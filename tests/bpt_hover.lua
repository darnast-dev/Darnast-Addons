-- SPDX-License-Identifier: GPL-3.0-only
-- Run from the repository root with lua5.1 tests/bpt_hover.lua.
-- Exercise the real settings handlers and tooltip ticker without a WoW client.
local addon = "Darnast_BetterPriceTracker"
local P, choices = {}, {}
local frame, tick, down, inspected, hidden
local function noop() end
local methods = {
    SetScript = function(self, event, fn) self[event] = fn end,
    SetEnabled = function(self, on) self.enabled = on end,
    Hide = function() hidden = true end,
    GetRight = function() return 100 end,
    IsShown = function() return true end,
    GetItem = function() inspected = true return "Dreamfoil", "item:13463" end,
}
local function widget() return setmetatable({}, {__index=function(_, k) return methods[k] or noop end}) end
function CreateFrame(kind)
    local w = widget()
    if kind == "Frame" then frame = w end
    return w
end
local D = {
    text=widget, fill=widget, edit=widget, panel=widget, say=noop, money=function() return "-" end,
    options=function(_, build) build(widget()) end,
    button=function(_, _, _, _, label, onClick)
        local b = widget()
        b.OnClick = onClick
        choices[label] = b
        return b
    end,
    now=function() return 3600 end,
}
DarnastAddons = D
C_Timer = {NewTicker=function(_, update) tick = update end}
GameTooltip, SlashCmdList = widget(), {}
UIParent = {GetWidth=function() return 1920 end, GetHeight=function() return 1080 end}
ClearOverrideBindings = noop
local bound
function SetOverrideBindingClick(_, _, key) bound = key end
function IsShiftKeyDown() return down == "SHIFT" end
function IsAltKeyDown() return down == "ALT" end
function IsControlKeyDown() return down == "CTRL" end
for _, name in ipairs({"Scale", "Auctioneer", "Placement", "Market", "Main"}) do
    assert(loadfile(addon.."/"..name..".lua"))(addon, P)
end
P.chart, P.draw, P.stats, D.placePriceTip = widget, noop, noop, noop
P.series = function(id) return {id=id,values={},stamp={},localData=true} end
P.init()
assert(P.db.hoverModifier == "SHIFT")
local history = {}
Darnast_BetterPriceTrackerDB = {openKey="J", localHistory=history, hoverModifier="UNKNOWN"}
frame:OnEvent("PLAYER_LOGIN")
assert(P.db.hoverModifier == "SHIFT" and bound == "J")
local labels = {SHIFT="Shift", ALT="Alt", CTRL="Ctrl"}
for _, key in ipairs({"SHIFT", "ALT", "CTRL", "SHIFT"}) do
    local button = assert(choices[labels[key]])
    if button.enabled then button:OnClick() end
    assert(P.db.hoverModifier == key and Darnast_BetterPriceTrackerDB.hoverModifier == key)
    for other, label in pairs(labels) do
        assert(choices[label].enabled == (key ~= other))
        down, inspected = other, false
        tick()
        assert(inspected == (key == other), "wrong trigger for "..label)
    end
    down, hidden = key, false
    tick()
    down = nil
    tick()
    assert(hidden, "chart should hide on release")
    P.init()
    assert(P.db.hoverModifier == key and P.db.localHistory == history)
    assert(P.db.openKey == "J" and bound == "J")
end
print("PASS: Shift by default, independent Alt/Ctrl choices, release and saved settings")
