local function log(s) print("[Lab2] "..s.."\n") end
local function valid(o) return o and o:IsValid() end
local function name(o) return o:GetFName():ToString() end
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
local function options()
    local _,map=state()
    assert(map:find("/Title/PL_Title",1,true),"wrong map")
    local menu
    for _,w in ipairs(FindAllOf("WBP_TitleMenu_C") or {}) do
        if valid(w:GetOwningPlayer()) and w:IsVisible() then
            assert(not menu,"multiple title menus")
            menu=w
        end
    end
    assert(valid(menu),"no menu")
    menu:BndEvt__WBP_TitleMenu_WBP_Title_MenuButton_Option_K2Node_ComponentBoundEvent_1_OnClicked__DelegateSignature()
    log("options request")
end
local function findEntry()
    local pages=FindAllOf("WBP_OptionSettings_C") or {}
    log("options count "..#pages)
    for _,page in ipairs(pages) do
        local anchor=page.WBP_OptionSettings_MenuButton_Graphic
        local list=valid(anchor) and anchor:GetParent()
        if valid(list) then
            log("list "..name(list:GetClass()).." children="..list:GetChildrenCount().." visible="..tostring(page:IsVisible()))
            for i=0,list:GetChildrenCount()-1 do
                local b=list:GetChildAt(i)
                if valid(b) and name(b:GetClass())=="WBP_OptionSettings_MenuButton_C" then
                    local title=b.BP_PalTextBlock_Name:GetText():ToString()
                    if title:find("Key Manager",1,true) or title:find("按键管理",1,true) then
                        log("ours "..title.." visible="..tostring(b:IsVisible()).." slot="..i)
                        return b
                    end
                end
            end
        end
    end
end
local function later(ms,fn)
    ExecuteWithDelay(ms,function() ExecuteInGameThread(function()
        local ok,err=pcall(function() guard();fn() end)
        if not ok then log("error "..tostring(err)) end
    end) end)
end
later(14500,options)
later(17500,findEntry)
later(19000,function()
    local b=assert(findEntry())
    local function walk(w,what)
        local chain={}
        for i=1,15 do
            if not valid(w) then break end
            local g=w:GetCachedGeometry()
            local size=StaticFindObject("/Script/UMG.Default__SlateBlueprintLibrary"):GetLocalSize(g)
            chain[#chain+1]=name(w)..":"..name(w:GetClass()).."("..math.floor(size.X).."x"..math.floor(size.Y)..")"
            w=w:GetParent()
        end
        log(what.." "..table.concat(chain," > "))
    end
    local page=FindFirstOf("WBP_OptionSettings_C")
    for _,w in ipairs(FindAllOf("WBP_OptionSettings_C") or {}) do if w:IsVisible() then page=w end end
    local fields={}
    page:GetClass():ForEachProperty(function(a) fields[#fields+1]=name(a) end)
    log("opts "..table.concat(fields,","))
    walk(b,"menu");walk(b.BP_PalTextBlock_Name,"label")
    local keys=FindFirstOf("WBP_Key_Settings_C")
    walk(keys,"keys")
    walk(page,"page")
end)
