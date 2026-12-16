-- Embedded at build time. Only validated tokens are supplied by the native side.
local original = rawget(_G,"RegisterKeyBind")
local dbg = debug
local function note(s) pcall(print,"[PalKeyManager] "..s.."\n") end
if type(original)~="function" or not dbg or not dbg.getinfo or not dbg.getupvalue
    or not dbg.getlocal or not Key or not ModifierKey then return note("unsupported Lua runtime") end
local info=dbg.getinfo(original,"Su")
if not info or info.what~="C" or info.nups~=2 then return note("nonstandard registration entry") end
local thread=coroutine.running()
local mods={SHIFT=16,CONTROL=17,ALT=18}
local function parse(s)
    if type(s)~="string" or s:find("++",1,true) or s:sub(-1)=="+" or s:sub(1,1)=="+" then return end
    local bits, list, key=0,{}
    for word in s:upper():gmatch("[^+]+") do
        if key then return end
        if word=="CTRL" then word="CONTROL" end
        if mods[word] then
            local bit=1<<mods[word]
            if bits&bit~=0 or ModifierKey[word]~=mods[word] then return end
            list[#list+1]=mods[word]
            bits=bits|bit
        else
            key=Key[word]
            if type(key)~="number" or key<1 or key>254 then return end
        end
    end
    if not key then return end
    return {key=key,mask=bits,mods=list}
end
local count=0
for _,r in pairs(request) do
    r.base=parse(r.from)
    if r.to~="OFF" then r.new=parse(r.to) end
    if not r.base or (not r.new and r.to~="OFF") then return note("invalid chord") end
    count=count+1
end
local function upvalue(fn,name)
    for i=1,32 do
        local k,v=dbg.getupvalue(fn,i)
        if not k then break end
        if k==name then return v end
    end
end
local function fromMain(f)
    local s=f and f.source
    return s and s:sub(1,1)=="@" and s:gsub("\\","/"):lower():sub(-#suffix)==suffix
end
local function mainLocal(wanted)
    for level=3,16 do
        local i=dbg.getinfo(level,"S")
        if not i then break end
        if i.what=="main" and fromMain(i) then
            for n=1,200 do
                local name,value=dbg.getlocal(level,n)
                if not name then break end
                if name==wanted then return value end
            end
        end
    end
end
-- Fixed entry hashes prove all five calls are adjacent and unconditional.
-- The first call preflights the complete current binding set before any override.
local ordered={
    {"TogglePanel","Toggle nearby panel"},{"ToggleSettings","Toggle settings modal"},
    {"CycleSort","Cycle sort"},{"ToggleCard","Toggle aim card"},{"NextPage","Next page"}
}
local expected,index={},1
local function preflight()
    local cfg=mainLocal("cfg")
    local keys=type(cfg)=="table" and rawget(cfg,"Keys")
    if type(keys)~="table" or getmetatable(keys) then return false end
    for _,pair in ipairs(ordered) do
        local chord=parse(rawget(keys,pair[1]))
        local r=request[pair[2]]
        if not chord or (r and (r.id~=pair[1] or chord.key~=r.base.key or chord.mask~=r.base.mask)) then
            return false
        end
        expected[pair[2]]=chord
    end
    return true
end
local function modifierMask(t)
    if type(t)~="table" or getmetatable(t) or #t>3 then return end
    local mask,count=0,0
    for i,v in pairs(t) do
        if type(i)~="number" or i%1~=0 or i<1 or i>#t or (v~=16 and v~=17 and v~=18) then return end
        if mask&(1<<v)~=0 then return end
        mask=mask|(1<<v)
        count=count+1
    end
    if count==#t then return mask end
end
-- A direct plan contains the complete final block, not just changed rows.
-- Its symbols must exist in the running main chunk before the first call.
local function checkDirect()
    local matched=0
    for _,item in ipairs(direct) do
        local spec=parse(item.base)
        if not spec then return false end
        if item.symbol~="" then
            local f=mainLocal(item.symbol)
            if type(f)~="function" then return false end
            local info=dbg.getinfo(f,"S")
            if not fromMain(info) or info.linedefined~=item.line then return false end
        end
        if source=="PalboxAnywhere" then
            local prefix=item.symbol=="handle_open_key" and "open" or "selector"
            if mainLocal(prefix.."_key")~=spec.key or modifierMask(mainLocal(prefix.."_modifiers"))~=spec.mask then return false end
            if mainLocal("config_load_ok")~=true or mainLocal("selector_ui_module_ok")~=true then return false end
        end
        expected[item.id]=spec
        local r=request[item.id]
        if r then
            if r.from~=item.base then return false end
            matched=matched+1
        end
    end
    return matched==count
end
local function identify(...)
    local n=select("#",...)
    local key,second,third=...
    local fn=(n==3 and third or second)
    if (n~=2 and n~=3) or type(fn)~="function" or not fromMain(dbg.getinfo(fn,"S")) then return end
    local token=upvalue(fn,"action")
    local r=request[token]
    local chord=r and r.base
    if direct then
        local item=direct[index]
        if not item or (index==1 and not checkDirect()) then return end
        local info=dbg.getinfo(fn,"S")
        if info.linedefined~=item.line or (item.symbol~="" and mainLocal(item.symbol)~=fn) then return end
        token=item.id
        r=request[token]
        chord=expected[token]
        index=index+1
    elseif source=="PalScouter" then
        if not ordered[index] or ordered[index][2]~=token then return end
        local target=upvalue(fn,"fn")
        if type(target)~="function" or not fromMain(dbg.getinfo(target,"S")) then return end
        if index==1 and not preflight() then return end
        chord=expected[token]
        index=index+1
    elseif source=="RingOfMercyToggle" then
        if fn~=mainLocal("onKey") or type(upvalue(fn,"toggle"))~="function" then return end
        token="ToggleRing"
        r=request[token]
        chord=r and r.base
    end
    if not chord then return end
    local mask=0
    if n==3 then
        mask=modifierMask(second)
        if not mask then return end
    end
    if chord.key~=key or chord.mask~=mask then return end
    if not r then return "pass" end
    return r,fn,token
end
local wrapper
local function restore()
    if rawget(_G,"RegisterKeyBind")==wrapper then rawset(_G,"RegisterKeyBind",original) end
end
wrapper=function(...)
    if coroutine.running()~=thread or rawget(_G,"RegisterKeyBind")~=wrapper then return original(...) end
    local ok,r,fn,token=pcall(identify,...)
    -- All reviewed targets register their first eligible action at startup.
    -- Leave an unexpected entry untouched. Never intercept a later rebuild.
    if not ok or not r then
        restore()
        note("unmatched registration, inherited")
        return original(...)
    end
    if r=="pass" then return original(...) end
    request[token]=nil
    count=count-1
    if count==0 then restore() end
    note((direct and source.."/" or "")..r.id.." "..r.from.." -> "..r.to.." requested")
    if not r.new then return end
    if #r.new.mods==0 then return original(r.new.key,fn) end
    return original(r.new.key,r.new.mods,fn)
end
rawset(_G,"RegisterKeyBind",wrapper)
