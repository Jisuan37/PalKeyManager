local menuPath="/Game/Pal/Blueprint/UI/UserInterface/MainMenu/Option/WBP_OptionSettings.WBP_OptionSettings_C"
local base="/Game/Pal/Blueprint/UI/System/Style/WBP_PalCommonButtonBase.WBP_PalCommonButtonBase_C"
-- Bindings and native actions are read-only here. Existing key rows
-- are read on the game thread. No key configuration setter or apply hook.
local submit,poll,sample=PKM_Request,PKM_Poll,PKM_Sample
if type(submit)~="function" or type(poll)~="function" then return end
local function ok(o) return o and o:IsValid() end
local function same(a,b) return ok(a) and ok(b) and a:GetAddress()==b:GetAddress() end
local function note(s) print("[PalKeyManager] "..s.."\n") end
local function object(path) return StaticFindObject("/Script/"..path) end
local modes={"device","zh-Hans","en"}
local chosen=PKM_Language("read")
local function language()
    if chosen=="en" or chosen=="zh-Hans" then return chosen end
    return PKM_Language("system")
end
local function label(b,lang)
    b.BP_PalTextBlock_Name:SetText(FText(lang=="en" and "Key Manager" or "按键管理"))
end
local screen,button,ui,draft
local session=0
local function T(c,e) return ui.lang=="en" and e or c end
local function split(s)
    local fields={}
    for v in (s.."\t"):gmatch("([^\t]*)\t") do fields[#fields+1]=v end
    return fields
end
local function limit(s,n)
    local p=utf8.offset(s,n+1)
    return p and s:sub(1,p-1).."…" or s
end
local keys,vk,display,unreal,keyName={},{},{},{},{}
local function key(i,id,caption,ue)
    keys[#keys+1]=id
    vk[i]=id
    display[id]=caption or id
    unreal[ue or id]=id
    keyName[id]=ue or id
end
for i=65,90 do key(i,string.char(i)) end
local digits={"Zero","One","Two","Three","Four","Five","Six","Seven","Eight","Nine"}
for i,d in ipairs(digits) do key(47+i,d:upper(),tostring(i-1),d) end
for i=1,24 do key(111+i,"F"..i) end
for i,d in ipairs(digits) do key(95+i,"NUM_"..d:upper(),"Num "..(i-1),"NumPad"..d) end
for _,v in ipairs({
    {1,"LEFT_MOUSE_BUTTON","Mouse 1","LeftMouseButton"},{2,"RIGHT_MOUSE_BUTTON","Mouse 2","RightMouseButton"},
    {4,"MIDDLE_MOUSE_BUTTON","Mouse 3","MiddleMouseButton"},{5,"XBUTTON_ONE","Mouse 4","ThumbMouseButton"},
    {6,"XBUTTON_TWO","Mouse 5","ThumbMouseButton2"},{8,"BACKSPACE","Backspace","BackSpace"},{9,"TAB","Tab","Tab"},
    {13,"RETURN","Enter","Enter"},{27,"ESCAPE","Esc","Escape"},{32,"SPACE","Space","SpaceBar"},
    {33,"PAGE_UP","Page Up","PageUp"},{34,"PAGE_DOWN","Page Down","PageDown"},{35,"END","End","End"},
    {36,"HOME","Home","Home"},{37,"LEFT_ARROW","Left","Left"},{38,"UP_ARROW","Up","Up"},
    {39,"RIGHT_ARROW","Right","Right"},{40,"DOWN_ARROW","Down","Down"},{45,"INS","Ins","Insert"},{46,"DEL","Del","Delete"}
}) do key(table.unpack(v)) end
local function pretty(chord)
    if chord=="=" then return T("使用原始按键","Use original key") end
    if chord=="OFF" then return T("已禁用","Disabled") end
    if chord=="" or chord=="None" then return "—" end
    local k=chord:match("[^+]+$") or chord
    local prefix=chord:sub(1,#chord-#k):gsub("CONTROL","Ctrl"):gsub("SHIFT","Shift"):gsub("ALT","Alt")
    return prefix..(display[k] or k:gsub("^Gamepad_",""):gsub("_"," "))
end
local function phase(r)
    return ({Active=T("已生效","Active"),Pending=T("待重启","Restart pending"),
        ReadOnly=T("仅可查看","Read only"),Unconfirmed=T("未确认","Unconfirmed"),
        Invalid=T("已失效","Invalid"),Inherited=T("使用原始按键","Using original key")})[r[11]] or "?"
end
local function originalRows(rows)
    local input=FindAllOf("PalPlayerInput") or {}
    local page=screen.KeySettings
    if not ok(page) or #input~=1 then return end
    local library=object("Engine.Default__KismetInputLibrary")
    local function read(k)
        local id=k.KeyName:ToString()
        if id=="None" then return "" end
        local mapped=unreal[id] or id
        keyName[mapped]=id
        pcall(function()
            local s=library:Key_GetDisplayName(k,false):ToString()
            if s~="" then display[mapped]=s end
        end)
        return mapped
    end
    local seen={}
    for index,map in ipairs({page.InputActionsMap_KM,page.InputActionsMap_GP}) do
        map:ForEach(function(_,value)
            local row=value:get()
            if not ok(row) then return end
            local action,device,filter=row.ActionKeyName,row["Input Type"],row["Filter Type"]
            if device~=index-1 then return end
            local binding
            if filter==0 then binding=input[1]:GetActionConfigKeys(action,device)
            else binding=input[1]:GetAxisConfigKeys(action,device,filter) end
            local id="UE/"..device.."/"..action:ToString().."/"..filter
            if seen[id] then return end
            seen[id]=true
            local name=row.BP_PalTextBlock_Name:GetText():ToString()
            local a,b=read(binding.MainKey),read(binding.SecondaryKey)
            local r={"Palworld",id,"",index==1 and "KM" or "GP",name,"",a,a,"=","view","ReadOnly",
                T("请在游戏的按键绑定页修改。这里仅读取主键和备用键。","Use the game's Key Bindings page to edit primary and secondary keys.")}
            r.uid=id;r.alt=b;r.target="=";r.alias=""
            rows[#rows+1]=r
        end)
    end
end
local function dirty(r) return r.target~=r[9] or r.alias~=r[6] end
local function changes()
    local n=0
    for _,r in ipairs(ui.rows) do if dirty(r) then n=n+1 end end
    return n
end
local function title(r) return r.alias~="" and r.alias or r[5] end
local function planned(r) return r.target=="=" and r[7] or r.target end
local function clashes()
    local all,polling={},{}
    local function check(r,k)
        if not k or k=="" or k=="OFF" or k=="?" then return end
        local bucket=r[4].."/"..k
        local base=r[4].."/"..(k:match("[^+]+$") or k)
        local function flag(b)
            if b and b~=r then b.risk=b.risk or r;r.risk=r.risk or b end
        end
        flag(all[bucket])
        all[bucket]=r
        -- Palium can also fire on a modified chord with the same base key.
        flag(polling[base])
    end
    for _,r in ipairs(ui.rows) do
        r.risk=nil
        if r[1]=="Palium" then
            for _,key in ipairs({planned(r),r.alt}) do
                polling[r[4].."/"..(key:match("[^+]+$") or key)]=r
            end
        end
    end
    for _,r in ipairs(ui.rows) do check(r,planned(r));check(r,r.alt) end
end
local function import(data,saved)
    local rows,byId,header={},{},nil
    for line in data:gmatch("([^\n]+)\n") do
        local v=split(line)
        if not header then
            if #v~=5 or v[1]~="PKMN1" or #v[2]~=64 then return false end
            header=v
        else
            if #v~=13 or #rows>=4096 then return false end
            v.uid=table.concat({v[1],v[2],v[3],v[4],v[2]=="" and v[5] or "",v[7]},"\t")
            v.target,v.alias,v.index=v[9],v[6],#rows+1
            rows[#rows+1]=v
            byId[v.uid]=v
        end
    end
    if not header then return false end
    local n=#rows
    local success=pcall(originalRows,rows)
    if not success then while #rows>n do table.remove(rows) end end
    for i=n+1,#rows do byId[rows[i].uid]=rows[i] end
    if not saved then
        for _,r in ipairs(ui.rows) do
            if dirty(r) or ui.edit and ui.edit.row==r then
                local next=byId[r.uid]
                if not next or next[9]~=r[9] or next[6]~=r[6] or next[10]~=r[10] then return false end
                next.target,next.alias=r.target,r.alias
            end
        end
        if ui.edit then ui.edit.row=byId[ui.edit.row.uid] end
    end
    ui.rows,ui.revision,ui.language,ui.invalid=rows,header[2],header[3],header[4]=="invalid"
    note("native rows="..n.." game="..(#rows-n).." "..header[3])
    return true
end


-- Borrow the authored key tab and its outer scroll list. The manager owns
-- just one additional child of the key page. Never bind a game action.
local close,query,back,ask,edit,stage,redraw,draw
local function class(w) return w:GetClass():GetFName():ToString() end
local function widget(kind)
    local c=type(kind)=="string" and object("UMG."..kind) or kind:GetClass()
    local w=StaticConstructObject(c,screen.WidgetTree)
    assert(ok(w),"widget")
    return w
end
local function create(template)
    local cls
    if type(template)=="string" then
        cls=StaticFindObject("/Game/Pal/Blueprint/UI/UserInterface/Common/"..template.."."..template.."_C")
    else cls=template:GetClass() end
    assert(ok(cls),"missing native class")
    local w=ui.lib:Create(screen,cls,ui.pc)
    assert(ok(w),"blueprint")
    return w
end
local function add(parent,w,ref)
    local s=parent:AddChild(w)
    assert(ok(s) and same(w:GetParent(),parent),"slot")
    if ref then
        local src=ref.Slot
        assert(class(s)==class(src),"unexpected layout")
        s:SetPadding(src.Padding)
        s:SetHorizontalAlignment(src.HorizontalAlignment)
        s:SetVerticalAlignment(src.VerticalAlignment)
        if class(s)~="ScrollBoxSlot" then s:SetSize(src.Size) end
    end
    return s
end
local keyMenu="BndEvt__WBP_OptionSettings_WBP_OptionSettings_MenuButton_Key_K2Node_ComponentBoundEvent_4_OnClicked__DelegateSignature"
local function mount()
    local k=screen.KeySettings
    ui.pc=screen:GetOwningPlayer()
    ui.lib=object("UMG.Default__WidgetBlueprintLibrary")
    ui.keys=k
    ui.scroll=screen.WBP_PalCommonScrollList.ScrollBox_0
    ui.template=k.VerticalBox_KM_Action:GetChildAt(0)
    ui.heading=k.VerticalBox_KM:GetChildAt(0)
    local inner=k.VerticalBox_KM:GetParent()
    assert(same(k:GetParent(),ui.scroll) and same(k.VerticalBox_GP:GetParent(),inner)
        and class(ui.template)=="WBP_OptionSettings_ListContent_C" and class(inner)=="ScrollBox","key layout")
    ui.previousOffset=k:IsVisible() and ui.scroll:GetScrollOffset() or 0
    if not k:IsVisible() then
        ui.opening=12
        screen[keyMenu](screen)
    end
    ui.panel=widget("VerticalBox")
    add(inner,ui.panel,k.VerticalBox_KM)
    ui.views={}
    ui.offset=ui.offset or {}
    ui.filters=ui.filters or {}
    ui.searchTemplate=StaticFindObject("/Game/Pal/Blueprint/UI/UserInterface/Title/WBP_Title_WorldSelect.WBP_Title_WorldSelect_C:WidgetTree.PalEditableTextBox_Search")
    ui.rowHeight=ui.template.CanvasPanel_0.Slot:GetSize().Y
    ui.rowPad=ui.template.Slot.Padding
    ui.keyWidth=ui.template.WBP_OptionSettings_ListContentButton.WidgetTree.RootWidget:GetChildAt(0).Slot:GetSize().X
    ui.device=k.Current==1 and "GP" or "KM"
    ui.key=ui.filters[ui.device]
    -- The key tab's own ScrollBox follows focus but has zero scroll range.
    -- Use its setting on the actual scrolling ancestor for this view only.
    if ui.scroll.ScrollWhenFocusChanges==0 and inner.ScrollWhenFocusChanges==1 then
        ui.follow=inner.ScrollWhenFocusChanges
        ui.destination=ui.scroll.NavigationDestination
        ui.scroll:SetNavigationDestination(0)
        ui.scroll:SetScrollWhenFocusChanges(ui.follow)
    end
    k.VerticalBox_KM:SetVisibility(1)
    k.VerticalBox_GP:SetVisibility(1)
end
close=function(switching)
    local u=ui
    ui=nil
    draft=nil
    if not u then return end
    PKM_Shift("reset")
    if u.prompt and ok(u.prompt.dialog) then pcall(function() u.prompt.dialog:RemoveFromParent() end) end
    if ok(u.guide) then pcall(function() u.guide:RemoveFromParent() end) end
    if ok(u.scroll) then
        if switching and u.revision and u.busy~="saving" then
            if u.view and not u.view.temporary then u.offset[u.view.id]=u.scroll:GetScrollOffset() end
            -- Keep data only for this settings session. Import rechecks each
            -- edited source and its saved state before the next apply.
            u.filters[u.device]=u.key
            draft={rows=u.rows,collapsed=u.collapsed,search=u.search,risks=u.risks,
                filters=u.filters,offset=u.offset,focus=u.focus}
        end
        if u.follow and u.scroll.ScrollWhenFocusChanges==u.follow then
            u.scroll:SetScrollWhenFocusChanges(0)
            if u.scroll.NavigationDestination==0 then u.scroll:SetNavigationDestination(u.destination) end
        end
    end
    if ok(u.panel) then pcall(function() u.panel:RemoveFromParent() end) end
    if ok(u.keys) then
        pcall(function()
            local k=u.keys
            k.VerticalBox_KM:SetVisibility(k.Current==0 and 4 or 1)
            k.VerticalBox_GP:SetVisibility(k.Current==1 and 4 or 1)
            if not switching and k:IsVisible() then
                u.scroll:SetScrollOffset(u.previousOffset)
                button.WBP_PalInvisibleButton:SetUserFocus(u.pc)
            end
        end)
    end
end
local function trouble(err)
    note("native layout error "..tostring(err):sub(1,240))
    close()
end
local function measure()
    local layout=object("UMG.Default__WidgetLayoutLibrary")
    local scale=layout:GetViewportScale(screen)
    local w=layout:GetViewportSize(screen).X/scale
    local inset=screen.CanvasPanel_Settings.Slot:GetOffsets()
    local list=screen.WBP_PalCommonScrollList
    local pad=list:GetParent().Slot.Padding
    local gap=list.Slot:GetOffsets()
    local margin=ui.template.BP_PalTextBlock_Name.Slot:GetOffsets().Left
    local width=math.max(120,w-inset.Left-inset.Right-pad.Left-pad.Right-gap.Left-gap.Right-2*ui.keyWidth-3*margin)
    if ui.width==width then return false end
    ui.width=width
    return true
end
local function remember()
    local f=ui.field
    if f and ok(f) then
        local s=f:GetText():ToString()
        if ui.edit then ui.edit.alias=s else ui.search=s end
    end
end
local function fire(c)
    if not c or not c.action or ui.busy then return end
    remember()
    ui.focus=c.id
    c.action()
end
local function textBlock(template)
    local t=widget(template)
    t:SetFont(template.Font)
    t:SetColorAndOpacity(template.ColorAndOpacity)
    t:SetVisibility(3)
    return t
end
local function fit(t,s,width)
    t:SetText(FText(s))
    t:ForceLayoutPrepass()
    if t:GetDesiredSize().X<=width then return end
    local lo,hi=0,utf8.len(s)
    while lo+1<hi do
        local n=(lo+hi)//2
        t:SetText(FText(limit(s,n)))
        t:ForceLayoutPrepass()
        if t:GetDesiredSize().X>width then hi=n else lo=n end
    end
    t:SetText(FText(limit(s,lo)))
end
-- Reuse the complete row blueprint, including its common button, focus
-- animation, base and flare. The unused modes are all visible on Create.
local function native(parent)
    local w=create(ui.template)
    add(parent,w,ui.template)
    for _,id in ipairs({"WBP_Title_WorldSettings_ListButton","WBP_OptionSettings_ListContentLR",
        "WBP_OptionSettings_ListContentSwitch","WBP_OptionSettings_ListContentSlider","WBP_OptionSettings_ClickableButton"}) do
        w[id]:SetVisibility(1)
    end
    local b=w.WBP_OptionSettings_ListContentButton
    b:SetVisibility(1)
    return {w=w,hit=w.Button,label=w.BP_PalTextBlock_Name,original=b}
end
local function action(c,id,fn)
    c.id,c.action=id,fn
    ui.actions[c.hit:GetAddress()]=c
    if not ui.first then ui.first=c end
    if ui.focus==id then ui.want=c end
end
-- A key well has no modifier/secondary label. Fit a Pal text block to
-- the well's own fill anchors only when a single icon cannot describe it.
local function caption(b)
    local box=widget("VerticalBox")
    local slot=b.Image_Key:GetParent():AddChild(box)
    slot:SetAnchors({Minimum={X=0,Y=0},Maximum={X=1,Y=1}})
    slot:SetOffsets({Left=0,Top=0,Right=0,Bottom=0})
    box:SetVisibility(3)
    local t=textBlock(ui.template.BP_PalTextBlock_Name)
    local s=box:AddChild(t)
    s:SetSize({SizeRule=1,Value=1})
    s:SetVerticalAlignment(2)
    t:SetJustification(1)
    return t
end
local function well(c,custom,key,alt,plain)
    local b=custom and c.custom or c.original
    local token=custom and "right" or "left"
    local icon=false
    if not plain and keyName[key] and (not alt or alt=="") then
        c.w:SetKeyIcon({KeyName=FName(keyName[key])},ui.device=="KM" and 0 or 1)
        local src=c.original.Image_Key
        if ok(src.Brush.ResourceObject) then
            if custom then b:SetIcon(src.Brush) end
            icon=true
        end
    end
    b.Image_Key:SetVisibility(icon and 4 or 1)
    if not icon then
        c[token]=c[token] or caption(b)
        local s=plain or pretty(key)..(alt and alt~="" and " / "..pretty(alt) or "")
        fit(c[token],s,ui.keyWidth-16)
    end
    if c[token] then c[token]:SetVisibility(icon and 1 or 3) end
end
local function columns(c,name,left,right,alt,risk,header,captionText)
    local hash=table.concat({name,left,right,alt or "",tostring(risk),tostring(header),captionText or "",ui.device,ui.lang,ui.width},"\t")
    if c.hash==hash then return end
    local b=c.original
    if not c.custom then
        c.custom=create(b)
        add(b:GetParent(),c.custom,b)
    end
    b:SetVisibility(4);c.custom:SetVisibility(4)
    -- SetKeyIcon addresses the first well. Copy the custom brush first.
    well(c,true,right,nil,header and right or captionText)
    well(c,false,left,alt,header and left)
    c.custom:EnableWarning(risk and true or false)
    fit(c.label,name,ui.width)
    c.hash=hash
end
-- Each view has its own pool. Changing filters collapses unmatched rows
-- in place. Edits never detach the list or recreate its scroll container.
local function block(kind,make)
    local v=ui.view
    v.n=v.n+1
    local c=v[v.n]
    if not c then
        c=make(v.box)
        c.kind=kind
        v[v.n]=c
    end
    assert(c.kind==kind,"unstable view")
    if not c.live then c.w:SetVisibility(4);c.live=true;c.hidden=false end
    return c
end
local function line(text)
    local c=block("line",function(p)
        local t=textBlock(ui.heading)
        add(p,t,ui.heading)
        t:SetAutoWrapText(true)
        return {w=t}
    end)
    if c.text~=text then c.w:SetText(FText(text));c.text=text end
end
local function command(parent)
    local w=create("WBP_CommonButton")
    local s=parent:AddChild(w)
    s:SetSize({SizeRule=1,Value=1})
    local gap=parent:GetChildrenCount()>1 and ui.rowPad.Bottom or 0
    s:SetPadding({Left=gap,Top=0,Right=0,Bottom=0})
    w:Setup(false)
    return {w=w,hit=w.WBP_PalInvisibleButton,label=w.Text_Main}
end
local function textField(parent)
    local template=ui.searchTemplate
    local f=widget(ok(template) and template or "EditableTextBox")
    if ok(template) then f.WidgetStyle=template.WidgetStyle end
    f.WidgetStyle.TextStyle.Font=ui.template.BP_PalTextBlock_Name.Font
    local host=f
    if not ui.edit then
        -- Reuse the adjacent button's frame without adding another focus target.
        host=widget("Overlay")
        local frame=create("WBP_CommonButton")
        local border=host:AddChild(frame)
        border:SetHorizontalAlignment(0)
        border:SetVerticalAlignment(0)
        frame:Setup(false)
        frame:SetText(FText(""))
        frame.WBP_PalInvisibleButton:SetVisibility(1)
        frame:SetVisibility(3)
        local inset=ui.rowPad.Bottom
        local field=host:AddChild(f)
        field:SetHorizontalAlignment(0)
        field:SetVerticalAlignment(0)
        field:SetPadding({Left=inset,Top=inset,Right=inset,Bottom=inset})
    end
    local s=parent:AddChild(host)
    s:SetSize({SizeRule=1,Value=2})
    return {w=f}
end
local function bar(...)
    local c=block("bar",function(p)
        local box=widget("HorizontalBox")
        local size=widget("SizeBox")
        add(p,size,ui.template)
        size:SetMinDesiredHeight(ui.rowHeight)
        size:AddChild(box)
        return {w=size,box=box}
    end)
    local items={...}
    for i,item in ipairs(items) do
        local id,s,fn=item[1],item[2],item[3]
        local a=c[i]
        if id=="field" then
            if not a then a=textField(c.box);c[i]=a end
            ui.field=a.w
            a.w:SetHintText(FText(ui.edit and T("输入别名","Enter an alias") or T("搜索功能、来源或按键","Search actions, sources or keys")))
            if a.w:GetText():ToString()~=s then a.w:SetText(FText(s)) end
            a.w:SetVisibility(0)
        else
            if not a then a=command(c.box);c[i]=a end
            a.w:SetVisibility(4)
            if a.text~=s then a.w:SetText(FText(s));a.text=s end
            -- Disabling the entire CommonButton replaces the background
            -- with an opaque disabled Slate brush. Disable the label and
            -- remove the hit target from both mouse and focus navigation.
            a.hit:SetVisibility(fn and 4 or 1)
            a.label:SetIsEnabled(fn~=nil)
            a.w:SetRenderOpacity(fn and 1 or 0.75)
            if fn then action(a,id,fn) end
        end
    end
    for i=#items+1,#c do c[i].w:SetVisibility(1) end
end
local function filterKey(chord)
    return chord and chord:match("([^+%s]+)%s*$")
end
local function matches(r,search)
    local k=planned(r)
    return r[4]==ui.device and (not ui.risks or r.risk) and
        (not ui.key or filterKey(k)==ui.key or filterKey(r[7])==ui.key or filterKey(r.alt)==ui.key) and
        (search=="" or table.concat({r[1],title(r),r[5],r[2],pretty(k),pretty(r[7]),pretty(r.alt or "")}," "):lower():find(search,1,true))
end
-- Both selector arrows use a left-facing brush. Rotate our own image
-- without adding a second button or changing the template's transform.
local function disclosure(c)
    local arrow=ui.template.WBP_OptionSettings_ListContentLR.WBP_OptionSettings_ListContentRArrow
    local canvas=arrow.WidgetTree.RootWidget
    local src=canvas:GetChildAt(1)
    if not ok(src) or class(src)~="Image" or not ok(src.Brush.ResourceObject) then return end
    local img=widget("Image")
    img:SetBrush(src.Brush)
    img:SetVisibility(3)
    local s=c.label:GetParent():AddChild(img)
    local inset=c.label.Slot:GetOffsets().Left
    local size=src.Slot:GetSize()
    local height=inset*2/3
    s:SetAnchors({Minimum={X=0,Y=0.5},Maximum={X=0,Y=0.5}})
    s:SetAlignment({X=0.5,Y=0.5})
    s:SetPosition({X=inset/2,Y=0})
    s:SetSize({X=height*size.X/size.Y,Y=height})
    return img
end
-- Keep indices stable through searches and folds. Add new rows in small
-- batches on the game thread. No delayed callback owns a detached widget.
local function bindRow(c,r)
    if r.src then
        if not c.heading then
            c.heading=true
            c.w.Base:SetVisibility(1)
            c.label:SetFont(ui.heading.Font)
            c.label:SetColorAndOpacity(ui.heading.ColorAndOpacity)
            c.w.Slot:SetPadding(ui.heading.Slot.Padding)
            c.arrow=c.arrow or disclosure(c)
            if c.arrow then c.arrow:SetVisibility(3) end
            if c.custom then c.custom:SetVisibility(1);c.original:SetVisibility(1) end
        end
        local src=r.src
        local folded=ui.collapsed[src]
        if c.arrow then c.arrow:SetRenderTransformAngle(folded and 180 or -90) end
        local text=(c.arrow and "" or folded and "›  " or "⌄  ")..src.."    "..r.count
        if c.hash~=text or c.width~=ui.width then
            c.width=ui.width
            fit(c.label,text,ui.width)
            local s=c.w.CanvasPanel_0.Slot
            s:SetSize({X=s:GetSize().X,Y=c.label:GetDesiredSize().Y})
            c.hash=text
        end
        action(c,"group/"..src,function() ui.collapsed[src]=not folded;redraw() end)
    else
        if c.heading then
            c.heading=nil;c.hash=nil
            if c.arrow then c.arrow:SetVisibility(1) end
            c.w.Base:SetVisibility(4)
            c.label:SetFont(ui.template.BP_PalTextBlock_Name.Font)
            c.label:SetColorAndOpacity(ui.template.BP_PalTextBlock_Name.ColorAndOpacity)
            c.w.Slot:SetPadding(ui.rowPad)
            c.w.CanvasPanel_0.Slot:SetSize(ui.template.CanvasPanel_0.Slot:GetSize())
        end
        local hint
        if r.target=="=" then
            hint=r[10]=="bind" and T("更改按键","Change key") or
                r[10]=="label" and T("仅可重命名","Rename only") or "—"
        end
        columns(c,(dirty(r) and "* " or "")..title(r),r[7],r.target,r.alt,r.risk~=nil,false,hint)
        action(c,r.uid,function() edit(r) end)
    end
end
local function fill()
    local v=ui.view
    local batch=ui.batch
    local untilTime=os.clock()+0.007
    while batch.next<=#batch.rows do
        local r=batch.rows[batch.next]
        local c=block("row",native)
        if r.visible then
            if c.hidden then c.w:SetVisibility(4);c.hidden=false end
            bindRow(c,r)
        elseif not c.hidden then c.w:SetVisibility(1);c.hidden=true end
        batch.next=batch.next+1
        if os.clock()>=untilTime and v.n==#v then return end
    end
    ui.batch=nil
end
-- Match the original guide bar's canvas anchors. Its left spacer stretches
-- to fill the available space, so reserve only the bar's desired width.
local function guideLayout()
    local bar=ui.guideBar
    local src=bar.Slot
    local s=ui.guide.Slot
    local p=src:GetOffsets()
    s:SetAnchors(src:GetAnchors())
    s:SetAlignment(src:GetAlignment())
    s:SetOffsets({Left=p.Left,Top=p.Top,Right=p.Right+bar:GetDesiredSize().X,Bottom=p.Bottom})
end
local function makeGuide(c)
    local icon=screen.WBP_PalKeyGuideIcon_Default
    local text=screen.BP_PalTextBlock_Default
    local bar=icon:GetParent()
    if not same(bar,text:GetParent()) or not same(bar:GetParent(),screen.CanvasPanel_Settings)
        or class(bar)~="HorizontalBox" or class(bar.Slot)~="CanvasPanelSlot" then return end
    c.w:SetKeyIcon({KeyName=FName("LeftShift")},0)
    c.original:SetVisibility(1)
    local src=c.original.Image_Key
    if not ok(src.Brush.ResourceObject) then return end
    local guide=widget("HorizontalBox")
    ui.guide,ui.guideBar=guide,bar
    bar:GetParent():AddChild(guide)
    guide:SetVisibility(3)
    guide:AddChild(widget("Spacer")):SetSize({SizeRule=1,Value=1})
    local image=widget("Image")
    image:SetBrush(src.Brush)
    local size=widget("SizeBox")
    size:SetHeightOverride(icon:GetDesiredSize().Y)
    size:SetWidthOverride(icon:GetDesiredSize().X)
    size:AddChild(image)
    add(guide,size,icon)
    ui.guideText=textBlock(text)
    add(guide,ui.guideText,text)
    guideLayout()
end
local function languageRow()
    local c=block("language",function(p)
        local row=native(p)
        row.selector=row.w.WBP_OptionSettings_ListContentLR
        row.selector:SetVisibility(4)
        if not ui.guide then makeGuide(row) end
        return row
    end)
    local lr=c.selector
    ui.selector=lr
    local index=chosen=="en" and 2 or chosen=="zh-Hans" and 1 or 0
    if c.lang~=ui.lang then
        c.label:SetText(FText(T("界面语言","Interface language")))
        lr:SetupSelections({T("设备语言","Device language"),"简体中文","English"},index)
        c.lang=ui.lang
    end
    if lr.Current~=index then lr:SelectByIndex(index) end
    action(c,"language",function() lr:SelectByIndex((lr.Current+1)%#modes) end)
    if ui.guideText then ui.guideText:SetText(FText(T("English","简体中文"))) end
end
local function undo()
    local offset=ui.scroll:GetScrollOffset()
    for _,r in ipairs(ui.rows) do
        if dirty(r) then r.target,r.alias=r[9],r[6] end
    end
    ui.notice=nil
    redraw("refresh")
    ui.scroll:SetScrollOffset(offset)
end
local function columnHeader(last)
    local h=block("row",native)
    columns(h,T("玩家操作","Player actions"),T("原始按键","Original key"),last or T("自定义按键","Custom key"),nil,nil,true)
    h.hit:SetVisibility(1)
    h.w:SetVisibility(3)
end
local function groupPage()
    clashes()
    local groups,order={},{}
    local search=ui.search:lower()
    for _,r in ipairs(ui.rows) do
        if r[4]==ui.device then
            local src=r[1]
            if not groups[src] then groups[src]={src=src,count=0};order[#order+1]=src end
            local g=groups[src]
            g[#g+1]=r
            r.visible=false
            if matches(r,search) then
                g.count=g.count+1
                r.visible=not ui.collapsed[src]
            end
        end
    end
    languageRow()
    bar({"field",ui.search},{"search",T("搜索","Search"),function() redraw() end},
        {"clear",T("清空","Clear"),function() ui.search="";ui.key=nil;ui.risks=false;redraw() end},
        {"filter",ui.key and pretty(ui.key) or T("按键筛选","Filter key"),function() ui.pick=true;redraw("allkeys") end},
        {"risk",T("只看冲突","Conflicts")..(ui.risks and " ✓" or ""),function() ui.risks=not ui.risks;redraw() end})
    local function apply()
        local risk=false
        for _,r in ipairs(ui.rows) do if dirty(r) and r.target~=r[9] and r.risk then risk=true end end
        ask(risk and "conflict" or "save",function() query(true) end)
    end
    local pending=changes()
    bar({"refresh",T("刷新","Refresh"),function() query(false) end},
        {"reset",T("全部恢复","Restore all"),function()
            ask("reset",function()
                for _,r in ipairs(ui.rows) do if r[10]~="view" then r.target="=";r.alias="" end end
                redraw("apply")
            end)
        end},{"undo",T("撤销更改","Undo changes"),pending>0 and undo or nil},
        {"apply",T("应用","Apply").." ("..pending..")",pending>0 and apply or nil})
    columnHeader()
    local flat={}
    local count=0
    for _,src in ipairs(order) do
        local g=groups[src]
        count=count+g.count
        g.visible=g.count>0
        flat[#flat+1]=g
        for _,r in ipairs(g) do flat[#flat+1]=r end
    end
    if count==0 then
        local titleLine=ui.view[1]
        titleLine.w:SetText(FText(T("没有匹配项","No matches")))
        titleLine.text=nil
    end
    ui.batch={rows=flat,next=1}
    fill()
end

local function prefix(e)
    return (e.ctrl and "CONTROL+" or "")..(e.alt and "ALT+" or "")..(e.shift and "SHIFT+" or "")
end
local function setKey(e,target)
    e.target=target
    e.ctrl=target:find("CONTROL+",1,true)~=nil
    e.alt=target:find("ALT+",1,true)~=nil
    e.shift=target:find("SHIFT+",1,true)~=nil
end
local function pickList()
    local function pick(k)
        ui.pick=nil
        if ui.edit then setKey(ui.edit,prefix(ui.edit)..k);redraw("list")
        else ui.key=k;redraw("filter") end
    end
    if not ui.edit then bar({"allkeys",T("全部按键","All keys"),function() pick(nil) end},{"back",T("取消","Cancel"),back})
    else bar({"back",T("取消","Cancel"),back}) end
    local choices,cols=keys,4
    if ui.device=="GP" and not ui.edit then
        -- Filtering the read-only controller list must not offer keyboard
        -- shortcuts or invent controller bindings.
        choices,cols={},2
        local seen={}
        for _,r in ipairs(ui.rows) do
            if r[4]=="GP" then
                for _,key in ipairs({r[7],planned(r),r.alt}) do
                    local id=filterKey(key)
                    if id and id~="?" and id~="OFF" and not seen[id] then
                        choices[#choices+1]=id;seen[id]=true
                    end
                end
            end
        end
    end
    for i=1,#choices,cols do
        local items={}
        for j=i,math.min(i+cols-1,#choices) do
            local k=choices[j]
            items[#items+1]={"pick/"..k,pretty(k),function() pick(k) end}
        end
        bar(table.unpack(items))
    end
end
edit=function(r)
    ui.edit={row=r,alias=r.alias}
    setKey(ui.edit,r.target)
    redraw("list")
end
stage=function()
    local e=ui.edit
    local r=e.row
    local alias=e.alias:match("^%s*(.-)%s*$")
    if alias:find("%c") or not utf8.len(alias) or utf8.len(alias)>48 then
        ui.notice="invalidAlias";redraw();return
    end
    r.target=e.target==r[7] and "=" or e.target
    r.alias=alias
    ui.edit=nil;ui.notice=nil
    redraw(r.uid)
end
local function editPage()
    local e=ui.edit
    local r=e.row
    local can=r[10]=="bind"
    local labelOnly=r[10]=="label"
    line(r[1].."   /   "..r[5])
    line((labelOnly or r[11]=="Inherited") and r[12] or phase(r).."    "..r[12])
    local old=r.target
    r.target=e.target;clashes();r.target=old
    local restricted=labelOnly or r[10]=="view"
    columnHeader(restricted and T("修改权限","Permissions"))
    local preview=block("row",native)
    local hint=labelOnly and T("仅可重命名","Rename only") or restricted and T("仅可查看","Read only")
    columns(preview,title(r),r[7],e.target,r.alt,r.risk~=nil,false,hint)
    preview.hit:SetVisibility(1)
    preview.w:SetVisibility(3)
    if can then
        local function modifier(a,text)
            return {a,text..(e[a] and " ✓" or ""),function()
                e[a]=not e[a]
                if e.target~="=" and e.target~="OFF" then e.target=prefix(e)..e.target:match("[^+]+$") end
                redraw()
            end}
        end
        bar({"list",T("列表选键","Key list"),function() ui.pick=true;redraw("pick/A") end},
            modifier("ctrl","Ctrl"),modifier("alt","Alt"),modifier("shift","Shift"))
        bar({"capture",T("录入按键","Capture key"),function() ui.capture={ticks=0};ui.notice=nil;redraw("back") end},
            {"inherit",T("恢复原始按键","Use original key"),function() setKey(e,"=");redraw() end},
            {"off",T("禁用此动作","Disable action"),function() setKey(e,"OFF");redraw() end})
        line(T("可能触发其他模组。F5 至 F10 请优先从列表选取。鼠标键仅从列表选择。",
            "Other mods can still fire. Use the list for F5 to F10 and mouse buttons."))
    end
    if can or labelOnly then
        line(labelOnly and T("重命名（留空恢复编号）","Rename (clear to restore number)") or T("显示别名（可选）","Alias (optional)"))
        bar({"field",e.alias},{"erase",T("清除","Clear"),function() e.alias="";redraw() end})
    end
    line(r.risk and T("可能冲突     ","May conflict with     ")..r.risk[1].." / "..title(r.risk) or "")
    local buttons={{"back",T("取消","Cancel"),back}}
    if can or labelOnly or r[10]=="reset" then
        buttons[#buttons+1]={"restore",T("恢复","Restore"),function() e.alias="";setKey(e,"=");stage() end}
    end
    if can or labelOnly then buttons[#buttons+1]={"stage",T("暂存","Stage"),stage} end
    bar(table.unpack(buttons))
end
local function message(id)
    local messages={
        conflict=T("按键可能冲突，是否仍要保存当前修改？","Some keys may conflict. Save changes anyway?"),
        save=T("是否保存当前修改？","Save current changes?"),
        discard=T("放弃未应用的修改并返回？","Discard staged changes and return?"),
        reset=T("恢复所有可管理按键和名称？点击应用后才会保存。","Restore all managed keys and names? Choose Apply to save."),
        invalid=T("配置损坏，已保留原文件。请退出游戏后检查 overrides.pkm。","Invalid configuration preserved. Check overrides.pkm with the game closed."),
        invalidAlias=T("请使用不含控制字符的名称，最多 48 个字符。","Use up to 48 characters without control characters."),
        lost=T("录入已取消，点击录入可重试。","Capture cancelled. Select Capture key to retry."),
        saved=T("已保存。改键需完整重启。","Saved. Restart to change keys."),
        busy=T("正在读取，请稍候…","Loading…"),
        saving=T("正在保存…","Saving…"),
        changed=T("来源或配置已变化，暂存项已保留。请重新核对。","Source or configuration changed. Edits retained. Review before applying."),
        error=T("无法完成操作。请检查组件并刷新。","Unable to complete. Check components and refresh."),
        check=T("请刷新以核对保存结果。","Refresh to verify the save result."),
        localeFailed=T("语言偏好保存失败，已保留原选择。","Language preference could not be saved. Previous selection kept."),
        ready=T("选择玩家操作查看或编辑。管理器的改动请用本页按钮应用或恢复。","Select a player action to view or edit it. Use the buttons on this page to apply or restore changes.")
    }
    return messages[id] or ""
end
ask=function(id,fn)
    ui.question={id=id,fn=fn,focus=ui.focus}
    redraw("no")
end
back=function()
    if ui.busy then return end
    if ui.question then
        local id=ui.question.focus
        ui.question=nil;redraw(id)
    elseif ui.capture then ui.capture=nil;ui.notice="lost";redraw("capture")
    elseif ui.pick then ui.pick=nil;redraw(ui.edit and "list" or "filter")
    elseif ui.edit then
        local id=ui.edit.row.uid
        ui.edit=nil;ui.notice=nil;redraw(id)
    elseif changes()>0 then ask("discard",close)
    else close() end
end
local function confirm()
    local c=ui.prompt
    if not c then
        -- The native window centers itself in its parent. The settings root
        -- spans the viewport, whereas the scroll box excludes the left menu.
        local canvas=screen.WidgetTree.RootWidget
        assert(class(canvas)=="CanvasPanel" and same(screen.CanvasPanel_Settings:GetParent(),canvas),"settings canvas")
        local w=create("WBP_CommonPopupWindow")
        c={dialog=w,yes={hit=w.WBP_CommonButton_L.WBP_PalInvisibleButton},
            no={hit=w.WBP_CommonButton_R.WBP_PalInvisibleButton}}
        ui.prompt=c
        local slot=canvas:AddChild(w)
        slot:SetAnchors({Minimum={X=0,Y=0},Maximum={X=1,Y=1}})
        slot:SetOffsets({Left=0,Top=0,Right=0,Bottom=0})
        slot:SetZOrder(screen.CanvasPanel_Settings.Slot:GetZOrder()+1)
        w:SetOneButton(false)
        local sub=textBlock(ui.template.BP_PalTextBlock_Name)
        local font=sub.Font
        font.Size=math.floor(font.Size*0.85+0.5)
        sub:SetFont(font)
        sub:SetRenderOpacity(0.82)
        sub:SetJustification(1)
        sub:SetAutoWrapText(true)
        add(w.ScrollBox_Text,sub,w.BP_PalRichTextBlock_Message)
        c.sub=sub
    end
    c.dialog:SetVisibility(0)
    c.dialog:SetMainText(FText(message(ui.question.id)))
    local saving=ui.question.id=="save" or ui.question.id=="conflict"
    c.sub:SetText(FText(T("设置生效需要重新启动游戏","Restart the game for changes to take effect.")))
    c.sub:SetVisibility(saving and 3 or 1)
    c.dialog:OverrideLeftButtonText(FText(T("确认","Confirm")))
    c.dialog:OverrideRightButtonText(FText(T("取消","Cancel")))
    action(c.no,"no",back)
    action(c.yes,"yes",function()
        local q=ui.question;ui.question=nil;ui.focus=q.focus;q.fn()
    end)
    c.no.hit:SetUserFocus(ui.pc)
end
draw=function()
    if ui.busy then line(message(ui.busy=="drain" and "busy" or ui.busy));return end
    if ui.pick then line(T("选择按键","Choose a key"))
    elseif ui.edit then line(ui.notice and message(ui.notice) or T("按键详情","Binding details"))
    else line(message(ui.notice or (ui.invalid and "invalid" or "ready"))) end
    if ui.capture then
        line(ui.capture.armed and T("按下组合键。Esc 取消，Backspace 清除。","Press a chord. Esc cancels. Backspace clears.") or
            T("请先松开触发按键。","Release the opening key first."))
        bar({"back",T("取消","Cancel"),back})
    elseif ui.pick then pickList()
    elseif ui.edit then editPage()
    else groupPage() end
end
redraw=function(focus)
    if ui.question then
        ui.actions={};ui.first=nil;ui.want=nil;ui.field=nil;ui.selector=nil;ui.batch=nil
        PKM_Shift("reset")
        if ui.guide then ui.guide:SetVisibility(1) end
        confirm()
        return
    end
    if ui.prompt then ui.prompt.dialog:SetVisibility(1) end
    local id=ui.busy or (ui.capture and "capture") or
        (ui.pick and (ui.edit and "choose" or "filter"..ui.device)) or (ui.edit and ui.edit.row[10]) or ui.device
    local prev=ui.view
    local changed=not prev or prev.id~=id
    if prev and changed then
        if not prev.temporary then ui.offset[prev.id]=ui.scroll:GetScrollOffset() end
        prev.box:SetVisibility(1)
    end
    local v=ui.views[id]
    if not v then
        v={box=widget("VerticalBox"),id=id,temporary=id~="KM" and id~="GP"}
        ui.panel:AddChild(v.box)
        ui.views[id]=v
    end
    v.box:SetVisibility(4)
    v.n=0
    ui.view=v;ui.actions={};ui.first=nil;ui.want=nil;ui.field=nil;ui.batch=nil
    ui.selector=nil
    PKM_Shift("reset")
    ui.focus=focus or ui.focus
    draw()
    if ui.guide then ui.guide:SetVisibility(ui.selector and 3 or 1) end
    for i=v.n+1,#v do
        if v[i].live then v[i].w:SetVisibility(1);v[i].live=false end
    end
    local f=ui.want or ui.first
    if f and not (ui.field and ui.field:HasUserFocus(ui.pc)) then
        -- Explicit view restoration owns its offset. Let Slate follow the
        -- next user navigation, even across off-screen rows.
        if ui.follow then ui.scroll:SetScrollWhenFocusChanges(0) end
        f.hit:SetUserFocus(ui.pc)
        if ui.follow then ui.scroll:SetScrollWhenFocusChanges(ui.follow) end
    end
    if changed then ui.scroll:SetScrollOffset(ui.offset[id] or 0) end
end
local function capture()
    local c=ui.capture
    local code=sample()
    c.ticks=c.ticks+1
    if code<0 or c.ticks>=300 or (code&255)==27 then back();return end
    if not c.armed then
        if code==0 then c.armed=true;redraw() end
        return
    end
    local k=code&255
    if k==0 or k<8 then return end
    if not vk[k] then back();return end
    local target=(code&256~=0 and "CONTROL+" or "")..(code&512~=0 and "ALT+" or "")..
        (code&1024~=0 and "SHIFT+" or "")..vk[k]
    setKey(ui.edit,code==8 and "=" or target)
    ui.capture=nil;redraw("capture")
end
local function hex(s)
    if s=="" then return "-" end
    return (s:gsub(".",function(c) return string.format("%02X",c:byte()) end))
end
query=function(save)
    if ui.busy then return end
    local data=ui.lang
    if save then
        if not ui.revision or ui.language~=ui.lang or ui.invalid then ui.notice="changed";redraw();return end
        data=data.."\n"..ui.revision.."\n"
        for _,r in ipairs(ui.rows) do
            if dirty(r) then data=data..r.index.."\t"..r.target.."\t"..hex(r.alias).."\n" end
        end
    end
    if not submit(data) then
        -- Drain one previous worker. Never retry a save.
        if not save and not ui.draining then ui.busy="drain";redraw();return end
        ui.notice="error";redraw();return
    end
    ui.busy=save and "saving" or "busy"
    ui.notice=nil
    redraw()
end
local function readChoice()
    local value=PKM_Language("read")
    if value~="pending" then chosen=value end
    return value
end
local function updateLanguage()
    if ui.requested then
        local saved=readChoice()
        if saved=="pending" then return end
        local failed=ui.requested~=saved
        ui.requested=nil
        if failed then ui.notice="localeFailed";redraw("language");return end
        if ui.lang~=language() then
            remember()
            ui.lang=language()
            label(button,ui.lang)
            query(false)
            return true
        end
        if ui.notice=="localeFailed" then ui.notice=nil end
        redraw("language")
        return
    end
    if not ui.selector then return end
    local typing=ui.field and (ui.field:HasUserFocus(ui.pc) or ui.field:HasUserFocusedDescendants(ui.pc))
    if ui.guide then ui.guide:SetVisibility(typing and 1 or 3) end
    local nextMode=modes[ui.selector.Current+1]
    if PKM_Shift(typing and "reset" or "poll")==1 then nextMode=T("en","zh-Hans") end
    if nextMode and nextMode~=chosen then
        remember()
        if PKM_Language(nextMode)=="queued" then ui.requested=nextMode
        else ui.notice="localeFailed";redraw("language") end
    end
end
local function update()
    if not ok(screen) or not screen:IsVisible() or not ok(button) or not ok(ui.panel) or
       not ok(ui.panel:GetParent()) or not ok(ui.pc) then close();return end
    local k=ui.keys
    if not same(k,screen.KeySettings) or not same(k:GetParent(),ui.scroll) then close(true);return end
    if not k:IsVisible() then
        if ui.opening and ui.opening>0 then ui.opening=ui.opening-1;return end
        close(true);return
    end
    ui.opening=nil
    local device=k.Current==1 and "GP" or "KM"
    if k.VerticalBox_KM:IsVisible() then k.VerticalBox_KM:SetVisibility(1) end
    if k.VerticalBox_GP:IsVisible() then k.VerticalBox_GP:SetVisibility(1) end
    if device~=ui.device and not ui.question then
        remember()
        ui.filters[ui.device]=ui.key;ui.key=ui.filters[device]
        ui.device=device;ui.edit=nil;ui.pick=nil;ui.question=nil;ui.capture=nil
        redraw("search")
    end
    if ui.busy then
        local result=poll()
        if not result then return end
        if ui.busy=="drain" then
            ui.busy=nil;ui.draining=true;query(false);ui.draining=nil;return
        end
        local saved=ui.busy=="saving"
        ui.busy=nil
        if result:sub(1,1)=="!" then
            ui.notice=result=="!5" and "changed" or (result=="!7" or result=="!8") and "check" or "error"
            note("native helper "..result)
        elseif not import(result,saved) then ui.notice="changed"
        else ui.notice=saved and "saved" or nil end
        redraw()
        return
    end
    if ui.batch then fill() end
    if updateLanguage() then return end
    ui.ticks=ui.ticks+1
    if ui.ticks%12==0 then
        if ui.guide then guideLayout() end
        if measure() then remember();redraw() end
        if ui.field and not ui.edit then
            local text=ui.field:GetText():ToString()
            if text~=ui.search then ui.search=text;redraw() end
        end
    end
    local down=ui.pc:IsInputKeyDown({KeyName=FName("Gamepad_FaceButton_Right")}) or
               ui.pc:IsInputKeyDown({KeyName=FName("Escape")})
    local pressed=down and not ui.down
    ui.down=down
    if pressed then back();return end
    if ui.capture then capture() end
end
local function tick(active)
    if not ui or session~=active then return end
    local success,err=pcall(update)
    if not success then trouble(err);return end
    if ui then
        ExecuteWithDelay(ui.batch and 8 or (ui.capture or ui.selector) and 32 or 85,function()
            ExecuteInGameThread(function() tick(active) end)
        end)
    end
end
local function open()
    if ui then return end
    session=session+1
    ui=draft or {rows={},search="",collapsed={},focus="search"}
    draft=nil
    ui.lang=language();ui.ticks=0;ui.down=true
    mount()
    measure()
    -- A previous panel may have closed while a one-shot worker was finishing.
    poll()
    query(false)
    tick(session)
end

local pending
local generation=0
local function detach()
    close()
    if ok(button) then pcall(function() button:RemoveFromParent() end) end
    button,screen=nil,nil
end
local installed={}
local function listen(path,cb)
    if installed[path] then return true end
    local success,id=pcall(RegisterHook,path,function(context)
        pcall(function() cb(context:get()) end)
    end)
    installed[path]=success and id~=nil
    return installed[path]
end
local function launch(source)
    if ui and ok(source) then
        for _,name in ipairs({"Graphic","Sound","Game","Other","Key"}) do
            local m=screen["WBP_OptionSettings_MenuButton_"..name]
            if ok(m) and same(source,m.WBP_PalInvisibleButton) then close(true);return end
        end
        local c=ui.actions and ui.actions[source:GetAddress()]
        if c and same(c.hit,source) then
            local success,err=pcall(fire,c)
            if not success then trouble(err) end
        end
        return
    end
    if not ok(screen) or not ok(button) or not same(source,button.WBP_PalInvisibleButton) then return end
    if not screen:IsVisible() or not button:IsVisible() or not ok(button:GetParent()) then return end
    local anchor=screen.WBP_OptionSettings_MenuButton_Graphic
    if not ok(anchor) or not same(button:GetParent(),anchor:GetParent()) then return end
    readChoice()
    label(button,language())
    local success,err=pcall(open)
    if not success then trouble(err) end
end
local function attach(page)
    if not ok(page) or not page:IsVisible() or page:GetFullName():find("Default__",1,true) then return end
    if not ui then readChoice() end
    local parentButton=page.WBP_OptionSettings_MenuButton_Graphic
    if not ok(parentButton) then return end
    local list=parentButton:GetParent()
    if not ok(list) then return end
    if same(screen,page) and ok(button) and same(button:GetParent(),list) then label(button,language());return end
    if ok(screen) and ok(button) and not same(screen,page) and screen:IsVisible() then return end
    if not listen(base..":BP_OnClicked",launch) then return end
    local lib=StaticFindObject("/Script/UMG.Default__WidgetBlueprintLibrary")
    local pc=page:GetOwningPlayer()
    if not ok(lib) or not ok(pc) then return end
    local row=lib:Create(page,parentButton:GetClass(),pc)
    if not ok(row) or not ok(row.WBP_PalInvisibleButton) or not ok(row.BP_PalTextBlock_Name) then return end
    detach()
    local success=pcall(function()
        label(row,language())
        add(list,row,parentButton)
        label(row,language())
        assert(same(row:GetParent(),list))
    end)
    if not success then pcall(function() row:RemoveFromParent() end);return end
    screen,button=page,row
    note("options entry attached")
end
local function queue(page)
    if not ok(page) then return end
    generation=generation+1
    local ticket=generation
    pending=page
    ExecuteWithDelay(80,function()
        ExecuteInGameThread(function()
            if ticket~=generation then return end
            local current=pending
            pending=nil
            pcall(attach,current)
        end)
    end)
end
local function cancel(page)
    if same(page,pending) then pending=nil;generation=generation+1 end
end
local function bind()
    local keyClass=menuPath:gsub("WBP_OptionSettings","WBP_Key_Settings")
    listen(keyClass..":SwitchPanel",function(k)
        if ui and same(k,ui.keys) and ok(ui.panel) then
            k.VerticalBox_KM:SetVisibility(1)
            k.VerticalBox_GP:SetVisibility(1)
        end
    end)
    listen(menuPath..":OpenPanel",queue)
    listen(menuPath..":OnSetup",queue)
    listen(menuPath..":ClosePanel",function(page)
        cancel(page)
        if same(page,screen) then pcall(language);detach() end
    end)
    listen(menuPath..":Destruct",function(page)
        cancel(page)
        if same(page,screen) then detach() end
    end)
end
NotifyOnNewObject(menuPath,function(page)
    ExecuteInGameThread(function()
        pcall(bind)
        pcall(queue,page)
    end)
end)
ExecuteWithDelay(5000,function()
    ExecuteInGameThread(function()
        pcall(language)
        pcall(bind)
        local pages=FindAllOf("WBP_OptionSettings_C") or {}
        for _,page in ipairs(pages) do pcall(attach,page) end
    end)
end)
