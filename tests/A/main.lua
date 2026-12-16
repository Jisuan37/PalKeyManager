local function count(action)
    local n=0
    return function() n=n+1 print("[PKM-Test] "..action.."="..n.."\n") end
end
local function add(key,action)
    RegisterKeyBind(key,count(action))
end
add(Key.F13,"A")
add(Key.F15,"Other")
RegisterKeyBind(Key.F13,{ModifierKey.SHIFT},count("Shift"))
add(Key.F17,"Same1")
add(Key.F17,"Same2")
ExecuteWithDelay(700,function()
    RegisterKeyBind(Key.F16,count("Late"))
    print("[PKM-Test] late ready\n")
end)
