local original=RegisterKeyBind
Key={F7=118,F8=119,F13=124,F14=125,F15=126,ONE=49,NUM_ONE=97}
ModifierKey={SHIFT=16,CONTROL=17,ALT=18}
local function install(base,to,wrapped)
    source="PalScouter"
    suffix="/mods/palscouter/scripts/main.lua"
    request={["Toggle nearby panel"]={id="TogglePanel",from=base,to=to}}
    RegisterKeyBind=wrapped or original
    seen=nil
    assert(load(code))()
end
local function run(key,mods,action,sourcePath,base)
    startKey=key
    startMods=mods
    startToken=action or "Toggle nearby panel"
    originalSpec=base or "F8"
    return assert(load([[
        local cfg={Keys={TogglePanel=originalSpec,ToggleSettings="F7",CycleSort="F13",ToggleCard="SHIFT+F8",NextPage="SHIFT+F7"}}
        local function fn() return cfg end
        local action=startToken
        callback=function() return fn(),action end
        local ret
        if startMods then ret=RegisterKeyBind(startKey,startMods,callback)
        else ret=RegisterKeyBind(startKey,callback) end
        return ret,cfg
    ]],sourcePath or "@D:\\Mods\\PalScouter\\Scripts\\main.lua"))()
end
install("F8","CONTROL+SHIFT+F14")
local ret,cfg=run(119)
assert(ret==71 and seen[1]==125 and seen[2][1]==17 and seen[2][2]==16 and seen[3]==callback)
assert(cfg.Keys.TogglePanel=="F8" and RegisterKeyBind==original)
run(119)
assert(seen[1]==119)
install("SHIFT+F8","NUM_ONE")
assert(run(119,{16},nil,nil,"SHIFT+F8")==71 and seen[1]==97 and seen[2]==callback)
install("F8","OFF")
run(119)
assert(not seen and RegisterKeyBind==original)
install("F8","F14")
run(119,nil,"Toggle settings modal")
assert(seen[1]==119 and RegisterKeyBind==original)
install("F8","F14")
run(119,nil,nil,"@D:/Mods/Other/Scripts/main.lua")
assert(seen[1]==119)
install("F8","F14")
run(118,nil,nil,nil,"F7")
assert(seen[1]==118)
install("F8","F14")
run(119,{16})
assert(seen[1]==119 and seen[2][1]==16)
for _,invalid in ipairs({"SHIFT+SHIFT+F14","F14+CTRL","UNKNOWN","F14++","F14+"}) do
    install("F8",invalid)
    assert(RegisterKeyBind==original)
end
local other=function(...) return original(...) end
install("F8","F14",other)
assert(RegisterKeyBind==other)
install("F8","F14")
local ok,msg=pcall(RegisterKeyBind,119)
assert(not ok and msg:find("arity"))
install("F8","F14")
assert(coroutine.resume(coroutine.create(function() run(119) end)))
assert(seen[1]==119)
print("registration semantics OK")
