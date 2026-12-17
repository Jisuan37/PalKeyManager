-- Project-owned PKMInspector fixture only. Select one case in the lab copy.
-- Never ship the fixture or place it in the live game.
local scenario="disabled"
if scenario=="disabled" then return end
local function log(s) print("[Lab2] "..s.."\n") end
local function valid(o) return o and o:IsValid() end
local function name(o) return o:GetFName():ToString() end
local here=debug.getinfo(1,"S").source:sub(2):gsub("\\","/"):match("^(.*)/game/Mods/NativeMods/UE4SS/Mods/PKMInspector/Scripts/main.lua$")
if not here or not here:match("/work/lab$") then log("lab path guard") return end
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
    local function marker(path,expected)
        local f=assert(io.open(here.."/game/"..path,"rb"))
        local s=f:read("a");f:close()
        assert(s:match("^%s*(%S+)%s*$")==expected,"marker "..path)
    end
    marker("pkm-lab-only","isolated")
    marker("Pal/Binaries/Win64/steam_appid.txt","1623730")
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
                        assert(i==5 and list:GetChildrenCount()==6,"entry position")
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
later(11000,options)
local opt,keys,outer,inner,entry
local function shot()
    local sys=StaticFindObject("/Script/Engine.Default__KismetSystemLibrary")
    sys:ExecuteConsoleCommand(opt,FString("Shot showui"),opt:GetOwningPlayer())
end

later(13100,function()
    entry=assert(findEntry())
    opt=FindFirstOf("WBP_OptionSettings_C")
    keys=opt.KeySettings
    outer=opt.WBP_PalCommonScrollList.ScrollBox_0
    inner=keys.VerticalBox_KM:GetParent()
    entry.WBP_PalInvisibleButton:BP_OnClicked()
    log("manager entered")
end)
local function cls(w) return name(w:GetClass()) end
local function same(a,b) return valid(a) and valid(b) and a:GetAddress()==b:GetAddress() end
local function visit(w,fn)
    if not valid(w) or not w:IsVisible() then return end
    local id=cls(w)
    if id=="VerticalBox" or id=="HorizontalBox" or id=="SizeBox" or id=="ScaleBox" or id=="Overlay" then
        for i=0,w:GetChildrenCount()-1 do visit(w:GetChildAt(i),fn) end
    elseif id=="WBP_OptionSettings_ListContent_C" then
        fn(w,w.BP_PalTextBlock_Name:GetText():ToString())
    elseif id=="WBP_CommonButton_C" then fn(w,w.Text_Main:GetText():ToString())
    elseif id=="WBP_CommonPopupWindow_C" then visit(w.WBP_CommonButton_L,fn);visit(w.WBP_CommonButton_R,fn)
    elseif id=="PalEditableTextBox" or id=="EditableTextBox" or id=="EditableText" or id=="BP_PalTextBlock_C" then fn(w,w:GetText():ToString()) end
end
local function root()
    assert(inner:GetChildrenCount()==3,"manager not mounted")
    return inner:GetChildAt(2)
end
local function popup()
    local canvas=opt.WidgetTree.RootWidget
    for i=0,canvas:GetChildrenCount()-1 do
        local w=canvas:GetChildAt(i)
        if cls(w)=="WBP_CommonPopupWindow_C" and w:IsVisible() then return w end
    end
end
local function item(text,partial)
    local w
    visit(popup() or root(),function(c,s)
        if text==s or (partial and s:find(text,1,true)) then w=w or c end
    end)
    assert(valid(w),"missing "..text)
    return w
end
-- Read the displayed secondary key well. The detail page no longer
-- repeats either key in a separate text block below the row.
local function rightCaption(row)
    local key=row.WBP_OptionSettings_ListContentButton:GetParent():GetChildAt(2)
    local panel=key.Image_Key:GetParent()
    assert(not key.Image_Key:IsVisible(),"expected a text key")
    local t=panel:GetChildAt(panel:GetChildrenCount()-1):GetChildAt(0)
    assert(t:IsVisible(),"hidden key caption")
    return t:GetText():ToString()
end
local function click(text,partial)
    local r=item(text,partial)
    local hit=cls(r)=="WBP_CommonButton_C" and r.WBP_PalInvisibleButton or r.Button
    assert(r:IsVisible() and hit:IsVisible() and hit:GetIsEnabled(),"inactive "..text)
    hit:BP_OnClicked()
    return r
