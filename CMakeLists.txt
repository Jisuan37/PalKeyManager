cmake_minimum_required(VERSION 3.25)
project(PalKeyManager VERSION 0.5.2 LANGUAGES CXX C)
if(NOT MSVC OR NOT CMAKE_SIZEOF_VOID_P EQUAL 8 OR NOT CMAKE_BUILD_TYPE STREQUAL "Release")
  message(FATAL_ERROR "Use x64 MSVC Release")
endif()
set(CMAKE_CXX_STANDARD 23)
set(CMAKE_MSVC_RUNTIME_LIBRARY "MultiThreadedDLL")
file(TO_CMAKE_PATH "${SDK}" SDK)
set(deps "${SDK}/deps/first")
set(api "${SDK}/UE4SS/include")
set(gen "${CMAKE_CURRENT_BINARY_DIR}")
# Use the actual base and input layouts. No GUI types are instantiated by this mod.
file(READ "${api}/Mod/CppUserModBase.hpp" base)
string(REPLACE "#include <GUI/GUITab.hpp>" "namespace RC::GUI { class GUITab { public: using RenderFunctionType=void(*)(CppUserModBase*); }; }" base "${base}")
file(WRITE "${gen}/Base.hpp" "namespace RC {class CppUserModBase;}\n${base}")
add_library(main SHARED src/mod.cpp)
target_compile_options(main PRIVATE /utf-8 /W4 /wd4100 /permissive- /EHsc)
target_include_directories(main PRIVATE "${gen}" "${api}" "${deps}/File/include" "${deps}/Input/include" "${deps}/String/include")
target_compile_definitions(main PRIVATE HAS_INPUT NOMINMAX WIN32_LEAN_AND_MEAN)
target_link_libraries(main PRIVATE "${gen}/UE4SS.lib" bcrypt delayimp)
target_link_options(main PRIVATE /DELAYLOAD:UE4SS.dll /Brepro)
enable_testing()
add_subdirectory(tests)
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS src/register.lua src/keymap.lua)
file(READ src/register.lua REGISTER_SCRIPT)
file(READ src/keymap.lua KEYMAP_SCRIPT)
configure_file(src/embedded.in embedded.hpp @ONLY)
# Some localized MSVC /showIncludes formats are not parsed by Ninja.
set_property(SOURCE src/mod.cpp APPEND PROPERTY OBJECT_DEPENDS
  "${CMAKE_CURRENT_SOURCE_DIR}/src/registry.hpp"
  "${CMAKE_CURRENT_SOURCE_DIR}/src/chords.hpp"
  "${CMAKE_CURRENT_SOURCE_DIR}/src/language.hpp"
  "${gen}/ui_version.hpp;${gen}/embedded.hpp;${gen}/Base.hpp;${CMAKE_CURRENT_SOURCE_DIR}/src/native.hpp;${CMAKE_CURRENT_SOURCE_DIR}/src/sdk.hpp;${CMAKE_CURRENT_SOURCE_DIR}/src/adapter.hpp;${CMAKE_CURRENT_SOURCE_DIR}/src/direct.hpp;${CMAKE_CURRENT_SOURCE_DIR}/src/hash.hpp")
