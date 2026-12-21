#pragma once
#include <windows.h>
#include <bcrypt.h>
#include <array>
#include <climits>
#include <cwchar>
#include <string.h>
#include <filesystem>
#include <fstream>
#include <stdexcept>
#include <string>
#include <string_view>
namespace fs = std::filesystem;
namespace {
// The catalog reads UTF-8 and hashes the exact TSV bytes. A wide file stream
// can fail on a single non-ASCII mod name in the default C locale.
std::string utf8(std::wstring_view text) {
    if(text.empty())return {};
    if(text.size()>INT_MAX/3)throw std::length_error("text too long");
    std::string bytes(text.size()*3,'\0');
    int n=WideCharToMultiByte(CP_UTF8,WC_ERR_INVALID_CHARS,text.data(),static_cast<int>(text.size()),
                              bytes.data(),static_cast<int>(bytes.size()),nullptr,nullptr);
    if(!n)throw std::runtime_error("invalid UTF-16");
    bytes.resize(n);
    return bytes;
}
fs::path module_path(HMODULE handle) {
    std::wstring buf(32768, 0);
    DWORD n=GetModuleFileNameW(handle,buf.data(),static_cast<DWORD>(buf.size()));
    if (!n || n>=buf.size()) throw std::runtime_error("missing module");
    buf.resize(n);
    return fs::path(buf);
}
bool isReparsePoint(const fs::path& path) {
    DWORD attrs=GetFileAttributesW(path.c_str());
    return attrs!=INVALID_FILE_ATTRIBUTES && (attrs & FILE_ATTRIBUTE_REPARSE_POINT)!=0;
}
bool safeTreePath(const fs::path& anchor,const fs::path& target) {
    std::error_code ec;
    if(anchor.empty() || target.empty()) return false;
    auto a=fs::absolute(anchor,ec).lexically_normal();
    if(ec || a.empty()) return false;
    auto t=fs::absolute(target,ec).lexically_normal();
    if(ec || t.empty()) return false;
    DWORD anchorAttrs=GetFileAttributesW(a.c_str());
    if(anchorAttrs==INVALID_FILE_ATTRIBUTES || (anchorAttrs & FILE_ATTRIBUTE_REPARSE_POINT)) return false;
    auto ai=a.begin(), ti=t.begin();
    for(; ai!=a.end(); ++ai, ++ti) {
        if(ti==t.end()) return false;
        if(_wcsicmp(ai->c_str(),ti->c_str())!=0) return false;
    }
    if(ti==t.end()) return true;
    auto current=a;
    for(; ti!=t.end(); ++ti) {
        if(ti->empty() || *ti==L".") continue;
        if(*ti==L"..") return false;
        current/=*ti;
        DWORD attrs=GetFileAttributesW(current.c_str());
        if(attrs==INVALID_FILE_ATTRIBUTES) {
            auto error=GetLastError();
            return error==ERROR_FILE_NOT_FOUND || error==ERROR_PATH_NOT_FOUND;
        }
        if(attrs & FILE_ATTRIBUTE_REPARSE_POINT) return false;
    }
    return true;
}
std::string sha256(const fs::path& path) {
    std::ifstream file(path,std::ios::binary);
    BCRYPT_HASH_HANDLE h{};
    if (!file || BCryptCreateHash(BCRYPT_SHA256_ALG_HANDLE,&h,nullptr,0,nullptr,0,0)) return {};
    std::array<unsigned char,65536> buf;
    std::array<unsigned char,32> digest;
    bool success=true;
    while (file) {
        file.read(reinterpret_cast<char*>(buf.data()),buf.size());
        if (file.gcount() && BCryptHashData(h,buf.data(),static_cast<ULONG>(file.gcount()),0)) {success=false; break;}
    }
    success=success && file.eof() && !file.bad() && !BCryptFinishHash(h,digest.data(),32,0);
    BCryptDestroyHash(h);
    if (!success) return {};
    std::string out;
    for (auto c:digest) {
        constexpr char hex[]="0123456789ABCDEF";
        out+=hex[c>>4]; out+=hex[c&15];
    }
    return out;
}
}
