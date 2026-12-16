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
#include "native.hpp"
#include "language.hpp"
namespace {
using language::Choice;
std::atomic<Choice> preference{Choice::device},requested{Choice::none};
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
    void log(std::wstring_view text) {
        std::lock_guard guard(io);
        std::wofstream(root/"session.log",std::ios::app)<<now()<<' '<<text<<'\n';
    }
    std::string published;
    bool scan() {
        std::vector<Row> rows(2048);
        size_t n=0;
        auto start=Clock::now();
        UE4SSProgram::get_program().get_all_input_events([&](Input::KeySet& keys) {
            for (const auto& [k,list]:keys.key_data) for (const auto& item:list) {
                if (n==rows.size()) return;
                auto& row=rows[n++];
                row.key=k; row.mods=item.required_modifier_keys.keys; row.kind=item.custom_data;
                if (item.custom_data==1 && item.custom_data2) {
                    auto name=static_cast<const Mod*>(item.custom_data2)->get_name();
                    if (name.size()<row.source.size()) name.copy(row.source.data(),name.size());
                }
            }
        });
        auto us=std::chrono::duration_cast<std::chrono::microseconds>(Clock::now()-start).count();
        std::wofstream snap(root/"snapshot.tmp");
        snap<<L"vk\tmask\tkind\tsource\n";
        for (size_t i=0;i<n;++i) {
            auto& r=rows[i];
            snap<<r.key<<'\t'<<r.mods<<'\t'<<r.kind<<'\t'<<r.source.data()<<'\n';
        }
        snap.close();
        if(!snap || n==rows.size()) {
            log(L"snapshot unavailable or truncated");
            return false;
        }
        auto current=sha256(root/"snapshot.tmp");
        if(current.empty())return false;
        // Avoid expiring snapshot-scoped labels on a no-op refresh.
        if(current==published && sha256(root/"snapshot.tsv")==current){
            fs::remove(root/"snapshot.tmp");
            return true;
        }
        if(!MoveFileExW((root/"snapshot.tmp").c_str(),(root/"snapshot.tsv").c_str(),MOVEFILE_REPLACE_EXISTING|MOVEFILE_WRITE_THROUGH)) {
            log(L"snapshot unavailable"); return false;
        }
        published=current;
        log(L"snapshot rows="+std::to_wstring(n)+L" us="+std::to_wstring(us));
        return true;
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
                main.register_function("PKM_Shift",&shiftShortcut);
                self.log(L"options bridge ready");
                return;
            }
            auto plan=inspectDirect(self.root,mod);
            if(!plan.actions.empty()){
                if(!plan.settingsHash.empty())
                    self.log(L"settings "+mod+L" "+std::wstring(plan.settingsHash.begin(),plan.settingsHash.end()));
                std::string data=plan.hash;
                for(const auto& a:plan.actions) data+=" "+a.id+"="+a.base;
                self.log(L"direct "+mod+L" "+std::wstring(data.begin(),data.end()));
            }
            if (self.config.changes.empty()) return;
            auto code=script(self.config,self.root,mod,plan);
            if (code.empty()) {self.log(L"inherit "+mod); return;}
            main.execute_string(code);
            self.log(L"adapter "+mod);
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
    ~Manager() override { if(native::task.valid()) native::task.wait(); }
    explicit Manager(fs::path dir):root(std::move(dir)) {
        native::directory=root;
        preference=language::load(root);
        ModName=L"PalKeyManager"; ModVersion=L"0.5.1"; ModAuthors=L"PalKeyManager";
        ModDescription=L"Local startup key overrides";
        std::wofstream(root/"session.log")<<L"PalKeyManager 0.5.1\n";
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

