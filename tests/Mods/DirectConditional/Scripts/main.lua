local function NeverTakeOver()
    print("[DirectTest] Conditional\n")
end
if Key.F17 then
    RegisterKeyBind(Key.F17,NeverTakeOver)
end
ExecuteWithDelay(650,function()
    RegisterKeyBind(Key.F16,function() print("[DirectTest] Late\n") end)
end)
