#include <windows.h>
#include <bcrypt.h>
#include <filesystem>
#include <fstream>
#include <array>
#include <cstdlib>
#include <iostream>
#include <lua.hpp>
#include "hash.hpp"
#include "adapter.hpp"

void check(bool ok,const std::string& why){if(!ok) throw std::runtime_error(why);}
int collect(lua_State* L){
    int n=lua_gettop(L);
    check(n==2||n==3,"arity");
    lua_getglobal(L,"events");
    lua_createtable(L,n,0);
    lua_pushvalue(L,lua_upvalueindex(1));lua_setfield(L,-2,"entry");
    for(int i=1;i<=n;i++){lua_pushvalue(L,i);lua_rawseti(L,-2,i);}
    lua_rawseti(L,-2,lua_rawlen(L,-2)+1);
    return 0;
}
void run(lua_State* L,const std::string& scriptText,const char* source="test"){
    if(luaL_loadbuffer(L,scriptText.data(),scriptText.size(),source) || lua_pcall(L,0,0,0))
        throw std::runtime_error(lua_tostring(L,-1));
}
int main(int argc,char** argv) try {
    if(argc==4 && std::string_view(argv[1])=="--inspect"){
        std::string name=argv[3];
        auto plan=inspectDirect(fs::path(argv[2])/"PalKeyManager",std::wstring(name.begin(),name.end()));
        auto category=plan.actionMap?"keymap":!plan.modules.empty()?"modules":plan.runtime?"runtime":plan.observe()?"sites":"direct";
        std::cout<<name<<" "<<category<<" "<<plan.actions.size()<<" "<<plan.hash<<" "<<plan.settingsHash;
        for(const auto& a:plan.actions)std::cout<<" "<<a.id<<"="<<(plan.observe()?std::to_string(a.call):a.base);
        std::cout<<"\n";
        return 0;
    }
    check(argc==2,"fixture path");
    check(utf8(L"").empty() && utf8(L"Mod-\u4e2d\U0001F600")=="Mod-\xE4\xB8\xAD\xF0\x9F\x98\x80","UTF-8 source");
    bool invalidName=false;
    try {utf8(std::wstring(1,wchar_t(0xD800)));} catch(const std::runtime_error&) {invalidName=true;}
    check(invalidName,"invalid UTF-16 must not alias another source");
    const fs::path root=fs::path(argv[1])/"PalKeyManager";
    const std::string fingerprint(64,'A');
    auto parse=[](const std::string& body){return parseConfig(digest(body)+"\n"+body);};
    auto first="PKM2\nExample "+fingerprint+" Valid F8 CONTROL+ALT+SHIFT+F14 E4B8AD\n";
    check(parse(first).changes.size()==1,"valid alias/chord");
    check(parse(first+"\n").checksum=="invalid","empty trailing row");
    check(parse("PKM1\nExample\n"+fingerprint+"\nValid F8 OFF\n").changes.size()==1,"legacy");
    for(auto bad:{"B F8 UNKNOWN -","B F8 SHIFT+ALT+F9 -","B F8 F25 -","B F8 F9 FF",
                  "B F8 F9 00","B F8 F9 C280","B F8 F9 C0AF","B F8 F9  -","B F8 F9 - ",
                  "B F8 F9 F09F","B F8 F9 ED A0","B F8 F9 EDA080","B+ F8 F9 -","B OBSERVED OFF -"}){
        auto broken=parse(first+"Example "+fingerprint+" "+bad+"\n");
        check(broken.checksum=="invalid" && broken.changes.empty(),"partial corrupt file applied");
    }
    check(parse(first+"PKM_ObservedLabel "+fingerprint+" U1 OBSERVED OFF -\n").changes.empty(),"observed override");
    check(!validAlias(std::string(98,'4')) && validAlias(std::string(96,'4')),"alias limit");
    auto rejected=[](std::string_view s){check(direct::analyze(s,digest).actions.empty(),"unsafe registration accepted");};
    rejected("-- RegisterKeyBind(Key.Q, fake)");
    rejected("local name='RegisterKeyBind(Key.A, foo)'");
    rejected("--[[\nRegisterKeyBind(Key.F13,function() end)\n]]");
    rejected("if true then RegisterKeyBind(Key.X,function() end) end");
    rejected("RegisterKeyBindAsync(Key.K,function() end)");
    rejected("local key=readKey() RegisterKeyBind(key,function() end)");
    rejected("local k=Key.K k=Key.L RegisterKeyBind(k,function() end)");
    rejected("local t={K=Key.F17,K=Key.K} RegisterKeyBind(t.K,function() end)");
    rejected("local t={K=Key.F17} RegisterKeyBind(t.other,function() end)");
    rejected("local t={K=Key.F17} RegisterKeyBind(t[k],function() end)");
    rejected("local t={K=Key.F17} t.K=Key.F18 RegisterKeyBind(t.K,function() end)");
    rejected("local function b(k,f) if k then RegisterKeyBind(k,f) end end b(Key.K,function() end)");
    rejected("local function b(k,f) RegisterKeyBind(Key.X,f) end b(Key.K,function() end)");
    rejected("local function b(k,f) RegisterKeyBind(k,f) end b(Key.F17,{},function() end)");
    rejected("local function b(k,f) RegisterKeyBind(k,f) end b(Key.K,b)");
    rejected("RegisterKeyBind(Key.K,function() a() end) RegisterKeyBind(Key.K,function() b() end)");
    rejected("RegisterKeyBind(Key.K,function() end) RegisterKeyBind(Key.L,function() end)");
    rejected("local function f() end RegisterKeyBind(Key.K,f) RegisterKeyBind(Key.L,f)");
    rejected("local function f() RegisterKeyBind(Key.L,function() end) end RegisterKeyBind(Key.F13,f)");
    rejected("local Key=1 RegisterKeyBind(Key.X,function() end)");
    rejected("RegisterKeyBind(Key.K,function() end) if enabled then RegisterKeyBind(Key.L,f) end");
    rejected("RegisterKeyBind(Key.X,{ModifierKey.SHIFT,ModifierKey.SHIFT},function() end)");
    rejected("RegisterKeyBind(Key.X,function() end) ExecuteWithDelay(10,doit)");
    rejected("local function f() end RegisterKeyBind(Key.K,f) RegisterKeyBind(Key.Y,missing)");
    std::string fixture=R"(return { OpenKey="k", ModifierKeys={"shift", "control"}, SelectorKey="L", SelectorModifierKeys={}, DebugMode=false, AllowWhileMounted=false, AllowInStage=false, })";
    auto box=boxPlan(fixture);
    check(box.actions.size()==2 && box.actions[0].base=="CONTROL+SHIFT+K" && box.actions[1].base=="L","literal config");
    check(boxPlan(fixture+" load()").actions.empty() && boxPlan("return {}").actions.empty(),"unsupported config");
    check(boxPlan(fixture.replace(fixture.find("control"),7,"shift")).actions.empty(),"duplicate modifiers");
    auto p=inspectDirect(root,L"DirectSample");
    check(p.actions.size()==4 && p.actions[0].id=="Local_Flash" && p.actions[1].id=="Local_Pin","named");
    check(p.actions[2].base=="SHIFT+F13" && p.actions[3].id.starts_with("Anon_"),"anonymous");
    auto other=inspectDirect(root,L"DirectOther");
    check(other.actions.size()==4 && other.actions[0].base=="F13" &&
          other.actions[1].base=="ALT+L" && other.actions[2].base=="SHIFT+L" &&
          other.actions[3].base=="L" && inspectDirect(root,L"DirectConditional").actions.empty(),
          "independent sources and shared-key fixture");
    check(inspectDirect(root,std::wstring(49,L'x')).actions.empty(),"overlong source name rejected");
    check(inspectDirect(root,L"MissingSource").actions.empty(),"missing source rejected");
    check(autoPickPlan(std::string(20000,' ')).actions.empty(),"overlong config rejected");
    {
        auto lockedPath=root.parent_path()/L"DirectOther"/L"Scripts"/L"main.lua";
        HANDLE locked=CreateFileW(lockedPath.c_str(),GENERIC_READ,0,nullptr,OPEN_EXISTING,
            FILE_ATTRIBUTE_NORMAL,nullptr);
        check(locked!=INVALID_HANDLE_VALUE,"lock fixture open");
        auto unreadable=inspectDirect(root,L"DirectOther");
        CloseHandle(locked);
        check(unreadable.actions.empty(),"unreadable source accepted");
    }
    {
        auto temp=fs::temp_directory_path()/("pkm-direct-path-"+std::to_string(GetCurrentProcessId()));
        std::error_code pathEc;
        fs::remove_all(temp,pathEc);
        fs::create_directories(temp/"Mods"/"PalKeyManager",pathEc);
        auto link=temp/"Mods"/"AutoPick2"/"Scripts";
        fs::create_directories(link.parent_path(),pathEc);
        auto target=root.parent_path()/L"AutoPick2"/L"Scripts";
        std::wstring command=L"cmd /c mklink /J \""+link.wstring()+L"\" \""+target.wstring()+L"\" >nul 2>&1";
        if(_wsystem(command.c_str())==0) {
            auto blocked=inspectDirect(temp/"Mods"/"PalKeyManager",L"AutoPick2");
            RemoveDirectoryW(link.c_str());
            fs::remove_all(temp,pathEc);
            check(blocked.actions.empty(),"reparse Scripts directory accepted");
        } else {
            fs::remove_all(temp,pathEc);
        }
    }
    auto autoPick=[&](const std::string& key,const std::string& mod,const std::string& extra){
        return std::string("local _config = {\n")
            +"    DELAY_TIME=500,\n    DEFAULT_RADIUS=0.5,\n    AUTO_PICKUP_RADIUS=5000,\n"
            +"    TOGGLE_KEY=\""+key+"\",\n    TOGGLE_MODIFIER=\""+mod+"\",\n}\nreturn _config\n"+extra;
    };
    auto ap=inspectDirect(root,L"AutoPick2");
    check(ap.actions.size()==1 && ap.actions[0].id=="ToggleAutoPick" &&
          ap.actions[0].base=="ALT+L" && ap.actions[0].line==72 &&
          ap.actions[0].local.empty() && !ap.settingsHash.empty(),"AutoPick2 fixed source plan");
    auto apShift=autoPickPlan(autoPick("F20","SHIFT",""));
    check(apShift.actions.size()==1 && apShift.actions[0].id=="ToggleAutoPick" &&
          apShift.actions[0].base=="SHIFT+F20","AutoPick2 literal settings");
    auto apCtrl=autoPickPlan(autoPick("K","CONTROL",""));
    check(apCtrl.actions.size()==1 && apCtrl.actions[0].base=="CONTROL+K","AutoPick2 control");
    for(auto [key,mod]:std::initializer_list<std::pair<std::string,std::string>>{
        {"UP_ARROW","ALT"},{"NUM_ONE","CONTROL"},{"LEFT_MOUSE_BUTTON","SHIFT"},{"ESCAPE","ALT"},{"F24","SHIFT"}}){
        auto p=autoPickPlan(autoPick(key,mod,""));
        check(p.actions.size()==1 && p.actions[0].base==mod+"+"+key,"AutoPick2 valid key shape");
    }
    check(!autoPickPlan("local _config={DELAY_TIME=500,DEFAULT_RADIUS=0.5,AUTO_PICKUP_RADIUS=5000,TOGGLE_KEY=\"L\",TOGGLE_MODIFIER=\"ALT\"}; return _config;").actions.empty(),"AutoPick2 semicolon wrapper");
    auto cfgWith=[&](const std::string& delay){
        return std::string("local _config={DELAY_TIME=")+delay+",DEFAULT_RADIUS=0.5,AUTO_PICKUP_RADIUS=5000,TOGGLE_KEY=\"L\",TOGGLE_MODIFIER=\"ALT\"} return _config";
    };
    check(!autoPickPlan(cfgWith("500")).actions.empty() && !autoPickPlan(cfgWith("500.0")).actions.empty(),"AutoPick2 integer/decimal");
    for(auto bad:{"500 . 0","1e3","-1","0x10","1..2","1.",".5","5 .0","5. 0",""})
        check(autoPickPlan(cfgWith(bad)).actions.empty(),"AutoPick2 spaced or exotic number accepted");
    int unsafeIndex=0;
    for(auto bad:{
        autoPick("l","ALT",""), autoPick("L","alt",""), autoPick("NOPE","ALT",""),
        autoPick("L","WIN",""), autoPick("L","CTRL",""), autoPick("ALT+L","ALT",""),
        autoPick("F0","ALT",""), autoPick("F25","ALT",""), autoPick("CONTROL","ALT",""),
        autoPick("","ALT",""), autoPick("L","",""),
        autoPick("L","ALT","load()"), autoPick("L","ALT","")+"; require('x')"}){
        check(autoPickPlan(bad).actions.empty(),"AutoPick2 unsafe setting accepted #"+std::to_string(++unsafeIndex));
    }
    auto missingKey="local _config={DELAY_TIME=500,DEFAULT_RADIUS=0.5,AUTO_PICKUP_RADIUS=5000,TOGGLE_MODIFIER=\"ALT\"} return _config";
    auto dupKey="local _config={DELAY_TIME=500,DEFAULT_RADIUS=0.5,AUTO_PICKUP_RADIUS=5000,TOGGLE_KEY=\"L\",TOGGLE_KEY=\"K\",TOGGLE_MODIFIER=\"ALT\"} return _config";
    auto unknownKey="local _config={DELAY_TIME=500,DEFAULT_RADIUS=0.5,AUTO_PICKUP_RADIUS=5000,TOGGLE_KEY=\"L\",TOGGLE_MODIFIER=\"ALT\",EXTRA=1} return _config";
    auto stringDelay="local _config={DELAY_TIME=\"500\",DEFAULT_RADIUS=0.5,AUTO_PICKUP_RADIUS=5000,TOGGLE_KEY=\"L\",TOGGLE_MODIFIER=\"ALT\"} return _config";
    auto wrongAlias="local _config={DELAY_TIME=500,DEFAULT_RADIUS=0.5,AUTO_PICKUP_RADIUS=5000,TOGGLE_KEY=\"L\",TOGGLE_MODIFIER=\"ALT\"} return other";
    auto escaped="local _config={DELAY_TIME=500,DEFAULT_RADIUS=0.5,AUTO_PICKUP_RADIUS=5000,TOGGLE_KEY=\"L\\x00\",TOGGLE_MODIFIER=\"ALT\"} return _config";
    auto missingMod="local _config={DELAY_TIME=500,DEFAULT_RADIUS=0.5,AUTO_PICKUP_RADIUS=5000,TOGGLE_KEY=\"L\"} return _config";
    auto arrayMod="local _config={DELAY_TIME=500,DEFAULT_RADIUS=0.5,AUTO_PICKUP_RADIUS=5000,TOGGLE_KEY=\"L\",TOGGLE_MODIFIER={\"ALT\"}} return _config";
    auto numberMod="local _config={DELAY_TIME=500,DEFAULT_RADIUS=0.5,AUTO_PICKUP_RADIUS=5000,TOGGLE_KEY=\"L\",TOGGLE_MODIFIER=18} return _config";
    auto boolKey="local _config={DELAY_TIME=500,DEFAULT_RADIUS=0.5,AUTO_PICKUP_RADIUS=5000,TOGGLE_KEY=true,TOGGLE_MODIFIER=\"ALT\"} return _config";
    for(auto bad:{missingKey,dupKey,unknownKey,stringDelay,wrongAlias,escaped,missingMod,arrayMod,numberMod,boolKey})
        check(autoPickPlan(bad).actions.empty(),"AutoPick2 malformed settings accepted");
    std::string boxFixture=R"(return { OpenKey="k", ModifierKeys={"shift", "control"}, SelectorKey="L", SelectorModifierKeys={}, DebugMode=false, AllowWhileMounted=false, AllowInStage=false, })";
    check(boxPlan(boxFixture).actions.size()==2,"Palbox baseline settings");
    check(boxPlan("local cfg={ OpenKey=\"k\", ModifierKeys={\"shift\",\"control\"}, SelectorKey=\"L\", SelectorModifierKeys={}, DebugMode=false, AllowWhileMounted=false, AllowInStage=false, } return cfg").actions.empty(),"Palbox wrapper must remain unsupported");
    Config apCfg;
    apCfg.changes={{"AutoPick2",bindingHash(ap.hash,ap.settingsHash),"ToggleAutoPick","ALT+L","F20","-"}};
    auto apWrapper=script(apCfg,root,L"AutoPick2",ap);
    check(!apWrapper.empty(),"AutoPick2 wrapper missing");
    check(script(Config{},root,L"AutoPick2",ap).empty(),"AutoPick2 empty request");
    check(script(Config{{{"Other",ap.hash,"ToggleAutoPick","ALT+L","F20","-"}}},root,L"AutoPick2",ap).empty(),"AutoPick2 wrong source");
    check(script(Config{{{"AutoPick2",ap.hash,"WrongId","ALT+L","F20","-"}}},root,L"AutoPick2",ap).empty(),"AutoPick2 wrong action");
    check(script(Config{{{"AutoPick2",ap.hash,"ToggleAutoPick","ALT+L","F20","-"}}},root,L"AutoPick2",ap).empty(),
          "AutoPick2 legacy undecorated dependency hash rejected");
    apCfg.changes[0].base="F20";
    check(script(apCfg,root,L"AutoPick2",ap).empty(),"AutoPick2 base mismatch");
    apCfg.changes[0].base="ALT+L";apCfg.changes[0].hash=std::string(64,'0');
    check(script(apCfg,root,L"AutoPick2",ap).empty(),"AutoPick2 version mismatch");
    auto driftCfg=autoPick("L","ALT","");
    auto radiusPos=driftCfg.find("AUTO_PICKUP_RADIUS=5000");
    check(radiusPos!=std::string::npos,"drift fixture");
    driftCfg.replace(radiusPos,std::string("AUTO_PICKUP_RADIUS=5000").size(),"AUTO_PICKUP_RADIUS=4500");
    auto apDrift=autoPickPlan(driftCfg);
    check(apDrift.actions.size()==1 && apDrift.actions[0].base=="ALT+L" &&
          apDrift.settingsHash!=ap.settingsHash,"AutoPick2 drift plan");
    Config oldRequest{{{"AutoPick2",bindingHash(ap.hash,ap.settingsHash),"ToggleAutoPick","ALT+L","F20","-"}}};
    auto scratch=fs::absolute(argv[0]).parent_path()/("pkm-direct-"+std::to_string(GetCurrentProcessId())+"-"+std::to_string(GetTickCount64()));
    check(fs::create_directory(scratch),"create AutoPick2 test directory");
    auto manager=scratch/"PalKeyManager", scripts=scratch/"AutoPick2/Scripts";
    fs::create_directories(manager/"adapters");
    const std::string loop=R"lua(for _,item in ipairs(bindings) do
    local action=item.name
    RegisterKeyBind(Key[item.key],function() fired=action end)
end
)lua";
    const std::string polling=R"lua(local held={KeyName=FName("L")}
