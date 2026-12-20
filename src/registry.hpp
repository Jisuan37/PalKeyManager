#pragma once
#include <map>
#include <set>
#include <Input/Handler.hpp>
#include "chords.hpp"

// The pinned SDK keeps the callback and its unload metadata together in KeyData.
// Retain only an address for comparison, never a foreign callback or its owner.
namespace registry {
using namespace RC::Input;
inline void subscription(){}
using Function=void(*)();
inline bool marker(const KeyData& item){
    if(item.custom_data || item.custom_data2)return false;
    auto f=item.callback.target<Function>();
    return f && *f==subscription;
}
inline uintptr_t address(const KeyData& item){
    if(!item.callback || !((item.custom_data==2 && item.custom_data2) ||
       (!item.custom_data && !item.custom_data2)))return 0;
    if(auto f=item.callback.target<Function>())return *f==subscription?0:reinterpret_cast<uintptr_t>(*f);
    return reinterpret_cast<uintptr_t>(&item.callback.target_type());
}
struct Candidate {
    std::string base;
    unsigned count{};
};
inline auto collect(const KeySet& keys){
    std::map<uintptr_t,Candidate> found;
    for(const auto& [k,list]:keys.key_data)for(const auto& item:list){
        if(auto token=address(item)){
            auto& c=found[token];
            c.base=chords::format(unsigned(k),item.required_modifier_keys.keys);
            ++c.count;
        }
    }
    return found;
}
inline bool moveBinding(KeySet& keys,uintptr_t token,const std::string& base,const std::string& target){
    auto from=chords::parse(base),to=chords::parse(target);
    if(!token || !from.vk || (!to.vk && target!="OFF"))return false;
    auto& map=keys.key_data;
    auto src=map.find(Key(from.vk));
    if(src==map.end())return false;
    auto& entries=src->second;
    auto it=std::find_if(entries.begin(),entries.end(),[&](auto& v){return address(v)==token;});
    if(it==entries.end() || it->required_modifier_keys.keys!=from.mask)return false;
    if(from.vk!=to.vk){
        // VK 0 is reserved and never subscribed. Keep disabled records in the
        // registry so the SDK still removes and frees them with their owner.
        auto& dest=map[Key(to.vk)];
        if(to.vk && !std::any_of(dest.begin(),dest.end(),marker))return false;
        dest.push_back(std::move(*it));
        entries.erase(it);
        it=dest.end()-1;
    }
    it->required_modifier_keys.keys=to.mask;
    it->requires_modifier_keys=to.mask!=0;
    return true;
}
struct Route {
    std::string owner,hash,id,base,actual;
};
using Modules=std::map<HMODULE,Route>;
inline auto resolve(uintptr_t token,const fs::path& mods,const fs::path& game,Modules& cache){
    Route r;
    HMODULE dll{};
    if(!GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS|GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT,
        reinterpret_cast<LPCWSTR>(token),&dll))return r;
    r.id="Cpp_"+std::to_string(token-reinterpret_cast<uintptr_t>(dll));
    if(auto it=cache.find(dll);it!=cache.end()){
        r.owner=it->second.owner;
        r.hash=it->second.hash;
        return r;
    }
    auto path=module_path(dll);
    auto folder=path.parent_path().parent_path();
    if(folder.parent_path()==mods && path==folder/"dlls"/"main.dll" && folder.filename()!=L"PalKeyManager")
        r.owner="DLL-"+folder.filename().string();
    else if(path.parent_path()==game/"Pal/Binaries/Win64" && path.extension()==L".dll" && path.filename()!=L"UE4SS.dll")
        r.owner="Bin-"+path.stem().string();
    else return r;
    if(!safeSource(r.owner) || !safeTreePath(game,path) || fs::file_size(path)>67108864)return Route{};
    r.hash=sha256(path);
    cache[dll]=r;
    return r;
}
class Routes {
    std::map<uintptr_t,Route> routes;
public:
    template<class Locked,class Subscribe,class Publish>
    void update(const Config& config,const fs::path& mods,const fs::path& game,
                Locked locked,Subscribe subscribe,Publish publish){
        std::map<uintptr_t,Candidate> before;
        locked([&](KeySet& keys){
            size_t total=0;
            for(auto& [k,list]:keys.key_data)if((total+=list.size())>=2048)return;
            before=collect(keys);
        });
        std::map<uintptr_t,Route> pending;
        Modules cache;
        std::set<unsigned> subscriptions;
        for(const auto& [token,c]:before){
            if(routes.contains(token) || c.count!=1 || c.base.empty())continue;
            Route r;
            try {r=resolve(token,mods,game,cache);}catch(...){continue;}
            if(r.hash.empty())continue;
            r.base=r.actual=c.base;
            for(auto& x:config.changes)if(x.source==r.owner && x.hash==r.hash && x.id==r.id && x.base==r.base)
                r.actual=x.target;
            auto vk=chords::parse(r.actual).vk;
            // Registration itself takes the input mutex. Subscribe outside it.
            if(vk && vk!=chords::parse(c.base).vk && !subscriptions.contains(vk)){
                subscribe(Key(vk),&subscription);
                subscriptions.insert(vk);
            }
            pending[token]=r;
        }
        if(pending.empty())return;
        locked([&](KeySet& keys){
            auto current=collect(keys);
            for(auto& [token,r]:pending){
                auto& c=current[token];
                if(c.count!=1 || c.base!=r.base)continue;
                if(r.actual==r.base || moveBinding(keys,token,r.base,r.actual))routes[token]=r;
            }
            // The input source remembers the subscription separately. Remove
            // our temporary no-op so IsKeyBindRegistered sees only real keys.
            for(auto vk:subscriptions)std::erase_if(keys.key_data[Key(vk)],marker);
        });
        for(auto& [token,r]:pending)if(routes.contains(token))publish(r);
    }
    std::string owner(const KeyData& item)const{
        auto it=routes.find(address(item));
        return it==routes.end()?std::string{}:it->second.owner;
    }
};
}
