-- Exercise the real tick and capture functions without synthesizing OS input.
local dir=debug.getinfo(1,"S").source:sub(2):match("^(.*[/\\])")
local file=assert(io.open(dir.."../package/Scripts/main.lua","rb"))
local source=file:read("a")
file:close()
local function section(a,b)
    local first=assert(source:find(a,1,true))
    return source:sub(first,assert(source:find(b,first,true))-1)
end
local queued=false
function PKM_Escape(op)
    if op=="poll" and queued then queued=false;return 1 end
    return 0
end
function remember()end
function changes()return 0 end
function editChanged()return false end
local update=assert(load(section("local function focused(","redraw=function(focus)")..
    section("local function capture()","local function hex(")..
    section("local function updateLanguage()","local function tick(").."return update"))()
local focused,escape,code,cancelled=true,false,0,0
local direct,pad,shortcut=false,false,nil
local widget={IsVisible=function()return true end,GetParent=function(self)return self end,
    HasUserFocus=function()return direct end,HasUserFocusedDescendants=function()return focused end,
    IsInputKeyDown=function(_,k)return k.KeyName=="Escape" and escape or k.KeyName=="Gamepad_FaceButton_Right" and pad end}
screen=widget
button=widget
widget.KeySettings=widget
widget.VerticalBox_KM={IsVisible=function()return false end}
widget.VerticalBox_GP=widget.VerticalBox_KM
ui={panel=widget,pc=widget,scroll=widget,keys=widget,device="KM",field=widget,ticks=0}
function ok(w)return w~=nil end
function same(a,b)return a==b end
ui.selector={Current=0}
modes={"zh-Hans"}
chosen=modes[1]
function PKM_Shift(mode)shortcut=mode;return 0 end
function FName(k)return k end
function back()cancelled=cancelled+1;ui.capture=nil end
function sample()return code end
escape=true;update()
assert(shortcut=="reset","Shift shortcut active during text entry")
focused=false;update()
assert(shortcut=="poll","Shift shortcut not restored")
assert(cancelled==0,"text Escape closed settings")
escape=false;update();escape=true;update()
assert(cancelled==1,"new Escape ignored")
escape=false;direct=true;update()
escape=true;update()
assert(cancelled==1 and shortcut=="reset","direct editor focus ignored")
escape=false;update();pad=true;update()
assert(cancelled==2,"controller back blocked")
direct=false;pad=false;ui.selector=nil
escape=false;focused=false;ui.field=nil;ui.first={hit=widget};cancelled=0
ui.capture={armed=true,ticks=0}
update()
assert(cancelled==1,"capture survived widget focus loss")
focused=true;ui.capture={ticks=0}
function redraw()end
update()
assert(ui.capture.armed)
code=-1;update()
assert(cancelled==2 and not ui.capture,"capture survived foreground loss")

ui.ticks=0;focused=false;escape=false;queued=true
local prior=cancelled
update()
assert(cancelled==prior+1 and not queued,"short Escape lost between ticks")
-- Exercise the same confirmation and save callback as Apply.
local leave=assert(load(section("local function dirty(","local function clashes()")..
    section("local function apply(","local function groupPage()")..
    section("local function editChanged()","local function editPage()")..
    section("ask=function(id,fn)","local function confirm()").."return back"))()
local closed,saves=0,0
function close()closed=closed+1 end
function query(save,exit)assert(save and exit);saves=saves+1 end
local row={[2]="Key",[6]="",[9]="=",[10]="bind",target="F9",alias=""}
ui={rows={row}}
leave()
assert(ui.question.id=="save" and closed==0)
leave()
assert(not ui.question and row.target=="F9" and saves==0)
row.risk=true
leave()
assert(ui.question.id=="conflict")
ui.question.fn()
assert(saves==1 and closed==0)
ui.question=nil
row.target="="
leave()
assert(closed==1 and not ui.question)

ui.edit={row=row,target="F8",alias=""}
row.risk=nil
leave(true)
assert(ui.question.id=="save" and row.target=="F8" and not ui.edit)
leave(true)
assert(not ui.question and row.target=="F8" and saves==1)
ui.edit={row=row,target="F7",alias=""}
leave()
assert(row.target=="F8" and not ui.question,"Cancel must discard detail edits")