function tick(pc)
    return pc:IsInputKeyDown(held),pc:WasInputKeyJustPressed({KeyName=FName("F13")})
end
other=FName("L")
)lua";
    auto probe=[&](const char* name,const std::string& text){
        auto dir=scratch/name/"Scripts";fs::create_directories(dir);
        std::ofstream(dir/"main.lua",std::ios::binary)<<text;
        return inspectDirect(manager,fs::path(name).wstring());
    };
    auto dynamic=probe("RuntimeKeys",loop),poll=probe("HoldKeys",polling);
    auto routerCode=R"lua(
package.preload["demo.keybinds"]=function()
    local api={}
    local actions={{id="open",config_key="Open",selector="Open"},{id="close",config_key="Close",selector="Close"}}
    function api.actions()return actions end
    function api.from_ue(k,shift,ctrl,alt,cmd)
        local vk=({L=76,F13=124,F14=125,Add=107,ThumbMouseButton=5})[k]
        if not vk then return end
        return {key={virtual_key=vk,ue_name=k},shift=shift,ctrl=ctrl,alt=alt,command=cmd,
            canonical=(ctrl and "Ctrl+" or "")..(alt and "Alt+" or "")..(shift and "Shift+" or "")..k}
    end
    function api.chord_for_config(c,k)return api.from_ue(c[k],false,false,false,false) end
    return api
