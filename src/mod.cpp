#include "sdk.hpp"
#include <windows.h>
#include <bcrypt.h>
#include <array>
#include <chrono>
#include <filesystem>
#include <fstream>
#include <string>
#include <mutex>
#include <atomic>

#include "hash.hpp"
using namespace RC;
using Lua = RC::LuaMadeSimple::Lua;
#include "adapter.hpp"
#include "registry.hpp"
#include "native.hpp"
#include "language.hpp"
namespace {
using language::Choice;
std::atomic<Choice> preference{Choice::device},requested{Choice::none};
// The settings screen can process Escape before the next Lua tick.
// Only filter messages removed from this game's own foreground window queue.
namespace escapeKey {
    HHOOK hook{};
    HWND window{};
    ULONGLONG expires{};
    bool pending=false,held=false;

    LRESULT CALLBACK filter(int code,WPARAM mode,LPARAM data) {
        if(code==HC_ACTION && mode==PM_REMOVE){
            auto& msg=*reinterpret_cast<MSG*>(data);
            if(msg.hwnd==window && msg.wParam==VK_ESCAPE &&
               (msg.message==WM_KEYDOWN || msg.message==WM_KEYUP) &&
               GetTickCount64()<expires && GetForegroundWindow()==window){
                if(msg.message==WM_KEYDOWN && !(msg.lParam & (1LL<<30))){
                    pending=true;
                    held=true;
                }
                if(held){
                    if(msg.message==WM_KEYUP)held=false;
                    msg.message=WM_NULL;
                    msg.wParam=0;
                    msg.lParam=0;
                }
            }
        }
        return CallNextHookEx(nullptr,code,mode,data);
    }
    void reset() {
        if(hook)UnhookWindowsHookEx(hook);
        hook=nullptr;
        window=nullptr;
        pending=held=false;
        expires=0;
    }
    int control(const Lua& lua) noexcept {
        try {
            const auto op=lua.get_string();
            if(op=="reset"){reset();return 0;}
            if(op=="arm"){
                HWND current=GetForegroundWindow();
                wchar_t cls[64]{};
                if(!current || GetWindowThreadProcessId(current,nullptr)!=GetCurrentThreadId() ||
                   !GetClassNameW(current,cls,64) || std::wstring_view(cls)!=L"UnrealWindow"){
                    reset();
                    return 0;
                }
                if(current!=window)reset();
                window=current;
                expires=GetTickCount64()+500;
                if(!hook)hook=SetWindowsHookExW(WH_GETMESSAGE,filter,nullptr,GetCurrentThreadId());
            }else if(op=="poll"){
                lua.set_integer(pending && window==GetForegroundWindow() ? 1 : 0);
                pending=false;
                return 1;
            }
        }catch(...){reset();}
        return 0;
    }
}
int shiftShortcut(const Lua& lua) noexcept {
    static language::ShiftTap tap;
    try {
        const bool enabled=lua.is_string() && lua.get_string()=="poll";
        lua.set_integer(tap.update(enabled?native::foregroundKeys(!tap.pressed):-1) ? 1 : 0);
        return 1;
    }catch(...){tap={};return 0;}
}
int locale(const Lua& lua) noexcept {
    try {
        if(!lua.is_string())return 0;
        const auto arg=lua.get_string();
        if(arg=="system")lua.set_string(language::systemTag(GetUserDefaultUILanguage()));
        else if(arg=="read")lua.set_string(requested.load()==Choice::none ?
            language::tag(preference.load()) : "pending");
        else {
            auto next=language::parse(arg);
            auto empty=Choice::none;
            if(next==Choice::none || !requested.compare_exchange_strong(empty,next))return 0;
            lua.set_string("queued");
        }
        return 1;
    }catch(...){return 0;}
}
struct Row {
    unsigned key,mods,kind;
    std::array<wchar_t,96> source{};
};
class Manager final: public CppUserModBase {
    fs::path root;
    Config config;
    std::mutex io;
    using Clock=std::chrono::steady_clock;
    std::atomic<long long> due{0};
    static long long now() {return std::chrono::duration_cast<std::chrono::milliseconds>(Clock::now().time_since_epoch()).count();}
    bool log(std::wstring_view text) {
        std::lock_guard guard(io);
        auto line=utf8(text);
        std::ofstream out(root/"session.log",std::ios::app);
        out<<now()<<' '<<line<<'\n';
        out.close();
        return bool(out);
    }
    std::string published;
    bool scanFailed=false;
    registry::Routes routes;
    fs::path game()const{return root.parent_path().parent_path().parent_path().parent_path().parent_path();}
    bool route(const registry::Route& r,std::string label="-"){
        auto text=r.owner+" "+r.hash+" "+r.id+" "+r.base+" "+r.actual+" "+label;
        return log(L"route "+std::wstring(text.begin(),text.end()));
    }
    inline static Manager* active{};
    std::map<std::string,registry::Route> delegates;
    std::set<std::string> reported;
    static int blueprint(const Lua& lua)noexcept{
        try{
            if(!active || !lua.is_string())return 0;
            auto& self=*active;
            auto arg=lua.get_string();
            if(arg.size()>768)return 0;
            std::istringstream input{std::string(arg)};
            std::string mode,name,path,fn,key,extra;
            if(!(input>>mode>>name>>path>>fn>>key) || input>>extra ||
               !safeSource("BP-"+name) || !path.starts_with("/Game/Mods/"+name+"/") ||
               path.find_first_not_of("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-/.")!=path.npos ||
               fn.size()>192 || fn.find_first_not_of("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_")!=fn.npos ||
               !validChord(key) || key.contains('+'))return 0;
            auto hash=digest(path+" "+fn);
            if(hash.empty())return 0;
            std::string id="BPKey_"+hash.substr(0,32);
            auto it=self.delegates.find(id);
            if(mode=="plan" && it==self.delegates.end()){
                auto file=self.game()/"Pal/Content/Paks/LogicMods"/(name+".pak");
                if(self.delegates.size()>=256 || !safeTreePath(self.game(),file) ||
                   !fs::is_regular_file(file) || fs::file_size(file)>67108864)return 0;
                registry::Route r{"BP-"+name,sha256(file),id,key,key};
                if(r.hash.empty())return 0;
                for(auto& x:self.config.changes)
                    if(x.source==r.owner && x.hash==r.hash && x.id==id && x.base==key &&
                       validChord(x.target) && !x.target.contains('+'))r.actual=x.target;
                it=self.delegates.emplace(id,r).first;
            }
            if(it==self.delegates.end() || it->second.base!=key)return 0;
            if(mode=="seen" && !self.reported.contains(id) && self.route(it->second,fn))
                self.reported.insert(id);
            lua.set_string(it->second.actual);
            return 1;
        }catch(...){return 0;}
    }
    bool scan() {
        routes.update(config,root.parent_path(),game(),
            [](auto f){UE4SSProgram::get_program().get_all_input_events(f);},
            [](auto key,auto f){UE4SSProgram::get_program().register_keydown_event(key,f,0,nullptr);},
            [&](const auto& r){route(r);});
        std::vector<Row> rows(2048);
        size_t n=0;
        auto start=Clock::now();
        UE4SSProgram::get_program().get_all_input_events([&](Input::KeySet& keys) {
            for (const auto& [k,list]:keys.key_data) for (const auto& item:list) {
                if(registry::marker(item))continue;
                auto owner=routes.owner(item);
                if(!unsigned(k) && !owner.empty())continue;
                if (n==rows.size()) return;
                auto& row=rows[n++];
                row.key=k; row.mods=item.required_modifier_keys.keys; row.kind=item.custom_data;
                if (item.custom_data==1 && item.custom_data2) {
                    auto name=static_cast<const Mod*>(item.custom_data2)->get_name();
                    if (name.size()<row.source.size()) name.copy(row.source.data(),name.size());
                }else std::copy(owner.begin(),owner.end(),row.source.begin());
            }
        });
        auto us=std::chrono::duration_cast<std::chrono::microseconds>(Clock::now()-start).count();
        // Keep the hashed TSV byte-identical when retained as LF text in Git.
        std::ofstream snap(root/"snapshot.tmp",std::ios::binary);
        snap<<"vk\tmask\tkind\tsource\n";
        for (size_t i=0;i<n;++i) {
            auto& r=rows[i];
            snap<<r.key<<'\t'<<r.mods<<'\t'<<r.kind<<'\t'<<utf8(r.source.data())<<'\n';
        }
        snap.close();
        if(!snap || n==rows.size()) return false;
        auto current=sha256(root/"snapshot.tmp");
        if(current.empty())return false;
        // Avoid expiring snapshot-scoped labels on a no-op refresh.
        if(current==published && sha256(root/"snapshot.tsv")==current){
            fs::remove(root/"snapshot.tmp");
            // After a failed refresh, confirm the recovery without touching the TSV.
            if(!scanFailed) return true;
        } else {
            if(!MoveFileExW((root/"snapshot.tmp").c_str(),(root/"snapshot.tsv").c_str(),
                            MOVEFILE_REPLACE_EXISTING|MOVEFILE_WRITE_THROUGH)) return false;
            published=current;
        }
        return log(L"snapshot rows="+std::to_wstring(n)+L" us="+std::to_wstring(us)+
                   L" sha256="+std::wstring(current.begin(),current.end()));
    }
    static void tick(CppUserModBase* base) noexcept {
        auto& self=*static_cast<Manager*>(base);
        // Only publish a language change after its independent write succeeds.
        if(auto next=requested.load();next!=Choice::none){
            try {if(language::save(self.root,next))preference=next;} catch (...) {}
            requested=Choice::none;
        }
        auto due=self.due.load();
        const bool queued=native::state.load()==native::State::queued;
        if (queued || (due && now()>=due && self.due.compare_exchange_strong(due,0))) {
            bool complete=false;
            try {complete=self.scan();} catch (...) {}
            self.scanFailed=!complete;
            if(!complete) {
                try {self.log(L"snapshot unavailable or truncated");} catch (...) {}
            }
            if(queued)native::dispatch(complete);
        }
    }
    static void start(CppUserModBase* base,CStringView name,Lua&,Lua& main,Lua&,Lua*) noexcept {
        try {
            auto& self=*static_cast<Manager*>(base);
            std::wstring mod(name.data,name.size);
            self.log(L"start "+mod);
            self.due=now()+2500;
            if(mod==L"PalKeyManager") {
                if(sha256(self.root/"Scripts/main.lua")!=PKM_SCRIPT_HASH ||
                   sha256(self.root/"PalKeyManager.exe")!=PKM_EXE_HASH) return;
                main.register_function("PKM_Request",&native::request);
                main.register_function("PKM_Poll",&native::poll);
                main.register_function("PKM_Sample",&native::sample);
                main.register_function("PKM_Language",&locale);
                main.register_function("PKM_Escape",&escapeKey::control);
                main.register_function("PKM_Shift",&shiftShortcut);
                active=&self;
                main.register_function("PKM_Blueprint",&blueprint);
                self.log(L"options bridge ready");
                return;
            }
            auto plan=inspectDirect(self.root,mod);
            if(plan.observe()){
                std::string data=plan.hash+" "+plan.settingsHash+" "+plan.session;
                for(const auto& a:plan.actions){
                    data+=" "+a.id+"="+std::to_string(a.call);
                    if(!a.hint.empty())data+=","+a.hint;
                }
                auto kind=plan.actionMap?L"keymap ":!plan.modules.empty()?L"modules ":plan.runtime?L"runtime ":L"sites ";
                if(!self.log(kind+mod+L" "+std::wstring(data.begin(),data.end())))return;
            }else if(!plan.actions.empty()){
                if(!plan.settingsHash.empty())
                    self.log(L"settings "+mod+L" "+std::wstring(plan.settingsHash.begin(),plan.settingsHash.end()));
                std::string data=plan.hash;
                for(const auto& a:plan.actions) data+=" "+a.id+"="+a.base;
                self.log(L"direct "+mod+L" "+std::wstring(data.begin(),data.end()));
            }
            if (self.config.changes.empty() && !plan.observe()) return;
            auto code=script(self.config,self.root,mod,plan);
            if (code.empty()) {self.log(L"inherit "+mod); return;}
            main.execute_string(code);
            self.log((plan.observe()?L"observe ":L"adapter ")+mod);
        } catch (...) {}
    }
    static void stop(CppUserModBase* base,CStringView name,Lua&,Lua&,Lua&,Lua*) noexcept {
        try {
            auto& self=*static_cast<Manager*>(base);
            self.due=0;
            self.log(L"stop "+std::wstring(name.data,name.size));
        } catch (...) {}
    }
public:
    ~Manager() override { escapeKey::reset();active=nullptr;if(native::task.valid()) native::task.wait(); }
    explicit Manager(fs::path dir):root(std::move(dir)) {
        native::directory=root;
        preference=language::load(root);
        ModName=L"PalKeyManager"; ModVersion=L"0.5.2"; ModAuthors=L"PalKeyManager";
        ModDescription=L"Local startup key overrides";
        std::ofstream(root/"session.log")<<"PalKeyManager 0.5.2\n";
        config=loadConfig(root);
        log(L"config "+std::wstring(config.checksum.begin(),config.checksum.end()));
        register_on_lua_start(&start);
        register_on_lua_stop(&stop);
        register_on_ue4ss_update(&tick);
    }
};
}
extern "C" __declspec(dllexport) CppUserModBase* start_mod() noexcept {
    try {
        auto handle=GetModuleHandleW(L"UE4SS.dll");
        if (!handle || sha256(module_path(handle))!="3843D81A8280096B0DE3C750EEBF15507E374C250DC551CBF07E7BE7ACC1E2BA") return nullptr;
        if (sha256(module_path(nullptr))!="034664F448E5F425A3BC6418E333DFAE04671A861B9DFB699BB87E4BDB3AE1C2") return nullptr;
        HMODULE own{};
        if (!GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS|GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT,
            reinterpret_cast<LPCWSTR>(&start_mod),&own)) return nullptr;
        auto root=module_path(own).parent_path().parent_path();
        if (root!=module_path(handle).parent_path()/"Mods"/"PalKeyManager") return nullptr;
        // No hidden remaps if the independent settings entry is missing or disabled.
        if(!fs::is_regular_file(root/"enabled.txt") || fs::exists(root/"disabled.txt") ||
           sha256(root/"Scripts/main.lua")!=PKM_SCRIPT_HASH || sha256(root/"PalKeyManager.exe")!=PKM_EXE_HASH ||
           sha256(root/"locales/en.json")!=PKM_EN_HASH || sha256(root/"locales/zh-Hans.json")!=PKM_ZH_HASH)
            return nullptr;
        return new Manager(root);
    } catch (...) {return nullptr;}
}
extern "C" __declspec(dllexport) void uninstall_mod(CppUserModBase* mod) {delete static_cast<Manager*>(mod);}

