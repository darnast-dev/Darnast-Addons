-- SPDX-License-Identifier: GPL-3.0-only
-- From the repository root: lua5.1 tests/bpt_tsm_popup.lua
-- The optional path lets maintainers check another release's Main.lua.
local path = arg[1] or "Darnast_BetterPriceTracker/Main.lua"

-- The one-line patch supplied by @0xVANISHED for Better Price Tracker 2.4.1.
-- Blizzard formats the dialog with nil arguments. In "15% of", the space
-- is a flag and the o starts an octal conversion. A literal % needs %%.
local before = "TSM shows minimum buyouts and auction counts. The recorder averages the cheapest 15% of units and tracks listed quantities.\n\nLocal tracking pauses and recorder data stays out of the charts.\n\n"
local after  = "TSM shows minimum buyouts and auction counts. The recorder averages the cheapest 15%% of units and tracks listed quantities.\n\nLocal tracking pauses and recorder data stays out of the charts.\n\n"
assert(not pcall(string.format, before, nil, nil), "the original report must reproduce")
assert(string.format(after, nil, nil) == before, "the fix must preserve the displayed text")

-- Drive the addon's real /bpt handler without loading the WoW client.
local function noop() end
local frame = {
    RegisterEvent = noop, SetSize = noop, SetPoint = noop,
    RegisterForClicks = noop, EnableMouse = noop,
    SetScript = function(self, event, handler) self[event] = handler end,
}
function CreateFrame(kind)
    if kind == "Frame" then return frame end
    assert(kind == "Button")
    return setmetatable({}, { __index = frame })
end
DarnastAddons = { options = noop, say = noop, trackerPlacement = { register = noop } }
C_Timer = { NewTicker = noop }
ClearOverrideBindings = noop
SlashCmdList, StaticPopupDialogs = {}, {}
local addon = { db = { source = "auto", openKey = "" }, init = noop }
function addon.setSource(source)
    addon.db.source = source
    return true
end

local pending
function StaticPopup_Show(key, first, second)
    assert(key == "DARNAST_BPT_ENABLE_TSM")
    local dialog = assert(StaticPopupDialogs[key])
    local shown = string.format(dialog.text, first, second)
    assert(shown:find("cheapest 15% of units", 1, true), "expected one visible percent sign")
    pending = dialog
    return dialog
end

assert(loadfile(path))("Darnast_BetterPriceTracker", addon)
frame:OnEvent("PLAYER_LOGIN")
SlashCmdList.DARNASTBETTERPRICE("source tsm")
assert(pending, "expected a TSM confirmation")
assert(addon.db.source == "auto", "must not change source before confirmation")
pending.OnAccept()
assert(addon.db.source == "tsm", "expected TSM after confirmation")
print("PASS: TSM confirmation shows 15% and waits for consent")
