#pragma once
#include <windows.h>
#include <bcrypt.h>
#include <array>
#include <filesystem>
#include <fstream>
#include <string>
namespace fs = std::filesystem;
namespace {
fs::path module_path(HMODULE handle) {
    std::wstring buf(32768, 0);
    DWORD n=GetModuleFileNameW(handle,buf.data(),static_cast<DWORD>(buf.size()));
    if (!n || n>=buf.size()) throw std::runtime_error("missing module");
    buf.resize(n);
    return fs::path(buf);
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
