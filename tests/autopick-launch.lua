-- Project-owned four-launch AutoPick2 isolation fixture.
-- Installed only in the DSH Fork's private lab PKMInspector; never shipped.
local function log(s) print("[Lab2] "..s.."\n") end
local function valid(o) return o and o:IsValid() end
local function name(o) return o:GetFName():ToString() end
local here=debug.getinfo(1,"S").source:sub(2):gsub("\\","/"):match("^(.*)/game/Mods/NativeMods/UE4SS/Mods/PKMInspector/Scripts/main.lua$")
local guardRepo,guardDate
if here then guardRepo,guardDate=here:match("^(.*)/LocalSessions/(%d%d%d%d%-%d%d%-%d%d)/work/lab$") end
if not guardRepo or not guardDate or guardRepo:find("%.%.")
    or not (guardRepo:match("/PalKeyManager$") or guardRepo:match("/PalKeyManager%-DSH$"))
    or (guardDate~="2026-12-16" and guardDate~="2026-12-17") then
    log("autopick lab path guard")
    return
end
local function readFile(path)
    local f=io.open(path,"rb")
    if not f then return nil end
    local s=f:read("*a");f:close()
    return s
end
local function writeFile(path,text)
    local f=assert(io.open(path,"wb"))
    f:write(text);f:close()
end
local stageText=readFile(here.."/autopick-stage.txt")
local stage=tonumber(stageText and stageText:match("^%s*(%d+)%s*$") or "")
local driverText=readFile(here.."/game/driver-name.txt")
local driverName=driverText and driverText:match("^%s*([%w_%.%-]+)%s*$") or "driver.txt"
if not stage or stage<0 or stage>3 then
    log("autopick fixture disabled")
    return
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
    local mods=assert(readFile(here.."/game/Mods/NativeMods/UE4SS/Mods/mods.txt"),"lab mods.txt")
    assert(mods:match("(%c)AutoPick2%s*:%s*1"),"autopick lab enablement")
end
local aborted=false
local function fail(message)
    if aborted then return end
    aborted=true
    local text=tostring(message)
    log("error "..text)
    pcall(writeFile,here.."/autopick-error.txt",text.."\n")
end
local function schedule(ms,fn)
    ExecuteWithDelay(ms,function() ExecuteInGameThread(function()
        if aborted then return end
        local ok,err=pcall(function() guard();fn() end)
        if not ok then fail(err) end
    end) end)
end
local function poll(label,tries,step,check,done)
    local function advance(left)
        schedule(step,function()
            if check() then done();return end
            if left<=0 then fail("timeout "..label);return end
            advance(left-1)
        end)
    end
    advance(tries)
end
local function peekState()
    local game=FindFirstOf("GameInstance")
    if not valid(game) or name(game:GetClass())~="BP_PalGameInstance_C" then return nil,"none" end
    local controller=FindFirstOf("PlayerController")
    local world=controller and controller:GetWorld()
    local map=valid(world) and world:GetFullName() or "none"
    return game,map
end
local function state()
    local game,map=peekState()
    assert(game,"wrong instance")
    return game,map
end
local opt,keys,outer,inner,entry
local dismissedLoginDialogs=0
local function cls(w) return name(w:GetClass()) end
local function visit(w,fn)
    if not valid(w) or not w:IsVisible() then return end
    local id=cls(w)
    if id=="VerticalBox" or id=="HorizontalBox" or id=="SizeBox" or id=="ScaleBox" or id=="Overlay" then
        for i=0,w:GetChildrenCount()-1 do visit(w:GetChildAt(i),fn) end
    elseif id=="WBP_OptionSettings_ListContent_C" then
        fn(w,w.BP_PalTextBlock_Name:GetText():ToString())
    elseif id=="WBP_CommonButton_C" then fn(w,w.Text_Main:GetText():ToString())
    elseif id=="WBP_CommonPopupWindow_C" then
        visit(w.WBP_CommonButton_L,fn);visit(w.WBP_CommonButton_R,fn)
    elseif id=="PalEditableTextBox" or id=="EditableTextBox" or id=="EditableText" or id=="BP_PalTextBlock_C" then
        fn(w,w:GetText():ToString())
    end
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
local function disabled(text)
    local b=item(text)
    assert(not b.Text_Main:GetIsEnabled() and not b.WBP_PalInvisibleButton:IsVisible(),"active "..text)
    return b
