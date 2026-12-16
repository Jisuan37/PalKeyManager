#include <windows.h>
#include <bcrypt.h>
#include <filesystem>
#include <fstream>
#include <array>
#include <iostream>
#include <lua.hpp>
#include "hash.hpp"
#include "adapter.hpp"

void check(bool ok,const char* why){if(!ok) throw std::runtime_error(why);}
int collect(lua_State* L){
    int n=lua_gettop(L);
    check(n==2||n==3,"arity");
    lua_getglobal(L,"events");
    lua_createtable(L,n,0);
    for(int i=1;i<=n;i++){lua_pushvalue(L,i);lua_rawseti(L,-2,i);}
    lua_rawseti(L,-2,lua_rawlen(L,-2)+1);
    return 0;
}
void run(lua_State* L,const std::string& scriptText,const char* source="test"){
    if(luaL_loadbuffer(L,scriptText.data(),scriptText.size(),source) || lua_pcall(L,0,0,0))
        throw std::runtime_error(lua_tostring(L,-1));
}
int main(int argc,char** argv) try {
    check(argc==2,"fixture path");
    const fs::path root=fs::path(argv[1])/"PalKeyManager";
    const std::string fingerprint(64,'A');
    auto parse=[](const std::string& body){return parseConfig(digest(body)+"\n"+body);};
    auto first="PKM2\nExample "+fingerprint+" Valid F8 CONTROL+ALT+SHIFT+F14 E4B8AD\n";
    check(parse(first).changes.size()==1,"valid alias/chord");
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
    check(inspectDirect(root,L"DirectOther").actions.size()==1 && inspectDirect(root,L"DirectConditional").actions.empty(),"independent sources");
    std::ifstream in(root.parent_path()/"DirectSample/Scripts/main.lua",std::ios::binary);
    std::string text{std::istreambuf_iterator<char>(in),{}};
    auto shifted=direct::analyze("-- line change\n"+text,digest);
    check(shifted.actions[3].id==p.actions[3].id && shifted.hash!=p.hash,"stable anonymous id");
    auto L=luaL_newstate(); luaL_openlibs(L);
    lua_pushinteger(L,1);lua_pushinteger(L,2);lua_pushcclosure(L,collect,2);
    lua_setglobal(L,"RegisterKeyBind");
    run(L,"original=RegisterKeyBind;Key={F13=124,F14=125,F15=126,F18=129};ModifierKey={SHIFT=16,ALT=18};events={}");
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
    lua_close(L);
    std::cout<<"Direct plans and runtime semantics OK\n";
    return 0;
} catch(const std::exception& e){std::cerr<<e.what()<<'\n'; return 1;}
