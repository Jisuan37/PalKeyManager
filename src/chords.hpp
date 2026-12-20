#pragma once
#include <array>
#include <string>
#include <string_view>

namespace chords {
struct Key {std::string name,engine;};
inline const auto keys=[]{
    std::array<Key,255> a{};
    auto put=[&](int vk,std::string name,std::string ue=""){a[vk]={name,ue.empty()?name:ue};};
    for(int i=65;i<=90;++i)put(i,std::string(1,char(i)));
    for(int i=1;i<=24;++i)put(111+i,"F"+std::to_string(i));
    int n=0;
    for(std::string word:{"Zero","One","Two","Three","Four","Five","Six","Seven","Eight","Nine"}){
        auto name=word;for(auto& c:name)if(c>='a' && c<='z')c-=32;
        put(48+n,name,word);put(96+n,"NUM_"+name,"NumPad"+word);++n;
    }
    put(1,"LEFT_MOUSE_BUTTON","LeftMouseButton");put(2,"RIGHT_MOUSE_BUTTON","RightMouseButton");
    put(4,"MIDDLE_MOUSE_BUTTON","MiddleMouseButton");put(5,"XBUTTON_ONE","ThumbMouseButton");put(6,"XBUTTON_TWO","ThumbMouseButton2");
    put(8,"BACKSPACE","BackSpace");put(9,"TAB","Tab");put(13,"RETURN","Enter");put(27,"ESCAPE","Escape");
    put(32,"SPACE","SpaceBar");put(33,"PAGE_UP","PageUp");put(34,"PAGE_DOWN","PageDown");
    put(35,"END","End");put(36,"HOME","Home");put(37,"LEFT_ARROW","Left");put(38,"UP_ARROW","Up");
    put(39,"RIGHT_ARROW","Right");put(40,"DOWN_ARROW","Down");put(45,"INS","Insert");put(46,"DEL","Delete");
    put(106,"MULTIPLY","Multiply");put(107,"ADD","Add");put(109,"SUBTRACT","Subtract");
    put(110,"DECIMAL","Decimal");put(111,"DIVIDE","Divide");
    return a;
}();
inline std::string format(unsigned vk,unsigned mask){
    if(vk>=keys.size() || keys[vk].name.empty() || (mask&~0x70000u))return {};
    std::string result;
    if(mask&131072)result+="CONTROL+";
    if(mask&262144)result+="ALT+";
    if(mask&65536)result+="SHIFT+";
    return result+keys[vk].name;
}
struct Binding {unsigned vk{},mask{};};
inline Binding parse(std::string_view value){
    unsigned mask=0;
    if(value.starts_with("CONTROL+")){mask|=131072;value.remove_prefix(8);}
    if(value.starts_with("ALT+")){mask|=262144;value.remove_prefix(4);}
    if(value.starts_with("SHIFT+")){mask|=65536;value.remove_prefix(6);}
    if(!value.empty())for(unsigned i=1;i<keys.size();++i)if(keys[i].name==value)return {i,mask};
    return {};
}
}