end
local function originalPage()
    opt.WBP_OptionSettings_MenuButton_Key.WBP_PalInvisibleButton:BP_OnClicked()
    assert(inner:GetChildrenCount()==2,"return to original")
end
local function findEntry()
    local pages=FindAllOf("WBP_OptionSettings_C") or {}
    for _,page in ipairs(pages) do
        local anchor=page.WBP_OptionSettings_MenuButton_Graphic
        local list=valid(anchor) and anchor:GetParent()
        if valid(list) then
            for i=0,list:GetChildrenCount()-1 do
                local b=list:GetChildAt(i)
                if valid(b) and name(b:GetClass())=="WBP_OptionSettings_MenuButton_C" then
                    local title=b.BP_PalTextBlock_Name:GetText():ToString()
                    if title:find("Key Manager",1,true) or title:find("按键管理",1,true) then
                        assert(i==5 and list:GetChildrenCount()==6,"entry position")
                        return b
                    end
                end
            end
        end
    end
end
local function entryReady()
    local page=FindFirstOf("WBP_OptionSettings_C")
    if not valid(page) or not page:IsVisible() then return false end
    local anchor=page.WBP_OptionSettings_MenuButton_Graphic
    local list=valid(anchor) and anchor:GetParent()
    if not valid(list) or list:GetChildrenCount()~=6 then return false end
    for i=0,list:GetChildrenCount()-1 do
        local b=list:GetChildAt(i)
        if valid(b) and name(b:GetClass())=="WBP_OptionSettings_MenuButton_C" then
            local title=b.BP_PalTextBlock_Name:GetText():ToString()
            if title:find("Key Manager",1,true) or title:find("按键管理",1,true) then return true end
        end
    end
    return false
end
local titleChecks=0
local titleKnownLoginTexts={
    "登录失败。 AutoLogin failed. Not logged in or no connection.",
    "网络错误发生。 当前无法使用多人游玩功能。 ConnectLoginNoEAS(0) failed due to the platform OSS giving an empty auth token",
    "網路錯誤發生。 當前無法使用多人遊玩功能。 ConnectLoginNoEAS(0) failed due to the platform OSS giving an empty auth token"
}
local titleTextFields={"MainText","MainMessage","Message","MessageText","Body","BodyText","Title","TitleText","Text","DialogText","Content"}
local titleTextMethods={"GetMainText","GetMessageText","GetMessage","GetText","GetTitleText","GetTitle"}
local function titleAdd(parts,s)
    if type(s)=="string" and s~="" and #parts<400 then parts[#parts+1]=s end
end
local function titleValueText(v,depth)
    depth=depth or 0
    if type(v)=="string" then return v end
    if v==nil or depth>2 then return nil end
    local tv=type(v)
    if tv~="table" and tv~="userdata" then return nil end
    local ok,r=pcall(function() return v:ToString() end)
    if ok and type(r)=="string" then return r end
    if ok and r~=nil and r~=v then
        local s=titleValueText(r,depth+1)
        if s then return s end
    end
    local ok2,r2=pcall(function() return v:GetText() end)
    if ok2 and r2~=nil and r2~=v then
        local s=titleValueText(r2,depth+1)
        if s then return s end
    end
    return nil
end
local function titleCollectObject(obj,parts)
    if obj==nil then return end
    local tv=type(obj)
    if tv~="table" and tv~="userdata" then return end
    for _,f in ipairs(titleTextFields) do
        local ok,v=pcall(function() return obj[f] end)
        if ok and v~=nil then
            local s=titleValueText(v)
            if s then titleAdd(parts,s) end
        end
    end
    for _,m in ipairs(titleTextMethods) do
        local ok,v=pcall(function() return obj[m](obj) end)
        if ok and v~=nil then
            local s=titleValueText(v)
            if s then titleAdd(parts,s) end
        end
    end
