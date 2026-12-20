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
bool safeSource(std::string_view s) {
    return !s.empty() && s.size()<=48 && s.find_first_not_of("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-")==s.npos;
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
std::string bindingHash(std::string_view first,std::string_view second) {
    std::string text;
    text.reserve(first.size()+1+second.size());
    text.append(first);
    text.push_back(':');
    text.append(second);
    return digest(text);
}

constexpr std::string_view ringEntry="C522AB803739887A7AC7A9CD081F2997108771F7E860E2E5A2972D6DC8C34AD2";
constexpr std::string_view autoPickEntry="6B4D5F0CFEE0235B8A6AF802CB3697194E6813820B20A419C124657A3ED2E76A";
struct Change { std::string source,hash,id,base,target,alias; };
bool hexString(std::string_view s) {return s.find_first_not_of("0123456789ABCDEF")==s.npos;}
struct Config {
    std::vector<Change> changes;
    std::string checksum="inherit";
};
// Keep the startup reader as strict as Settings.Parse. One invalid record
// must disarm the whole file, even when its checksum was recomputed.
bool validChord(std::string_view key) {return chords::parse(key).vk!=0;}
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
        if(line!=canonical || !safeSource(row.source) || !safeToken(row.id) ||
           row.id.contains('+') || !validAlias(row.alias) ||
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
// AutoPick2 asks the config module for one key and one modifier. Its main.lua
// is fixed to the audited build; only the literal config is user-editable.
direct::Plan autoPickPlan(std::string_view cfg) {
    std::map<std::string,std::vector<std::string>> settings;
    try {settings=direct::detail::Reader(cfg,digest).settings(false,true);}
    catch(const direct::detail::Reject&){return {};}
    if(settings.size()!=5)return {};
    for(auto id:{"DELAY_TIME","DEFAULT_RADIUS","AUTO_PICKUP_RADIUS"}) {
        auto it=settings.find(id);
        if(it==settings.end() || it->second.size()!=1 || it->second[0]!="#number")return {};
    }
    auto keyIt=settings.find("TOGGLE_KEY"),modIt=settings.find("TOGGLE_MODIFIER");
    if(keyIt==settings.end() || modIt==settings.end() ||
       keyIt->second.size()!=1 || modIt->second.size()!=1)return {};
    const auto& key=keyIt->second[0],mod=modIt->second[0];
    if(key.empty() || key.size()>40 || key.find('+')!=std::string::npos || !validChord(key) ||
       (mod!="CONTROL" && mod!="ALT" && mod!="SHIFT"))return {};
    direct::Plan p;
    p.hash=std::string(autoPickEntry);
    p.settingsHash=digest(cfg);
    if(p.settingsHash.empty())return {};
    // The callback is the inline function at main.lua line 72. The complete
    // main hash fixes that line; register.lua still verifies its runtime line.
    p.actions.push_back({"ToggleAutoPick",mod+"+"+key,"",72u});
    return p;
}
bool autoPickAlias(std::wstring_view name) {
    constexpr std::wstring_view canonical=L"AutoPick2";
    return name!=canonical && name.size()==canonical.size() &&
           _wcsnicmp(name.data(),canonical.data(),canonical.size())==0;
}
// Include sibling Lua modules (author defaults, settings loaders and config).
// Never execute them or follow links. Delimit names unambiguously on Windows.
std::string siteSettings(const fs::path& mods,const fs::path& scripts,
                         std::vector<std::string>* modules=nullptr) {
    if(!safeTreePath(mods,scripts))return {};
    std::map<std::string,std::string> files;
    uintmax_t bytes=0;
    size_t visited=0;
    for(auto it=fs::recursive_directory_iterator(scripts);it!=fs::recursive_directory_iterator();++it){
        const auto& f=*it;
        const auto& path=f.path();
        if(!modules)it.disable_recursion_pending();
        else if(++visited>1024 || it.depth()>5 || isReparsePoint(path))return {};
        if(_wcsicmp(path.extension().c_str(),L".lua") || (!it.depth() && !_wcsicmp(path.filename().c_str(),L"main.lua")))continue;
        if(!safeTreePath(mods,path) || !f.is_regular_file() || files.size()>=64)return {};
        auto name=path.lexically_relative(scripts).generic_wstring();
        if(name.find_first_not_of(L"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_.- /")!=name.npos)return {};
        bytes+=f.file_size();
        if(bytes>2097152)return {};
        auto hash=sha256(path);
        if(hash.empty())return {};
        files.emplace(std::string(name.begin(),name.end()),hash);
    }
    std::string data;
    for(const auto& [name,hash]:files){
        data+=name+":"+hash+"\n";
        if(modules)modules->push_back(name);
    }
    return files.empty()?"-":digest(data);
}
// Observe the original Lua API in this mod's VM only. A registration can
// live in a helper and receive a callback defined in a different file.
direct::Plan modulePlan(const fs::path& mods,const fs::path& scripts,std::string_view main){
    direct::Plan plan;
    plan.modules={"main.lua"};
    plan.settingsHash=siteSettings(mods,scripts,&plan.modules);
    if(plan.settingsHash.empty())return {};
    unsigned entries=0;
    for(size_t i=1;i<plan.modules.size();++i){
        auto path=scripts/plan.modules[i];
        auto size=fs::file_size(path);
        if(size>2097152 || !safeTreePath(mods,path))return {};
        std::ifstream file(path,std::ios::binary);
        std::string text(static_cast<size_t>(size),0);
        if(!file.read(text.data(),text.size()))return {};
        entries|=direct::detail::Reader(text,digest).registrationEntries();
    }
    if(!entries && main.contains("ExecuteWithDelay"))return {};
    entries|=direct::detail::Reader(main,digest).registrationEntries();
    if(!entries)return {};
    plan.runtime=true;
    plan.hash=digest(main);
    plan.session=std::to_string(GetCurrentProcessId())+"_"+std::to_string(GetTickCount64());
    for(unsigned index:{1u,2u}){
        if(!(entries&index))continue;
        direct::Action a;
        a.id="Dyn_"+std::to_string(index);
        a.call=index;
        a.async=index==2;
        plan.actions.push_back(a);
    }
    return plan;
}
std::string bridgeHash(const fs::path& mods,std::wstring_view name){
    auto game=mods.parent_path().parent_path().parent_path().parent_path();
    auto pak=game/"Pal/Content/Paks/LogicMods"/(std::wstring(name)+L".pak");
    if(!safeTreePath(game,pak) || !fs::is_regular_file(pak) || fs::file_size(pak)>67108864)return {};
    return sha256(pak);
}
// Look for embedded input and keybind modules, including Lua binary chunks.
// These strings only nominate a candidate. The live action table must agree.
bool hasActionMap(std::string_view data){
    for(auto marker:{"preload",".input",".keybinds","_action_for_chord","sync_bindings",
                     "chord_for_config","from_ue","config_key","actions"})
        if(!data.contains(marker))return false;
    return true;
}
// Registration helpers with no generic action token. The Lua side also
// verifies the caller, callback and captured action before changing a call.
struct CallbackProfile {
    std::wstring_view owner;
    std::string_view entry;
    unsigned first, second;
    std::string_view helpers{};
};
constexpr CallbackProfile callbackProfiles[]{
    {L"PalEZAdminTools","2C8302877421CE433C4450F49F5BC7A78E98B26FEBB9E7EE963A04DBC992BE92",72,84},
    {L"PalInsight","398B3853C16902DF80A7C0762343BFD9004C85485DCD278E1B10766B9A2F3CBE",21212,21214},
    {L"PalInsightQuickStack","76FAC24D0B4D0717E1016B964FA3D65815F6D6B87BB228D28E43A3079F543274",397,399},
    {L"SCWDSpeedHUD","953925D3BB2A6E81A766144757AD10996F265ACC191BF6ED73B5645420C2B439",1320,0},
    {L"WhiteCreativeMenu","75AF13D5B53CBCDB5FD5F1616547430CE14F8F04BC15984FA7D19607DD85C0AC",172,0,
        "2C57E92BD174002D956E9F07BAB04D410176FBF484C0035008AB74A1D982712E"},
    {L"PalSSFree34HomeRecall","0863965ACFBCD016AAECF7A6D6E9B498960C51D00D9D0624D46BA9D4A5FE0AC5",1536,1538,
        "A3CFBF169931741CBFD2950BD4457B7A634AD6150A7333E6EED6C01D7C5E14AB"},
    {L"PalOK32GodHand","D2D206428281063359EAFB0A2A98857CADA114A6DC1D949F24C77D678641943C",1536,1538,
        "97F3865AA58E1529778E687C704CB3A7E892CC2CF752D9E911485FD089EA8E7E"}
};

direct::Plan inspectDirect(const fs::path& root, std::wstring_view name) {
    try {
        if(name.empty() || name.size()>48 || name.find_first_not_of(L"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-")!=name.npos ||
           name==L"PalScouter" || name==L"RingOfMercyToggle" || name==L"PKMProbeA" || name==L"PKM_ObservedLabel" || autoPickAlias(name)) return {};
        auto mods=root.parent_path();
        auto adapterPath=root/"adapters"/(std::wstring(name)+L".pkma");
        if(!safeTreePath(mods,adapterPath)) return {};
        if(fs::exists(adapterPath)) return {};
        auto path=mods/name/"Scripts/main.lua";
        if(!safeTreePath(mods,path)) return {};
        std::error_code ec;
        if(!fs::is_regular_file(path,ec) || ec)return {};
        auto size=fs::file_size(path,ec);
        if(ec || size>4194304)return {};
        for(const auto& profile:callbackProfiles){
            if(profile.owner!=name)continue;
            direct::Plan plan;
            plan.hash=sha256(path);
            if(plan.hash!=profile.entry)break;
            plan.settingsHash=siteSettings(mods,path.parent_path());
            if(plan.settingsHash.empty())return {};
            if(!profile.helpers.empty() && profile.helpers!=plan.settingsHash)break;
            plan.runtime=true;
            plan.reviewedCallbacks=true;
            plan.session=std::to_string(GetCurrentProcessId())+"_"+std::to_string(GetTickCount64());
            for(unsigned line:{profile.first,profile.second}){
                if(!line)continue;
                direct::Action site;
                site.call=line;
                site.id="Dyn_"+std::to_string(line);
                site.protectedCall=name==L"PalSSFree34HomeRecall" || name==L"PalOK32GodHand";
                site.async=name==L"SCWDSpeedHUD";
                plan.actions.push_back(site);
            }
            return plan;
        }
        if(size>1048576)return {};
        std::ifstream file(path,std::ios::binary);
        if(!file) return {};
        std::string data{std::istreambuf_iterator<char>(file),{}};
        if(!file || file.bad() || data.size()>1048576) return {};
        if(data.size()>262144 && !hasActionMap(data))return {};
        if(name==L"PalboxAnywhere"){
            auto filePath=path.parent_path()/"PalboxAnywhereConfig.lua";
            auto uiPath=path.parent_path()/"PalboxSelectorUI.lua";
            if(!safeTreePath(mods,filePath) || !safeTreePath(mods,uiPath)) return {};
            if(!fs::is_regular_file(filePath,ec) || ec || fs::file_size(filePath,ec)>16384 || ec ||
               sha256(uiPath)!="E020099263F00E212EFCD480A4422B92DF49F771299B9574AE8975EB44BA1E28")return {};
            std::ifstream settings(filePath,std::ios::binary);
            if(!settings) return {};
            std::string content{std::istreambuf_iterator<char>(settings),{}};
            if(!settings || settings.bad()) return {};
            auto p=boxPlan(content);
            if(p.hash.empty() || p.hash!=digest(data))return {};
            return p;
        }
        if(name==L"AutoPick2"){
            if(digest(data)!=autoPickEntry)return {};
            auto filePath=path.parent_path()/"config.lua";
            if(!safeTreePath(mods,filePath)) return {};
            if(!fs::is_regular_file(filePath,ec) || ec || fs::file_size(filePath,ec)>16384 || ec)return {};
            std::ifstream settings(filePath,std::ios::binary);
            if(!settings) return {};
            std::string content{std::istreambuf_iterator<char>(settings),{}};
            if(!settings || settings.bad())return {};
            auto p=autoPickPlan(content);
            if(p.hash.empty() || p.hash!=digest(data))return {};
            return p;
        }
        auto plan=direct::analyze(data,digest);
        if(!plan.actions.empty())return plan;
        for(std::wstring_view reserved:{L"PalboxAnywhere",L"PalScouter",L"RingOfMercyToggle",L"PKMProbeA",
                                      L"PKM_ObservedLabel",L"PalKeyManager",L"ImmersivePalworld"})
            if(name.size()==reserved.size() && !_wcsnicmp(name.data(),reserved.data(),name.size()))return {};
        if(hasActionMap(data)){
            plan.settingsHash=bridgeHash(mods,name);
            plan.hash=digest(data);
            if(plan.hash.empty() || plan.settingsHash.empty())return {};
            plan.actionMap=true;
            plan.session=std::to_string(GetCurrentProcessId())+"_"+std::to_string(GetTickCount64());
            return plan;
        }
        plan=direct::discover(data,digest);
        if(plan.actions.empty()){
            try {plan=direct::detail::Reader(data,digest).runtime();}
            catch(const direct::detail::Reject&){return modulePlan(mods,path.parent_path(),data);}
        }
        if(plan.observe()){
            plan.settingsHash=siteSettings(mods,path.parent_path());
            if(plan.settingsHash.empty())return {};
            plan.session=std::to_string(GetCurrentProcessId())+"_"+std::to_string(GetTickCount64());
        }
        return plan;
    } catch(...) { return {}; }
}
std::string script(const Config& config,const fs::path& root, std::wstring_view name,const direct::Plan& plan) {
    try {
        if(autoPickAlias(name)) return {};
        if(name==L"AutoPick2") {
            if(plan.hash!=std::string(autoPickEntry) || plan.settingsHash.empty() ||
               plan.actions.size()!=1 || plan.actions[0].id!="ToggleAutoPick") return {};
        }
        auto mods=root.parent_path();
        auto dir=mods/name;
        auto mainPath=dir/"Scripts/main.lua";
        if(!safeTreePath(mods,mainPath)) return {};
        if(plan.observe()){
            auto descriptor=root/"adapters"/(std::wstring(name)+L".pkma");
            if(!safeTreePath(mods,descriptor) || fs::exists(descriptor) || sha256(mainPath)!=plan.hash)return {};
            std::vector<std::string> files;
            if(!plan.modules.empty())files.push_back("main.lua");
            auto settings=plan.actionMap?bridgeHash(mods,name):
                siteSettings(mods,mainPath.parent_path(),plan.modules.empty()?nullptr:&files);
            if(settings!=plan.settingsHash || files!=plan.modules)return {};
            std::string owner;
            for(auto ch:name){
                if(ch>127)return {};
                owner+=static_cast<char>(ch);
            }
            auto fingerprint=bindingHash(plan.hash,plan.settingsHash);
            if(fingerprint.empty() || !safeSource(owner) || !safeToken(plan.session))return {};
            if(plan.actionMap){
                std::string setup="local source='"+owner+"'\nlocal session='"+plan.session+"'\nlocal keys={\n";
                for(unsigned vk=1;vk<chords::keys.size();++vk){
                    const auto& key=chords::keys[vk];
                    if(!key.name.empty())setup+="["+std::to_string(vk)+"]={'"+key.name+"','"+key.engine+"'},\n";
                }
                setup+="}\nlocal request={}\n";
                for(const auto& row:config.changes){
                    if(row.source!=owner || row.hash!=fingerprint)continue;
                    if(!safeToken(row.id) || !row.id.starts_with("Map_") || !validChord(row.base) ||
                       (row.target!="OFF" && !validChord(row.target)))return {};
                    auto target=chords::parse(row.target);
                    if(target.vk==VK_ESCAPE)return {};
                    setup+="request['"+row.id+"']={base='"+row.base+"',target='"+row.target+"',vk="+
                           std::to_string(target.vk)+",mask="+std::to_string(target.mask)+"}\n";
                }
                return setup+keymapScript;
            }
            std::string code="local source='"+owner+"'\nlocal suffix=('/Mods/"+owner+"/Scripts/main.lua'):lower()\n"
                             "local direct=nil\nlocal request={}\nlocal sites={session='"+plan.session+"',runtime="+
                             (plan.runtime?"true":"false")+",\n";
            for(const auto& a:plan.actions){
                if(a.scope && !validChord(a.base))return {};
                code+="{id='"+a.id+"',symbol='"+a.local+"',line="+std::to_string(a.line)+
                    ",scope="+std::to_string(a.scope)+",base='"+a.base+"',ue='"+chords::keys[chords::parse(a.base).vk].engine+"'"+
                    ",last="+std::to_string(a.last)+",call="+std::to_string(a.call)+
                    ",entry='RegisterKeyBind"+(a.async?"Async":"")+"',guarded="+(a.protectedCall?"true":"false")+
                    ",global="+(a.global?"true":"false")+"},\n";
            }
            code+="}\n";
            if(plan.reviewedCallbacks)code+="sites.reviewed=true\n";
            if(!plan.modules.empty()){
                code+="sites.modules={";
                for(const auto& file:plan.modules)code+="'"+file+"',";
                code+="}\n";
            }
            if(plan.runtime || plan.actions.back().id.starts_with("Poll_")){
                code+="sites.engine={";
                for(unsigned vk=1;vk<chords::keys.size();++vk){
                    const auto& k=chords::keys[vk];
                    if(!k.engine.empty())code+="['"+k.engine+"']="+std::to_string(vk)+",";
                }
                code+="}\n";
            }
            std::string requests;
            for(const auto& row:config.changes){
                if(row.source!=owner)continue;
                if(row.hash!=fingerprint || !validChord(row.base) || (row.target!="OFF" && !validChord(row.target)) ||
                   std::none_of(plan.actions.begin(),plan.actions.end(),[&](const auto& a){
                       if(a.id.starts_with("Poll_"))return a.id==row.id && (a.base.empty() || a.base==row.base) &&
                           !row.base.contains('+') && !row.target.contains('+');
                       if(plan.runtime)return row.id.starts_with(a.id+"_") && safeToken(row.id) && !row.id.contains('+');
                       return a.id==row.id && (!a.scope || a.base==row.base);
                   })){
                    requests.clear();
                    break;
                }
                requests+="request['"+row.id+"']={from='"+row.base+"',to='"+row.target+"',ue='"+
                    (row.target=="OFF"?"None":chords::keys[chords::parse(row.target).vk].engine)+"'}\n";
            }
            return code+requests+embedded;
        }
        if(name==L"AutoPick2") {
            auto configPath=dir/"Scripts/config.lua";
            auto descriptor=root/"adapters/AutoPick2.pkma";
            if(!safeTreePath(mods,descriptor) || fs::exists(descriptor) ||
               !safeTreePath(mods,configPath) || sha256(configPath)!=plan.settingsHash) return {};
        }
        std::string lua,reviewed;
        for(const auto& [source,hash,id,base,target,alias]:config.changes) {
            if(std::wstring(source.begin(),source.end())!=name) continue;
            if(lua.empty()) {
                if(name==L"AutoPick2") {
                    if(sha256(mainPath)!=plan.hash || hash!=bindingHash(plan.hash,plan.settingsHash)) return {};
                } else if(sha256(mainPath)!=hash) return {};
                if(name==L"PalScouter") {
                    auto configPath=dir/"Scripts/config.lua";
                    auto dllPath=dir/"dlls/main.dll";
                    if(!safeTreePath(mods,configPath) || !safeTreePath(mods,dllPath)) return {};
                    if(sha256(configPath)!="77113382564FFBD8399340626AE0D1DD5332E93268015DF9308D5AD1F2DFF36D" ||
                       sha256(dllPath)!="37BA7E6FAB12D476CA9DE13500483A3C21062470FBC5262EE467EFBB5E8B0517") return {};
                } else if(name==L"PKMProbeA") {
                    if(!fs::exists(module_path(nullptr).parent_path().parent_path().parent_path().parent_path()/"pkm-lab-only")) return {};
                } else if(name!=L"RingOfMercyToggle" && name!=L"AutoPick2" && plan.actions.empty()) {
                    auto spec=root/"adapters"/(source+".pkma");
                    if(!safeTreePath(mods,spec)) return {};
                    std::error_code ec;
                    if(!fs::is_regular_file(spec,ec) || ec || fs::file_size(spec,ec)>512 || ec) return {};
                    std::ifstream descriptor(spec);
                    if(!descriptor) return {};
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
                std::string expectedHash=name==L"AutoPick2"?bindingHash(plan.hash,plan.settingsHash):plan.hash;
                if(hash!=expectedHash || std::none_of(plan.actions.begin(),plan.actions.end(),[&](const auto& a){
                    return a.id==id && a.base==base;
                })) return {};
            } else if(id!=reviewed || lua.find("request['")!=std::string::npos) return {};
            lua+="request['"+token+"']={id='"+id+"',from='"+base+"',to='"+target+"'}\n";
        }
        if(lua.empty()) return {};
        lua+="local sites=nil\nlocal direct=nil\n";
        if(!plan.actions.empty()){
            lua+="direct={\n";
            for(const auto& a:plan.actions)
                lua+="{id='"+a.id+"',base='"+a.base+"',symbol='"+a.local+"',line="+std::to_string(a.line)+"},\n";
            lua+="}\n";
        }
        return lua+embedded;
    } catch(...) { return {}; }
}
}
