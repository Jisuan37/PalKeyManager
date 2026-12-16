# The test executable uses the input implementation and Lua VM from the pinned SDK.
include(key_subset.cmake)
include(lua.cmake)
add_executable(direct_test direct.cpp)
target_include_directories(direct_test PRIVATE "${gen}" "../src")
target_link_libraries(direct_test PRIVATE LuaRaw bcrypt)
target_compile_definitions(direct_test PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN)
set_property(SOURCE direct.cpp APPEND PROPERTY OBJECT_DEPENDS
    "${gen}/embedded.hpp;${PROJECT_SOURCE_DIR}/src/adapter.hpp;${PROJECT_SOURCE_DIR}/src/hash.hpp;${PROJECT_SOURCE_DIR}/src/direct.hpp")
add_test(NAME direct_plans COMMAND direct_test "${CMAKE_CURRENT_SOURCE_DIR}/Mods")
find_program(POWERSHELL NAMES pwsh powershell REQUIRED)
add_test(NAME settings COMMAND "${POWERSHELL}" -NoProfile -File "${CMAKE_CURRENT_SOURCE_DIR}/settings.ps1" -Root "${PROJECT_SOURCE_DIR}" -TestDir "${gen}")
