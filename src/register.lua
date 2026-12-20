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
        if type(i)~="number" or i%1~=0 or i<1 or i>#t or math.type(v)~="integer" or (v~=16 and v~=17 and v~=18) then return end
        if mask&(1<<v)~=0 then return end
        mask=mask|(1<<v)
        count=count+1
    end
    if count==#t then return mask end
end
-- These sites can run after startup. Never identify a dynamic action by
-- registration order. Use an indexed local or a token held by the callback.
if sites and sites.engine then
    local runtime=sites
    local function scriptFile(info,file)
        local path=info and info.source
        local ending=("/Mods/"..source.."/Scripts/"..file..".lua"):lower()
        return path and path:sub(1,1)=="@" and path:gsub("\\","/"):lower():sub(-#ending)==ending
    end
    -- UE4SS custom_module_searcher prepends "return function()\n" to
    -- required modules. Keep IDs in source coordinates; main.lua is raw.
    local function sourceLine(info,line)
        if runtime.reviewed and not fromMain(info) then return line-1 end
        return line
    end
    local function reviewedToken(caller,fn)
        local callback=dbg.getinfo(fn,"S")
        local line=sourceLine(callback,callback.linedefined)
        if source=="PalSSFree34HomeRecall" or source=="PalOK32GodHand" then
            if not scriptFile(caller,"ss_rt") then return end
            if fromMain(callback) and line==52 then return "Hotkey" end
            if not scriptFile(callback,"ss_logic") then return end
            if source=="PalSSFree34HomeRecall" and line==56 then return "Menu" end
            if source=="PalOK32GodHand" and line==416 then
                local mode=upvalue(fn,"idx")
                if math.type(mode)=="integer" and mode>=1 and mode<=7 then return "Mode"..mode end
            end
            return
        end
        if callback.source~=caller.source then return end
        if source=="WhiteCreativeMenu" and scriptFile(caller,"WhiteMenuLocalization") and line==172 then
            return "CycleLanguage"
        end
        if not fromMain(caller) then return end
        if source=="PalEZAdminTools" and line==caller.currentline then
            if line==72 then return "TogglePanel" end
            if line==84 then return "BackupToggle" end
        elseif source=="PalInsightQuickStack" and line==386 then
            return "QuickStack"
        elseif source=="PalInsight" and line==21455 then
            local prefix=upvalue(fn,"prefix")
            if prefix=="settings" or prefix=="palboxSearch" or prefix=="condenserFilter" or prefix=="potentialVision" then
                return prefix
            end
        elseif source=="SCWDSpeedHUD" and line==1303 then
            return upvalue(fn,"kind")
        end
    end
    local orderedSites={session=sites.session}
    local entries,byLine,seen={},{},{}
    local moduleFiles={}
    if runtime.modules then
        for index,file in ipairs(runtime.modules) do
            local path=file:lower()
            if moduleFiles[path] then return end
            moduleFiles[path]=index
        end
    end
    local function moduleFile(info)
        local path=info.source
        if not path or path:sub(1,1)~="@" then return end
        path=path:gsub("\\","/"):lower()
        local _,last=path:find(("/Mods/"..source.."/Scripts/"):lower(),1,true)
        if last then return moduleFiles[path:sub(last+1)] end
    end
    local function moduleToken(caller,fn)
        local callback=dbg.getinfo(fn,"S")
        local file,definition=moduleFile(caller),moduleFile(callback)
        if not file or not definition or caller.currentline<1 or callback.linedefined<1 then return end
        -- Both locations are covered by the script fingerprints. Never use
        -- registration order, a memory address or a key alone as identity.
        local token=("M%d_L%d_C%d_L%d"):format(file,caller.currentline,definition,callback.linedefined)
        local action=upvalue(fn,"actionId") or upvalue(fn,"action") or upvalue(fn,"idx") or upvalue(fn,"kind")
        if math.type(action)=="integer" and action>=0 then action=tostring(action) end
        if type(action)=="string" and action:match("^[A-Za-z0-9_]+$") then token=token.."_"..action end
        return token
    end
    local function report(id,key,mask,r)
        note("site "..source.."/"..id.." "..key.." "..mask.." "..(r and r.to or "=").." "..runtime.session)
    end
    for _,item in ipairs(sites) do
        item.poll=item.id:match("^Poll_")
        if item.poll then
            byLine[item.call]=item
            entries.FName=rawget(_G,"FName") or nil
        elseif runtime.runtime then
            byLine[runtime.modules and item.entry or item.call]=item
            local entry=rawget(_G,item.entry)
            if runtime.modules and not entry then goto nextEntry end
            if type(entry)~="function" then return end
            local meta=dbg.getinfo(entry,"Su")
            if meta.what~="C" or meta.nups~=2 then return end
            entries[item.entry]=entry
        else
            orderedSites[#orderedSites+1]=item
        end
        ::nextEntry::
    end
    local function inspect(name,...)
        local level=4 -- inspect, pcall, scoped, caller
        local caller=dbg.getinfo(level,"Slf")
        local guarded=caller and caller.func==pcall
        if guarded then level=level+1;caller=dbg.getinfo(level,"Sl") end
        if not caller or (not runtime.modules and not runtime.reviewed and not fromMain(caller)) then return end
        local item=byLine[runtime.modules and name or sourceLine(caller,caller.currentline)]
        if not item or (not runtime.modules and item.guarded~=guarded) then return end
        local key,second,third=...
        local n=select("#",...)
        if name=="FName" then
            if not item.poll or n~=1 or not runtime.engine[key] or (item.ue~="" and key~=item.ue) then return end
            return item.id,runtime.engine[key],0
        end
        if item.poll or item.entry~=name or (n~=2 and n~=3) or math.type(key)~="integer" or key<1 or key>254 then return end
        local fn,mask=second,0
        if n==3 then fn,mask=third,modifierMask(second) end
        if not mask or type(fn)~="function" then return end
        local token
        if runtime.modules then
            token=moduleToken(caller,fn)
        elseif runtime.reviewed then
            token=reviewedToken(caller,fn)
        elseif dbg.getinfo(fn,"S").source~=caller.source then return
        elseif item.symbol~="" then
            for i=1,128 do
                local k,v=dbg.getlocal(level,i)
                if not k then break end
                if k==item.symbol then
                    if token~=nil or type(v)~="string" then return end
                    token=v
                end
            end
        else
            token=upvalue(fn,"action") or upvalue(fn,"actionId") or upvalue(fn,"binding") or upvalue(fn,"item")
            if type(token)=="table" and not getmetatable(token) then
                token=rawget(token,"actionId") or rawget(token,"id") or rawget(token,"name")
            end
        end
        if type(token)~="string" or not token:match("^[a-zA-Z_][a-zA-Z0-9_]*$") then return end
        local id=item.id.."_"..token
        if #id>48 then return end
        return id,key,mask,fn
    end
    for name,entry in pairs(entries) do
        local function scoped(...)
            if rawget(_G,name)~=scoped then return entry(...) end
            local ok,id,key,mask,fn=pcall(inspect,name,...)
            if not ok or not id then return entry(...) end
            local r=request[id]
            if r and (r.base.key~=key or r.base.mask~=mask) then r=nil end
            if seen[id] and (fn or seen[id]~=key) then
                if seen[id]~="duplicate" then seen[id]="duplicate";report(id,key,mask,nil) end
                return entry(...)
            end
            if seen[id] then return entry(r and r.ue or (...)) end
            local function done(...)
                seen[id]=key;report(id,key,mask,r)
                return ...
            end
            if not r then return done(entry(...)) end
            if not fn then return done(entry(r.ue)) end
            if not r.new then return done() end
            if #r.new.mods==0 then return done(entry(r.new.key,fn)) end
            return done(entry(r.new.key,r.new.mods,fn))
        end
        rawset(_G,name,scoped)
    end
    if #orderedSites==0 then return end
    sites=orderedSites
end
-- Only for statically identified sites. Keep the original sync or
-- async entry, argument list, callback and return values. Observe baseline
-- registrations too, so a key from a config file never has to be guessed.
if sites then
    local originals,wrappers={},{}
    local late=sites[1].scope~=0
    local reported=false
    local function restoreAll()
        for name,wrapper in pairs(wrappers) do
            if rawget(_G,name)==wrapper then rawset(_G,name,originals[name]) end
        end
    end
    local function match(item,name,...)
        if not item or item.entry~=name or (not late and coroutine.running()~=thread) then return end
        -- match -> pcall -> wrapper -> [author's pcall] -> main or initializer
        local caller=dbg.getinfo(4,"Slf")
        if item.guarded then
            if not caller or caller.func~=pcall then return end
            caller=dbg.getinfo(5,"Sl")
        end
        if not fromMain(caller) or caller.currentline~=item.call then return end
        if late then
            if caller.what~="Lua" or caller.linedefined~=item.scope then return end
        elseif caller.what~="main" then return end
        local n=select("#",...)
        local key,second,third=...
        if (n~=2 and n~=3) or math.type(key)~="integer" or key<1 or key>254 then return end
        local fn,mask=second,0
        if n==3 then fn,mask=third,modifierMask(second) end
        if not mask or type(fn)~="function" then return end
        if item.literal and (item.literal.key~=key or item.literal.mask~=mask) then return end
        local cb=dbg.getinfo(fn,"S")
        if cb.source~=caller.source or cb.linedefined~=item.line or cb.lastlinedefined~=item.last then return end
        if item.symbol~="" then
            local expected
            if item.global then expected=rawget(_G,item.symbol) else expected=mainLocal(item.symbol) end
            if expected~=fn then return end
        end
        local r=request[item.id]
        if r and (r.base.key~=key or r.base.mask~=mask) then return end
        return "site "..source.."/"..item.id.." "..key.." "..mask.." "..(r and r.to or "=").." "..sites.session,r,fn
    end
    local function wrap(name,entry)
        return function(...)
            if rawget(_G,name)~=wrappers[name] then return entry(...) end
            local ok,record,r,fn=pcall(match,sites[index],name,...)
            if not ok or not record then
                if not late or not reported then restoreAll() end
                return entry(...)
            end
            local publish=not reported
            index=index+1
            if index>#sites then
                -- With a saved override the same initializer may run again
                -- on a later world load. Keep its exact-site checks in this
                -- Lua state only. All other registrations pass through.
                if late and count>0 then index=1;reported=true else restoreAll() end
            end
            local function published(...)
                if publish then note(record) end
                return ...
            end
            if not r then return published(entry(...)) end
            if not r.new then return published() end
            if #r.new.mods==0 then return published(entry(r.new.key,fn)) end
            return published(entry(r.new.key,r.new.mods,fn))
        end
    end
    for _,item in ipairs(sites) do
        if late then
            item.literal=parse(item.base)
            if not item.literal then return end
        end
        local name=item.entry
        if not originals[name] then
            local entry=rawget(_G,name)
            if type(entry)~="function" then return end
            local details=dbg.getinfo(entry,"Su")
            if not details or details.what~="C" or details.nups~=2 then return end
            originals[name]=entry
            wrappers[name]=wrap(name,entry)
        end
    end
    for name,wrapper in pairs(wrappers) do rawset(_G,name,wrapper) end
    return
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
local function knownCallback(item,fn)
    if source=="AutoPick2" then
        if item.id~="ToggleAutoPick" or item.line~=72 then return false end
        local info=dbg.getinfo(fn,"u")
        if not info or info.nups~=1 then return false end
        local name,value=dbg.getupvalue(fn,1)
        if name~="CDO_ENABLED" or type(value)~="boolean" then return false end
    end
    return true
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
        if not knownCallback(item,fn) then return end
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