end
package.preload["demo.input"]=function()
    local api=require("demo.keybinds")
    local input={}
    input.__index=input
    function input:sync_bindings() return self.ready,42 end
    function input:_action_for_chord(key)
        if self.extra and key=="Alt+ThumbMouseButton" then return {id="hidden"} end
        for _,action in ipairs(api.actions())do
            if api.chord_for_config(self.config,action.config_key).canonical==key then return action end
        end
    end
    return input
end
local input=require("demo.input")
router=setmetatable({ready=true,config={Open="Add",Close="F13",EnablePlainHotkeys=true,RequireSlotPrefix=false}},input)
)lua";
    auto gameRoot=scratch/"bridge/game";
    auto mapRoot=gameRoot/"Mods/NativeMods/UE4SS/Mods/PalKeyManager";
    auto module=mapRoot.parent_path()/"FreshMap/Scripts";
    auto pak=gameRoot/"Pal/Content/Paks/LogicMods/FreshMap.pak";
    fs::create_directories(module);
    fs::create_directories(mapRoot);
    fs::create_directories(pak.parent_path());
    std::ofstream(module/"main.lua",std::ios::binary)<<routerCode;
    check(!inspectDirect(mapRoot,L"FreshMap").observe(),"missing bridge package");
    std::ofstream(pak)<<"fixture";
    auto mapPlan=inspectDirect(mapRoot,L"FreshMap");
    check(mapPlan.observe() && mapPlan.settingsHash==sha256(pak),"action table behind AnyKey");
    check(dynamic.observe() && poll.actions.size()==2,"dynamic registration and scoped polling discovery");
    const std::string indexed=R"lua(local function bind(tag,fn)
    if not IsKeyBindRegistered(defs[tag].Key) then
        pcall(RegisterKeyBindAsync,defs[tag].Key,defs[tag].mods,fn)
    end
