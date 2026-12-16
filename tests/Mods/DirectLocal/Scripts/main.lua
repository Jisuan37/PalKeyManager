local primary=Key.F17
local bindings={First=primary, Second=Key.F18}
local another=bindings.Second
local function bind(k, callback)
    RegisterKeyBind(k, callback)
end
local function OpenView() print("[LocalTest] Open\n") end
local function CloseView() print("[LocalTest] Close\n") end
bind(bindings.First, OpenView)
RegisterKeyBind(another, CloseView)
