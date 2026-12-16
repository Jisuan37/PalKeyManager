local menuPath="/Game/Pal/Blueprint/UI/UserInterface/MainMenu/Option/WBP_OptionSettings.WBP_OptionSettings_C"
local base="/Game/Pal/Blueprint/UI/System/Style/WBP_PalCommonButtonBase.WBP_PalCommonButtonBase_C"
-- Only the PKM-owned canvas and menu entry are edited. All native key rows
-- are read on the game thread. No key configuration setter or apply hook.
local submit,poll,sample=PKM_Request,PKM_Poll,PKM_Sample
if type(submit)~="function" or type(poll)~="function" then return end
local function ok(o) return o and o:IsValid() end
local function same(a,b) return ok(a) and ok(b) and a:GetAddress()==b:GetAddress() end
local function note(s) print("[PalKeyManager] "..s.."\n") end
local function object(path) return StaticFindObject("/Script/"..path) end
local function language()
    local lib=object("Engine.Default__KismetInternationalizationLibrary")
    local zh=ok(lib) and lib:GetCurrentLanguage():ToString():lower():sub(1,2)=="zh"
    if zh then PKM_Chinese() else PKM_English() end
    return zh and "zh-Hans" or "en"
end
local function label(b,lang)
    b.BP_PalTextBlock_Name:SetText(FText(lang=="en" and "Key Manager" or "按键管理"))
