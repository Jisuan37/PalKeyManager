#include "language.hpp"
#include <stdexcept>

using namespace language;
static_assert(systemTag(0x0804)=="zh-Hans" && systemTag(0x0404)=="zh-Hans");
static_assert(systemTag(0x0409)=="en" && systemTag(0x0411)=="ja" && systemTag(0)=="en");
void check(bool ok){if(!ok)throw std::runtime_error("language regression");}
int main(int argc,char** argv) {
    check(argc==2);
    ShiftTap tap;
    for(int key : {1024,0,1024,1024+65,1024,0,1024,-1,1024,0,1280,1024,0})check(!tap.update(key));
    check(!tap.update(1024) && !tap.update(1024) && tap.update(0) && !tap.update(0));
    namespace fs=std::filesystem;
    auto dir=fs::path(argv[1])/("language-"+std::to_string(GetCurrentProcessId()));
    check(fs::create_directory(dir));
    check(load(dir)==Choice::device);
    std::ofstream(dir/"culture.txt")<<"en";
    check(load(dir)==Choice::device);
    for(auto choice : {Choice::english,Choice::chinese,Choice::device,Choice::ja,Choice::ko,Choice::es,Choice::pt,Choice::ru,Choice::english})
        check(save(dir,choice) && load(dir)==choice);
    auto path=dir/"language.txt";
    HANDLE lock=CreateFileW(path.c_str(),GENERIC_READ,FILE_SHARE_READ,nullptr,OPEN_EXISTING,0,nullptr);
    check(lock!=INVALID_HANDLE_VALUE && !save(dir,Choice::chinese));
    CloseHandle(lock);
    check(load(dir)==Choice::english && !save(dir,Choice::none));
    std::ofstream(path)<<"zh-Hans!!!";
    check(load(dir)==Choice::device);
    fs::remove(path);
    fs::remove(dir/"culture.txt");
    fs::remove(dir);
}