end
local function titleCollectProperty(param,prop,parts)
    if prop==nil then return end
    if type(prop)=="string" then
        titleAdd(parts,prop)
        local ok,v=pcall(function() return param[prop] end)
        if ok and v~=nil then
            local s=titleValueText(v)
            if s then titleAdd(parts,s) end
        end
        return
    end
    local tv=type(prop)
    if tv~="table" and tv~="userdata" then return end
    local ok1,v1=pcall(function() return prop:GetValue() end)
    if ok1 and v1~=nil then
        local s=titleValueText(v1)
        if s then titleAdd(parts,s) end
    end
    local ok2,v2=pcall(function() return prop:GetValue(param) end)
    if ok2 and v2~=nil then
        local s=titleValueText(v2)
        if s then titleAdd(parts,s) end
    end
    local s=titleValueText(prop)
    if s then titleAdd(parts,s) end
end
local function titleCollectParameter(w,parts)
    local ok,param=pcall(function() return w.Parameter end)
    if not ok or param==nil then return end
    local tv=type(param)
    if tv~="table" and tv~="userdata" then return end
    if tv~="table" then
        local okv,isv=pcall(function() return valid(param) end)
        if not (okv and isv) then return end
    end
    titleCollectObject(param,parts)
    pcall(function()
        local cls=param:GetClass()
        if cls~=nil then
            cls:ForEachProperty(function(prop) titleCollectProperty(param,prop,parts) end)
        end
    end)
    if tv=="table" then
        for _,v in pairs(param) do
            if type(v)=="string" then
                titleAdd(parts,v)
            elseif type(v)=="table" or type(v)=="userdata" then
                local s=titleValueText(v)
                if s then titleAdd(parts,s) end
            end
        end
    end
