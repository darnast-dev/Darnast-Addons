local addon,G=...
local bus=CreateFrame("Frame")
G.bus=bus

local function command(arg)
    if not G.db then return end
    if not G.window then G.build() end
    if (arg or ""):lower():match("^%s*reset%s*$") then
        G.db.x,G.db.y=nil,nil
        G.position()
        G.minimap(true,true)
        G.window:Show()
    else G.window:SetShown(not G.window:IsShown()) end
end

bus:RegisterEvent("ADDON_LOADED")
bus:RegisterEvent("PLAYER_LOGIN")
bus:RegisterEvent("PLAYER_MONEY")
bus:RegisterEvent("PLAYER_ENTERING_WORLD")
bus:SetScript("OnEvent",function(_,event,name)
    if event=="ADDON_LOADED" and name==addon then
        DarnastGoldSessionTrackerDB=DarnastGoldSessionTrackerDB or {}
        G.db=DarnastGoldSessionTrackerDB
        G.db.sessions=G.db.sessions or {}
        SLASH_DARNASTGST1="/gst"
        SLASH_DARNASTGST2="/goldsession"
        SlashCmdList.DARNASTGST=command
    elseif event=="PLAYER_LOGIN" and G.db then
        G.installMinimap(command)
    elseif (event=="PLAYER_MONEY" or event=="PLAYER_ENTERING_WORLD") and G.window and G.window:IsShown() then
        G.refreshBalance()
    end
end)
