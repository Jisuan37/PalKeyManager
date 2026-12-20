local function Flash()
    print("[DirectTest] Other\n")
end
RegisterKeyBind(Key.F13,Flash)
-- Same physical key as AutoPick2's default ALT+L control, from another source:
-- proves PKM rebinding/disable/restore does not swallow the shared key or
-- collapse modifier independence.
RegisterKeyBind(Key.L,{ModifierKey.ALT},function() print("[DirectTest] SharedAltL\n") end)
RegisterKeyBind(Key.L,{ModifierKey.SHIFT},function() print("[DirectTest] SharedShiftL\n") end)
RegisterKeyBind(Key.L,function() print("[DirectTest] SharedPlainL\n") end)