end
local function box(text)
    local field
    visit(root(),function(w) if cls(w):find("EditableText") then field=w end end)
    assert(valid(field),"field")
    if text then field:SetText(FText(text)) end
    return field:GetText():ToString()
end
local layout=StaticFindObject("/Script/UMG.Default__WidgetLayoutLibrary")
local function resize(x,y)
    local settings=StaticFindObject("/Script/Engine.Default__GameUserSettings"):GetGameUserSettings()
    settings:SetFullscreenMode(2)
    settings:SetScreenResolution({X=x,Y=y})
    settings:ApplyResolutionSettings(false)
end
local function selector()
    local lr
    visit(root(),function(w,s)
        if s=="界面语言" or s=="Interface language" then lr=w.WBP_OptionSettings_ListContentLR end
    end)
    assert(valid(lr) and lr:IsVisible() and cls(lr)=="WBP_OptionSettings_ListContentLR_C","selector")
    return lr
end
local function language(tag)
    selector():SelectByIndex(assert(({device=0,["zh-Hans"]=1,en=2})[tag]))
end
local function originalPage()
    opt.WBP_OptionSettings_MenuButton_Key.WBP_PalInvisibleButton:BP_OnClicked()
    assert(inner:GetChildrenCount()==2,"return to original")
end
local function disabled(text)
    local b=item(text)
    assert(not b.Text_Main:GetIsEnabled() and not b.WBP_PalInvisibleButton:IsVisible(),"active "..text)
    return b
end
local function view(tag)
    local v=layout:GetViewportSize(opt)
    local num,conflict,icons,focus=0,0,0,"none"
    visit(root(),function(w,s)
        local n=cls(w)
        if n=="WBP_OptionSettings_ListContent_C" then
            local key=w.WBP_OptionSettings_ListContentButton
            if key:IsVisible() and w.Button:IsVisible() then
                num=num+1
                local other=key:GetParent():GetChildAt(2)
                if other.CanvasPanel_Warning:IsVisible() then conflict=conflict+1 end
                if key.Image_Key:IsVisible() then icons=icons+1 end
            end
            if w.Button:HasUserFocus(opt:GetOwningPlayer()) then focus=s end
        elseif n=="WBP_CommonButton_C" and w.WBP_PalInvisibleButton:HasUserFocus(opt:GetOwningPlayer()) then focus=s end
    end)
    log("view "..tag.." "..v.X.."x"..v.Y.." scale="..layout:GetViewportScale(opt).." rows="..num.." icons="..icons.." conflicts="..conflict.." focus="..focus.." scroll="..outer:GetScrollOffset().."/"..outer:GetScrollOffsetOfEnd())
    shot()
end

if scenario=="preferences" or scenario=="restart" then
    local lib=StaticFindObject("/Script/Engine.Default__KismetInternationalizationLibrary")
    local initial=lib:GetCurrentLanguage():ToString()
    local function checkMode(index,caption,hint)
        local lr=selector()
        assert(lr.Current==index and lr.BP_PalRichTextBlock_C_27:GetText():ToString()==caption,"selected language")
        assert(lib:GetCurrentLanguage():ToString()==initial,"game language changed")
        local canvas=opt.CanvasPanel_Settings
        local guide=canvas:GetChildAt(canvas:GetChildrenCount()-1)
        assert(guide:IsVisible() and cls(guide)=="HorizontalBox" and guide:GetChildrenCount()==3,"footer")
        assert(guide:GetChildAt(2):GetText():ToString()==hint and valid(guide:GetChildAt(1):GetChildAt(0).Brush.ResourceObject),"Shift hint")
        local original=opt.WBP_PalKeyGuideIcon_Default:GetParent()
        assert(math.abs(guide.Slot:GetOffsets().Right-original.Slot:GetOffsets().Right-original:GetDesiredSize().X)<2,"footer layout")
        log("mode "..caption.." hint "..hint.." game "..initial)
    end
    if scenario=="preferences" then
        local baseline
        later(15700,function()
            checkMode(0,"设备语言","English")
            item("玩家操作")
            disabled("撤销更改").WBP_PalInvisibleButton:BP_OnClicked()
            baseline=item("Toggle nearby panel")
            shot()
            selector():MoveRight()
        end)
        later(16900,function()
            checkMode(1,"简体中文","English")
            click("Toggle nearby panel");click("列表选键");click("F14")
            box("暂存测试");click("暂存")
            item("* 暂存测试");item("应用 (1)")
            click("Cycle sort");box("第二项");click("暂存")
            item("应用 (2)")
            shot()
            outer:SetScrollOffset(630)
        end)
        later(17700,function()
            assert(math.abs(outer:GetScrollOffset()-630)<1,"pre-undo scroll")
            click("撤销更改")
        end)
        later(18400,function()
            disabled("撤销更改");disabled("应用 (0)")
            assert(same(item("Toggle nearby panel"),baseline) and math.abs(outer:GetScrollOffset()-630)<1,"undo scroll/identity")
            item("Cycle sort")
            log("undo retained row and scroll "..outer:GetScrollOffset())
            outer:ScrollToStart()
            box("Toggle nearby");click("搜索")
            click("Toggle nearby panel");box("搜索中");click("暂存");click("撤销更改")
            assert(box()=="Toggle nearby" and same(item("Toggle nearby panel"),baseline),"undo filter")
            click("清空")
            selector():MoveRight()
        end)
        later(20200,function()
            checkMode(2,"English","简体中文")
            item("Player actions");disabled("Undo changes");shot()
            log("undo and language OK")
        end)
    else
        later(15700,function()
            checkMode(2,"English","简体中文")
            item("Player actions");disabled("Undo changes")
            shot()
            language("device")
        end)
        later(17700,function()
            checkMode(0,"设备语言","English")
            item("玩家操作");disabled("撤销更改");originalPage()
            assert(opt.CanvasPanel_Settings:GetChildrenCount()==6,"guide leaked")
            log("preference restart and device reset OK")
        end)
    end
