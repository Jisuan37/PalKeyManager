#pragma once
#include <windows.h>
#include <filesystem>
#include <fstream>
#include <string_view>
#include <string>

namespace language {
// Require an idle frame, a standalone Shift press and a clean release.
// A chord, focus loss or text entry disarms the gesture until keys are up.
struct ShiftTap {
    bool armed=false,pressed=false;
    bool update(int code) {
        const bool toggle=pressed && code==0;
        if(code!=1024)armed=code==0;
        pressed=armed && code==1024;
        return toggle;
    }
};
enum class Choice { device, chinese, english, ja, ko, es, pt, ru, none };
constexpr std::string_view systemTag(LANGID id) {
    if(PRIMARYLANGID(id)==LANG_JAPANESE)return "ja";
    if(PRIMARYLANGID(id)==LANG_KOREAN)return "ko";
    if(PRIMARYLANGID(id)==LANG_SPANISH)return "es";
    if(PRIMARYLANGID(id)==LANG_PORTUGUESE)return "pt";
    if(PRIMARYLANGID(id)==LANG_RUSSIAN)return "ru";
    return PRIMARYLANGID(id)==LANG_CHINESE ? "zh-Hans" : "en";
}
constexpr Choice parse(std::string_view s) {
    if(s=="device")return Choice::device;
    if(s=="zh-Hans")return Choice::chinese;
    if(s=="en")return Choice::english;
    if(s=="ja")return Choice::ja;
    if(s=="ko")return Choice::ko;
    if(s=="es")return Choice::es;
    if(s=="pt")return Choice::pt;
    if(s=="ru")return Choice::ru;
    return Choice::none;
}
constexpr std::string_view tag(Choice value) {
    if(value==Choice::ja)return "ja";
    if(value==Choice::ko)return "ko";
    if(value==Choice::es)return "es";
    if(value==Choice::pt)return "pt";
    if(value==Choice::ru)return "ru";
    return value==Choice::chinese?"zh-Hans":value==Choice::english?"en":"device";
}
inline Choice load(const std::filesystem::path& dir) {
    // culture.txt was an automatic cache of the game's locale, not a user choice.
    std::ifstream input(dir/"language.txt",std::ios::binary);
    char data[8]{};
    input.read(data,sizeof(data));
    const auto value=parse({data,static_cast<size_t>(input.gcount())});
    return value==Choice::none ? Choice::device : value;
}
inline bool save(const std::filesystem::path& dir,Choice value) {
    if(value==Choice::none)return false;
    const auto path=dir/"language.txt";
    const auto tmp=dir/("language-"+std::to_string(GetCurrentProcessId())+".tmp");
    HANDLE h=CreateFileW(tmp.c_str(),GENERIC_WRITE,0,nullptr,CREATE_NEW,FILE_ATTRIBUTE_NORMAL,nullptr);
    if(h==INVALID_HANDLE_VALUE)return false;
    const auto data=tag(value);
    DWORD n{};
    bool ok=WriteFile(h,data.data(),static_cast<DWORD>(data.size()),&n,nullptr) && n==data.size();
    if(!CloseHandle(h))ok=false;
    if(ok && MoveFileExW(tmp.c_str(),path.c_str(),MOVEFILE_REPLACE_EXISTING|MOVEFILE_WRITE_THROUGH))return true;
    DeleteFileW(tmp.c_str());
    return false;
}
}
