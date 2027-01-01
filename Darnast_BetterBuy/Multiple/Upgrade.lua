-- The standalone 1.x package loads its own account-wide file. It depends
-- optionally on Better Buy, so check at PLAYER_LOGIN, after both files load.
local _,bundle=...
local M=bundle.Multiple
local legacyName="Darnast_BetterBuyMultiple"

local function configured(db)
    if not db then return false end
    if next(db.watch or {}) or next(db.caps or {}) or next(db.review or {}) or next(db.testLog or {}) then return true end
    for _,rows in pairs(db.logs or {}) do
        if next(rows) then return true end
    end
    return false
end

function M.prepareWatchlist()
    local loaded=(C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
    Darnast_BetterBuyDB=Darnast_BetterBuyDB or {caps={},logs={},buyKey="ALT-MOUSEWHEELDOWN",preview=false}
    local old=Darnast_BetterBuyMultipleDB
    local standalone=loaded and loaded(legacyName) or (not loaded and type(old)=="table")
    local current=Darnast_BetterBuyWatchDB
    if standalone and not old and not current then
        -- Fresh legacy install. Its own PLAYER_LOGIN handler runs after ours.
        old={caps={},logs={},buyKey="ALT-MOUSEWHEELDOWN",preview=false}
        Darnast_BetterBuyMultipleDB=old
    end
    if standalone and type(old)=="table" and (not current or Darnast_BetterBuyDB.importingMultiple or
            (not configured(current) and configured(old))) then
        -- Follow the legacy table through logout so purchases and review
        -- locks made during the transition are saved with Better Buy too.
        Darnast_BetterBuyWatchDB=old
        Darnast_BetterBuyDB.importingMultiple=true
        DarnastAddons.say("Better Buy has linked your Multiple settings. Exit WoW normally, then move the old Darnast_BetterBuyMultiple folder out of AddOns.")
    elseif standalone then
        -- If a previously retired copy was re-enabled, do not replace
        -- newer bundled history. Carry over any unresolved order on logout.
        if current and old then
            local guard=CreateFrame("Frame")
            guard:RegisterEvent("PLAYER_LOGOUT")
            guard:SetScript("OnEvent",function()
                current.review=current.review or {}
                for key,locked in pairs(old.review or {}) do
                    if locked then current.review[key]=true end
                end
            end)
        end
        DarnastAddons.say("The old Better Buy Multiple is loaded. Disable it and reload to use the bundled mode. Your bundled data is separate.")
    end
    -- Never register two Multiple tabs, bindings or purchase handlers.
    if standalone then return false end
    Darnast_BetterBuyDB.importingMultiple=nil
    return true
end