end
local function titleCollectWidgetTree(w,parts)
    local roots={}
    local ok1,r1=pcall(function() return w.WidgetTree and w.WidgetTree.RootWidget end)
    if ok1 and r1~=nil then roots[#roots+1]=r1 end
    local ok2,r2=pcall(function() return w.WBP_CommonPopupWindow and w.WBP_CommonPopupWindow.WidgetTree and w.WBP_CommonPopupWindow.WidgetTree.RootWidget end)
    if ok2 and r2~=nil then roots[#roots+1]=r2 end
    local stack={}
    for _,r in ipairs(roots) do stack[#stack+1]=r end
    local visited={}
    local steps=0
    while #stack>0 and steps<2000 do
        local node=table.remove(stack)
        steps=steps+1
        if node~=nil and not visited[node] then
            visited[node]=true
            local okv,isv=pcall(function() return valid(node) end)
            if okv and isv then
                titleCollectObject(node,parts)
                local okt,rt=pcall(function() return node:GetText() end)
                if okt and rt~=nil then
                    local s=titleValueText(rt)
                    if s then titleAdd(parts,s) end
                end
                local oktc,c=pcall(function() return node:GetChildrenCount() end)
                if oktc and type(c)=="number" then
                    for i=0,c-1 do
                        local okc,ch=pcall(function() return node:GetChildAt(i) end)
                        if okc and ch~=nil then stack[#stack+1]=ch end
                    end
                end
            end
        end
    end
end
local function knownLoginDialog(w)
    local parts={}
    titleCollectObject(w,parts)
    titleCollectParameter(w,parts)
    titleCollectWidgetTree(w,parts)
    local text=table.concat(parts," | ")
    local function normalize(s)
        s=s:gsub("\r"," ")
        s=s:gsub("%s+"," ")
        s=s:gsub("%s*。%s*","。")
        s=s:gsub("%s*，%s*","，")
        s=s:gsub("^%s+",""):gsub("%s+$","")
        return s
    end
    local normalized=normalize(text)
    if normalized:find("?",1,true) or normalized:find("？",1,true) then
        if #text>240 then text=text:sub(1,240).."..." end
        return false,text,"question"
    end
    local matched=nil
    for _,known in ipairs(titleKnownLoginTexts) do
        if normalized==normalize(known) then matched=known; break end
    end
    local okp,popup=pcall(function() return w.WBP_CommonPopupWindow end)
    if not okp or popup==nil then
        if #text>240 then text=text:sub(1,240).."..." end
        return false,text,"buttons-unreadable"
    end
    local function shown(field)
        local ok,b=pcall(function() return popup[field] end)
        if not ok or b==nil then return false end
        local okv,vis=pcall(function() return b:IsVisible() end)
        return okv and vis==true
    end
    local function label(field)
        local ok,b=pcall(function() return popup[field] end)
        if not ok or b==nil then return nil end
        for _,get in ipairs({
            function() return b.Text_Main:GetText():ToString() end,
            function() return b.BP_PalTextBlock_Name:GetText():ToString() end}) do
            local okName,name=pcall(get)
            if okName and type(name)=="string" and name~="" then return normalize(name) end
        end
        return nil
    end
    if not shown("WBP_CommonButton_L") or not shown("WBP_CommonButton_R") then
        if #text>240 then text=text:sub(1,240).."..." end
        return false,text,"buttons-unreadable"
    end
    local left=label("WBP_CommonButton_L")
    local right=label("WBP_CommonButton_R")
    if left==nil or right==nil then
        if #text>240 then text=text:sub(1,240).."..." end
        return false,text,"buttons-unreadable"
    end
    local function allowed(value, values)
        for _,item in ipairs(values) do if value==item then return true end end
        return false
    end
    local leftOk=allowed(left,{"OK","确定","确认"})
    local rightOk=allowed(right,{"否","取消","关闭","No","Cancel","Close"})
    if not leftOk or not rightOk then
        if #text>240 then text=text:sub(1,240).."..." end
        return false,text,"buttons["..left.."|"..right.."]"
    end
    if matched==nil then
        if #text>240 then text=text:sub(1,240).."..." end
        return false,text,"no-pattern"
    end
    if #text>240 then text=text:sub(1,240).."..." end
    return true,text,matched
end
local function titleIsLoginMap(m)
    if type(m)~="string" then return false end
    local p="/Game/Pal/Maps/Login/PL_Login"
    local pos=m:find(p,1,true)
    if not pos then return false end
    local c=m:sub(pos+#p,pos+#p)
    if c~="" and c:match("[%w_]") then return false end
    return true
end
local function titleClassName(w)
    local okc,c=pcall(function() return w:GetClass() end)
    if okc and c~=nil then
        if type(c)=="string" then return c end
        local okf,f=pcall(function() return c:GetFName():ToString() end)
        if okf and type(f)=="string" and f~="" then return f end
        local okn,n=pcall(function() return c:GetFullName() end)
        if okn and type(n)=="string" and n~="" then return n end
        local okt,t=pcall(function() return c:ToString() end)
        if okt and type(t)=="string" and t~="" then return t end
    end
    return "unknown"
end
local function titleObjectName(w)
    local okf,f=pcall(function() return w:GetFName():ToString() end)
    if okf and type(f)=="string" and f~="" then return f end
    local okt,t=pcall(function() return w:ToString() end)
    if okt and type(t)=="string" and t~="" then return t end
    return "unknown"
end
local function titleDialogLabel(w)
    return titleClassName(w).."/"..titleObjectName(w)
end
local titleDiagnosticLast=""
local function titleDiagnostic(msg)
    if msg~=titleDiagnosticLast or titleChecks==1 or titleChecks%20==0 then
        titleDiagnosticLast=msg
        log(msg)
    end
end
local function titleReady()
    titleChecks=titleChecks+1
    local game,map=peekState()
    local mapText=tostring(map)
    if titleChecks==5 or titleChecks%20==0 then
        log("title probe n="..titleChecks.." game="..tostring(valid(game)).." map="..tostring(map))
    end
    local loginMap=titleIsLoginMap(mapText)
    local visibleDialogs={}
    for _,w in ipairs(FindAllOf("WBP_PalDialog_C") or {}) do
        local okv,vis=pcall(function() return valid(w) and w:IsVisible() end)
        if okv and vis then visibleDialogs[#visibleDialogs+1]=w end
    end
    if #visibleDialogs>0 then
        local confirmed=0
        local unidentified=0
        local details={}
        for _,w in ipairs(visibleDialogs) do
            local label=titleDialogLabel(w)
            if not loginMap then
                unidentified=unidentified+1
                details[#details+1]=label.." status=unidentified reason=non-login-map confirmed=0"
            else
                local known,text,matched=knownLoginDialog(w)
                if not known then
                    unidentified=unidentified+1
                    local snippet=text~="" and (" text=\""..text.."\"") or " text=<none>"
                    details[#details+1]=label.." status=unidentified reason=unknown-dialog detail="..tostring(matched).." confirmed=0"..snippet
                else
                    local okc=pcall(function() w:OnShortcutConfirm() end)
                    if okc then
                        confirmed=confirmed+1
                    else
                        unidentified=unidentified+1
                        details[#details+1]=label.." status=identified reason=confirm-failed pattern="..tostring(matched).." confirmed=0"
                    end
                end
            end
        end
        if confirmed>0 then
            dismissedLoginDialogs=dismissedLoginDialogs+confirmed
            log("dismissed known offline login dialog count="..confirmed.." total="..dismissedLoginDialogs)
        end
        if unidentified>0 then
            titleDiagnostic("title dialog guard map="..mapText.." login_map="..tostring(loginMap).." visible="..#visibleDialogs.." known_confirmed="..confirmed.." unidentified="..unidentified.." "..table.concat(details," ; "))
        end
        return false
    end
    if not mapText:find("/Title/PL_Title",1,true) then return false end
    for _,w in ipairs(FindAllOf("WBP_TitleMenu_C") or {}) do
        local ok,ready=pcall(function()
            return valid(w:GetOwningPlayer()) and w:IsVisible()
        end)
        if ok and ready then return true end
    end
    return false
end
local worldChecks=0
local function worldReady()
    worldChecks=worldChecks+1
    local game,map=peekState()
    if worldChecks==1 or worldChecks%20==0 then log("world probe n="..worldChecks.." map="..tostring(map)) end
    if not game then return false end
    if not map:find("/MainWorld",1,true) then return false end
    if game:GetSelectedWorldName():ToString()~="PKM_LAB_HUD01" then return false end
    if not valid(FindFirstOf("BP_PalHUD_InGame_C")) then return false end
    for _,w in ipairs(FindAllOf("UserWidget") or {}) do
        if valid(w) and w:IsVisible() then
            local id=name(w:GetClass())
            if id=="WBP_CharacterMake_C" or id=="WBP_PalCutsceneOverlay_C" then return false end
        end
    end
    return true
end
local function driverComplete()
    local s=readFile(here.."/game/"..driverName)
    return s and s:find("complete",1,true)~=nil
end

-- Read-only reflection of AutoPick2's DropItem CDO range. Never mutate here.
local DROP_ITEM_CLASS_PATH="/Game/Pal/Blueprint/MapObject/Object/DropItem/BP_MapObject_CommonDropItem3D.BP_MapObject_CommonDropItem3D_C"
local DROP_ITEM_ASSET_PATH="/Game/Pal/Blueprint/MapObject/Object/DropItem/BP_MapObject_CommonDropItem3D"
local dropAssetRequested=false
local EXPECTED_ENABLED_RADIUS=5000
local function cdoRange()
    local okU,palUtility=pcall(function() return StaticFindObject("/Script/Pal.Default__PalUtility") end)
    if not okU or palUtility==nil then return nil,nil,"PalUtility unavailable" end
    local okUV,uv=pcall(function() return palUtility:IsValid() end)
    if not okUV or not uv then return nil,nil,"PalUtility invalid" end
    local okC,cls=pcall(function() return StaticFindObject(DROP_ITEM_CLASS_PATH) end)
    if (not okC or not valid(cls)) and not dropAssetRequested then
        dropAssetRequested=true
        for _,path in ipairs({
            DROP_ITEM_CLASS_PATH,
            DROP_ITEM_ASSET_PATH..".BP_MapObject_CommonDropItem3D",
            DROP_ITEM_ASSET_PATH}) do
            local okL,obj,found,loaded=pcall(LoadAsset,path)
            log("autopick asset load path="..path.." ok="..tostring(okL).." found="..tostring(found).." loaded="..tostring(loaded).." err="..tostring(obj))
        end
        okC,cls=pcall(function() return StaticFindObject(DROP_ITEM_CLASS_PATH) end)
    end
    if not okC or cls==nil then return nil,nil,"DropItem class unavailable" end
    local okCV,cv=pcall(function() return cls:IsValid() end)
    if not okCV or not cv then return nil,nil,"DropItem class invalid" end
    local okD,cdo=pcall(function() return palUtility:GetDefaultObject(cls) end)
    if not okD or cdo==nil then return nil,nil,"DropItem CDO unavailable" end
    local okDV,dv=pcall(function() return cdo:IsValid() end)
    if not okDV or not dv then return nil,nil,"DropItem CDO invalid" end
    local reasons={}
    local okP,v=pcall(function() return cdo.PlayDestroyFXPlayerRange end)
    if okP and v~=nil then
        local n=tonumber(v)
        if n then
            local rounded=math.floor(n+0.5)
            if math.abs(n-rounded)<=0.01 then n=rounded end
            return n,"property"
        end
        reasons[#reasons+1]="property type="..type(v)
    else
        reasons[#reasons+1]="property error="..tostring(v)
    end
    local okG,g=pcall(function() return cdo:GetPropertyValue("PlayDestroyFXPlayerRange") end)
    if okG and g~=nil then
        local n=tonumber(g)
        if n then
            local rounded=math.floor(n+0.5)
            if math.abs(n-rounded)<=0.01 then n=rounded end
            return n,"GetPropertyValue"
        end
        reasons[#reasons+1]="GetPropertyValue type="..type(g)
    else
        reasons[#reasons+1]="GetPropertyValue error="..tostring(g)
    end
    return nil,nil,table.concat(reasons,"; ")
end
local probeCount=0
local probeStop=false
local probeFinal=nil
local function sampleCdo(phase)
    local value,method,err=cdoRange()
    if not value then
        fail("autopick cdo unreadable: "..tostring(err))
        return nil
    end
    probeCount=probeCount+1
    log(string.format("autopick cdo n=%d range=%s method=%s phase=%s",probeCount,tostring(value),method,phase))
    return value
end
local probeTick
probeTick=function()
    if aborted or probeStop then return end
    sampleCdo("key")
    if not aborted and not probeStop then schedule(200,probeTick) end
end
local function finish()
    local finalText=probeFinal~=nil and tostring(probeFinal) or "missing"
    local result=string.format("stage=%d\ndismissed_login_dialogs=%d\ncdo_samples=%d\ncdo_final=%s\n",
        stage,dismissedLoginDialogs,probeCount,finalText)
    writeFile(here.."/autopick-result.txt",result)
    writeFile(here.."/autopick-done.txt",tostring(stage).."\n")
    log("autopick stage "..stage.." complete cdo_final="..finalText)
end
local function waitSaved()
    local expected=({[0]="F20",[1]="已禁用",[2]="更改按键"})[stage]
    poll("save notice",80,400,function()
        return pcall(item,"已保存",true)
    end,function()
        schedule(300,function()
            local caption=rightCaption(item("自动拾取开关"))
            assert(caption==expected,"saved caption "..caption.." expected "..expected)
            disabled("撤销更改")
            log("autopick stage "..stage.." saved caption="..caption)
            schedule(250,function()
                originalPage()
                finish()
            end)
        end)
    end)
end
local function editStage()
    schedule(500,function()
        box("AutoPick2");click("搜索")
        poll("AutoPick2 row",40,400,function()
            return pcall(item,"自动拾取开关")
        end,function()
            local title="自动拾取开关"
            if stage==0 then
                assert(rightCaption(item(title))=="更改按键","baseline row")
                click(title);click("列表选键");click("F20");click("暂存")
                assert(rightCaption(item(title,true))=="F20","draft F20")
                click("应用 (1)");assert(popup(),"save popup");click("确认")
                waitSaved()
            elseif stage==1 then
                assert(rightCaption(item(title))=="F20","loaded F20")
                click(title);click("禁用此动作");click("暂存")
                assert(rightCaption(item(title,true))=="已禁用","draft OFF")
                click("应用 (1)");assert(popup(),"save popup");click("确认")
                waitSaved()
            elseif stage==2 then
                assert(rightCaption(item(title))=="已禁用","loaded OFF")
                click(title);click("恢复原始按键");click("暂存")
                assert(rightCaption(item(title,true))=="更改按键","draft restore")
                click("应用 (1)");assert(popup(),"save popup");click("确认")
                waitSaved()
            end
        end)
    end)
end
local afterWorld
afterWorld=function()
    schedule(1600,function()
        local game=select(1,state())
        game:GoToDefaultMap()
        log("autopick stage "..stage.." return title requested")
        poll("title return",160,500,titleReady,function()
            if stage==3 then finish();return end
            schedule(1500,function()
                local menu
                for _,w in ipairs(FindAllOf("WBP_TitleMenu_C") or {}) do
                    if valid(w:GetOwningPlayer()) and w:IsVisible() then
                        assert(not menu,"multiple title menus")
                        menu=w
                    end
                end
                assert(valid(menu),"no title menu")
                menu:BndEvt__WBP_TitleMenu_WBP_Title_MenuButton_Option_K2Node_ComponentBoundEvent_1_OnClicked__DelegateSignature()
                poll("options entry",60,400,entryReady,function()
                    opt=FindFirstOf("WBP_OptionSettings_C")
                    entry=assert(findEntry(),"manager entry")
                    keys=opt.KeySettings
                    outer=opt.WBP_PalCommonScrollList.ScrollBox_0
                    inner=keys.VerticalBox_KM:GetParent()
                    entry.WBP_PalInvisibleButton:BP_OnClicked()
                    log("autopick stage "..stage.." manager entered")
                    poll("manager mounted",40,400,function()
                        return valid(inner) and inner:GetChildrenCount()==3
                    end,editStage)
                end)
            end)
        end)
    end)
end
local function startWorld()
    log("autopick stage "..stage.." world ready")
    schedule(8000,function()
        poll("AutoPick2 initial cdo",80,250,function()
            local value=sampleCdo("initial")
            return value==EXPECTED_ENABLED_RADIUS
        end,function()
            writeFile(here.."/game/autopick.ready","lab")
            log("autopick probe ready t="..os.time().." driver="..driverName)
            schedule(50,function() probeTick() end)
            poll("AutoPick2 driver complete",220,300,driverComplete,function()
                schedule(700,function()
                    probeStop=true
                    probeFinal=sampleCdo("final")
                    afterWorld()
                end)
            end)
        end)
    end)
end
local function begin()
    local game,map=state()
    assert(map:find("/Title/PL_Title",1,true),"not at title")
    assert(not game:IsNewGame(),"unexpected new-game flag")
    local idText=readFile(here.."/resume.txt")
    local id=assert(idText and idText:match("^%s*([A-F0-9]+)%s*$"),"invalid isolated world id")
    assert(#id==32,"world id length")
    assert(game:SelectWorldSaveDirectoryName(id),"select failed")
    assert(game:GetSelectedWorldSaveDirectoryName():ToString()==id and game:GetSelectedWorldName():ToString()=="PKM_LAB_HUD01","wrong test world")
    game:StartGame(true,false,false)
    log("autopick stage "..stage.." world resume requested")
    poll("world HUD",220,500,worldReady,startWorld)
end
schedule(2500,function()
    poll("title",100,500,titleReady,function() schedule(5000,begin) end)
end)
