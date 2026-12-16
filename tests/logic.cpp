#include <lua.hpp>
#include <string>
#include <fstream>
#include <iostream>
#include "embedded.hpp"
int record(lua_State* L){
    const auto n=lua_gettop(L);
    if (n==2 || n==3) {
        lua_createtable(L,n,0);
        for(int i=1;i<=n;++i) {lua_pushvalue(L,i);lua_rawseti(L,-2,i);}
        lua_setglobal(L,"seen");
        lua_pushinteger(L,71);
        return 1;
    }
    return luaL_error(L,"arity");
}
int main(int argc,char** argv) {
    if(argc!=2) return 1;
    auto L=luaL_newstate();
    luaL_openlibs(L);
    lua_pushinteger(L,1);lua_pushinteger(L,2);lua_pushcclosure(L,record,2);
    lua_setglobal(L,"RegisterKeyBind");
    lua_pushstring(L,embedded);lua_setglobal(L,"code");
    int result=luaL_dofile(L,argv[1]);
    if(result) std::cerr<<lua_tostring(L,-1)<<'\n';
    lua_close(L);
    return result;
}