end
bind("Open",function() fired="Open" end)
bind("Pin",function() fired="Pin" end)
)lua";
    auto helper=probe("Indexed",indexed);
    check(helper.runtime && helper.actions.front().local=="tag","indexed registration helper");
    const std::string configured="function down(pc) return pc:WasInputKeyJustReleased({KeyName=FName(cfg.Toggle)}) end";
    auto variable=probe("ConfigQuery",configured);
    check(variable.runtime && variable.actions.size()==1,"config polling");
    const std::string mixedCode=R"lua(local held={KeyName=FName("L")}
function isHeld(pc) return pc:IsInputKeyDown(held) end
local function Toggle() fired="Mixed" end
RegisterKeyBind(Key.L,Toggle)
)lua";
    auto mixed=probe("Mixed",mixedCode);
    check(mixed.actions.size()==2 && mixed.actions.front().id=="Call_Toggle" &&
          mixed.actions.back().id=="Poll_1","registration and polling in one script");
    const std::string timerCode=R"lua(ExecuteWithDelay(250,function()
    RegisterKeyBindAsync(Key.F13,function() fired="Timer" end)
    RegisterKeyBind(Key.L,function() fired="Second" end)
end)
)lua";
    auto timer=probe("DelayedKeys",timerCode);
    check(timer.observe() && timer.actions.size()==2 && timer.actions[0].async && timer.actions[0].scope==1,
          "timer callback registration");
    check(probe("CustomTimer","object:ExecuteWithDelay(200,function() RegisterKeyBind(Key.L,function() end) end)").actions.empty(),
          "unverified scheduler");
    check(probe("BadPoll","local k={KeyName=FName('L')}\nshow(k)\npc:IsInputKeyDown(k)").actions.empty(),
          "don't modify a displayed key");
    check(probe("AmbiguousPoll","pc:IsInputKeyDown({KeyName=FName('L')});FName('L')").actions.empty(),
          "multiple constructors at same site");
    auto generic=scratch/"FreshMod/Scripts";
    fs::create_directories(generic);
    const std::string fresh=R"lua(--[=[ RegisterKeyBind(Key.F1, fake) ]=]
local cfg = require("config")
local marker = [[RegisterKeyBindAsync(Key.F2, fake)]]
local function OpenMap() hits.map=hits.map+1 end
RegisterKeyBind(Key[cfg.MapKey], {ModifierKey[cfg.Modifier]}, OpenMap)
function ToggleMenu() hits.menu=hits.menu+1 end
pcall(RegisterKeyBindAsync, Key.F13, ToggleMenu)
local ok = pcall(RegisterKeyBind, Key.F13,
    function() hits.pin=hits.pin+1 end)
assert(ok)
RegisterKeyBindAsync(Key.XBUTTON_ONE, function() hits.mouse=hits.mouse+1 end)
print(marker)
)lua";
    std::ofstream(generic/"main.lua",std::ios::binary)<<fresh;
    std::ofstream(generic/"config.lua",std::ios::binary)<<"return {MapKey='L',Modifier='ALT'}";
    auto site=inspectDirect(manager,L"FreshMod");
    check(site.actions.size()==4,"fresh mod: business code, config, pcall and async sites");
    auto hinted=direct::discover("pcall(RegisterKeyBind,Key[config.OpenHotkey],function()end)",digest);
    check(hinted.actions.size()==1 && hinted.actions[0].hint=="OpenHotkey" &&
          hinted.actions[0].base.empty(),"config field is a hint only");
    check(site.settingsHash==digest("config.lua:"+sha256(generic/"config.lua")+"\n"),"site dependency contract");
    auto lateDir=scratch/"Late-Keys/Scripts";
    fs::create_directories(lateDir);
    const std::string lateCode=R"lua(local function initialize()
    RegisterKeyBind(Key.L, function() hits.map=hits.map+1 end)
    RegisterKeyBind(Key.F13, {ModifierKey.SHIFT}, function() hits.pin=hits.pin+1 end)
    if diagnostic then
        RegisterKeyBind(Key.F20, function() hits.test=hits.test+1 end)
    end
