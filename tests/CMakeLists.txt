# The test executable uses the input implementation and Lua VM from the pinned SDK.
include(key_subset.cmake)
include(lua.cmake)
# Parse the production entry and guarded engine fixture with the same Lua VM
# before packaging. Neither may try to access a game outside its own context.
add_test(NAME native_entry_guard COMMAND logic "${PROJECT_SOURCE_DIR}/package/Scripts/main.lua")
add_test(NAME native_fixture_guard COMMAND logic "${CMAKE_CURRENT_SOURCE_DIR}/native-page.lua")
add_executable(language_test language.cpp)
target_include_directories(language_test PRIVATE "../src")
target_compile_definitions(language_test PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN)
set_property(SOURCE language.cpp APPEND PROPERTY OBJECT_DEPENDS "${PROJECT_SOURCE_DIR}/src/language.hpp")
add_test(NAME language_preferences COMMAND language_test "${gen}")
add_executable(direct_test direct.cpp)
target_include_directories(direct_test PRIVATE "${gen}" "../src")
target_link_libraries(direct_test PRIVATE LuaRaw bcrypt)
target_compile_definitions(direct_test PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN)
set_property(SOURCE direct.cpp APPEND PROPERTY OBJECT_DEPENDS
    "${gen}/embedded.hpp;${PROJECT_SOURCE_DIR}/src/adapter.hpp;${PROJECT_SOURCE_DIR}/src/hash.hpp;${PROJECT_SOURCE_DIR}/src/direct.hpp")
add_test(NAME direct_plans COMMAND direct_test "${CMAKE_CURRENT_SOURCE_DIR}/Mods")
find_program(POWERSHELL NAMES pwsh powershell REQUIRED)
add_test(NAME settings COMMAND "${POWERSHELL}" -NoProfile -File "${CMAKE_CURRENT_SOURCE_DIR}/settings.ps1" -Root "${PROJECT_SOURCE_DIR}" -TestDir "${gen}")
