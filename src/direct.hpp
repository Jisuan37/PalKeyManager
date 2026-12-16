#pragma once
#include <algorithm>
#include <map>
#include <set>
#include <string>
#include <string_view>
#include <vector>

// Strict subset of Lua. Never run a source file to discover its bindings.
// Only literal data, immutable key references and local functions precede the
// final straight-line registration block. Any unsupported statement invalidates the whole plan.
namespace direct {
struct Action {
    std::string id, base, local;
    unsigned line{};
};
struct Plan {
    std::string hash;
    std::vector<Action> actions;
    std::string settingsHash;
};
using Hash=std::string(*)(std::string_view);
namespace detail {
using View=std::string_view;
inline bool alpha(char c) {return (c>='a'&&c<='z')||(c>='A'&&c<='Z')||c=='_';}
inline bool digit(char c) {return c>='0'&&c<='9';}
struct Token {View text; unsigned line;};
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
    void lex() {
        unsigned line=1;
        size_t i=source.starts_with("\xEF\xBB\xBF")?3:0;
        while(i<source.size()) {
            size_t start=i;
            char c=source[i++];
            if(c=='\n'){++line;continue;}
            if(c=='\r'){require(i<source.size() && source[i]=='\n');continue;}
            if(c==' ' || c=='\t')continue;
            if(c=='-' && i<source.size() && source[i]=='-'){
                ++i;
                // Reject long comments rather than guessing at nested delimiters.
                require(i==source.size() || source[i]!='[');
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
                require(source[i]!='[' && source[i]!='=');
            }
            auto word=source.substr(start,i-start);
            require(word!="_ENV" && word!="_G" && word!="RegisterKeyBindAsync" &&
                    word!="dofile" && word!="load" && word!="loadfile" && word!="require" &&
                    word!="debug" && word!="rawset" && word!="setmetatable" && word!="goto");
            require(words.size()<32768);
            words.push_back({word,line});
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
    // The function itself is an opaque value. Track blocks, not parentheses
    // in comments or string literals. No registration may hide in a helper.
    Token functionBody() {
        require(eat("("));
        std::vector<View> ends{"end"};
        Token last{};
        while(!ends.empty()){
            last=pop();
            auto s=last.text;
            require(s!="RegisterKeyBind" && s!="IsKeyBindRegistered");
            if(s=="function"||s=="if"||s=="do")ends.push_back("end");
            if(s=="repeat")ends.push_back("until");
            if(s=="until"||s=="end"){require(ends.back()==s);ends.pop_back();}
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
    Action registration() {
        bool wrapped=!eat("RegisterKeyBind");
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
        for(auto m:{"CONTROL","ALT","SHIFT"})if(mods.contains(m))a.base+=std::string(m)+"+";
        a.base+=key;
        require(a.base.size()<=48);
        if(eat("function")){
            auto start=words[pos-1];
            auto end=functionBody();
            a.line=start.line;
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
public:
    Reader(View text,Hash digest):source(text),hash(digest){}
    // Literal settings parser for reviewed modules. No function calls, variable
    // references, escapes, computed fields or duplicate assignments.
    std::map<std::string,std::vector<std::string>> settings(){
        require(source.size()<=16384 && source.find('\0')==View::npos);
        lex();
        auto literal=[&](){
            auto s=pop().text;
            require((s.front()=='"' || s.front()=='\'') && s.size()>2 && s.size()<=42);
            std::string value(s.substr(1,s.size()-2));
            for(char& c:value){
                require(alpha(c)||digit(c));
                if(c>='a' && c<='z')c-=32;
            }
            return value;
        };
        std::map<std::string,std::vector<std::string>> result;
        require(eat("return") && eat("{"));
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
            else values.push_back(literal());
            if(!eat(",")){require(eat("}"));break;}
        }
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
};
}
inline Plan analyze(std::string_view text,Hash hash){
    try {return detail::Reader(text,hash).run();}
    catch(const detail::Reject&){return {};}
}
}