end

if scenario=="polish" then
    local group="PalScouter    "
    local title="Toggle nearby panel"
    local arrow,prompt
    later(15700,function()
        local parent=item(group,true).BP_PalTextBlock_Name:GetParent()
        arrow=parent:GetChildAt(parent:GetChildrenCount()-1)
        assert(cls(arrow)=="Image" and valid(arrow.Brush.ResourceObject) and arrow:IsVisible(),"native arrow")
        assert(rightCaption(item(title))=="更改按键")
        view("expanded")
    end)
    later(16500,function() click(group,true) end)
    later(17200,function() assert(arrow:IsVisible());view("collapsed") end)
    later(18000,function()
        click(group,true);box("BPModLoader");click("搜索")
        local row=click("未知按键",true)
        item("重命名（留空恢复编号）")
        assert(rightCaption(item("玩家操作"))=="修改权限")
        assert(rightCaption(item(row.BP_PalTextBlock_Name:GetText():ToString()))=="仅可重命名")
    end)
    later(18700,function() view("rename") end)
    later(19400,function()
        click("取消");click("清空");click(title)
        item("恢复原始按键")
        assert(rightCaption(item("玩家操作"))=="自定义按键")
        assert(rightCaption(item(title))=="使用原始按键")
    end)
    later(20200,function() view("editable") end)
    later(20900,function() click("列表选键");click("F14");click("暂存");click("应用 (",true) end)
    later(21800,function()
        prompt=assert(popup(),"modal")
        local a,o=prompt.Slot:GetAnchors(),prompt.Slot:GetOffsets()
        assert(same(prompt:GetParent(),opt.WidgetTree.RootWidget) and a.Minimum.X==0 and a.Minimum.Y==0 and a.Maximum.X==1 and a.Maximum.Y==1)
        assert(o.Left==0 and o.Top==0 and o.Right==0 and o.Bottom==0 and prompt.Slot:GetZOrder()>opt.CanvasPanel_Settings.Slot:GetZOrder())
        local sub=prompt.ScrollBox_Text:GetChildAt(1)
        assert(prompt.ScrollBox_Text:GetChildrenCount()==2 and sub:IsVisible() and sub:GetText():ToString()=="设置生效需要重新启动游戏")
        assert(sub.Font.Size<keys.VerticalBox_KM_Action:GetChildAt(0).BP_PalTextBlock_Name.Font.Size)
        view("save")
    end)
    later(22700,function()
        click("取消");item("应用 (1)");click("全部恢复")
        assert(same(prompt,popup()) and not prompt.ScrollBox_Text:GetChildAt(1):IsVisible())
        click("取消");click("撤销更改");disabled("撤销更改");originalPage()
        assert(not valid(prompt:GetParent()),"modal left behind")
        log("polish OK")
    end)
end

