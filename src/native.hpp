#pragma once
#include <future>
#include "ui_version.hpp"

namespace native {
// Each job owns a private pipe pair. No request files, shell, named endpoints
// or persistent process. Only the two child pipe handles may be inherited.
struct Handle {
    HANDLE value{};
    Handle()=default;
    Handle(const Handle&)=delete;
    void close(){if(value && value!=INVALID_HANDLE_VALUE) CloseHandle(value); value=nullptr;}
    ~Handle(){close();}
};
struct Attributes {
    LPPROC_THREAD_ATTRIBUTE_LIST list{};
    ~Attributes(){if(list) DeleteProcThreadAttributeList(list);}
};
inline std::string exchange(const fs::path& root,std::string request) {
    const auto exe=root/"PalKeyManager.exe";
    Handle lock;
    lock.value=CreateFileW(exe.c_str(),GENERIC_READ,FILE_SHARE_READ,nullptr,OPEN_EXISTING,0,nullptr);
    if(lock.value==INVALID_HANDLE_VALUE || sha256(exe)!=PKM_EXE_HASH ||
        sha256(root/"Scripts/main.lua")!=PKM_SCRIPT_HASH || !fs::is_regular_file(root/"enabled.txt") ||
        fs::exists(root/"disabled.txt")) return "!3";
    auto pivot=request.find('\n');
    auto language=request.substr(0,pivot);
    if(language!="en" && language!="zh-Hans") return "!6";
    std::string args="PalKeyManager.exe --native-pipe "+language;
    std::string body;
    if(pivot!=std::string::npos){
        unsigned char bytes[16]{};
        if(BCryptGenRandom(nullptr,bytes,sizeof(bytes),BCRYPT_USE_SYSTEM_PREFERRED_RNG)) return "!6";
        auto nonce=digest(std::string_view(reinterpret_cast<char*>(bytes),sizeof(bytes))).substr(0,16);
        body="PKMA1\t"+nonce+"\t"+request.substr(pivot+1);
        args+=" "+nonce+" "+digest(body);
    }
    SECURITY_ATTRIBUTES sa{sizeof(sa),nullptr,TRUE};
    Handle read,write,childIn,childOut;
    if(!CreatePipe(&childIn.value,&write.value,&sa,65536) ||
       !CreatePipe(&read.value,&childOut.value,&sa,65536) ||
       !SetHandleInformation(read.value,HANDLE_FLAG_INHERIT,0) ||
       !SetHandleInformation(write.value,HANDLE_FLAG_INHERIT,0)) return "!1";
    STARTUPINFOEXW si{};
    si.StartupInfo.cb=sizeof(si);
    si.StartupInfo.dwFlags=STARTF_USESTDHANDLES|STARTF_USESHOWWINDOW;
    si.StartupInfo.wShowWindow=SW_HIDE;
    si.StartupInfo.hStdInput=childIn.value;
    si.StartupInfo.hStdOutput=si.StartupInfo.hStdError=childOut.value;
    SIZE_T n=0;
    InitializeProcThreadAttributeList(nullptr,1,0,&n);
    std::vector<unsigned char> buffer(n);
    Attributes attrs;
    si.lpAttributeList=reinterpret_cast<LPPROC_THREAD_ATTRIBUTE_LIST>(buffer.data());
    if(!InitializeProcThreadAttributeList(si.lpAttributeList,1,0,&n)) return "!1";
    attrs.list=si.lpAttributeList;
    HANDLE list[]={childIn.value,childOut.value};
    if(!UpdateProcThreadAttribute(attrs.list,0,PROC_THREAD_ATTRIBUTE_HANDLE_LIST,list,sizeof(list),nullptr,nullptr)) return "!1";
    PROCESS_INFORMATION pi{};
    std::wstring cmd(args.begin(),args.end());
    if(!CreateProcessW(exe.c_str(),cmd.data(),nullptr,nullptr,TRUE,EXTENDED_STARTUPINFO_PRESENT|CREATE_NO_WINDOW,
                       nullptr,root.c_str(),&si.StartupInfo,&pi)) return "!1";
    CloseHandle(pi.hThread);
    Handle process;
    process.value=pi.hProcess;
    childIn.close();childOut.close();
    DWORD sent=0;
    if(!body.empty() && (!WriteFile(write.value,body.data(),static_cast<DWORD>(body.size()),&sent,nullptr) ||
                          sent!=body.size())) return "!1";
    write.close();
    std::string result;
    auto limit=GetTickCount64()+12000;
    for(;;){
        if(GetTickCount64()>limit) return "!8";
        DWORD count{};
        if(!PeekNamedPipe(read.value,nullptr,0,nullptr,&count,nullptr)) break;
        if(!count){Sleep(10);continue;}
        char chunk[8192];
        if(!ReadFile(read.value,chunk,std::min<DWORD>(sizeof(chunk),count),&count,nullptr) || !count) break;
        result.append(chunk,count);
        if(result.size()>2097152) return "!8";
    }
    DWORD code{};
    if(WaitForSingleObject(process.value,2000)!=WAIT_OBJECT_0 || !GetExitCodeProcess(process.value,&code)) return "!8";
    if(code!=0) return "!"+std::to_string(code);
    if(result.size()<73 || !result.starts_with("PKMN1\t") || result[70]!='\t' ||
        digest(std::string_view(result).substr(71))!=result.substr(6,64)) return "!8";
    return result;
}
inline fs::path directory;
inline std::future<std::string> task;
// Only the UE4SS update thread enumerates live registrations. The game
// thread queues a request and polls without waiting for disk or process I/O.
enum class State { idle, queued, running, failed };
inline std::atomic<State> state{State::idle};
inline std::string pending;
inline int request(const Lua& lua) noexcept {
    try {
        if(state.load()!=State::idle || !lua.is_string()) return 0;
        auto data=lua.get_string();
        if(data.empty() || data.size()>32000) return 0;
        pending.assign(data);
        state=State::queued;
        lua.set_string("ok");return 1;
    }catch(...){return 0;}
}
inline void dispatch(bool complete) noexcept {
    try {
        if(complete){
            task=std::async(std::launch::async,exchange,directory,std::move(pending));
            state=State::running;
            return;
        }
    }catch(...){}
    state=State::failed;
}
inline int poll(const Lua& lua) noexcept {
    try {
        const auto phase=state.load();
        if(phase==State::queued) return 0;
        if(phase==State::running){
            if(task.wait_for(std::chrono::milliseconds(0))!=std::future_status::ready) return 0;
            auto result=task.get();
            state=State::idle;
            lua.set_string(result);return 1;
        }
    }catch(...){}
    state=State::idle;
    lua.set_string("!1");return 1;
}
// Only the capture dialog receives a key code. The list uses a Shift-only
// gesture. Ignore all other foreground processes and non-game windows.
inline int foregroundKeys(bool shiftOnly=false) noexcept {
    DWORD pid{};
    auto window=GetForegroundWindow();
    wchar_t cls[64]{};
    if(!window || !GetWindowThreadProcessId(window,&pid) || pid!=GetCurrentProcessId() ||
       !GetClassNameW(window,cls,64) || std::wstring_view(cls)!=L"UnrealWindow") {
        return -1;
    }
    auto down=[](int k){return (GetAsyncKeyState(k)&0x8000)!=0;};
    if(shiftOnly && !down(VK_SHIFT))return 0;
    int code=0;
    if(down(VK_ESCAPE)) code=VK_ESCAPE;
    else if(down(VK_LWIN)||down(VK_RWIN)) code=-1;
    else {
        for(int i=1;i<=135;++i){
            if(i>=16 && i<=18)continue;
            if(down(i)){code=code==0?i:255;}
        }
        if(down(VK_CONTROL)) code|=256;
        if(down(VK_MENU)) code|=512;
        if(down(VK_SHIFT)) code|=1024;
    }
    return code;
}
inline int sample(const Lua& lua) noexcept {
    lua.set_integer(foregroundKeys());return 1;
}
}
