-- Run from the directory containing Darnast_BetterPriceTracker with Lua 5.1.
local path=(os.getenv("TEST_ROOT") or "").."Darnast_BetterPriceTracker/Scale.lua"
local slider,readout,reset,grip,watch,deferred
local shift,x,y=false,1000,600
local function near(a,b) assert(math.abs(a-b)<.00001,tostring(a).." ~= "..tostring(b)) end
function IsShiftKeyDown() return shift end
function GetCursorPosition() return x,y end
UIParent={width=2560,height=1440,ui=.8}
function UIParent:GetEffectiveScale() return self.ui end
function UIParent:GetWidth() return self.width end
function UIParent:GetHeight() return self.height end
C_Timer={After=function(sec,fn) assert(sec==0) deferred=fn end}
GameTooltip={IsOwned=function(self,o) return self.owner==o end,
    SetOwner=function(self,o) self.owner=o end,Hide=function(self) self.owner=nil end,
    Show=function() end,AddLine=function(_,s) assert(s:find("Shift")) end}
local M={}
local function new() return setmetatable({events={},scripts={}},{__index=M}) end
function M:SetScript(key,fn) self.scripts[key]=fn end
function M:RegisterEvent(key) self.events[key]=true end
function M:run(key,...) self.scripts[key](self,...) end
function M:SetPoint(a,b,c,u,v)
    self.anchor={a,b,c,u,v}
    if self.main then
        assert(a=="TOPLEFT" and b==UIParent and c=="BOTTOMLEFT")
        self.left,self.top=u*self.scale,v*self.scale
    end
end
function M:ClearAllPoints() self.anchor=nil end
function M:GetLeft() return self.left/self.scale end
function M:GetTop() return self.top/self.scale end
function M:SetSize(w,h) self.w,self.h=w,h end
function M:SetScale(s) self.scale=s end
function M:GetScale() return self.scale end
function M:SetText(s) self.text=s end
function M:SetOrientation(s) assert(s=="HORIZONTAL") end
function M:EnableMouse(on) assert(on) end
function M:SetValue(v)
    self.value=v
    if self.scripts.OnValueChanged then self:run("OnValueChanged",v) end
end
function M:SetMinMaxValues(a,b) assert(a==65 and b==200) end
function M:SetValueStep(v) assert(v==1) end
function M:SetObeyStepOnDrag(v) assert(v) end
function M:RegisterForDrag(v) assert(v=="LeftButton") end
function M:StartMoving() self.moving=true end
function M:StopMovingOrSizing() self.moving=nil end
function M:SetNormalTexture(t) assert(type(t)=="string" and #t>1) end
M.SetHighlightTexture,M.SetPushedTexture,M.SetThumbTexture=M.SetNormalTexture,M.SetNormalTexture,M.SetNormalTexture
function CreateFrame(kind,_,parent)
    local f=new()
    if kind=="Slider" then slider=f
    elseif kind=="Button" then grip=f assert(parent.main)
    elseif kind=="Frame" then watch=f
    else error(kind) end
    return f
end
DarnastAddons={fill=function() end,
    text=function(_,_,_,_,s)
        local t=new()
        if s=="" then readout=t end
        return t
    end,
    button=function(_,_,_,_,s,fn) assert(s=="Reset") reset=fn end}
local P={db={windowScale=1.1}}
assert(loadfile(path))("Test",P)
P.scaleOptions(new(),18,176)
assert(slider.value==110 and readout.text=="110%")
slider:SetValue(125)
assert(P.db.windowScale==1.25)
local f=new()
f.main,f.left,f.top=true,280,1150
local function normal() end
f:SetScript("OnDragStart",normal)
P.initScale(f)
assert(f.scripts.OnDragStart==normal and f.scale==1.25)
assert(grip.anchor[1]=="BOTTOMRIGHT" and 890+grip.anchor[4]-grip.w>861)
assert(watch.events.UI_SCALE_CHANGED and watch.events.DISPLAY_SIZE_CHANGED)
grip:run("OnEnter")
assert(GameTooltip.owner==grip)
grip:run("OnDragStart")
assert(not GameTooltip.owner and f.moving and not grip.scripts.OnUpdate)
grip:run("OnDragStop")
assert(not f.moving and f.scale==1.25)
local function begin()
    shift=true
    grip:run("OnDragStart")
    assert(grip.scripts.OnUpdate)
end
local function move(d)
    x=x+890*d*UIParent.ui
    y=y-626*d*UIParent.ui
    grip:run("OnUpdate")
end
begin()
move(.25)
near(f.scale,1.5)
near(f.left,280)
near(f.top,1150)
assert(P.db.windowScale==1.5 and slider.value==150 and readout.text=="150%")
move(-2)
assert(f.scale==.65)
move(3)
assert(f.scale==2)
near(f.left,280)
near(f.top,1252)
move(-1)
near(f.scale,1.5)
near(f.top,1150)
shift=false
move(-.1)
assert(f.scale==1.5 and not grip.scripts.OnUpdate)
begin()
grip:run("OnHide")
assert(not grip.scripts.OnUpdate)
-- Temporary screen limits update display only, even before the chart opens again.
begin()
watch:run("OnEvent","DISPLAY_SIZE_CHANGED")
assert(not grip.scripts.OnUpdate)
UIParent.height=768
deferred()
near(f.scale,752/626)
assert(readout.text=="150%  (fit 120%)" and P.db.windowScale==1.5)
UIParent.width,UIParent.height=512,700
P.applyScale(f)
near(f.scale,496/890)
assert(P.db.windowScale==1.5)
watch:run("OnEvent","UI_SCALE_CHANGED")
UIParent.width,UIParent.height,UIParent.ui=1920,1080,1
deferred()
assert(readout.text=="150%" and f.scale==1.5 and slider.value==150)
reset()
assert(readout.text=="100%" and P.db.windowScale==1 and f.scale==1)
f.left,f.top=1020,640
begin()
move(.4)
near(f.scale,1.4)
near(f.left,1920-890*1.4)
near(f.top,626*1.4)
grip:run("OnMouseUp")
assert(not grip.scripts.OnUpdate)
-- Opening the main chart before the options panel also works.
local other={db={}}
assert(loadfile(path))("Test",other)
other.initScale(f)
assert(f.scale==1)
other.scaleOptions(new(),18,176)
assert(slider.value==100)