if scenario=="layout" then
    local function inspectRows()
        local row=item("Toggle nearby panel")
        local ref=keys.VerticalBox_KM_Action:GetChildAt(0)
        local function equalSlot(a,b)
            local x,y=a.Slot,b.Slot
            assert(cls(x)==cls(y))
            for _,key in ipairs({"Left","Right","Top","Bottom"}) do assert(x.Padding[key]==y.Padding[key],key) end
            assert(x.HorizontalAlignment==y.HorizontalAlignment and x.VerticalAlignment==y.VerticalAlignment)
            assert(x.Size.SizeRule==y.Size.SizeRule and x.Size.Value==y.Size.Value)
        end
        local key=row.WBP_OptionSettings_ListContentButton
        local other=key:GetParent():GetChildAt(2)
        assert(cls(row)==cls(ref) and cls(row.Button)==cls(ref.Button) and cls(key)==cls(other))
        assert(same(key:GetParent(),other:GetParent()) and same(root():GetParent(),inner))
        assert(same(inner,keys.VerticalBox_GP:GetParent()) and same(keys:GetParent(),outer))
        assert(cls(outer)=="ScrollBox" and cls(opt.WBP_PalCommonScrollList)=="WBP_PalCommonScrollList_C")
        equalSlot(entry,opt.WBP_OptionSettings_MenuButton_Graphic)
        equalSlot(row,ref);equalSlot(key,other)
        equalSlot(item("PalScouter    ",true),keys.VerticalBox_KM:GetChildAt(0))
        local height=row.CanvasPanel_0.Slot:GetSize().Y
        local font=row.BP_PalTextBlock_Name.Font.Size
        assert(height==ref.CanvasPanel_0.Slot:GetSize().Y and font==ref.BP_PalTextBlock_Name.Font.Size)
        assert(key.Image_Key:IsVisible() and valid(key.Image_Key.Brush.ResourceObject))
        log("native "..cls(row).." "..cls(row.Slot).." height="..height.." pad="..row.Slot.Padding.Bottom..
            " font="..font.." "..cls(key).." x2 "..cls(row.Button).." two scroll ancestors OK")
    end
    later(15500,function() inspectRows();view("zh") end)
    later(16100,function() resize(1280,720) end)
    later(17400,function() view("small") end)
    later(18100,function() item("Toggle HUD").Button:SetUserFocus(opt:GetOwningPlayer()) end)
    later(19200,function() view("focus-end");assert(outer:GetScrollOffset()>3000,"follow focus") end)
    later(19800,function() outer:ScrollToEnd() end)
    later(20700,function() view("bottom") end)
    later(21400,function() click("Toggle HUD") end)
    later(22200,function() view("read") end)
    later(22900,function() click("取消") end)
    later(23800,function() view("restored");assert(item("Toggle HUD").Button:HasUserFocus(opt:GetOwningPlayer()) and math.abs(outer:GetScrollOffsetOfEnd()-outer:GetScrollOffset())<1,"restoration") end)
    later(24400,function() opt:NextTab() end)
    later(25400,function() view("gp") end)
    later(25800,function() click("按键筛选");click("L3");item("Ring of Mercy Toggle");click("清空");log("controller filter OK") end)
    later(26300,function() resize(1280,960);language("en") end)
    later(28100,function() view("en") end)
    later(28800,function() opt:PreTab() end)
    later(30000,function() outer:ScrollToStart() end)
    later(30800,function() view("km") end)
    later(31300,function() click("Toggle nearby panel") end)
    later(32300,function() view("edit") end)
    later(33000,function() click("Key list") end)
    later(34000,function() view("pick") end)
    later(34600,function() click("F14");box("test");click("Stage");click("Apply",true) end)
    later(35600,function() view("yes") end)
    later(36200,function()
        click("Cancel");click("Undo changes");disabled("Undo changes")
        item("Toggle nearby panel")
        language("device");resize(1440,900)
    end)
    later(38000,function() item("玩家操作");log("cancel complete") end)
end

