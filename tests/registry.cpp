#include "hash.hpp"
#include "adapter.hpp"
#include "registry.hpp"
#include <Input/PlatformInputSource.hpp>
using namespace RC::Input;
struct Sample:PlatformInputSource{
    std::vector<InputEvent> events;
    bool is_available()override{return true;}
    bool activate()override{return true;}
    const char* get_name()override{return "PKM";}
    std::vector<InputEvent>& process_event(Handler*)override{return events;}
};
void Handler::init(){register_input_source(std::make_shared<Sample>());}
extern "C" __declspec(dllimport) void addKeys(KeySet*,int*);
int main(int argc,char** argv){
    if(argc!=2)return 1;
    fs::path game=argv[1],mods=game/"Mods/NativeMods/UE4SS/Mods";
    KeySet keys;
    int calls[4]{};
    addKeys(&keys,calls);
    auto& events=keys.key_data[Key(124)];
    Config cfg;
    registry::Modules cache;
    for(int i=0;i<2;++i){
        auto route=registry::resolve(registry::address(events[i]),mods,game,cache);
        if(route.owner!="Bin-FreshNative" || route.hash.size()!=64)return 2;
        cfg.changes.push_back({route.owner,route.hash,route.id,"F13",i?"OFF":"ALT+F14","-"});
    }
    auto exercise=[&](Config config, bool apply){
        Handler handler;
        handler.init();
        if(!handler.set_input_source("PKM"))return false;
        auto source=std::static_pointer_cast<Sample>(Handler::get_input_source("PKM"));
        for(auto& x:events)handler.register_keydown_event(Key(124),x.callback,x.custom_data,x.custom_data2);
        registry::Routes routes;
        bool locked=false;
        int count=0;
        for(int i=0;i<2;++i)routes.update(config,mods,game,
            [&](auto f){locked=true;handler.get_events_safe(f);locked=false;},
            [&](Key key,auto f){
                if(locked || key!=Key(125))throw std::logic_error("subscription");
                handler.register_keydown_event(key,f);
            },[&](auto&){++count;});
        KeySet sample;
        handler.get_events_safe([&](KeySet& s){sample=s;});
        auto& kept=sample.key_data[Key(124)];
        if(count!=2 || kept.size()!=(apply?2:4))return false;
        if(!apply)return sample.key_data.size()==1;
        auto& moved=sample.key_data[Key(125)];
        if(moved.size()!=1 || moved[0].custom_data2!=calls ||
           moved[0].required_modifier_keys.keys!=262144 || !moved[0].requires_modifier_keys ||
           sample.key_data[Key(0)].size()!=1 || !routes.owner(kept.front()).empty())return false;
        if(!handler.has_event_on_key(Key(125)) || handler.is_keydown_event_registered(Key(125)) ||
            handler.has_event_on_key(Key(0)))return false;
        auto dispatch=[&](int key,unsigned mask){
            source->events={{Key(key)}};
            source->events.front().modifier_keys.keys=mask;
            handler.process_event();
        };
        dispatch(124,0);
        dispatch(125,0);
        dispatch(125,131072);
        if(calls[0] || calls[1] || calls[2]!=1 || calls[3]!=1)return false;
        dispatch(125,262144);
        return calls[0]==1 && calls[1]==0 && calls[2]==1 && calls[3]==1;
    };
    if(!exercise(cfg,true))return 3;
    cfg.changes[0].base="F14";
    cfg.changes[1].hash.assign(64,'0');
    return exercise(cfg,false)?0:4;
}
