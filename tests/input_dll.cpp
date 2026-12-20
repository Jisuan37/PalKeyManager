#include <Input/Handler.hpp>
using namespace RC::Input;
extern "C" __declspec(dllexport) void addKeys(KeySet* keys,int* calls){
    auto& list=keys->key_data[Key(124)];
    auto& a=list.emplace_back();
    a.custom_data=2;a.custom_data2=calls;
    a.callback=[calls]{++calls[0];};
    list.emplace_back().callback=[calls]{++calls[1];};
    for(int i=2;i<4;++i)list.emplace_back().callback=[calls,i]{++calls[i];};
}
