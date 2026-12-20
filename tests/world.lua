local function log(s) print("[Lab2] "..s.."\n") end
local function valid(o) return o and o:IsValid() end
local function name(o) return o:GetFName():ToString() end
local function inspect(c,pat)
    if not valid(c) then return end
    local id=name(c)
    local fields={}
    c:ForEachProperty(function(p)
        if not pat or name(p):lower():find(pat) then fields[#fields+1]=name(p) end
    end)
    log(id.." fields "..table.concat(fields,","))
    c:ForEachFunction(function(f)
        if pat and not name(f):lower():find(pat) then return end
        local args={}
        f:ForEachProperty(function(p) if #args<8 then args[#args+1]=p:GetFullName():match("^%S+").." "..name(p) end end)
        log(id.."."..name(f).."("..table.concat(args,",")..")")
    end)
end
local here=debug.getinfo(1,"S").source:sub(2):gsub("\\","/"):match("^(.*)/game/Mods/NativeMods/UE4SS/Mods/PKMInspector/Scripts/main.lua$")
if not here or not here:match("/work/lab$") then log("lab path guard") return end
local cmd=here.."/test.txt"
local function state()
    local game=FindFirstOf("GameInstance")
    assert(valid(game) and name(game:GetClass())=="BP_PalGameInstance_C","wrong instance")
    local controller=FindFirstOf("PlayerController")
    local world=controller and controller:GetWorld()
    local map=valid(world) and world:GetFullName() or "none"
    local sel=game:GetSelectedWorldSaveDirectoryName():ToString()
    log("map "..map.." selectedEmpty="..tostring(sel=="").." new="..tostring(game:IsNewGame()))
    return game,map,sel
end
local function guard()
    local sys=StaticFindObject("/Script/Engine.Default__KismetSystemLibrary")
    local args=sys:GetCommandLine():ToString():gsub("\\","/")
    assert(args:find("-UserDir="..here.."/profile ",1,true) and args:find("-NoSteam",1,true),"profile guard")
    local f=assert(io.open(here.."/game/pkm-lab-only","rb"));f:close()
end
local function widgets()
    local list=FindAllOf("UserWidget") or {}
    local found={}
    for _,w in ipairs(list) do
        local c=w:GetClass()
        local id=name(c)
        if not found[id] then
            found[id]=true
            if id=="WBP_CharaCre_C" or id=="WBP_Title_WorldSelect_C" or id=="WBP_Title_WorldSettings_C" or id=="WBP_TItle_C" then
                log("object "..id.." visible="..tostring(w:IsVisible()).." inView="..tostring(w:IsInViewport()))
                inspect(c)
            elseif w:IsInViewport() then log("view "..id) end
        end
    end
end
local draws=0
local function measure()
    local pre,post=RegisterHook("/Script/Engine.HUD:DrawText",function() end,function(ctx,text)
        local ok,match=pcall(function() return text:get():ToString()=="NEARBY PALS" end)
        if ok and match then draws=draws+1 end
    end)
    log("draw probe ready")
    local f=assert(io.open(here.."/game/hud.ready","wb"))
    f:write("lab");f:close()
    for i=1,14 do
        ExecuteWithDelay(i*1000,function() ExecuteInGameThread(function()
            log("frameWindow "..i.." titleDraws="..draws)
            draws=0
            if i==14 then UnregisterHook("/Script/Engine.HUD:DrawText",pre,post) end
        end) end)
    end
end
local function act(op)
    guard()
    local game,map,sel=state()
    if op=="finish" then
        assert(map:find("/MainWorld",1,true) and game:IsNewGame() and game:GetSelectedWorldName():ToString()=="PKM_LAB_HUD01")
        local menu
        for _,w in ipairs(FindAllOf("UserWidget") or {}) do
            if name(w:GetClass())=="WBP_CharaCre_C" and w:IsVisible() then
                assert(not menu,"duplicate menu")
                menu=w
            end
        end
        assert(valid(menu) and menu:IsVisible(),"no menu")
        local b=menu.WBP_CharaCre_MenuButton_Finish
        assert(valid(b) and b:IsVisible(),"no finish")
        log("finish "..name(b:GetClass()))
        local function dialog()
            local win
            for _,w in ipairs(FindAllOf("UserWidget") or {}) do
                if name(w:GetClass())=="WBP_PalDialog_C" and w:IsVisible() then
                    assert(not win,"ambiguous dialog")
                    win=w
                end
            end
            return win
        end
        assert(not dialog(),"existing dialog")
        menu:BndEvt__WBP_CharaCre_WBP_CharaCre_MenuButton_Finish_K2Node_ComponentBoundEvent_1_OnClicked__DelegateSignature(b)
        ExecuteWithDelay(2200,function() ExecuteInGameThread(function()
            guard()
            local win=dialog()
            if valid(win) and valid(menu) and menu:IsVisible() and game:GetSelectedWorldName():ToString()=="PKM_LAB_HUD01" then
                log("confirm creation")
                win:OnShortcutConfirm()
            end
        end) end)
    elseif op=="resume" then
        assert(map:find("/Title/PL_Title",1,true) and sel=="" and not game:IsNewGame(),"need title")
        local f=assert(io.open(here.."/resume.txt","rb"))
        local id=f:read("*a"); f:close()
        assert(#id==32 and id:match("^[A-F0-9]+$"),"invalid isolated world")
        assert(game:SelectWorldSaveDirectoryName(id),"select failed")
        assert(game:GetSelectedWorldSaveDirectoryName():ToString()==id and game:GetSelectedWorldName():ToString()=="PKM_LAB_HUD01","wrong test world")
        game:StartGame(true,false,false)
        log("resume requested")
    elseif op=="player" then
        local pc=FindFirstOf("PlayerController")
        local pawn=pc:K2_GetPawn()
        log("pawn "..(valid(pawn) and name(pawn:GetClass()) or "none"))
    elseif op=="views" then
        local seen={}
        for _,w in ipairs(FindAllOf("UserWidget") or {}) do
            local c=w:GetClass()
            local id=name(c)
            if not seen[id] and w:IsVisible() then
                seen[id]=true
                log("visible "..id)
                if id:lower():find("dialog") or id:find("Confirm") or id:find("Popup") or id:find("Check") or id:find("YesNo") or id:find("CommonWindow") then inspect(c) end
            end
        end
    elseif op=="box" then
        assert(map:find("/MainWorld",1,true) and valid(FindFirstOf("BP_PalHUD_InGame_C")),"need HUD")
        assert(game:GetSelectedWorldName():ToString()=="PKM_LAB_HUD01","wrong test world")
        for _,w in ipairs(FindAllOf("UserWidget") or {}) do
            if w:IsVisible() then
                local id=name(w:GetClass())
                assert(id~="WBP_CharacterMake_C" and id~="WBP_PalCutsceneOverlay_C","still loading")
            end
        end
        -- Count local system notifications only. Never access message data.
        local path="/Script/Pal.PalUtility:SendSystemToPlayerChat"
        assert(valid(StaticFindObject(path)),"no notification observer")
        local total=0
        local pre,post=RegisterHook(path,function() end,function()
            total=total+1
            log("local notice "..total)
        end)
        ExecuteWithDelay(11000,function() ExecuteInGameThread(function()
            UnregisterHook(path,pre,post)
            log("notice total "..total)
        end) end)
        local f=assert(io.open(here.."/game/box.ready","wb"))
        f:write("lab"); f:close()
        log("box probe ready")
    elseif op=="measure" then
        assert(map:find("/MainWorld",1,true) and valid(FindFirstOf("BP_PalHUD_InGame_C")),"need HUD")
        measure()
    elseif op=="leave" then
        assert(map:find("/MainWorld",1,true),"need world")
        game:GoToDefaultMap()
    elseif op=="query" then
        inspect(game:GetClass(),"startgame")
        inspect(game:GetClass():GetSuperStruct(),"world")
        widgets()
    elseif op=="state" then
        local hud=FindFirstOf("BP_PalHUD_InGame_C")
        log("hud="..tostring(valid(hud)))
        widgets()
    elseif op=="new" then
        assert(map:find("/Title/PL_Title",1,true) and sel=="" and not game:IsNewGame(),"not empty title")
        game:SetNewWorldName("PKM_LAB_HUD01")
        assert(game:GetSelectedWorldName():ToString()=="PKM_LAB_HUD01","world name")
        game:SetIsNewGame()
        assert(game:IsNewGame(),"new flag")
        game:StartGame(true,false,false)
        log("local launch requested")
    end
end
-- Lifecycle lab. A resume id is written only for a world created in this profile.
local marker=io.open(here.."/resume.txt","rb")
local resume=marker~=nil
if marker then marker:close() end
ExecuteWithDelay(15500,function() ExecuteInGameThread(function()
    local ok,err=pcall(act,resume and "resume" or "new")
    if not ok then log("auto "..tostring(err)) end
end) end)
ExecuteWithDelay(36500,function() ExecuteInGameThread(function()
    local ok,err=pcall(act,resume and "player" or "finish")
    if not ok then log("auto "..tostring(err)) end
end) end)
local last
LoopAsync(600,function()
    local f=io.open(cmd,"rb")
    if not f then return false end
    local value=f:read("*a"); f:close()
    if #value>0 and value~=last then
        last=value
        ExecuteInGameThread(function()
            local ok,err=pcall(act,value:match("^%a+"))
            if not ok then log("error "..tostring(err)) end
            log("done "..value)
        end)
    end
    return false
end)
