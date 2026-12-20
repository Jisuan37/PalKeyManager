#pragma once
#include "Base.hpp"
// Only member declarations used across the DLL boundary, all resolved by decorated name.
// No instances of these opaque host classes are created, copied or indexed.
namespace RC {
class Mod {
public:
    RC_UE4SS_API StringViewType get_name() const;
};
class UE4SSProgram {
public:
    RC_UE4SS_API static UE4SSProgram& get_program();
    RC_UE4SS_API void get_all_input_events(std::function<void(Input::KeySet&)>);
    RC_UE4SS_API void register_keydown_event(Input::Key,const Input::EventCallbackCallable&,uint8_t,void*);
};
namespace LuaMadeSimple {
class Lua {
public:
    RC_UE4SS_API void execute_string(std::string_view) const;
    RC_UE4SS_API bool is_string(int32_t=1) const;
    RC_UE4SS_API std::string_view get_string(int32_t=1) const;
    RC_UE4SS_API void set_string(std::string_view) const;
    RC_UE4SS_API void set_integer(int64_t) const;
    using LuaFunction = int (*)(const Lua&);
    RC_UE4SS_API void register_function(const std::string&, const LuaFunction&) const;
};
}
}
static_assert(sizeof(RC::CppUserModBase) == 192);
static_assert(sizeof(RC::Input::KeyData) == 96);
static_assert(_ITERATOR_DEBUG_LEVEL == 0);
