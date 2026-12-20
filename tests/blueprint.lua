-- Run the production page's real hook with mock UE reflection objects.
local dir=debug.getinfo(1,"S").source:sub(2):match("^(.*[/\\])")
local file=assert(io.open(dir.."../package/Scripts/main.lua","rb"))
local source=file:read("a")
file:close()
local before,after
local received={}
function PKM_Request() end
function PKM_Poll() end
function PKM_Language() return "en" end
function PKM_Blueprint(msg)
    received[#received+1]=msg
    return msg:match(" Open L$") and "XBUTTON_ONE" or "F14"
end
function RegisterHook(path,a,b)
    assert(path=="/Script/Engine.Actor:EnableInput")
    before,after=a,b
end
function FName(s)return {ToString=function()return s end}end
assert(load(assert(source:match("^(.-)%-%- End blueprint input delegates%."))))()
local function array(list)
    return {ForEach=function(_,fn) for i,v in ipairs(list)do fn(i,{get=function()return v end}) end end}
end
local function row(name,fn,evt,ctrl)
    return {InputChord={Key={KeyName=FName(name)},bCtrl=ctrl or false,bShift=false,bAlt=false,bCmd=false},
        InputKeyEvent=evt or 0,FunctionNameToBind=FName(fn)}
end
local path="BlueprintGeneratedClass /Game/Mods/FreshBP/ModActor.ModActor_C"
local list={row("L","Open"),row("F13","Down"),row("F13","Up",1),row("B","Exit",0,true)}
local binding={GetClass=function()return {GetFullName=function()return "Class /Script/Engine.InputKeyDelegateBinding" end}end,
    InputKeyDelegateBindings=array(list)}
local class={GetFullName=function()return path end,DynamicBindingObjects=array({binding})}
local actor={IsValid=function()return true end,GetClass=function()return class end}
local ctx={get=function()return actor end}
local function key(i)return list[i].InputChord.Key.KeyName:ToString()end
before(ctx)
assert(key(1)=="ThumbMouseButton" and key(2)=="F13" and key(3)=="F13" and key(4)=="B")
before(ctx);after(ctx)
assert(key(1)=="ThumbMouseButton")
after(ctx)
assert(key(1)=="L" and #received==2 and received[2]=="seen FreshBP /Game/Mods/FreshBP/ModActor.ModActor_C Open L")
list[5]=row("AnyKey","Router")
before(ctx);assert(key(1)=="L");after(ctx)
list[5]=nil
path="BlueprintGeneratedClass /Game/Pal/Main_C"
before(ctx);assert(key(1)=="L");after(ctx)
assert(#received==2)
-- Two overrides targeting the same free key must not depend on delegate order.
path="BlueprintGeneratedClass /Game/Mods/FreshBP/ModActor.ModActor_C"
list[5]=row("J","First")
list[6]=row("K","Second")
before(ctx)
assert(key(1)=="ThumbMouseButton" and key(5)=="J" and key(6)=="K","ambiguous blueprint target")
after(ctx)
assert(key(1)=="L" and key(5)=="J" and key(6)=="K")
-- A later failed write must roll back earlier changes before EnableInput copies them.
list[6]=nil
local original=list[5].InputChord.Key
for _,mode in ipairs({"throw","ignore"}) do
    list[5].InputChord.Key=setmetatable({},{
        __index=original,
        __newindex=function() if mode=="throw" then error("write failed") end end
    })
    local start=#received
    before(ctx)
    assert(key(1)=="L" and key(5)=="J","partial blueprint write: "..mode)
    after(ctx)
    assert(#received==start+2,"failed plan acknowledged")
end
list[5].InputChord.Key=original
before(ctx)
assert(key(1)=="ThumbMouseButton" and key(5)=="F14")
after(ctx)
assert(key(1)=="L" and key(5)=="J")
-- An unrelated nested EnableInput must use its own plan and restore independently.
local other=row("M","Third")
local otherClass={GetFullName=function()return "BlueprintGeneratedClass /Game/Mods/FreshBP/Other.Other_C" end,
    DynamicBindingObjects=array({{GetClass=binding.GetClass,InputKeyDelegateBindings=array({other})}})}
local otherCtx={get=function()return {IsValid=actor.IsValid,GetClass=function()return otherClass end} end}
before(ctx)
before(otherCtx)
assert(other.InputChord.Key.KeyName:ToString()=="F14","nested class skipped")
before(ctx);after(ctx)
assert(key(1)=="ThumbMouseButton")
after(otherCtx)
assert(other.InputChord.Key.KeyName:ToString()=="M" and key(1)=="ThumbMouseButton")
after(ctx)
assert(key(1)=="L")