end
onWorld=initialize
)lua";
    std::ofstream(lateDir/"main.lua",std::ios::binary)<<lateCode;
    auto late=inspectDirect(manager,L"Late-Keys");
    check(late.actions.size()==2 && late.settingsHash=="-" && late.actions[0].base=="L" && late.actions[1].base=="SHIFT+F13",
          "named initializer with delayed literal sites");
    for(auto s:{
        "if enabled then RegisterKeyBind(Key.X,function() end) end",
        "for i=1,3 do RegisterKeyBind(Key.X,function() end) end",
        "local function later() RegisterKeyBindAsync(Key.X,function() end) end",
        "local function later() if ok then RegisterKeyBind(Key.X,function() end) end end",
        "local function later() while active do RegisterKeyBind(Key.X,function() end) end end",
        "local function later() RegisterKeyBind(Key.X,function() end)\nif ok then RegisterKeyBind(Key.X,function() ok() end) end end",
        "local function later() RegisterKeyBind(variable,function() end) end",
        "local function later() RegisterKeyBind(Key.X,function() end) end\nRegisterKeyBind(Key.Y,function() ok() end)",
        "while RegisterKeyBind(Key.X,function() end) do break end",
        "local function earlier() RegisterKeyBind(Key.X,function() end) end\nlocal function later() RegisterKeyBind(Key.Y,function() ok() end) end",
        "local b=RegisterKeyBind b(Key.F9,function() end)",
        "local function f() end\nRegisterKeyBind(Key.F9,f)\nRegisterKeyBindAsync(Key.F8,f)",
        "RegisterKeyBind(Key.F9,function() end)\nRegisterKeyBind(Key.F8,function() end)",
        "--[==[RegisterKeyBind(Key.F9,function() end)]==]",
        "RegisterKeyBind(Key.F9,function() end)\nif IsKeyBindRegistered(Key.K) then return end",
        "pcall(RegisterKeyBind, Key.F8, external)",
        "RegisterKeyBind(Key.F8, function() end)\nRegisterKeyBindAsync(Key.F7,unknown)",
        "RegisterKeyBind(Key.F8,function() end)\n--[[unclosed",
        "local RegisterKeyBind=function() end\nRegisterKeyBind(Key.F8,function() end)"}){
        check(direct::discover(s,digest).actions.empty(),std::string("unsafe site: ")+s);
    }
    fs::create_directories(scripts);
    fs::copy_file(root.parent_path()/"AutoPick2/Scripts/main.lua",scripts/"main.lua");
    std::ofstream(scripts/"config.lua",std::ios::binary)<<driftCfg;
    check(script(oldRequest,manager,L"AutoPick2",ap).empty(),"changed config after inspection");
    check(script(oldRequest,manager,L"AutoPick2",apDrift).empty(),
          "AutoPick2 old request survives dependency change");
    Config freshRequest{{{"AutoPick2",bindingHash(apDrift.hash,apDrift.settingsHash),"ToggleAutoPick","ALT+L","F20","-"}}};
    check(!script(freshRequest,manager,L"AutoPick2",apDrift).empty(),
          "AutoPick2 new request missing after dependency change");
    auto spec=manager/"adapters/autopick2.PKMA";
    std::ofstream(spec)<<"FirstNamedBindV1 autopick2 "<<ap.hash<<" ToggleAutoPick\n";
    Config portable{{{"autopick2",ap.hash,"ToggleAutoPick","ALT+L","F20","-"}}};
    check(inspectDirect(manager,L"AutoPick2").actions.empty() &&
          script(freshRequest,manager,L"AutoPick2",apDrift).empty() &&
          script(portable,manager,L"autopick2",{}).empty(),"AutoPick2 descriptor conflict");
    fs::remove(spec);
    std::ofstream(scripts/"config.lua",std::ios::binary)<<autoPick("F20","SHIFT","");
    std::ifstream in(root.parent_path()/"DirectSample/Scripts/main.lua",std::ios::binary);
    std::string text{std::istreambuf_iterator<char>(in),{}};
    auto shifted=direct::analyze("-- line change\n"+text,digest);
    check(shifted.actions[3].id==p.actions[3].id && shifted.hash!=p.hash,"stable anonymous id");
    auto L=luaL_newstate(); luaL_openlibs(L);
    auto mapScript=[&](std::string target){
        auto hash=bindingHash(mapPlan.hash,mapPlan.settingsHash);
        Config settings;
        if(target!="=")settings.changes={{"FreshMap",hash,"Map_open","ADD",target,"-"}};
        return script(settings,mapRoot,L"FreshMap",mapPlan);
    };
    check(mapScript("ALT+ESCAPE").empty(),"reserved key in action map");
    for(auto target:{"=","ALT+XBUTTON_ONE","OFF","F13"}){
        auto vm=luaL_newstate();
        luaL_openlibs(vm);
        run(vm,"originalRequire=require;records={};print=function(s)records[#records+1]=s end");
        run(vm,mapScript(target));
        run(vm,routerCode,"@D:/Mods/FreshMap/Scripts/main.lua");
        run(vm,"assert(require==originalRequire);local ok,v=router:sync_bindings();assert(ok and v==42);"
               "function action(k)local a=router:_action_for_chord(k);return a and a.id end;"
               "assert(action('F13')=='close' and router.config.Open=='Add' and #records==1)");
        if(std::string_view(target)=="ALT+XBUTTON_ONE"){
            run(vm,"assert(action('Alt+ThumbMouseButton')=='open' and not action('Add') and not action('ThumbMouseButton'));"
                   "router.extra=true;router:sync_bindings();"
                   "assert(action('Alt+ThumbMouseButton')=='hidden' and action('Add')=='open','hidden action replaced');"
                   "router.extra=nil;router:sync_bindings();assert(action('Alt+ThumbMouseButton')=='open');"
                   "router.config.Open='L';assert(action('L')=='open' and not action('Alt+ThumbMouseButton'));"
                   "router:sync_bindings();assert(action('L')=='open')");
        }else if(std::string_view(target)=="OFF")run(vm,"assert(not action('Add'))");
        else run(vm,"assert(action('Add')=='open')");
        run(vm,"router.ready=false;assert(not router:sync_bindings());assert(action(router.config.Open)=='open')");
        lua_close(vm);
    }
    std::ofstream(pak)<<"changed";
    check(mapScript("OFF").empty(),"package changed after plan");
    lua_pushinteger(L,1);lua_pushinteger(L,2);lua_pushcclosure(L,collect,2);
    lua_setglobal(L,"RegisterKeyBind");
    run(L,"original=RegisterKeyBind;Key={F13=124,F14=125,F15=126,F18=129,L=76,F19=130,F20=131};ModifierKey={SHIFT=16,CONTROL=17,ALT=18};events={}");
    lua_pushinteger(L,2);lua_pushinteger(L,2);lua_pushcclosure(L,collect,2);
    lua_setglobal(L,"RegisterKeyBindAsync");
    run(L,"originalAsync=RegisterKeyBindAsync;Key.XBUTTON_ONE=5;Key.MIDDLE_MOUSE_BUTTON=4;"
          "realPrint=print;print=function(s) if s:find('^%[PalKeyManager%] site ') then records[#records+1]=s end end");
    Config runtime;
    // Run the shared helper and its callbacks as separate Lua chunks.
    auto reviewed=probe("PalOK32GodHand","return {}");
    check(reviewed.actions.empty(),"unrecognized helper version");
    reviewed.hash=digest("return {}");
    reviewed.settingsHash="-";
    reviewed.runtime=reviewed.reviewedCallbacks=true;
    reviewed.session="42_10";
    direct::Action helperSite;
    helperSite.call=1538;helperSite.id="Dyn_1538";helperSite.protectedCall=true;
    reviewed.actions.push_back(helperSite);
    Config modes;
    auto reviewedHash=bindingHash(reviewed.hash,reviewed.settingsHash);
    modes.changes={{"PalOK32GodHand",reviewedHash,"Dyn_1538_Mode1","F13","ALT+F14","-"},
                   {"PalOK32GodHand",reviewedHash,"Dyn_1538_Mode2","F14","OFF","-"}};
    auto loadHelper=[&](const std::string& body,const char* path){
        auto wrapped="return function()\n"+body+"\nend";
        if(luaL_loadbuffer(L,wrapped.data(),wrapped.size(),path) || lua_pcall(L,0,1,0) || lua_pcall(L,0,0,0))
            throw std::runtime_error(lua_tostring(L,-1));
    };
    auto nested=scratch/"NewModule/Scripts/input";
    check(!probe("TextOnly","-- RegisterKeyBind(Key.L, fn)\nreturn 'RegisterKeyBindAsync'").observe(),
          "comments and strings are not registration APIs");
    fs::create_directories(nested);
    std::string bridge="function assign(k,cb) return pcall(RegisterKeyBind,k,{18},cb) end\n"
                       "function later(k,cb) RegisterKeyBindAsync(k,cb) end";
    std::ofstream(nested/"router.lua",std::ios::binary)<<bridge;
    std::string moduleEntry="require('input.router')\n"
        "assert(assign(Key.L,function() fired='first' end))\n"
        "assert(assign(Key.L,function() fired='second' end))\n"
        "later(Key.F13,function() fired='async' end)";
    auto modulePlanTest=probe("NewModule",moduleEntry);
    check(modulePlanTest.modules.size()==2 && modulePlanTest.actions.size()==2,"nested modulePlanTest registration");
    auto genericHash=bindingHash(modulePlanTest.hash,modulePlanTest.settingsHash);
    Config remapModule;
    remapModule.changes={{"NewModule",genericHash,"Dyn_1_M2_L2_C1_L2","ALT+L","SHIFT+F14","-"},
                         {"NewModule",genericHash,"Dyn_2_M2_L3_C1_L4","F13","OFF","-"}};
    run(L,"RegisterKeyBind=original;events={};records={};savedRequire=require;require=function()end");
    run(L,script(remapModule,manager,L"NewModule",modulePlanTest));
    loadHelper(bridge,"@D:/Mods/NewModule/Scripts/input/router.lua");
    run(L,moduleEntry,"@D:/Mods/Foreign/Scripts/main.lua");
    run(L,"assert(#records==0 and #events==3);events={}");
    run(L,moduleEntry,"@D:/Mods/NewModule/Scripts/main.lua");
    run(L,"assert(#records==3 and #events==2 and events[1][1]==125 and events[1][2][1]==16);"
          "assert(events[2][1]==76 and events[2][2][1]==18);events[1][3]();assert(fired=='first');"
          "events[2][3]();assert(fired=='second');require=savedRequire;RegisterKeyBind=original;RegisterKeyBindAsync=originalAsync");
    std::ofstream(nested/"router.lua",std::ios::app)<<" -- changed";
    check(script(remapModule,manager,L"NewModule",modulePlanTest).empty(),"nested script changed after planning");
    auto updated=inspectDirect(manager,L"NewModule");
    check(updated.settingsHash!=modulePlanTest.settingsHash && script(remapModule,manager,L"NewModule",updated).find("to='OFF'")==std::string::npos,
          "stale module override");
    run(L,"events={};records={}");
    run(L,script(modes,manager,L"PalOK32GodHand",reviewed));
    loadHelper("function bind(k,fn)"+std::string(1537,'\n')+"return pcall(RegisterKeyBind,k,fn) end",
               "@D:/Mods/PalOK32GodHand/Scripts/ss_rt.lua");
    auto callback=std::string(415,'\n')+"for idx=1,2 do assert(bind(123+idx,function() fired=idx end)) end";
    loadHelper(callback,"@D:/Mods/Other/Scripts/ss_logic.lua");
    run(L,"assert(#records==0 and #events==2);events={}");
    loadHelper(callback,"@D:/Mods/PalOK32GodHand/Scripts/ss_logic.lua");
    run(L,"assert(#records==2 and #events==1 and events[1][1]==125 and events[1][2][1]==18);"
          "events[1][3]();assert(fired==1);RegisterKeyBind=original;records={};events={}");
    auto mixedHash=bindingHash(mixed.hash,mixed.settingsHash);
    Config twoPaths;
    twoPaths.changes={{"Mixed",mixedHash,"Call_Toggle","L","ALT+F14","-"},
                      {"Mixed",mixedHash,"Poll_1","L","XBUTTON_ONE","-"}};
    run(L,"events={};records={};FName=function(k)return k end");
    run(L,script(twoPaths,manager,L"Mixed",mixed));
    run(L,mixedCode,"@D:/Mods/Mixed/Scripts/main.lua");
    run(L,"assert(isHeld({IsInputKeyDown=function(_,key)return key.KeyName end})=='ThumbMouseButton');"
          "assert(#events==1 and events[1][1]==125 and events[1][2][1]==18 and #records==2);"
          "events[1][3]();assert(fired=='Mixed' and RegisterKeyBind==original);FName=nil");
    auto timerHash=bindingHash(timer.hash,timer.settingsHash);
    Config delayedChanges;
    delayedChanges.changes={{"DelayedKeys",timerHash,timer.actions[0].id,"F13","CONTROL+ADD","-"},
                            {"DelayedKeys",timerHash,timer.actions[1].id,"L","OFF","-"}};
    run(L,"events={};records={};Key.ADD=107;ExecuteWithDelay=function(delay,fn) assert(delay==250);deferred=fn end");
    run(L,script(delayedChanges,manager,L"DelayedKeys",timer));
    run(L,timerCode,"@D:/Mods/DelayedKeys/Scripts/main.lua");
    run(L,"assert(#events==0 and #records==0);assert(coroutine.resume(coroutine.create(deferred)));"
          "assert(#events==1 and #records==2 and events[1].entry==2 and events[1][1]==107 and events[1][2][1]==17);"
          "events[1][3]();assert(fired=='Timer');RegisterKeyBind=original;RegisterKeyBindAsync=originalAsync");
    runtime.changes={{"RuntimeKeys",bindingHash(dynamic.hash,dynamic.settingsHash),"Dyn_3_Open","F13","ALT+F14","-"},
        {"HoldKeys",bindingHash(poll.hash,poll.settingsHash),"Poll_1","L","XBUTTON_ONE","-"},
        {"HoldKeys",bindingHash(poll.hash,poll.settingsHash),"Poll_3","F13","OFF","-"}};
    run(L,"events={};records={};bindings={{name='Side',key='F13'},{name='Open',key='F13'}}");
    run(L,script(runtime,manager,L"RuntimeKeys",dynamic));
    run(L,loop,"@D:/Mods/RuntimeKeys/Scripts/main.lua");
    run(L,"assert(#events==2 and #records==2 and events[1][1]==124 and events[2][1]==125 and events[2][2][1]==18);"
          "events[2][3]();assert(fired=='Open');RegisterKeyBind=original;records={};FName=function(k)return k end");
    runtime.changes.push_back({"Indexed",bindingHash(helper.hash,helper.settingsHash),"Dyn_3_Pin","CONTROL+L","OFF","-"});
    run(L,"events={};defs={Open={Key=76,mods={17}},Pin={Key=76,mods={17}}};IsKeyBindRegistered=function()return false end");
    run(L,script(runtime,manager,L"Indexed",helper));
    run(L,indexed,"@D:/Mods/Indexed/Scripts/main.lua");
    run(L,"assert(#records==2 and #events==1 and events[1].entry==2 and events[1][1]==76);"
          "events[1][3]();assert(fired=='Open');RegisterKeyBindAsync=originalAsync;records={}");
    run(L,script(runtime,manager,L"HoldKeys",poll));
    run(L,polling,"@D:/Mods/HoldKeys/Scripts/main.lua");
    run(L,"local function read(self,k)return k.KeyName end;local pc={IsInputKeyDown=read,WasInputKeyJustPressed=read};"
          "local a,b=tick(pc);tick(pc);assert(a=='ThumbMouseButton' and b=='None' and other=='L' and #records==2);FName=nil");
    runtime.changes.push_back({"ConfigQuery",bindingHash(variable.hash,variable.settingsHash),"Poll_1","L","F14","-"});
    run(L,"FName=function(k)return k end;records={};cfg={Toggle='L'};pc={WasInputKeyJustReleased=function(_,key)return key.KeyName end}");
    run(L,script(runtime,manager,L"ConfigQuery",variable));
    run(L,configured,"@D:/Mods/ConfigQuery/Scripts/main.lua");
    run(L,"assert(down(pc)=='F14' and down(pc)=='F14' and #records==1);cfg.Toggle='F13';"
          "assert(down(pc)=='F13' and #records==2);cfg.Toggle='L';assert(down(pc)=='L');FName=nil;records={}");
    auto lateStart=[&](const Config& changes){
        run(L,"events={};records={};diagnostic=false;hits={map=0,pin=0,test=0};RegisterKeyBind=original");
        run(L,script(changes,manager,L"Late-Keys",late));
        run(L,lateCode,"@D:/Mods/Late-Keys/Scripts/main.lua");
        run(L,"assert(#events==0 and #records==0)");
    };
    lateStart({});
    run(L,"assert(coroutine.resume(coroutine.create(onWorld)));assert(#events==2 and #records==2 and RegisterKeyBind==original)");
    auto dep=bindingHash(late.hash,late.settingsHash);
    auto body=std::string("PKM2\nLate-Keys ")+dep+" "+late.actions[0].id+" L CONTROL+F14 -\n"+
              "Late-Keys "+dep+" "+late.actions[1].id+" SHIFT+F13 OFF -\n";
    auto changes=parse(body);
    check(changes.changes.size()==2,"hyphenated source");
    lateStart(changes);
    run(L,"assert(coroutine.resume(coroutine.create(onWorld)));assert(#records==2 and #events==1 and events[1][1]==125 "
          "and events[1][2][1]==17);events[1][3]();assert(hits.map==1 and hits.pin==0);"
          "RegisterKeyBind(Key.L,function()end);diagnostic=true;onWorld();assert(#events==4 and events[2][1]==76 "
          "and events[3][1]==125 and events[4][1]==131 and #records==2)");
    lateStart(changes);
    run(L,"Key.L=77;onWorld();Key.L=76;assert(#events==2 and #records==0 and RegisterKeyBind==original and events[1][1]==77)");
    lateStart({});
    run(L,"onWorld();assert(#events==2 and events[1][1]==76 and events[2][1]==124 and events[2][2][1]==16)");
    std::ofstream(lateDir/"defaults.lua")<<"return {}";
    check(script(changes,manager,L"Late-Keys",late).empty(),"new dependency after inspection");
    check(site.observe() && site.actions[0].id=="Call_OpenMap" && site.actions[1].id=="Call_ToggleMenu" &&
          site.actions[2].id.starts_with("Inline_") && site.actions[3].async,"site identities");
    auto fingerprintSites=bindingHash(site.hash,site.settingsHash);
    auto startFresh=[&](const Config& changes,const char* path="@D:/Mods/FreshMod/Scripts/main.lua",const char* setup=""){
        run(L,"events={};records={};hits={map=0,menu=0,pin=0,mouse=0};package.loaded.config={MapKey='L',Modifier='ALT'}");
        run(L,setup);
        auto wrapper=script(changes,manager,L"FreshMod",site);
        check(!wrapper.empty(),"site observer");
        run(L,wrapper);
        run(L,fresh,path);
        run(L,"assert(RegisterKeyBind==original and RegisterKeyBindAsync==originalAsync)");
    };
    startFresh({});
    run(L,"assert(#records==4 and #events==4 and records[1]=='[PalKeyManager] site FreshMod/Call_OpenMap 76 262144 = "+site.session+"\\n',"
          "'observations='..#records..' first='..tostring(records[1]));"
          "assert(events[1].entry==1 and events[2].entry==2 and events[3].entry==1 and events[4].entry==2)");
    Config remapped{{{"FreshMod",fingerprintSites,"Call_OpenMap","ALT+L","CONTROL+MIDDLE_MOUSE_BUTTON","-"},
                     {"FreshMod",fingerprintSites,"Call_ToggleMenu","F13","SHIFT+F14","-"},
                     {"FreshMod",fingerprintSites,site.actions[3].id,"XBUTTON_ONE","OFF","-"}}};
    startFresh(remapped);
    run(L,"assert(#records==4 and #events==3 and events[1][1]==4 and events[1][2][1]==17 and events[1].entry==1);"
          "assert(events[2][1]==125 and events[2][2][1]==16 and events[2].entry==2 and events[3][1]==124);"
          "events[1][3]();events[2][3]();events[3][2]();"
          "assert(hits.map==1 and hits.menu==1 and hits.pin==1 and hits.mouse==0 and records[4]:find(' OFF'))");
    startFresh(remapped,"@D:/Mods/Foreign/Scripts/main.lua");
    run(L,"assert(#records==0 and #events==4 and events[1][1]==76 and events[2][1]==124)");
    startFresh(remapped,"@D:/Mods/FreshMod/Scripts/main.lua","package.loaded.config.Modifier='SHIFT'");
    run(L,"assert(#records==0 and #events==4 and events[1][2][1]==16 and events[2][1]==124)");
    startFresh({});
    run(L,"assert(#events==4 and events[1][1]==76 and events[2][1]==124 and events[4][1]==5);print=realPrint;events={}");
    std::ofstream(generic/"config.lua",std::ios::app)<<"--updated";
    check(script(remapped,manager,L"FreshMod",site).empty(),"late config change");
    auto changedSite=inspectDirect(manager,L"FreshMod");
    check(changedSite.observe() && script(remapped,manager,L"FreshMod",changedSite).find("to='OFF'")==std::string::npos,
          "stale site request");
    Config cfg;
    auto map=[&](int i,const char* target){
        auto a=p.actions[i];
        cfg.changes.push_back({"DirectSample",p.hash,a.id,a.base,target,"-"});
    };
    map(0,"F14");map(3,"ALT+F18");
    auto wrapper=script(cfg,root,L"DirectSample",p);
    check(!wrapper.empty(),"wrapper missing");
    run(L,wrapper);
    run(L,text,"@D:/Mods/DirectSample/Scripts/main.lua");
    run(L,"assert(#events==4 and events[1][1]==125 and events[2][1]==124 and events[3][2][1]==16 and events[4][1]==129 and events[4][2][1]==18 and RegisterKeyBind==original); events[1][2]();events[2][2]();events[4][3]()");
    cfg.changes[1].base="F13";
    check(script(cfg,root,L"DirectSample",p).empty(),"partial base mismatch");
    cfg.changes[1].base="F15";cfg.changes[1].hash=std::string(64,'0');
    check(script(cfg,root,L"DirectSample",p).empty(),"partial version mismatch");
    run(L,"events={}");
    run(L,wrapper);
    run(L,text,"@D:/Mods/Wrong/Scripts/main.lua");
    run(L,"assert(#events==4 and events[1][1]==124 and events[4][1]==126 and RegisterKeyBind==original)");
    cfg.changes.clear();map(1,"OFF");
    run(L,"events={}");
    run(L,script(cfg,root,L"DirectSample",p));
    run(L,text,"@D:/Mods/DirectSample/Scripts/main.lua");
    run(L,"assert(#events==3 and events[1][1]==124 and events[2][2][1]==16 and RegisterKeyBind==original)");
    auto local=inspectDirect(root,L"DirectLocal");
    check(local.actions.size()==2 && local.actions[0].id=="Local_OpenView" &&
          local.actions[0].base=="F17" && local.actions[1].base=="F18","local constant table and forwarding");
    std::ifstream sample(root.parent_path()/"DirectLocal/Scripts/main.lua",std::ios::binary);
    std::string code{std::istreambuf_iterator<char>(sample),{}};
    cfg.changes={{"DirectLocal",local.hash,"Local_OpenView","F17","SHIFT+F14","-"}};
    run(L,"events={};Key.F17=128");
    run(L,script(cfg,root,L"DirectLocal",local));
    run(L,code,"@D:/Mods/DirectLocal/Scripts/main.lua");
    run(L,"assert(#events==2 and events[1][1]==125 and events[1][2][1]==16 and events[2][1]==129 and RegisterKeyBind==original); events[1][3]();events[2][2]()");
    std::ifstream autoMain(root.parent_path()/"AutoPick2/Scripts/main.lua",std::ios::binary);
    std::string autoCode{std::istreambuf_iterator<char>(autoMain),{}};
    apCfg.changes={{"AutoPick2",bindingHash(ap.hash,ap.settingsHash),"ToggleAutoPick","ALT+L","F20","-"}};
    run(L,"events={};CDO_ENABLED=false;RegisterHook=function() end;LoopAsync=function() end;StaticFindObject=function() return nil end;package.loaded.config=nil;package.preload.config=function() return {DELAY_TIME=500,DEFAULT_RADIUS=0.5,AUTO_PICKUP_RADIUS=5000,TOGGLE_KEY='L',TOGGLE_MODIFIER='ALT'} end");
    run(L,script(apCfg,root,L"AutoPick2",ap));
    run(L,autoCode,"@D:/Mods/AutoPick2/Scripts/main.lua");
    run(L,"assert(#events==1 and events[1][1]==131 and type(events[1][2])=='function' and RegisterKeyBind==original);"
          "local n,v=debug.getupvalue(events[1][2],1);assert(n=='CDO_ENABLED' and v==true);"
          "events[1][2]();local _,after=debug.getupvalue(events[1][2],1);assert(after==false)");
    // Same physical key, other source and modifier separation: PKM changes only
    // the audited AutoPick2 registration and restores the public entry.
    run(L,"events={};RegisterKeyBind=original;CDO_ENABLED=false;package.loaded.config=nil;package.preload.config=function() return {DELAY_TIME=500,DEFAULT_RADIUS=0.5,AUTO_PICKUP_RADIUS=5000,TOGGLE_KEY='L',TOGGLE_MODIFIER='ALT'} end");
    run(L,script(apCfg,root,L"AutoPick2",ap));
    run(L,autoCode,"@D:/Mods/AutoPick2/Scripts/main.lua");
    run(L,"RegisterKeyBind(Key.L,{ModifierKey.ALT},function() end);"
          "RegisterKeyBind(Key.L,{ModifierKey.SHIFT},function() end);"
          "RegisterKeyBind(Key.L,function() end)","@D:/Mods/Other/Scripts/main.lua");
    run(L,"assert(#events==4 and events[1][1]==131 and events[2][1]==76 and events[2][2][1]==18 and "
          "events[3][1]==76 and events[3][2][1]==16 and events[4][1]==76 and type(events[4][2])=='function' "
          "and RegisterKeyBind==original)");
    run(L,"events={};RegisterKeyBind=original");
    apCfg.changes[0].target="OFF";
    run(L,script(apCfg,root,L"AutoPick2",ap));
    run(L,autoCode,"@D:/Mods/AutoPick2/Scripts/main.lua");
    run(L,"RegisterKeyBind(Key.L,{ModifierKey.ALT},function() end)","@D:/Mods/Other/Scripts/main.lua");
    run(L,"assert(#events==1 and events[1][1]==76 and events[1][2][1]==18 and RegisterKeyBind==original)");
    apCfg.changes[0].target="SHIFT+F20";
    auto apShiftCfg=Config{{{"AutoPick2",bindingHash(apShift.hash,apShift.settingsHash),"ToggleAutoPick","SHIFT+F20","F20","-"}}};
    run(L,"events={};RegisterKeyBind=original;package.loaded.config=nil;package.preload.config=function() return {DELAY_TIME=500,DEFAULT_RADIUS=0.5,AUTO_PICKUP_RADIUS=5000,TOGGLE_KEY='F20',TOGGLE_MODIFIER='SHIFT'} end;Key.F20=131");
    auto shiftWrapper=script(apShiftCfg,manager,L"AutoPick2",apShift);
    check(!shiftWrapper.empty(),"AutoPick2 shift wrapper missing");
    run(L,shiftWrapper);
    run(L,autoCode,"@D:/Mods/AutoPick2/Scripts/main.lua");
    run(L,"assert(#events==1 and events[1][1]==131 and type(events[1][2])=='function' and RegisterKeyBind==original,'events='..#events..' key='..tostring(events[1] and events[1][1])..' reg='..tostring(RegisterKeyBind==original))");
    // A reviewed plan with a different config key must not intercept the
    // real registration; the original entry receives it unchanged.
    run(L,"events={};RegisterKeyBind=original;CDO_ENABLED=false;package.loaded.config=nil;package.preload.config=function() return {DELAY_TIME=500,DEFAULT_RADIUS=0.5,AUTO_PICKUP_RADIUS=5000,TOGGLE_KEY='L',TOGGLE_MODIFIER='ALT'} end");
    Config apMismatch{{{"AutoPick2",bindingHash(apShift.hash,apShift.settingsHash),"ToggleAutoPick","SHIFT+F20","F19","-"}}};
    run(L,script(apMismatch,manager,L"AutoPick2",apShift));
    fs::remove_all(scratch);
    run(L,autoCode,"@D:/Mods/AutoPick2/Scripts/main.lua");
    run(L,"assert(#events==1 and events[1][1]==76 and events[1][2][1]==18 and RegisterKeyBind==original)");
    // Same source name and base, but a callback defined at another line is
    // not the audited inline callback and receives the original call.
    run(L,"events={};RegisterKeyBind=original;package.loaded.config=nil;package.preload.config=function() return {DELAY_TIME=500,DEFAULT_RADIUS=0.5,AUTO_PICKUP_RADIUS=5000,TOGGLE_KEY='L',TOGGLE_MODIFIER='ALT'} end");
    apCfg.changes={{"AutoPick2",bindingHash(ap.hash,ap.settingsHash),"ToggleAutoPick","ALT+L","F20","-"}};
    run(L,script(apCfg,root,L"AutoPick2",ap));
    run(L,"RegisterKeyBind(Key.L,{ModifierKey.ALT},function() end)","@D:/Mods/AutoPick2/Scripts/main.lua");
    run(L,"assert(#events==1 and events[1][1]==76 and events[1][2][1]==18 and RegisterKeyBind==original)");
    // Correct line but an empty modifier table is not the configured ALT+L.
    run(L,"events={};RegisterKeyBind=original");
    run(L,script(apCfg,root,L"AutoPick2",ap));
    run(L,std::string(71,'\n')+"RegisterKeyBind(Key.L,{},function() end)","@D:/Mods/AutoPick2/Scripts/main.lua");
    run(L,"assert(#events==1 and events[1][1]==76 and next(events[1][2])==nil and RegisterKeyBind==original)");
    // Correct path, line, key and modifiers, but the callback body is empty:
    // line number alone is not callback identity.
    run(L,"events={};RegisterKeyBind=original");
    run(L,script(apCfg,root,L"AutoPick2",ap));
    run(L,std::string(71,'\n')+"RegisterKeyBind(Key.L,{ModifierKey.ALT},function() end)","@D:/Mods/AutoPick2/Scripts/main.lua");
    run(L,"assert(#events==1 and events[1][1]==76 and events[1][2][1]==18 and RegisterKeyBind==original)");
    // Same line, key and mask from another source must also pass through.
    run(L,"events={};RegisterKeyBind=original");
    run(L,script(apCfg,root,L"AutoPick2",ap));
    run(L,std::string(71,'\n')+"RegisterKeyBind(Key.L,{ModifierKey.ALT},function() end)","@D:/Mods/Other/Scripts/main.lua");
    run(L,"assert(#events==1 and events[1][1]==76 and events[1][2][1]==18 and RegisterKeyBind==original)");
    lua_close(L);
    std::cout<<"Direct, AutoPick2 plans and runtime semantics OK\n";
    return 0;
} catch(const std::exception& e){std::cerr<<e.what()<<'\n'; return 1;}
