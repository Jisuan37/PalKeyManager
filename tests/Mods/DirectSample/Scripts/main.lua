-- This probe has no adapter, metadata or dependency on the manager.
local flashes=0
local pins=0
local function Flash()
    flashes=flashes+1
    print("[DirectTest] Flash="..flashes.."\n")
end
local Pin=function()
    pins=pins+1
    print("[DirectTest] Pin="..pins.."\n")
end
RegisterKeyBind(Key.F13, Flash)
RegisterKeyBind(Key.F13, Pin)
RegisterKeyBind(Key.F13,{ModifierKey.SHIFT},function()
    print("[DirectTest] Modified\n")
end)
RegisterKeyBind(Key.F15,function() print("[DirectTest] Anonymous\n") end)