if scenario=="edit" then
    local panelTitle="Toggle nearby panel"
    local function changed()
        return item("原生 UI 测试",true)
    end
    local function fieldIs(s) assert(box()==s,"field mismatch") end
    local function leave()
        assert(inner:GetChildrenCount()==2 and keys.VerticalBox_KM:IsVisible() and not keys.VerticalBox_GP:IsVisible(),"restore original")
        assert(same(findEntry(),entry) and entry:GetParent():GetChildrenCount()==6,"duplicate entry")
    end
    local original
    later(15700,function()
        original=item(panelTitle)
        click("PalScouter    ",true)
        assert(not original:IsVisible(),"collapse")
        click("PalScouter    ",true)
        assert(same(original,item(panelTitle)),"row replaced")
        click("只看冲突");click("只看冲突",true)
        click("按键筛选");item("F24");item("Del");click("F8")
        item(panelTitle)
        click("清空")
        box("Toggle nearby");click("搜索")
        click(panelTitle);click("禁用此动作");click("取消")
        click(panelTitle);click("列表选键");click("F14")
        box("原生 UI 测试");click("暂存")
        assert(same(original,changed()),"draft")
        log("collapse filter pick stage identity OK")
        click("刷新")
    end)
    later(17900,function()
        fieldIs("Toggle nearby");changed()
        language("en")
    end)
    later(20100,function()
        fieldIs("Toggle nearby");changed()
        click("Apply",true);click("Cancel");changed()
        click("Apply",true);click("Confirm")
        log("confirm dispatched")
    end)
    later(22400,function()
        changed()
        item("Saved.",true)
        disabled("Undo changes");originalPage();leave()
        entry.WBP_PalInvisibleButton:BP_OnClicked()
    end)
    later(24700,function()
        changed().Button:BP_OnClicked()
        fieldIs("原生 UI 测试")
        item("Restart pending",true);assert(rightCaption(changed())=="F14","saved key")
        click("Restore")
        item("* "..panelTitle)
        click("Undo changes");changed();disabled("Undo changes");originalPage();leave()
        entry.WBP_PalInvisibleButton:BP_OnClicked()
        log("saved alias + F14 readback and discard OK")
    end)
    later(26700,function()
        changed()
        click("Restore all");click("Confirm");item("* "..panelTitle)
        click("Apply",true);click("Confirm")
    end)
    later(28700,function()
        item(panelTitle);item("Saved.",true)
        disabled("Undo changes");language("device")
    end)
    later(30200,function()
        item("玩家操作");originalPage();leave();log("restore all saved OK")
    end)
end

