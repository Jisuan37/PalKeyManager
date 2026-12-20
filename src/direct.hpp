#pragma once
#include <algorithm>
#include <map>
#include <set>
#include <string>
#include <string_view>
#include <vector>
#include "chords.hpp"

// Never execute source to discover bindings. The original literal subset
// supplies a complete plan. Site discovery requires additional runtime evidence.
namespace direct {
struct Action {
    std::string id, base, local;
    unsigned line{};
    unsigned call{},last{},scope{};
    bool async{},protectedCall{},global{};
    std::string hint;
};
struct Plan {
    std::string hash;
    std::vector<Action> actions;
    std::string settingsHash;
    std::string session;
    bool runtime{};
    bool actionMap{};
    bool reviewedCallbacks{};
    std::vector<std::string> modules;
    bool observe() const {return actionMap || (!actions.empty() && actions.front().call!=0);}
};
using Hash=std::string(*)(std::string_view);
namespace detail {
using View=std::string_view;
inline bool alpha(char c) {return (c>='a'&&c<='z')||(c>='A'&&c<='Z')||c=='_';}
inline bool digit(char c) {return c>='0'&&c<='9';}
struct Token {View text; unsigned line; size_t at;};
struct Reject {};
class Reader {
    View source;
    Hash hash;
    std::vector<Token> words;
    size_t pos{};
    std::map<std::string,unsigned> functions;
    std::set<std::string> names,ids,wrappers;
    std::map<std::string,std::string> keys;
    std::set<unsigned> anonymousLines;
    void require(bool ok) const {if(!ok) throw Reject{};}
    void lex(bool sites=false,bool runtime=false,unsigned* entries=nullptr) {
        unsigned line=1;
        size_t i=source.starts_with("\xEF\xBB\xBF")?3:0;
        auto longText=[&](size_t open){
            if(open>=source.size() || source[open]!='[')return false;
            auto sep=source.find_first_not_of('=',open+1);
            if(sep==View::npos || source[sep]!='[')return false;
            require(sites && sep-open<=32);
            auto close="]"+std::string(sep-open-1,'=')+"]";
            auto end=source.find(close,sep+1);
            require(end!=View::npos);
            i=end+close.size();
            line+=static_cast<unsigned>(std::count(source.begin()+open,source.begin()+i,'\n'));
            return true;
        };
        while(i<source.size()) {
            size_t start=i;
            char c=source[i++];
            if(c=='\n'){++line;continue;}
            if(c=='\r'){require(i<source.size() && source[i]=='\n');continue;}
            if(c==' ' || c=='\t')continue;
            if(c=='-' && i<source.size() && source[i]=='-'){
                ++i;
                if(sites && longText(i))continue;
                require(sites || i==source.size() || source[i]!='[');
                while(i<source.size() && source[i]!='\n' && source[i]!='\r')++i;
                continue;
            }
            if(c=='"' || c=='\''){
                for(;;){
                    require(i<source.size());
                    char ch=source[i++];
                    if(ch==c)break;
                    if(ch=='\\'){require(i<source.size());ch=source[i++];}
                    require(ch!='\r' && ch!='\n');
                }
            } else if(alpha(c)||digit(c)) {
                while(i<source.size() && (alpha(source[i])||digit(source[i])))++i;
            } else if(c=='[' && i<source.size()) {
                if(!sites || !longText(start))require(source[i]!='[' && source[i]!='=');
            }
            auto word=source.substr(start,i-start);
            // Discovery does not interpret the script. Only the runtime
            // wrapper can authorize an actual call and its callback.
            if(entries){
                if(word=="RegisterKeyBind")*entries|=1;
                if(word=="RegisterKeyBindAsync")*entries|=2;
                continue;
            }
            require(word!="_ENV" && word!="_G" && word!="load" && word!="loadfile" &&
                    (sites ? runtime || word!="IsKeyBindRegistered" :
                        word!="RegisterKeyBindAsync" && word!="dofile" && word!="require") &&
                    word!="debug" && word!="rawset" && word!="setmetatable" && word!="goto");
            require(words.size()<32768);
            words.push_back({word,line,start});
        }
    }
    Token pop(){require(pos<words.size());return words[pos++];}
    bool eat(View text){
        if(pos==words.size() || words[pos].text!=text)return false;
        ++pos;return true;
    }
    std::string ident() {
        auto s=pop().text;
        require(alpha(s.front()) && s.size()<=40);
        return std::string(s);
    }
    // Delayed bindings must be unconditional, literal and inline, all in
    // one named initializer or a single top-level timer callback.
    Token functionBody(Plan* initializer=nullptr,unsigned scope=0,bool timer=false) {
        require(eat("("));
        std::vector<View> ends{"end"};
        std::set<std::string> required,conditional;
        Token last{};
        while(!ends.empty()){
            last=pop();
            auto s=last.text;
            if(initializer && (s=="RegisterKeyBind" || (timer && s=="RegisterKeyBindAsync"))){
                require(ends.size()==1 || (!timer && ends.size()==2 && ends.back()=="if"));
                require(initializer->actions.empty() || initializer->actions.front().scope==scope);
                --pos;
                auto action=registration(timer);
                require(action.local.empty() && ids.size()<=64);
                if(ends.size()>1){
                    // Extra diagnostic branches never authorize overrides.
                    require(!required.contains(action.base));
                    conditional.insert(action.base);
                    continue;
                }
                require(!conditional.contains(action.base) && required.insert(action.base).second);
                action.scope=scope;
                action.call=last.line;
                action.id="Late_"+action.id.substr(5);
                initializer->actions.push_back(action);
                continue;
            }
            require(s!="RegisterKeyBind" && s!="RegisterKeyBindAsync" && s!="IsKeyBindRegistered");
            if(s=="if")ends.push_back("if");
            if(initializer && (s=="while" || s=="for"))ends.push_back("do");
            if(s=="do" && ends.back()=="do")ends.back()="end";
            else if(s=="function"||s=="do")ends.push_back("end");
            if(s=="repeat")ends.push_back("until");
            if(s=="until"||s=="end"){require(ends.back()==s || (s=="end" && ends.back()=="if"));ends.pop_back();}
        }
        return last;
    }
    std::string keyRef() {
        if(eat("Key")) {require(eat("."));return ident();}
        auto id=ident();
        if(eat("."))id+="."+ident();
        require(keys.contains(id));
        return keys.at(id);
    }
    // Accept exactly a two-parameter forwarding function. Never infer
    // control flow, change arity, or evaluate arbitrary expressions.
    bool forwarder() {
        auto saved=pos;
        try {
            require(eat("("));
            auto k=ident();
            require(eat(","));
            auto f=ident();
            require(k!=f && k!="RegisterKeyBind" && f!="RegisterKeyBind");
            require(eat(")") && eat("RegisterKeyBind") && eat("(") && eat(k) &&
                    eat(",") && eat(f) && eat(")"));
            eat(";");
            require(eat("end"));
            return true;
        }catch(const Reject&){
            pos=saved;
            return false;
        }
    }
    void declaration() {
        bool fn=eat("function");
        auto id=ident();
        require(id!="Key" && id!="ModifierKey" && id!="RegisterKeyBind" && names.insert(id).second);
        if(!fn){require(eat("="));fn=eat("function");}
        if(fn){
            if(forwarder()){wrappers.insert(id);return;}
            functions.emplace(id,words[pos-1].line);
            functionBody();
        }else if(eat("{")){
            while(!eat("}")){
                auto field=id+"."+ident();
                require(eat("=") && !keys.contains(field));
                auto value=keyRef();
                keys.emplace(field,value);
                if(!eat(",")){require(eat("}"));break;}
            }
        }else if(pos<words.size() && (words[pos].text=="Key" ||
                  names.contains(std::string(words[pos].text)))){
            auto value=keyRef();
            keys.emplace(id,value);
        }else{
            auto s=pop().text;
            require(s=="nil" || s=="true" || s=="false" || s.front()=='\'' || s.front()=='"' ||
                    std::all_of(s.begin(),s.end(),digit));
        }
    }
    Action registration(bool allowAsync=false) {
        bool async=allowAsync && eat("RegisterKeyBindAsync");
        bool wrapped=!async && !eat("RegisterKeyBind");
        if(wrapped)require(wrappers.contains(ident()));
        require(eat("("));
        auto key=keyRef();
        require(eat(","));
        std::set<std::string> mods;
        if(eat("{")){
            require(!wrapped);
            while(!eat("}")){
                require(eat("ModifierKey") && eat("."));
                auto mod=ident();
                require((mod=="CONTROL"||mod=="SHIFT"||mod=="ALT") && mods.insert(mod).second);
                if(!eat(",")){require(eat("}"));break;}
            }
            require(eat(","));
        }
        Action a;
        a.async=async;
        for(auto m:{"CONTROL","ALT","SHIFT"})if(mods.contains(m))a.base+=std::string(m)+"+";
        a.base+=key;
        require(a.base.size()<=48);
        if(eat("function")){
            auto start=words[pos-1];
            auto end=functionBody();
            a.line=start.line;
            a.last=end.line;
            require(anonymousLines.insert(a.line).second);
            auto tag=hash(View(start.text.data(),end.text.data()+end.text.size()-start.text.data()));
            require(tag.size()==64);
            a.id="Anon_"+tag.substr(0,32);
        }else{
            a.local=ident();
            require(functions.contains(a.local));
            a.line=functions.at(a.local);
            a.id="Local_"+a.local;
        }
        require(eat(")") && ids.insert(a.id).second);
        return a;
    }
    static bool entry(View word) {return word=="RegisterKeyBind" || word=="RegisterKeyBindAsync";}
    View peek(size_t offset=0) const {return pos+offset<words.size()?words[pos+offset].text:View{};}
    // Locate the callback without evaluating the key expression or any author
    // configuration. Only the original call at runtime supplies the actual chord.
    void argument() {
        auto start=pos;
        std::vector<View> ends;
        while(!ends.empty() || peek()!=","){
            auto s=pop().text;
            require(!entry(s) && s!="function" && s!=";");
            if(s=="(")ends.push_back(")");
            if(s=="[")ends.push_back("]");
            if(s=="{")ends.push_back("}");
            if(s==")" || s=="]" || s=="}"){
                require(!ends.empty() && ends.back()==s);
                ends.pop_back();
            }
        }
        require(pos!=start && eat(","));
    }
public:
    Reader(View text,Hash digest):source(text),hash(digest){}
    unsigned registrationEntries(){
        unsigned entries=0;
        if(source.contains("RegisterKeyBind") && !source.contains('\0'))lex(true,true,&entries);
        return entries;
    }
    Plan runtime(bool pollingOnly=false){
        require(source.size()<=262144 && source.find('\0')==View::npos &&
            (source.find("RegisterKeyBind")!=View::npos || source.find("InputKey")!=View::npos));
        lex(true,true);
        Plan p;
        bool semantic=false,checksKeys=false;
        std::set<unsigned> lines;
        auto at=[&](size_t i){return i<words.size()?words[i].text:View{};};
        auto query=[](View name){return name=="IsInputKeyDown" || name=="WasInputKeyJustPressed" ||
            name=="WasInputKeyJustReleased" || name=="GetInputKeyTimeDown";};
        for(size_t i=0;i<words.size();++i){
            if(at(i)=="IsKeyBindRegistered")checksKeys=true;
            if(at(i)=="action" || at(i)=="actionId" || at(i)=="binding" || at(i)=="item")semantic=true;
            if(!pollingOnly && entry(at(i))){
                bool guarded=at(i-2)=="pcall" && at(i-1)=="(" && at(i+1)==",";
                require(guarded || (at(i+1)=="(" && at(i-1)!="." && at(i-1)!=":" && at(i-1)!="function"));
                Action a;a.call=words[guarded?i-2:i].line;a.async=at(i)=="RegisterKeyBindAsync";
                a.protectedCall=guarded;
                // A registration helper often receives an action identifier
                // and looks up its key in a table. Recover that exact local.
                auto index=at(i+4);
                if(at(i+3)=="[" && at(i+5)=="]" && at(i+6)=="." &&
                   (at(i+7)=="Key" || at(i+7)=="key") && !index.empty() &&
                   alpha(index.front()) && index.size()<=40)a.local=index;
                a.id="Dyn_"+std::to_string(a.call);
                require(lines.insert(a.call).second);
                p.actions.push_back(a);
            }
            if(at(i)!="FName")continue;
            require(at(i+1)=="(" && at(i-1)!="function");
            if(at(i-3)!="{" || at(i-2)!="KeyName" || at(i-1)!="=")continue;
            auto s=at(i+2);
            auto close=i+3;
            std::string base;
            if(s.size()>=3 && (s.front()=='"' || s.front()=='\'')){
                auto name=s.substr(1,s.size()-2);
                for(auto& k:chords::keys)if(k.engine==name){base=k.name;break;}
                if(base.empty())continue;
            }else if((s=="cfg" || s=="Config" || s=="config" || s=="settings" || s=="Settings") &&
                     at(i+3)=="." && !at(i+4).empty() && alpha(at(i+4).front()))close=i+5;
            else continue;
            if(at(close)!=")" || at(close+1)!="}" || words[close].line!=words[i].line)continue;
            bool used=at(i-6)==":" && query(at(i-5)) && at(i-4)=="(" && at(close+2)==")";
            if(at(i-6)=="local" && at(i-4)=="=" && !at(i-5).empty() && alpha(at(i-5).front())){
                // A cached key must never double as display text, an action
                // mapping or a value forwarded to another module.
                for(size_t j=0;j<words.size();++j)if(at(j)==at(i-5) && j!=i-5){
                    require(j>i && at(j-3)==":" && query(at(j-2)) && at(j-1)=="(" && at(j+1)==")");
                    used=true;
                }
            }
            if(!used)continue;
            Action a;a.call=words[i].line;a.base=base;
            a.id="Poll_"+std::to_string(a.call);
            require(lines.insert(a.call).second &&
                std::count_if(words.begin(),words.end(),[&](auto t){return t.line==a.call && t.text=="FName";})==1);
            p.actions.push_back(a);
        }
        require(!p.actions.empty() && p.actions.size()<=64);
        for(auto& a:p.actions)if(a.id.starts_with("Dyn_"))require(!a.local.empty() || (semantic && !checksKeys));
        p.runtime=true;p.hash=hash(source);require(p.hash.size()==64);
        return p;
    }
    // Literal settings parser for reviewed modules. No function calls, variable
    // references, escapes, computed fields or duplicate assignments.
    std::map<std::string,std::vector<std::string>> settings(bool canonical=true,bool extended=false){
        require(source.size()<=16384 && source.find('\0')==View::npos);
        lex();
        auto literal=[&](){
            auto s=pop().text;
            require((s.front()=='"' || s.front()=='\'') && s.size()>2 && s.size()<=42);
            std::string value(s.substr(1,s.size()-2));
            for(char& c:value){
                require(alpha(c)||digit(c));
                if(canonical && c>='a' && c<='z')c-=32;
            }
            return value;
        };
        auto number=[&](){
            auto digits=[](View s){return !s.empty() && std::all_of(s.begin(),s.end(),digit);};
            if(pos==words.size() || !digits(words[pos].text))return false;
            auto end=words[pos].at+words[pos].text.size();
            ++pos;
            if(pos<words.size() && words[pos].text=="." && words[pos].at==end){
                auto afterDot=words[pos].at+1;
                ++pos;
                require(pos<words.size() && digits(words[pos].text) && words[pos].at==afterDot);
                ++pos;
            }
            return true;
        };
        std::map<std::string,std::vector<std::string>> result;
        bool wrapped=extended && eat("local");
        std::string alias;
        if(wrapped){alias=ident();require(eat("=")&&eat("{"));}
        else require(eat("return")&&eat("{"));
        while(!eat("}")){
            auto id=ident();
            require(!result.contains(id) && eat("="));
            auto& values=result[id];
            if(eat("{")){
                while(!eat("}")){
                    values.push_back(literal());
                    if(!eat(",")){require(eat("}"));break;}
                }
                values.push_back("#array");
            } else if(eat("true") || eat("false")) values.push_back("#bool");
            else if(extended && number()) values.push_back("#number");
            else values.push_back(literal());
            if(!eat(",")){require(eat("}"));break;}
        }
        if(wrapped){eat(";");require(eat("return")&&eat(alias));}
        eat(";");
        require(pos==words.size());
        return result;
    }
    Plan run(){
        require(source.size()<=262144 && source.find('\0')==View::npos && source.find("RegisterKeyBind")!=View::npos);
        lex();
        Plan plan;
        while(pos<words.size()){
            if(eat(";"))continue;
            if(plan.actions.empty() && eat("local"))declaration();
            else {
                require(plan.actions.size()<64);
                plan.actions.push_back(registration());
            }
        }
        require(!plan.actions.empty());
        plan.hash=hash(source);
        require(plan.hash.size()==64);
        return plan;
    }
    // A second, independent protocol for real-world scripts with setup code,
    // dependencies and hooks. Never mix a late initializer with startup sites.
    Plan sites(){
        require(source.size()<=262144 && source.find('\0')==View::npos && source.find("RegisterKeyBind")!=View::npos);
        lex(true);
        Plan plan;
        std::map<std::string,Action> callbacks;
        std::vector<View> ends;
        std::set<unsigned> calls;
        while(pos<words.size()){
            bool guarded=peek()=="pcall" && peek(1)=="(" && entry(peek(2));
            if(guarded || entry(peek())){
                require(ends.empty() && plan.actions.size()<64);
                require(plan.actions.empty() || !plan.actions.front().scope);
                if(pos)require(words[pos-1].text!="." && words[pos-1].text!=":" && words[pos-1].text!="function");
                unsigned call=words[pos].line;
                require(calls.insert(call).second);
                if(guarded)pos+=2;
                bool async=pop().text=="RegisterKeyBindAsync";
                require(eat(guarded?",":"("));
                auto keyStart=pos;
                argument();
                const auto keyEnd=pos-1;
                if(peek()!="function" && peek(1)!=")")argument();
                Action a;
                if(eat("function")){
                    auto start=words[pos-1],end=functionBody();
                    a.line=start.line;
                    a.last=end.line;
                    auto tag=hash(source.substr(start.at,end.at+end.text.size()-start.at));
                    require(tag.size()==64);
                    a.id="Inline_"+tag.substr(0,32);
                    // Use a field referenced by the key argument itself as a
                    // display hint only. Never scan arbitrary config strings.
                    if(keyEnd-keyStart==6 && words[keyStart].text=="Key" && words[keyStart+1].text=="[" &&
                       words[keyStart+3].text=="." && words[keyStart+5].text=="]"){
                        auto field=words[keyStart+4].text;
                        if(alpha(field.front()) && field.size()<=40)a.hint=field;
                    }
                }else{
                    auto name=ident();
                    require(callbacks.contains(name));
                    a=callbacks.at(name);
                    a.local=name;
                    a.id="Call_"+name;
                }
                require(eat(")") && ids.insert(a.id).second && anonymousLines.insert(a.line).second);
                a.call=call;
                a.async=async;
                a.protectedCall=guarded;
                plan.actions.push_back(a);
                continue;
            }
            auto token=pop();
            auto s=token.text;
            if(s=="function"){
                auto at=pos-1;
                std::string name;
                bool global=false;
                if(peek(1)=="(" && !entry(peek()) && alpha(peek().front())){
                    name=ident();
                    global=!at || words[at-1].text!="local";
                }else if(at>=3 && words[at-3].text=="local" && words[at-1].text=="="){
                    auto id=words[at-2].text;
                    if(alpha(id.front()) && id.size()<=40)name=std::string(id);
                }
                // Ignore unrelated method declarations and hook bodies.
                while(peek()!="("){auto part=pop().text;require(!entry(part) && (alpha(part.front()) || part=="." || part==":"));}
                bool named=ends.empty() && !name.empty() && !global;
                bool timer=at>=4 && ends.size()==1 && ends.back()==")" && name.empty() &&
                    (words[at-4].text=="ExecuteWithDelay" || words[at-4].text=="ExecuteInGameThreadWithDelay") &&
                    (at==4 || (words[at-5].text!="." && words[at-5].text!=":")) &&
                    words[at-3].text=="(" && std::ranges::all_of(words[at-2].text,digit) && words[at-1].text==",";
                auto end=functionBody(plan.actions.empty() && (named || timer)?&plan:nullptr,token.line,timer);
                if(timer && !plan.actions.empty() && plan.actions.front().scope==token.line)require(peek()==")");
                if(ends.empty() && !name.empty()){
                    Action a;
                    a.line=token.line;a.last=end.line;a.global=global;
                    require(callbacks.emplace(name,a).second);
                }
            } else if(s=="while" || s=="for")ends.push_back("do");
            else if(s=="do" && !ends.empty() && ends.back()=="do")ends.back()="end";
            else if(s=="if" || s=="do")ends.push_back("end");
            else if(s=="repeat")ends.push_back("until");
            else if(s=="(")ends.push_back(")");
            else if(s=="[")ends.push_back("]");
            else if(s=="{")ends.push_back("}");
            else if(s=="end" || s=="until" || s==")" || s=="]" || s=="}"){
                require(!ends.empty() && ends.back()==s);
                ends.pop_back();
            }
        }
        require(ends.empty() && !plan.actions.empty());
        plan.hash=hash(source);
        require(plan.hash.size()==64);
        return plan;
    }
};
}
inline Plan analyze(std::string_view text,Hash hash){
    try {return detail::Reader(text,hash).run();}
    catch(const detail::Reject&){return {};}
}
inline Plan discover(std::string_view text,Hash hash){
    Plan plan;
    try {
        plan=detail::Reader(text,hash).sites();
        // Keep named and inline callback IDs stable while including any
        // independently identifiable polled keys in the same file.
        if(text.contains("FName") && text.contains("InputKey")){
            auto polls=detail::Reader(text,hash).runtime(true);
            if(plan.actions.size()+polls.actions.size()<=64)
                plan.actions.insert(plan.actions.end(),polls.actions.begin(),polls.actions.end());
        }
    }catch(const detail::Reject&){}
    return plan;
}
}
