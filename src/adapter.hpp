#pragma once
#include <sstream>
#include <set>
#include "embedded.hpp"
#include "direct.hpp"
namespace {
constexpr std::string_view panelEntry="5CF005E39FE54146AEB968886B81813BB7669508B3A5169CC52AA1C4502231C2";
constexpr std::string_view testEntry="ACFD730906244D5CD9F43EEE7C6B3798A6BABA54CA28F93C62525C0BC6B7C6F7";

bool safeToken(std::string_view s) {
    return !s.empty() && s.size()<=48 && s.find_first_not_of("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_+")==s.npos;
}
std::string digest(std::string_view s) {
    unsigned char raw[32]{};
    if(BCryptHash(BCRYPT_SHA256_ALG_HANDLE,nullptr,0,
        reinterpret_cast<PUCHAR>(const_cast<char*>(s.data())),static_cast<ULONG>(s.size()),raw,32)) return {};
    std::string out;
    for(auto b:raw) {
        constexpr char hex[]="0123456789ABCDEF";
        out+=hex[b>>4]; out+=hex[b&15];
    }
    return out;
}

constexpr std::string_view ringEntry="C522AB803739887A7AC7A9CD081F2997108771F7E860E2E5A2972D6DC8C34AD2";
struct Change { std::string source,hash,id,base,target,alias; };
bool hexString(std::string_view s) {return s.find_first_not_of("0123456789ABCDEF")==s.npos;}
struct Config {
    std::vector<Change> changes;
    std::string checksum="inherit";
};
// Keep the startup reader as strict as Settings.Parse. One invalid record
// must disarm the whole file, even when its checksum was recomputed.
bool validChord(std::string_view key) {
    for(std::string_view prefix:{"CONTROL+","ALT+","SHIFT+"})
        if(key.starts_with(prefix)) key.remove_prefix(prefix.size());
    if(key.size()==1 && key.front()>='A' && key.front()<='Z')return true;
    if(key.starts_with("F") && key.size()<=3){
        for(int n=1;n<=24;++n)if(key=="F"+std::to_string(n))return true;
    }
    for(auto symbol:{"LEFT_MOUSE_BUTTON","RIGHT_MOUSE_BUTTON","MIDDLE_MOUSE_BUTTON","XBUTTON_ONE",
        "XBUTTON_TWO","BACKSPACE","TAB","RETURN","ESCAPE","SPACE","PAGE_UP","PAGE_DOWN",
        "END","HOME","LEFT_ARROW","UP_ARROW","RIGHT_ARROW","DOWN_ARROW","INS","DEL"})
        if(key==symbol)return true;
    if(key.starts_with("NUM_"))key.remove_prefix(4);
    for(auto digit:{"ZERO","ONE","TWO","THREE","FOUR","FIVE","SIX","SEVEN","EIGHT","NINE"})
        if(key==digit)return true;
    return false;
}
bool validAlias(std::string_view hex) {
    if(hex=="-")return true;
    if(hex.empty() || hex.size()>384 || hex.size()%2 || !hexString(hex))return false;
    auto digit=[](char c){return c<='9'?c-'0':c-'A'+10;};
    char bytes[192];
    for(size_t i=0;i<hex.size();i+=2)bytes[i/2]=static_cast<char>(16*digit(hex[i])+digit(hex[i+1]));
    wchar_t text[48];
    int n=MultiByteToWideChar(CP_UTF8,MB_ERR_INVALID_CHARS,bytes,static_cast<int>(hex.size()/2),text,48);
    return n>0 && std::none_of(text,text+n,[](wchar_t c){return c<32 || (c>=127 && c<=159);});
}
Config parseConfig(const std::string& data) {
    Config result;
    const auto invalid=[]()->Config {return {{},"invalid"};};
    if(data.size()>32768)return invalid();
    if(data.size()<66 || data[64]!='\n' || data.back()!='\n' ||
        digest(std::string_view(data).substr(65))!=data.substr(0,64)) return invalid();
    result.checksum=data.substr(0,64);
    std::istringstream lines(data.substr(65));
    std::string version,line;
    Change row;
    if(!std::getline(lines,version)) return invalid();
    if(version=="PKM1") {
        if(!std::getline(lines,row.source) || !std::getline(lines,row.hash)) return invalid();
        row.alias="-";
    } else if(version!="PKM2") return invalid();
    std::set<std::pair<std::string,std::string>> ids;
    while(std::getline(lines,line)) {
        std::istringstream fields(line);
        if(version=="PKM2" && !(fields>>row.source>>row.hash)) return invalid();
        if(!(fields>>row.id>>row.base>>row.target)) return invalid();
        if(version=="PKM2" && !(fields>>row.alias)) return invalid();
        const bool observation=row.source=="PKM_ObservedLabel";
        auto canonical=row.id+" "+row.base+" "+row.target;
        if(version=="PKM2")canonical=row.source+" "+row.hash+" "+canonical+" "+row.alias;
        if(line!=canonical || !safeToken(row.source) || !safeToken(row.id) ||
           row.source.contains('+') || row.id.contains('+') || !validAlias(row.alias) ||
           row.hash.size()!=64 || !hexString(row.hash) || !ids.emplace(row.source,row.id).second ||
           (observation ? row.base!="OBSERVED" || row.target!="=" : !validChord(row.base)) ||
           (row.target!="=" && row.target!="OFF" && !validChord(row.target)) ||
           row.base==row.target) return invalid();
        if(row.target!="=") result.changes.push_back(row);
    }
    if(ids.empty() && version=="PKM1") return invalid();
    return result;
}
Config loadConfig(const fs::path& root) {
    const auto path=root/"overrides.pkm";
    if(!fs::exists(path))return {};
    if(!fs::is_regular_file(path) || fs::file_size(path)>32768)return {{},"invalid"};
    std::ifstream input(path,std::ios::binary);
    if(!input)return {{},"invalid"};
    std::string data{std::istreambuf_iterator<char>(input),{}};
    if(input.bad())return {{},"invalid"};
    return parseConfig(data);
}
direct::Plan boxPlan(std::string_view cfg) {
    std::map<std::string,std::vector<std::string>> settings;
    try {settings=direct::detail::Reader(cfg,digest).settings();}
    catch(const direct::detail::Reject&){return {};}
    if(settings.size()!=7)return {};
    for(auto id:{"DebugMode","AllowWhileMounted","AllowInStage"})
        if(settings[id].size()!=1 || settings[id][0]!="#bool")return {};
    direct::Plan p;
    p.hash="E726A74C340CC061C446E41E07F8FCE5E79E9D424FA5C4F1BE6FA8C4823E70EC";
    p.settingsHash=digest(cfg);
    if(p.settingsHash.empty())return {};
    for(bool selector:{false,true}){
        auto& keys=settings[selector?"SelectorKey":"OpenKey"];
        auto& mods=settings[selector?"SelectorModifierKeys":"ModifierKeys"];
        if(keys.size()!=1 || !safeToken(keys[0]) || mods.empty() || mods.back()!="#array")return {};
        mods.pop_back();
        std::string base;
        size_t count=0;
        for(auto mod:{"CONTROL","ALT","SHIFT"})if(std::find(mods.begin(),mods.end(),mod)!=mods.end()){
            base+=std::string(mod)+"+";
            ++count;
        }
        base+=keys[0];
        if(count!=mods.size() || base.size()>48)return {};
        auto symbol=selector?"handle_selector_key":"handle_open_key";
        p.actions.push_back({std::string("Local_")+symbol,base,symbol,selector?2154u:2150u});
    }
    if(p.actions[0].base==p.actions[1].base)return {};
    return p;
}
direct::Plan inspectDirect(const fs::path& root, std::wstring_view name) {
    if(name.empty() || name.size()>48 || name.find_first_not_of(L"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_")!=name.npos ||
       name==L"PalScouter" || name==L"RingOfMercyToggle" || name==L"PKMProbeA" || name==L"PKM_ObservedLabel" ||
       fs::exists(root/"adapters"/(std::wstring(name)+L".pkma"))) return {};
    auto path=root.parent_path()/name/"Scripts/main.lua";
    if(!fs::is_regular_file(path) || fs::file_size(path)>262144) return {};
    std::ifstream file(path,std::ios::binary);
    std::string data{std::istreambuf_iterator<char>(file),{}};
    if(!file || file.bad()) return {};
    if(name==L"PalboxAnywhere"){
        auto filePath=path.parent_path()/"PalboxAnywhereConfig.lua";
        if(!fs::is_regular_file(filePath) || fs::file_size(filePath)>16384 ||
           sha256(path.parent_path()/"PalboxSelectorUI.lua")!="E020099263F00E212EFCD480A4422B92DF49F771299B9574AE8975EB44BA1E28")return {};
        std::ifstream settings(filePath,std::ios::binary);
        std::string content{std::istreambuf_iterator<char>(settings),{}};
        auto p=boxPlan(content);
        if(p.hash.empty() || p.hash!=digest(data))return {};
        return p;
    }
    return direct::analyze(data,digest);
}
std::string script(const Config& config,const fs::path& root, std::wstring_view name,const direct::Plan& plan) {
    std::string lua,reviewed;
    for(const auto& [source,hash,id,base,target,alias]:config.changes) {
        if(std::wstring(source.begin(),source.end())!=name) continue;
        if(lua.empty()) {
            const auto dir=root.parent_path()/name;
            if(sha256(dir/"Scripts/main.lua")!=hash) return {};
            if(name==L"PalScouter") {
                if(sha256(dir/"Scripts/config.lua")!="77113382564FFBD8399340626AE0D1DD5332E93268015DF9308D5AD1F2DFF36D" ||
                   sha256(dir/"dlls/main.dll")!="37BA7E6FAB12D476CA9DE13500483A3C21062470FBC5262EE467EFBB5E8B0517") return {};
            } else if(name==L"PKMProbeA") {
                if(!fs::exists(module_path(nullptr).parent_path().parent_path().parent_path().parent_path()/"pkm-lab-only")) return {};
            } else if(name!=L"RingOfMercyToggle" && plan.actions.empty()) {
                auto spec=root/"adapters"/(source+".pkma");
                if(!fs::is_regular_file(spec) || fs::file_size(spec)>512) return {};
                std::ifstream descriptor(spec);
                std::string schema,owner,fingerprint,extra;
                if(!(descriptor>>schema>>owner>>fingerprint>>reviewed) || (descriptor>>extra) ||
                   schema!="FirstNamedBindV1" || owner!=source || fingerprint!=hash || !safeToken(reviewed)) return {};
            }
            lua="local source='"+source+"'\nlocal suffix=('/Mods/"+source+"/Scripts/main.lua'):lower()\nlocal request={}\n";
        }
        std::string token=id;
        if(name==L"PalScouter") {
            if(hash!=panelEntry) return {};
            if(id=="TogglePanel") token="Toggle nearby panel";
            else if(id=="ToggleSettings") token="Toggle settings modal";
            else if(id=="CycleSort") token="Cycle sort";
            else if(id=="ToggleCard") token="Toggle aim card";
            else if(id=="NextPage") token="Next page";
            else return {};
        } else if(name==L"RingOfMercyToggle") {
            if(hash!=ringEntry || id!="ToggleRing" || base!="FIVE") return {};
        } else if(name==L"PKMProbeA") {
            if(hash!=testEntry || !((id=="A" && base=="F13") || (id=="Other" && base=="F15"))) return {};
        } else if(!plan.actions.empty()) {
            if(hash!=plan.hash || std::none_of(plan.actions.begin(),plan.actions.end(),[&](const auto& a){
                return a.id==id && a.base==base;
            })) return {};
        } else if(id!=reviewed || lua.find("request['")!=std::string::npos) return {};
        lua+="request['"+token+"']={id='"+id+"',from='"+base+"',to='"+target+"'}\n";
    }
    if(lua.empty()) return {};
    lua+="local direct=nil\n";
    if(!plan.actions.empty()){
        lua+="direct={\n";
        for(const auto& a:plan.actions)
            lua+="{id='"+a.id+"',base='"+a.base+"',symbol='"+a.local+"',line="+std::to_string(a.line)+"},\n";
        lua+="}\n";
    }
    return lua+embedded;
}
}