if scenario=="cycle" then
    local function maps()
        local t={}
        for _,map in ipairs({keys.InputActionsMap_KM,keys.InputActionsMap_GP,keys.UIActionsMap_KM,keys.UIActionsMap_GP}) do
            map:ForEach(function(k,v)
                local w=v:get()
                if valid(w) then t[#t+1]=k:get():ToString().."="..w:GetAddress().."@"..w:GetParent():GetAddress() end
            end)
        end
        return table.concat(t,"|"),#t
    end
    local signature,originalScroll,nav
    local function nativeOnly()
        assert(inner:GetChildrenCount()==2 and outer:GetChildrenCount()==5)
        assert(outer.ScrollWhenFocusChanges==originalScroll and outer.NavigationDestination==nav,"navigation restore")
        assert(signature==maps() and same(findEntry(),entry),"changed native row or menu")
    end
    local function count(tag)
        log("objects "..tag.." rows="..#(FindAllOf("WBP_OptionSettings_ListContent_C") or {}).." common="..#(FindAllOf("WBP_CommonButton_C") or {}).." boxes="..#(FindAllOf("VerticalBox") or {}))
    end
    local function gc()
        collectgarbage("collect")
        StaticFindObject("/Script/Engine.Default__KismetSystemLibrary"):CollectGarbage()
    end
    later(12700,function()
        local s=FindFirstOf("WBP_OptionSettings_C")
        originalScroll=s.WBP_PalCommonScrollList.ScrollBox_0.ScrollWhenFocusChanges
        nav=s.WBP_PalCommonScrollList.ScrollBox_0.NavigationDestination
        count("baseline")
    end)
    later(15900,function()
        local n
        signature,n=maps()
        log("maps "..n.." focus mode="..outer.ScrollWhenFocusChanges.." dest="..outer.NavigationDestination)
        item("Toggle HUD").Button:SetUserFocus(opt:GetOwningPlayer())
    end)
    later(16700,function()
        view("focus")
        assert(outer:GetScrollOffset()>3000,"focus did not scroll")
        outer:SetScrollOffset(835)
    end)
    later(17500,function()
        assert(math.abs(outer:GetScrollOffset()-835)<1,"manual scroll overridden")
        click("Toggle nearby panel")
        box("未提交");click("暂存")
        opt:BndEvt__WBP_OptionSettings_WBP_OptionSettings_MenuButton_Graphic_K2Node_ComponentBoundEvent_0_OnClicked__DelegateSignature()
    end)
    later(18700,function()
        nativeOnly()
        assert(opt.GraphicSettings:IsVisible())
        shot()
    end)
    later(19500,function() entry.WBP_PalInvisibleButton:BP_OnClicked() end)
    later(21600,function()
        item("* 未提交")
        log("draft survived native switch")
        click("撤销更改");disabled("撤销更改");originalPage()
        nativeOnly();gc()
    end)
    later(22800,function() count("after switch");nativeOnly() end)
    for i=1,5 do
        local t=23500+(i-1)*2450
        later(t,function() nativeOnly();entry.WBP_PalInvisibleButton:BP_OnClicked() end)
        later(t+1800,function()
            assert(inner:GetChildrenCount()==3 and same(findEntry(),entry))
            item("Toggle HUD");item("Toggle nearby panel")
            disabled("撤销更改");originalPage();nativeOnly();gc()
            log("cycle "..i.." OK")
        end)
    end
    later(36800,function() nativeOnly();count("after cycles");shot();log("lifecycle done") end)
end

if scenario=="stress" then
    local loaded,first,begin,reference
    local function countRows()
        local n=0
        visit(root(),function(w) if cls(w)=="WBP_OptionSettings_ListContent_C" and w.Button:IsVisible() and w.WBP_OptionSettings_ListContentButton:IsVisible() then n=n+1 end end)
        return n
    end
    local function measureLoad()
        local n=inner:GetChildrenCount()==3 and countRows() or 0
        local elapsed=math.floor((os.clock()-begin)*1000)
        if not first and n>0 then first=elapsed;log("first visible count="..n.." elapsed_ms="..first) end
        if n>=480 then
            loaded=elapsed
            log("all visible count="..n.." elapsed_ms="..elapsed)
        elseif elapsed<13000 then later(150,measureLoad)
        else log("timeout "..n.." rows") end
    end
    later(15600,function()
        reference=item("Toggle nearby panel")
        -- Local inert registrations only. No key events are generated.
        for i=1,400 do RegisterKeyBind(Key.F24,function() return end) end
        begin=os.clock()
        click("刷新")
        later(100,measureLoad)
    end)
    later(25100,function()
        view("stress")
        assert(loaded and same(reference,item("Toggle nearby panel")),"growth")
        outer:ScrollToEnd()
    end)
    later(26100,function()
        view("tail")
        assert(math.abs(outer:GetScrollOffset()-outer:GetScrollOffsetOfEnd())<2,"reach end")
        outer:ScrollToStart()
    end)
    later(27200,function()
        local group=item("PKMInspector    ",true)
        local start=os.clock()
        group.Button:BP_OnClicked()
        local half=os.clock()
        group.Button:BP_OnClicked()
        log(string.format("collapse ms=%.2f expand ms=%.2f",(half-start)*1000,(os.clock()-half)*1000))
        local search=item("搜索")
        box("Toggle nearby")
        start=os.clock();search.WBP_PalInvisibleButton:BP_OnClicked()
        local ms=(os.clock()-start)*1000
        log(string.format("search ms=%.2f count=%s",ms,countRows()))
        assert(countRows()==1)
        click("清空")
        assert(same(reference,item("Toggle nearby panel")))
        originalPage()
        assert(inner:GetChildrenCount()==2)
        log("stress done")
    end)
end

if scenario=="guards" then
    later(15700,function()
        click("Toggle nearby panel")
        click("录入按键")
        log("capture requested")
    end)
    later(16800,function()
        local lost=false
        visit(root(),function(_,s) if s:find("录入已取消",1,true) then lost=true end end)
        log("capture cancelled after focus loss="..tostring(lost))
        if not lost then click("取消") end
        click("Shift");click("列表选键");click("F14")
        assert(rightCaption(item("Toggle nearby panel"))=="Shift+F14","modified key")
        box(string.rep("字",49));click("暂存");item("48",true)
        click("取消")
        box("PKMInspector");click("搜索");item("没有匹配项")
        RegisterKeyBind(Key.F23,function() end)
    end)
    later(17700,function() click("刷新") end)
    later(19900,function()
        click("未知按键",true)
        box("只读别名");click("暂存")
        item("* 只读别名")
        click("清空")
        click("Toggle nearby panel");box("草稿");click("暂存")
        RegisterKeyBind(Key.F24,function() end)
        click("应用 (",true);click("确认")
    end)
    later(22200,function()
        item("来源或配置已变化",true);item("* 草稿")
        click("刷新")
    end)
    later(24300,function()
        item("* 草稿");click("撤销更改");disabled("撤销更改");originalPage()
        assert(inner:GetChildrenCount()==2)
        log("late registration and stale request guard OK")
    end)
end
