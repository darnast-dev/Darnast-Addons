-- SPDX-License-Identifier: GPL-3.0-only
-- From the repository root run lua5.1 tests/hf_hover.lua.
-- Drive the real hover ticker, settings and paging with a synthetic item.
local addon, H = "Darnast_HFVP", {}
local buttons, held = {}, {}
local frame, chart, tick, binding
local function noop() end
local methods = {
    SetScript=function(self,event,fn) self[event]=fn end,
    SetEnabled=function(self,value) self.enabled=value end,
    SetText=function(self,text) self.text=text end,
    Show=function(self) self.shown=true end,
    Hide=function(self) self.shown=false end,
    IsShown=function(self) return self.shown end,
    GetEffectiveScale=function() return 1 end,
    GetWidth=function() return 1920 end, GetHeight=function() return 1080 end,
    GetLeft=function() return 780 end, GetRight=function() return 1040 end,
    GetTop=function() return 900 end, GetBottom=function() return 600 end,
    GetItem=function() return "Dreamfoil","item:13463" end,
}
local function widget()
    return setmetatable({shown=true},{__index=function(_,k)
        if k:match("^[A-Z]") then return methods[k] or noop end
    end})
end
methods.CreateTexture,methods.CreateFontString=widget,widget
function CreateFrame(kind)
    local w=widget()
    if kind=="Frame" and not frame then frame=w end
    return w
end
UIParent,GameTooltip,SlashCmdList=widget(),widget(),{}
DarnastAddons={
    options=function(_,build) build(widget()) end,
    panel=function() chart=widget() return chart end,
    button=function(_,_,_,_,label,click)
        local b=widget()
        b.OnClick=click
        buttons[label]=b
        return b
    end,
    edit=widget, text=widget, fill=widget, register=noop, realmDate=os.date,
    market=function() return "Test" end, now=function() return 180000 end,
}
C_Timer={NewTicker=function(interval,fn) if interval==.09 then tick=fn end end}
function InCombatLockdown() return false end
function ClearOverrideBindings() binding=nil end
function SetOverrideBindingClick(_,_,key) binding=key end
function IsShiftKeyDown() return held.Shift end
function IsAltKeyDown() return held.Alt end
function IsControlKeyDown() return held.Ctrl end
for _,name in ipairs({"Placement","Logic","Demand","Main"}) do
    assert(loadfile(addon.."/"..name..".lua"))(addon,H)
end
local db={data={},hours=3,watch={},watchKey="ALT-J",hoverModifier="unknown"}
Darnast_HFVPDB=db
Darnast_BetterPriceTrackerDB={hoverModifier="ALT"}
frame:OnEvent("PLAYER_LOGIN")
assert(db.hoverModifier=="SHIFT" and buttons.Shift.enabled==false)
for _,key in ipairs({"Shift","Alt","Ctrl","Shift"}) do
    if buttons[key].enabled then buttons[key]:OnClick() end
    assert(db.hoverModifier==key:upper() and not buttons[key].enabled)
    local page=key=="Ctrl" and "Alt" or "Ctrl"
    held={[page]=true}
    tick()
    assert(not chart or not chart.shown)
    held[key]=true
    tick()
    assert(chart.shown and chart.footer.text=="Hour 1/3  /  "..page.." to page")
    held[page]=false
    tick()
    held[page]=true
    tick()
    tick()
    assert(chart.footer.text:find("Hour 2/3",1,true))
    held={}
    tick()
    assert(not chart.shown and not DarnastAddons.hfvBounds)
    assert(binding=="ALT-J" and Darnast_BetterPriceTrackerDB.hoverModifier=="ALT")
end
print("PASS: separate hover and watch preferences, first hour, paging and release")