end
local screen,button,ui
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
local keys,vk,display,unreal={},{},{},{}
local function key(i,id,caption,ue)
    keys[#keys+1]=id
    vk[i]=id
    display[id]=caption or id
    unreal[ue or id]=id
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
    if chord=="=" then return T("继承","Inherit") end
    if chord=="OFF" then return T("已禁用","Disabled") end
    if chord=="" or chord=="None" then return "—" end
    local k=chord:match("[^+]+$") or chord
    local prefix=chord:sub(1,#chord-#k):gsub("CONTROL","Ctrl"):gsub("SHIFT","Shift"):gsub("ALT","Alt")
    return prefix..(display[k] or k:gsub("^Gamepad_",""):gsub("_"," "))
end
local function phase(r)
    return ({Active=T("已生效","Active"),Pending=T("待重启","Restart pending"),
        ReadOnly=T("仅可查看","Read only"),Unconfirmed=T("未确认","Unconfirmed"),
        Invalid=T("已失效","Invalid"),Inherited=T("继承","Inherited")})[r[11]] or "?"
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
    local all,plain={},{}
    local function check(r,k)
        if not k or k=="" or k=="OFF" or k=="?" then return end
        local bucket=r[4].."/"..k
        local base=r[4].."/"..(k:match("[^+]+$") or k)
        local function flag(b)
            if b and b~=r then b.risk=b.risk or r;r.risk=r.risk or b end
        end
        flag(all[bucket]);all[bucket]=r
        local list=plain[base] or {}
        for _,b in ipairs(list) do if b[1]=="Palium" or r[1]=="Palium" then flag(b) end end
        list[#list+1]=r;plain[base]=list
    end
    for _,r in ipairs(ui.rows) do r.risk=nil end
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
    local n=#rows
    local success=pcall(originalRows,rows)
    if not success then while #rows>n do table.remove(rows) end end
    ui.rows,ui.revision,ui.language,ui.invalid=rows,header[2],header[3],header[4]=="invalid"
    note("native rows="..n.." game="..(#rows-n).." "..header[3])
    return true
end


-- A fixed design surface inside a ScaleBox keeps the footer and the three
-- columns available at narrow resolutions. Pool only the current page.
local navy={R=0.006,G=0.022,B=0.057,A=1}
local dark={R=0.012,G=0.054,B=0.108,A=1}
local blue={R=0.022,G=0.136,B=0.248,A=1}
local accent={R=0.006,G=0.27,B=0.425,A=1}
local hot={R=0.025,G=0.42,B=0.61,A=1}
local warn={R=0.36,G=0.094,B=0.045,A=1}
local draw,close,query,back,ask,edit,stage
local function widget(kind)
    local o=StaticConstructObject(object("UMG."..kind),screen.WidgetTree)
    assert(ok(o),kind)
    return o
end
local function place(slot,x,y,w,h)
    slot:SetPosition({X=x,Y=y})
    slot:SetSize({X=w,Y=h})
end
local function mount()
    local canvas=button:GetParent():GetParent():GetParent():GetParent()
    assert(ok(canvas) and canvas:GetClass():GetFName():ToString()=="CanvasPanel","parent")
    local panel=widget("Border")
    ui.panel=panel
    local slot=canvas:AddChildToCanvas(panel)
    slot:SetAnchors({Minimum={X=0,Y=0},Maximum={X=1,Y=1}})
    slot:SetOffsets({Left=0,Top=0,Right=0,Bottom=0})
    slot:SetZOrder(185)
    panel:SetBrushColor(navy)
    local scale=widget("ScaleBox")
    panel:AddChild(scale)
    local size=widget("SizeBox")
    size:SetWidthOverride(1600);size:SetHeightOverride(900)
    scale:AddChild(size)
    ui.canvas=widget("CanvasPanel")
    size:AddChild(ui.canvas)
    ui.pc=screen:GetOwningPlayer()
    ui.lib=object("UMG.Default__WidgetBlueprintLibrary")
    ui.type=button.WBP_PalInvisibleButton:GetClass()
    ui.pool={}
end
local function remember()
    if not ui then return end
    if ui.field and ok(ui.field.obj) then
        local s=ui.field.obj:GetText():ToString()
        if ui.field.key=="alias" and ui.edit then ui.edit.alias=s
        elseif ui.field.key=="search" then ui.search=s end
    end
    for _,cell in ipairs(ui.pool) do
        if cell.live and cell.hit and cell.hit:HasUserFocus(ui.pc) then ui.focus=cell.id end
    end
end
local function field(id,x,y,w,h,s)
    local f=ui.field
    if not f then
        f={obj=widget("EditableTextBox")}
        ui.field=f
        f.slot=ui.canvas:AddChildToCanvas(f.obj)
        pcall(function()
            local font=button.BP_PalTextBlock_Name.Font
            f.obj:SetFont(font)
        end)
    end
    place(f.slot,x,y,w,h)
    f.obj:SetVisibility(0)
    if f.key~=id or f.obj:GetText():ToString()~=s then f.obj:SetText(FText(s)) end
    f.key=id;f.live=true
end
local function cell(id,x,y,w,h,text,action,color,points)
    ui.count=ui.count+1
    local c=ui.pool[ui.count]
    if not c then
        c={bg=widget("Border"),label=widget("TextBlock")}
        ui.pool[ui.count]=c
        c.slot=ui.canvas:AddChildToCanvas(c.bg)
        c.bg:AddChild(c.label)
        c.label:SetFont(button.BP_PalTextBlock_Name.Font)
        c.label:SetJustification(1)
        c.label:SetAutoWrapText(false)
        c.bg:SetHorizontalAlignment(0)
        c.bg:SetVerticalAlignment(2)
    end
    c.action,c.id,c.live,c.color=action,id,true,color or (action and blue or dark)
    place(c.slot,x,y,w-4,h-4)
    c.bg:SetVisibility(3)
    c.bg:SetBrushColor(c.color)
    c.label.Font.Size=points or 20
    c.label:SetFont(c.label.Font)
    -- Measure the actual localized glyphs. Slate's automatic wrapping can
    -- otherwise put a second line below the fixed-height click target.
    c.label:SetText(FText(text))
    c.label:ForceLayoutPrepass()
    local width=c.label:GetDesiredSize().X
    if width>w-20 then
        local point=math.max(15,math.floor((points or 20)*(w-20)/width))
        c.label.Font.Size=point
        c.label:SetFont(c.label.Font)
        c.label:ForceLayoutPrepass()
        width=c.label:GetDesiredSize().X
        if width>w-20 then
            local n=math.max(1,math.floor(utf8.len(text)*(w-28)/width)-1)
            c.label:SetText(FText(limit(text,n)))
        end
    end
    if action then
        if not c.hit then
            c.hit=ui.lib:Create(screen,ui.type,ui.pc)
            c.hitSlot=ui.canvas:AddChildToCanvas(c.hit)
        end
        place(c.hitSlot,x,y,w-4,h-4)
        c.hit:SetVisibility(0)
        ui.actions[c.hit:GetAddress()]=c
        if ui.focus==id then ui.focusCell=c end
        if not ui.first then ui.first=c end
    elseif c.hit then c.hit:SetVisibility(1) end
    return c
end
local function refreshFocus()
    for i=1,ui.count do
        local c=ui.pool[i]
        if c.action then
            local focused=c.hit:HasUserFocus(ui.pc)
            local now=focused or c.hit:IsHovered()
            if now~=c.hot then c.bg:SetBrushColor(now and hot or c.color);c.hot=now end
            if focused then ui.focus=c.id end
        end
    end
end
local function render()
    ui.count=0;ui.actions={};ui.first=nil;ui.focusCell=nil
    if ui.field then ui.field.live=false end
    draw()
    if ui.field and not ui.field.live then ui.field.obj:SetVisibility(1);ui.field.key=nil end
    for i,c in ipairs(ui.pool) do
        c.hot=false
        if i>ui.count and c.live then
            c.live=false;c.bg:SetVisibility(1)
            if c.hit then c.hit:SetVisibility(1) end
        end
    end
    local f=ui.focusCell or ui.first
    if f and not (ui.field and ui.field.live and ui.field.obj:HasUserFocus(ui.pc)) then
        f.hit:SetUserFocus(ui.pc)
    end
    refreshFocus()
end
local function redraw(focus)
    if not ui then return end
    ui.focus=focus or ui.focus
    render()
end
local function trouble(err)
    note("panel error "..tostring(err):sub(1,240))
    close()
end
close=function()
    local old=ui
    ui=nil
    if old and ok(old.panel) then pcall(function() old.panel:RemoveFromParent() end) end
    if old and ok(button) then pcall(function() button.WBP_PalInvisibleButton:SetUserFocus(old.pc) end) end
end
local function fire(c)
    if not c or not c.action or ui.busy then return end
    remember()
    ui.focus=c.id
    c.action()
end
local function shortcut(id,x,y,w,text,act,color)
    cell(id,x,y,w,64,text,act,color,19)
end
local function groupPage()
    clashes()
    local groups,order,rows={},{},{}
    local search=ui.search:lower()
    for _,r in ipairs(ui.rows) do
        local src,k=r[1],planned(r)
        if r[4]==ui.device and (not ui.risks or r.risk) and
            (not ui.key or k:match("[^+]+$")==ui.key or r[7]:match("[^+]+$")==ui.key or r.alt==ui.key) and
            (search=="" or table.concat({src,title(r),r[5],r[2],pretty(k),pretty(r[7]),pretty(r.alt or "")}," "):lower():find(search,1,true)) then
            if not groups[src] then groups[src]={};order[#order+1]=src end
            table.insert(groups[src],r)
        end
    end
    for _,source in ipairs(order) do
        local items=groups[source]
        rows[#rows+1]={src=source,count=#items}
        if not ui.collapsed[source] then
            for _,r in ipairs(items) do rows[#rows+1]=r end
        end
    end
    local pages=math.max(1,math.ceil(#rows/8))
    ui.page=math.min(ui.page,pages)
    local function toggle(device) ui.device=device;ui.page=1;redraw() end
    shortcut("km",32,88,225,T("键鼠","Keys / mouse"),function() toggle("KM") end,ui.device=="KM" and accent or blue)
    shortcut("gp",257,88,165,T("手柄","Gamepad"),function() toggle("GP") end,ui.device=="GP" and accent or blue)
    shortcut("search",422,88,126,T("搜索","Search"),function() ui.page=1;redraw() end)
    field("search",552,91,333,53,ui.search)
    shortcut("clear",894,88,112,T("清空","Clear"),function()
        ui.search="";ui.key=nil;ui.risks=false;ui.page=1;redraw()
    end)
    shortcut("filter",1006,88,286,ui.key and T("筛选  ","Filter  ")..pretty(ui.key) or T("按键筛选","Filter by key"),function()
        ui.pick=1;redraw("allkeys")
    end,ui.key and accent or blue)
    shortcut("risk",1292,88,280,T("只看冲突","Conflicts only")..(ui.risks and "  ✓" or ""),function()
        ui.risks=not ui.risks;ui.page=1;redraw()
    end,ui.risks and accent or blue)
    cell("",32,162,656,52,T("功能","Action"),nil,accent)
    cell("",688,162,374,52,T("原始按键","Original key"),nil,accent)
    cell("",1062,162,510,52,T("自定义按键","Custom key"),nil,accent)
    for i=1,8 do
        local r=rows[(ui.page-1)*8+i]
        if not r then break end
        local y=214+(i-1)*61
        if r.src then
            local src=r.src
            cell("group/"..src,32,y,1540,61,(ui.collapsed[src] and "+  " or "−  ")..limit(src,64).."    "..r.count,function()
                ui.collapsed[src]=not ui.collapsed[src];redraw()
            end,blue,20)
        else
            cell("",32,y,656,61,limit(title(r),23),nil,dark,19)
            local original=pretty(r[7])..(r.alt and r.alt~="" and (" / "..pretty(r.alt)) or "")
            cell("",688,y,374,61,limit(original,30),nil,dark,17)
            local text=(dirty(r) and "* " or "")..(r.risk and "! " or "")
            if r[10]=="label" then text=text..T("重命名","Rename")
            elseif r[10]=="view" or r[10]=="reset" then text=text..T("详情","Details")
            else text=text..pretty(r.target) end
            cell(r.uid,1062,y,510,61,text..(r.target=="=" and r[11]=="Inherited" and not dirty(r) and "" or "   ·   "..phase(r)),function() edit(r) end,r.risk and warn or blue,17)
        end
    end
    if #rows==0 then cell("",32,230,1540,120,T("没有匹配项","No matches"),nil,navy) end
    shortcut("prev",32,716,210,T("上一页","Previous"),function() ui.page=(ui.page-2)%pages+1;redraw() end)
    cell("",242,716,160,64,ui.page.."  /  "..pages,nil,navy)
    shortcut("next",402,716,210,T("下一页","Next"),function() ui.page=ui.page%pages+1;redraw() end)
    cell("",612,716,960,64,T("待应用  ","Staged  ")..changes()..T("     !  可能冲突，点击右列查看原因","     !  Potential conflict. Select a custom key for details."),nil,navy,17)
    shortcut("reset",32,806,255,T("全部恢复","Restore all"),function()
        ask("reset",function()
            for _,r in ipairs(ui.rows) do
                if r[10]~="view" then r.target="=";r.alias="" end
            end
            redraw("apply")
        end)
    end)
    shortcut("cancel",1100,806,230,T("取消","Cancel"),back)
    shortcut("apply",1330,806,242,T("应用","Apply"),function()
        if changes()==0 then return end
        local risk=false
        for _,r in ipairs(ui.rows) do if dirty(r) and r.target~=r[9] and r.risk then risk=true end end
        ask(risk and "conflict" or "save",function() query(true) end)
    end,accent)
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
    local pages=math.ceil(#keys/30)
    local function selectKey(k)
        ui.pick=nil
        if ui.edit then
            setKey(ui.edit,prefix(ui.edit)..k);redraw("list")
        else
            ui.key=k;ui.page=1;redraw("filter")
        end
    end
    cell("",32,110,1536,76,T("列表选键   ·   无需按下对应按键","Choose a key without pressing it"),nil,navy)
    for i=1,30 do
        local k=keys[(ui.pick-1)*30+i]
        if k then
            cell("pick/"..k,32+(i-1)%6*256,205+math.floor((i-1)/6)*92,256,90,pretty(k),function() selectKey(k) end)
        end
    end
    shortcut("prev",32,714,240,T("上一页","Previous"),function() ui.pick=(ui.pick-2)%pages+1;redraw() end)
    cell("",272,714,160,64,ui.pick.." / "..pages,nil,navy)
    shortcut("next",432,714,240,T("下一页","Next"),function() ui.pick=ui.pick%pages+1;redraw() end)
    if not ui.edit then shortcut("allkeys",850,714,300,T("全部按键","All keys"),function() selectKey(nil) end) end
    shortcut("back",1310,806,260,T("取消","Cancel"),back)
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
    cell("",32,98,1540,74,limit(r[1].."   /   "..r[5],82),nil,blue,22)
    cell("",32,176,1540,88,phase(r).."    "..r[12],nil,dark,19)
    cell("",32,268,770,80,T("原始按键     ","Original key     ")..pretty(r[7])..(r.alt and r.alt~="" and " / "..pretty(r.alt) or ""),nil,dark)
    cell("",802,268,770,80,T("自定义按键     ","Custom key     ")..pretty(e.target),nil,blue)
    if can then
        shortcut("list",32,365,295,T("列表选键","Choose from list"),function() ui.pick=1;redraw("pick/A") end,accent)
        for i,a in ipairs({"ctrl","alt","shift"}) do
            shortcut(a,327+(i-1)*135,365,135,a:sub(1,1):upper()..a:sub(2),function()
                e[a]=not e[a]
                if e.target~="=" and e.target~="OFF" then e.target=prefix(e)..e.target:match("[^+]+$") end
                redraw()
            end,e[a] and accent or blue)
        end
        shortcut("capture",732,365,266,T("录入按键","Capture key"),function()
            ui.capture={ticks=0};ui.notice=nil;redraw("back")
        end)
        shortcut("inherit",998,365,285,T("继承原值","Inherit"),function() setKey(e,"=");redraw() end)
        shortcut("off",1283,365,289,T("禁用此动作","Disable action"),function() setKey(e,"OFF");redraw() end)
        cell("",32,438,1540,68,T("可能触发其他模组。尤其是 F5 至 F10，请优先从列表选取。鼠标键仅从列表选择。",
            "Other mods can still fire. Prefer the list for F5 to F10 and mouse buttons."),nil,navy,18)
    end
    if can or labelOnly then
        cell("",32,514,440,72,labelOnly and T("重命名  ·  留空恢复编号","Rename · clear for number") or T("显示别名（可选）","Alias (optional)"),nil,blue,18)
        field("alias",480,518,860,60,e.alias)
        shortcut("erase",1350,516,222,T("清除","Clear"),function() e.alias="";redraw() end)
    end
    local old=r.target
    r.target=e.target;clashes()
    if r.risk then
        cell("",32,600,1540,94,T("可能冲突     ","May conflict with     ")..limit(r.risk[1].." / "..title(r.risk),68),nil,warn,19)
    end
    r.target=old
    if can or labelOnly or r[10]=="reset" then
        shortcut("restore",32,806,260,T("恢复","Restore"),function() e.alias="";setKey(e,"=");stage() end)
    end
    shortcut("back",1032,806,260,T("取消","Cancel"),back)
    if can or labelOnly then shortcut("stage",1292,806,280,T("暂存","Stage"),stage,accent) end
end
local function message(id)
    local messages={
        conflict=T("有可能重叠的按键。仍要保存并在重启后应用吗？","Some keys may overlap. Save and apply after restart?"),
        save=T("保存本次修改？改键需完整重启游戏，别名立即生效。","Save staged edits? Key changes need a full restart. Labels update immediately."),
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
        ready=T("点击右列编辑或查看详情","Select the right column to edit or inspect")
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
draw=function()
    cell("",32,12,400,68,T("按键管理","Key Manager"),nil,navy,30)
    cell("",432,12,914,68,message(ui.busy or ui.notice or (ui.invalid and "invalid" or "ready")),nil,navy,17)
    if ui.busy then return end
    if ui.question then
        cell("",130,270,1340,180,message(ui.question.id),nil,dark,24)
        shortcut("no",475,510,320,T("取消","Cancel"),back)
        shortcut("yes",805,510,320,T("确认","Confirm"),function()
            local q=ui.question;ui.question=nil;ui.focus=q.focus;q.fn()
        end,accent)
    elseif ui.capture then
        cell("",120,250,1360,165,ui.capture.armed and T("按下组合键。Esc 取消，Backspace 清除。","Press a chord. Esc cancels. Backspace clears.") or
            T("请先松开触发按键。","Release the opening key first."),nil,dark,24)
        shortcut("back",630,530,340,T("取消","Cancel"),back)
    elseif ui.pick then pickList()
    elseif ui.edit then editPage()
    else
        shortcut("refresh",1346,12,226,T("刷新","Refresh"),function() query(false) end)
        groupPage()
    end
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
    if not submit(data) then ui.notice="error";redraw();return end
    ui.busy=save and "saving" or "busy"
    ui.notice=nil
    redraw()
end
local function update()
    if not ok(screen) or not screen:IsVisible() or not ok(button) or not ok(ui.panel) or
       not ok(ui.panel:GetParent()) or not ok(ui.pc) then close();return end
    if ui.busy then
        local result=poll()
        if not result then return end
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
    ui.ticks=ui.ticks+1
    if ui.ticks%6==0 then
        local lang=language()
        if ui.lang~=lang then
            remember()
            ui.capture=nil;ui.lang=lang;label(button,lang);query(false);return
        end
        if ui.field and ui.field.live and ui.field.key=="search" then
            local text=ui.field.obj:GetText():ToString()
            if text~=ui.search then ui.search=text;ui.page=1;redraw() end
        end
    end
    local down=ui.pc:IsInputKeyDown({KeyName=FName("Gamepad_FaceButton_Right")}) or
               ui.pc:IsInputKeyDown({KeyName=FName("Escape")})
    local pressed=down and not ui.down
    ui.down=down
    if pressed then back();return end
    if ui.capture then capture() else refreshFocus() end
end
local function tick(active)
    if not ui or ui~=active then return end
    local success,err=pcall(update)
    if not success then trouble(err);return end
    if ui then
        ExecuteWithDelay(ui.capture and 32 or 85,function()
            ExecuteInGameThread(function() tick(active) end)
        end)
    end
end
local function open()
    if ui then return end
    ui={lang=language(),rows={},page=1,device="KM",search="",collapsed={},ticks=0,focus="km",down=true}
    mount()
    -- A previous panel may have closed while a one-shot worker was finishing.
    poll()
    query(false)
    tick(ui)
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
local function followLanguage(page,row,tag)
    if not same(page,screen) or not same(row,button) then return end
    ExecuteWithDelay(750,function() ExecuteInGameThread(function()
        if not same(page,screen) or not same(row,button) or not page:IsVisible() then return end
        local success,current=pcall(language)
        if success and current~=tag then label(row,current);tag=current end
        followLanguage(page,row,tag)
    end) end)
end
local function launch(source)
    if ui and ok(source) then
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
    label(button,language())
    local success,err=pcall(open)
    if not success then trouble(err) end
end
local function attach(page)
    if not ok(page) or not page:IsVisible() or page:GetFullName():find("Default__",1,true) then return end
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
        assert(ok(list:AddChild(row)))
        label(row,language())
        assert(same(row:GetParent(),list))
    end)
    if not success then pcall(function() row:RemoveFromParent() end);return end
    screen,button=page,row
    followLanguage(page,row,language())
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
    listen(menuPath..":OpenPanel",queue)
    listen(menuPath..":OnSetup",queue)
    listen(menuPath..":ClosePanel",function(page)
        cancel(page)
        if same(page,screen) then pcall(language);detach() end
    end)
    listen(menuPath..":Destruct",function(page)
        cancel(page)
        if same(page,screen) then ui,screen,button=nil,nil,nil end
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
