-- Check the production import and conflict calculation with mock game bindings.
local dir=debug.getinfo(1,"S").source:sub(2):match("^(.*[/\\])")
local file=assert(io.open(dir.."../package/Scripts/main.lua","rb"))
local source=file:read("a")
file:close()
local split=assert(source:match("(local function split.-)local function limit"))
local model=assert(source:match("(local function originalRows.-)%-%- Borrow the authored"))
local import,clashes,title=assert(load(split..model.."return import,clashes,title"))()
ui={rows={}}
unreal,keyName,display={},{},{}
function ok(o)return o~=nil end
function note()end
function object()return {} end
function T(c)return c end
local function text(s)return {ToString=function()return s end} end
local function map(device)
    local row={ActionKeyName=text("Jump"),["Input Type"]=device,["Filter Type"]=0,
        BP_PalTextBlock_Name={GetText=function()return text("跳跃") end}}
    return {ForEach=function(_,fn)fn(1,{get=function()return row end}) end}
end
screen={KeySettings={InputActionsMap_KM=map(0),InputActionsMap_GP=map(1)}}
function FindAllOf()
    return {{GetActionConfigKeys=function(_,action,device)
        return {MainKey={KeyName=text(device==0 and "K" or "PadA")},SecondaryKey={KeyName=text("L")}}
    end}}
end
local data="PKMN1\t"..string.rep("A",64).."\tzh-Hans\tok\t0\n"..
    "Example\tOpen\t1\tKM\t打开\t\tK\tK\t=\tbind\tInherited\t\t0\n"
assert(import(data,true))
assert(#ui.rows==1 and ui.rows[1].index==1,"game actions leaked into mod rows")
local row=ui.rows[1]
for _,key in ipairs({"=","L"}) do
    row.target=key
    clashes()
    assert(row.risk and row.risk[1]=="Palworld" and title(row.risk)=="跳跃")
end
for _,key in ipairs({"OFF","PadA","F5"}) do
    row.target=key
    clashes()
    assert(not row.risk)
end
row.target="L"
assert(import(data,false))
clashes()
assert(#ui.rows==1 and ui.rows[1].risk and ui.rows[1].target=="L")
