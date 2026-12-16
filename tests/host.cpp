// Lab only. No desktop input. The unmodified Win32Async and Handler code
// consume a synthetic OS sample. Never link this TU into main.dll.
#include <windows.h>
#include <cwchar>
#include <fstream>
#include <filesystem>
#include <chrono>
#include <algorithm>
#include "sdk.hpp"
#include <Input/Platform/Win32AsyncInputSource.hpp>
namespace fs=std::filesystem;
using namespace RC;
using namespace RC::Input;
namespace {
int keyDown{};
bool shiftDown{};
short sample(int vk) {return (vk==keyDown || (vk==VK_SHIFT && shiftDown))?short(0x8000):0;}
HWND foreground() {return HWND(1);}
int windowClass(HWND,wchar_t* name,int len) {wcscpy_s(name,len,L"UnrealWindow"); return 12;}
}
#define GetAsyncKeyState sample
#define GetForegroundWindow foreground
#define GetClassNameW windowClass
#include "Win32AsyncInputSource.cpp"
#undef GetAsyncKeyState
#undef GetForegroundWindow
#undef GetClassNameW

void Handler::init() {register_input_source(std::make_shared<Win32AsyncInputSource>(L"UnrealWindow"));}
namespace {
using Clock=std::chrono::steady_clock;
struct Step {int key; bool shift; int waitMs;};
class Lab:public CppUserModBase {
    Handler engine;
    std::ofstream trace;
    Clock::time_point next;
    std::vector<Step> sequence;
    size_t index=0;
    bool panel=false,box=false;
    fs::path worldGate;
    void press(int key,int ms=70,bool shift=false,int gap=160) {
        sequence.push_back({key,shift,ms/2});
        sequence.push_back({key,shift,ms-ms/2});
        sequence.push_back({-1,false,gap/2});
        sequence.push_back({-1,false,gap-gap/2});
    }
    void step() {
        if(index>=sequence.size() || Clock::now()<next) return;
        if(!worldGate.empty()) {
            next=Clock::now()+std::chrono::milliseconds(250);
            if(!fs::exists(worldGate)) return;
            worldGate.clear();
            trace<<"HUD ready"<<std::endl;
            return;
        }
        auto [key,shift,wait]=sequence[index++];
        next=Clock::now()+std::chrono::milliseconds(wait);
        keyDown=key; shiftDown=shift;
        KeySet sampleKeys;
        // Same event-loop thread as the host. Only retain matching callbacks
        // for the current dispatch. Neither lock is held during execution.
        if(key>=0) UE4SSProgram::get_program().get_all_input_events([&](KeySet& keys) {
            auto it=keys.key_data.find(Key(key));
            if(it==keys.key_data.end()) return;
            for(const auto& row:it->second) {
                if(row.custom_data!=1 || !row.custom_data2) continue;
                auto name=static_cast<const Mod*>(row.custom_data2)->get_name();
                if(box ? name==L"PalboxAnywhere" : panel ? name==L"PalScouter" : (name==L"PKMProbeA" || name==L"PKMProbeB" ||
                        name==L"DirectSample" || name==L"DirectOther" || name==L"DirectLocal" || name==L"DirectConditional"))
                    sampleKeys.key_data[it->first].push_back(row);
            }
        });
        trace<<index<<" "<<key<<" "<<shift<<" "<<(key>=0?sampleKeys.key_data[Key(key)].size():0)<<std::endl;
        engine.get_events_safe([&](KeySet& dest){dest=std::move(sampleKeys);});
        engine.process_event();
        engine.get_events_safe([](KeySet& dest){dest.key_data.clear();});
        if(index==sequence.size()) trace<<"complete"<<std::endl;
    }
public:
    explicit Lab(fs::path dir): trace(dir/"driver.txt") {
        ModName=L"PKMLab";
        box=fs::exists(dir/"box.lab");
        panel=!box && fs::exists(dir/"panel.lab");
        if(panel) register_on_lua_start([](CppUserModBase*,CStringView name,LuaMadeSimple::Lua&,LuaMadeSimple::Lua& main,
                                          LuaMadeSimple::Lua&,LuaMadeSimple::Lua*) {
            if(std::wstring_view(name.data,name.size)!=L"PalScouter") return;
            main.execute_string(R"OBS(
                local ticks,last=0,nil
                LoopAsync(250,function()
                    ticks=ticks+1
                    local scanner=rawget(package.loaded,"scanner")
                    local value=scanner and scanner.nearby and tostring(scanner.nearby.active)
                    if value~=last then
                        last=value
                        print("[PKM-Lab] Scanner.nearby.active="..tostring(value).."\n")
                    end
                    if ticks==76 then ExecuteInGameThread(function()
                        local ok,hud=pcall(FindFirstOf,"BP_PalHUD_InGame_C")
                        print("[PKM-Lab] HUD available="..tostring(ok and hud and hud:IsValid() or false).."\n")
                    end) end
                    return ticks>=120
                end)
            )OBS");
        });
        engine.init();
        if(!engine.set_input_source("Win32Async")) throw std::runtime_error("input");
        if(box){
            worldGate=dir/"box.ready";
            press('K',100,false,2100); press(VK_F19,100,false,2100);
            press('L',100,false,2100); press(VK_F20,100,false,2100);
        } else if(panel && fs::exists(dir/"world.lab")) {
            worldGate=dir/"hud.ready";
            press(VK_F8,100,false,2000);
            press(VK_F14,100,false,3300);
            press(VK_F8,100,false,2000);
            press(VK_F14,100,false,2300);
        } else if(panel) {
            press(VK_F8,100,false,1000); press(VK_F14,100,false,1800);
            press(VK_F8,100,false,1000); press(VK_F14,100,false,1200);
            press(VK_F7,80,false,800); press(VK_RIGHT,80,false,1500); press(VK_F7,80,false,1100);
        } else {
            press(VK_F13); press(VK_F14); press(VK_F13,750); press(VK_F14,750);
            press(VK_F13,100,true); press(VK_F14,100,true); press(VK_F15);
            press(VK_F16); press(VK_F17); press(VK_F18);
        }
        for (auto s:sequence) if(s.key>=0) engine.register_keydown_event(Key(s.key),[]{});
        next=Clock::now()+std::chrono::seconds(panel?21:10);
        register_on_ue4ss_update([](CppUserModBase* self) {static_cast<Lab*>(self)->step();});
    }
};
}
extern "C" __declspec(dllexport) CppUserModBase* start_mod() {
    wchar_t exe[1024]{};
    GetModuleFileNameW(nullptr,exe,1024);
    auto root=fs::path(exe).parent_path().parent_path().parent_path().parent_path();
    if(root.filename()!=L"game" || root.parent_path().filename()!=L"lab" ||
       !fs::exists(root/"pkm-lab-only") || fs::exists(fs::path(exe).parent_path()/"dsound.dll") ||
       std::wstring_view(GetCommandLineW()).find(L"\\lab\\profile ")==std::wstring_view::npos) return nullptr;
    return new Lab(root);
}
extern "C" __declspec(dllexport) void uninstall_mod(CppUserModBase* mod) {delete static_cast<Lab*>(mod);}

