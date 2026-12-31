-- AH Bottom Tabs Wrapper | WoW Forever
-- Keep the real buttons, their parents and their click handlers. Buy remains
-- the origin even when the auction window moves or changes its UI scale.
local GAP, RIGHT_INSET = 3, 8
-- The Forever tab template has a shorter painted face than its frame.
-- Meet the unselected borders and let the gold lip extend into the
-- blank header of the next row. Keep the same pitch when switching tabs.
local MIN_PITCH, BORDER_OVERLAP = 28, 4
local events = CreateFrame("Frame")
local watched, seen, tabs = {}, {}, {}
local rows, raised = {}, {}
local auction, library, queued, placing, wrapped
local layout
local discovery
local external, rootCount, sweeps = {}, nil, 0

local function request()
    if queued or placing or not auction or not auction:IsVisible() then return end
    queued = true
    C_Timer.After(0, function()
        queued = false
        layout()
    end)
end

local function add(button)
    if not button or seen[button] or (button.IsForbidden and button:IsForbidden()) then return end
    seen[button] = true
    if not watched[button] then
        watched[button] = true
        button:HookScript("OnShow", request)
        button:HookScript("OnHide", request)
        button:HookScript("OnSizeChanged", request)
        -- Some addons restore their own anchors on selection or after opening.
        hooksecurefunc(button, "SetPoint", request)
        hooksecurefunc(button, "SetFrameLevel", request)
    end
    -- A selected tab may be disabled. Invisible one-pixel library proxies are
    -- for switching panels only and must never consume space or be moved.
    if button:IsVisible() and button:GetAlpha() > 0 and button:GetWidth() > 1 then
        tabs[#tabs + 1] = button
    end
end

-- The native buttons, LibAHTab buttons and Darnast buttons have different
-- parents. In a shared strata the later row can paint over the selected lip.
-- Keep a raised button's normal level relative to its parent so moving the
-- entire window forward does not become a permanent increase on every open.
local function levelFor(tab, minimum)
    local current = tab:GetFrameLevel()
    local parent = tab:GetParent()
    local base = parent and parent:GetFrameLevel() or 0
    local saved = raised[tab]
    local normal = current
    if saved and parent == saved.parent and
       (current == saved.applied or current - base == saved.offset) then
        normal = math.max(0, base + saved.normal)
    end
    local target = math.max(minimum, normal)
    if target > normal then
        saved = saved or {}
        saved.parent, saved.normal = parent, normal - base
        saved.applied, saved.offset = target, target - base
        raised[tab] = saved
    else
        raised[tab] = nil
    end
    if current ~= target then
        placing = true
        tab:SetFrameLevel(target)
        placing = false
    end
    return target
end

local function stackRows()
    -- Restore tabs that disappeared, including a return to one visible row.
    for tab in pairs(raised) do
        if not rows[tab] then
            if tab.IsForbidden and tab:IsForbidden() then
                raised[tab] = nil
            else
                levelFor(tab, 0)
            end
        end
    end
    -- Walk upward so each row clears the highest button in the row below.
    -- This works for every selection without hooking clicks or changing size.
    local row, floor, highest = nil, 0, 0
    for i = #tabs, 1, -1 do
        local tab = tabs[i]
        if row and row ~= rows[tab] then floor = highest + 1 end
        row = rows[tab]
        highest = math.max(highest, levelFor(tab, floor))
    end
end

local function addList(list)
    if list then
        for _, button in ipairs(list) do add(button) end
    end
end

-- Look for buttons attached to the tab strip, not just names registered
-- by particular addons. A tab host can itself be anchored to another tab.
-- Never inspect protected frames or move controls in the AH content area.
local function usable(frame)
    return frame and frame.IsVisible and not (frame.IsForbidden and frame:IsForbidden())
        and not (frame.IsProtected and frame:IsProtected()) and frame:IsVisible()
end

local function stripAnchor(frame, ah)
    for i=1,8 do
        if not frame.GetPoint or (frame.GetNumPoints and frame:GetNumPoints()==0) then break end
        local point, relative, from = frame:GetPoint(1)
        if issecretvalue and (issecretvalue(point) or issecretvalue(relative) or issecretvalue(from)) then break end
        if not point or not relative or not from then break end
        if relative == ah then
            if from:find("BOTTOM",1,true) then return ah end
            break
        end
        if seen[relative] then return relative end
        if relative == UIParent or relative == frame or not usable(relative) then break end
        frame = relative
    end
end

local function customTab(button, ah, buy, baseline, scale, inside)
    if button.GetNumPoints and button:GetNumPoints()==0 then return end
    local alpha = button:GetAlpha()
    if button.GetEffectiveAlpha then alpha = button:GetEffectiveAlpha() end
    if (issecretvalue and issecretvalue(alpha)) or alpha <= 0 then return end
    local anchor = stripAnchor(button, ah)
    if not anchor and not inside then return end
    local ratio = button:GetEffectiveScale() / scale
    local h, w, top = button:GetHeight(), button:GetWidth(), button:GetTop()
    if issecretvalue and (issecretvalue(h) or issecretvalue(w) or issecretvalue(top)) then return end
    if not top then return end
    h, w, top = h*ratio, w*ratio, top*ratio
    local ref = buy:GetHeight()*buy:GetEffectiveScale()/scale
    if w < 16 or h < ref*.5 or h > ref*1.65 then return end
    local point, relative, from = button:GetPoint(1)
    if issecretvalue and (issecretvalue(point) or issecretvalue(relative) or issecretvalue(from)) then return end
    if not point or not from then return end
    if watched[button] and point == "TOPLEFT" and relative == buy and from == "TOPLEFT" then
        -- Our own anchor on a wrapped row is below the original baseline.
        return true
    end
    local close = math.abs(top - baseline) <= 8
    if not close and anchor and anchor ~= ah then
        local y = anchor:GetTop()
        if issecretvalue and issecretvalue(y) then return end
        close = y and math.abs(top - y*anchor:GetEffectiveScale()/scale) <= 8
    end
    if not close then return end
    -- A skinned or icon-only tab may have no text. Anonymous plain buttons
    -- need both a label and a tab-style attachment to qualify.
    local name = button:GetName()
    if (name and (name:match("[Tt][Aa][Bb]$") or name:match("[Tt][Aa][Bb][^a-z]")))
        or button.tabHeader or button.tabID
        or (button.LeftActive and button.RightActive)
        or (button.LeftDisabled and button.RightDisabled) then return true end
    local text = button:GetText()
    if issecretvalue and issecretvalue(text) then return end
    if not anchor or not text or text == "" or w < h then return end
    return (anchor ~= ah and point:find("LEFT",1,true) and from:find("RIGHT",1,true))
        or (point == "TOPLEFT" and from == "BOTTOMLEFT")
        or (anchor ~= ah and relative == button:GetParent() and from == "TOPLEFT")
end

-- Some addons put their buttons or tab hosts straight on UIParent.
-- Cache only the roots attached to the AH, so normal tab clicks and
-- resize hooks do not keep walking unrelated interface windows.
local function attachedRoots(ah)
    local count = UIParent:GetNumChildren()
    if count ~= rootCount then
        rootCount = count
        wipe(external)
        for _, child in ipairs({UIParent:GetChildren()}) do
            if child ~= ah and not seen[child] and usable(child) then
                local ok, anchor = pcall(stripAnchor,child,ah)
                if ok and anchor then external[#external+1]=child end
            end
        end
    end
    return external
end

local function discover(parent, ah, buy, baseline, scale, depth)
    if not parent.GetChildren then return end
    local children = parent == UIParent and attachedRoots(ah) or {parent:GetChildren()}
    for _, child in ipairs(children) do
        if child ~= ah and not seen[child] and usable(child) then
            if child:IsObjectType("Button") then
                local ok, tab = pcall(customTab,child,ah,buy,baseline,scale,parent ~= UIParent)
                if ok and tab then add(child) end
            elseif depth > 0 and child:GetNumChildren() > 0
                and (parent ~= UIParent or stripAnchor(child,ah)) then
                discover(child, ah, buy, baseline, scale, depth-1)
            end
        end
    end
end

local function collect(ah, buy)
    wipe(tabs)
    wipe(seen)
    add(buy)
    -- These are separate, visible buttons between Buy and Sell. Their
    -- LibAHTab entries are transparent and belong to different parents.
    add(DarnastBetterBuyTab or DarnastBetterBuyFallback)
    add(DarnastBetterBuyMultipleTab or DarnastBetterBuyMultipleFallback)
    add(DarnastBDSTab or DarnastBDSFallback)
    addList(ah.Tabs)
    add(ah.SellTab)
    add(ah.AuctionsTab)

    local lib = LibStub and LibStub:GetLibrary("LibAHTab-1-0", true)
    if lib and lib ~= library and lib.CreateTab then
        library = lib
        hooksecurefunc(lib, "CreateTab", request)
    end
    local state = lib and lib.internalState
    addList(state and state.Tabs)
    addList(AuctionatorAHTabsContainer and AuctionatorAHTabsContainer.Tabs)
    add(WaylaidCostAHTab)
end

local function position(tab, buy, dx, dy)
    local point, relative, from, x, y = tab:GetPoint(1)
    if point == "TOPLEFT" and relative == buy and from == "TOPLEFT"
        and math.abs(x - dx) < 0.01 and math.abs(y - dy) < 0.01 then return end
    placing = true
    tab:ClearAllPoints()
    tab:SetPoint("TOPLEFT", buy, "TOPLEFT", dx, dy)
    placing = false
end

-- A short row needs no styling or spacing changes. This also avoids
-- interfering with custom margins chosen by an individual tab's owner.
local function fits(origin, baseline, available, scale)
    local edge = origin
    for _, tab in ipairs(tabs) do
        local ratio = tab:GetEffectiveScale() / scale
        local left, top = tab:GetLeft(), tab:GetTop()
        if not left or not top or left * ratio < edge - 0.75
            or math.abs(top * ratio - baseline) > 0.75 then return false end
        edge = (left + tab:GetWidth()) * ratio
    end
    return edge <= origin + available
end

layout = function()
    local ah = auction
    -- TSM temporarily collapses the original window while its own UI is up.
    if not ah or not ah:IsVisible() or ah:GetScale() < 0.05 or InCombatLockdown() then return end
    local buy = ah.BuyTab or (ah.Tabs and ah.Tabs[1])
    if not buy or (buy.IsForbidden and buy:IsForbidden()) or not buy:IsVisible() then return end
    local scale = ah:GetEffectiveScale()
    local left, first, top = ah:GetLeft(), buy:GetLeft(), buy:GetTop()
    if not left or not first or not top or scale <= 0 then return end
    local origin = first * buy:GetEffectiveScale() / scale
    local baseline = top * buy:GetEffectiveScale() / scale
    local available = ah:GetWidth() - (origin - left) - RIGHT_INSET
    if available <= 0 then return end
    collect(ah, buy)
    discover(ah, ah, buy, baseline, scale, 4)
    -- Include independently parented tabs only if anchored to this AH.
    if UIParent then discover(UIParent, ah, buy, baseline, scale, 1) end
    if not wrapped and fits(origin, baseline, available, scale) then return end
    wrapped = true

    wipe(rows)
    local x, down, pitch = 0, 0, MIN_PITCH
    for _, tab in ipairs(tabs) do
        local ratio = tab:GetEffectiveScale() / scale
        local width = tab:GetWidth() * ratio
        if x > 0 and x + width > available then
            x, down, pitch = 0, down + pitch, MIN_PITCH
        end
        rows[tab] = down
        if tab ~= buy and ratio > 0 then
            -- Leave intact native anchor chains alone when already in place.
            local l, t = tab:GetLeft(), tab:GetTop()
            if not l or not t or math.abs(l * ratio - origin - x) > 0.75
                or math.abs(t * ratio - baseline + down) > 0.75 then
                position(tab, buy, x / ratio, -down / ratio)
            end
        end
        pitch = math.max(pitch, (tab:GetHeight() - BORDER_OVERLAP) * ratio)
        x = x + width + GAP
    end
    stackRows()
end

local function stopDiscovery()
    if discovery then discovery:Cancel() discovery=nil end
    rootCount, sweeps = nil, 0
    wipe(external)
end

local function opened()
    -- No Auction House queries. Recheck while visible for third-party
    -- controls created well after the normal opening events.
    if not discovery and C_Timer.NewTicker and auction:IsVisible() then
        discovery=C_Timer.NewTicker(1,function()
            -- An existing external button may be shown or re-anchored
            -- without changing the number of UIParent children.
            sweeps=(sweeps+1)%5
            if sweeps==0 then rootCount=nil end
            request()
        end)
    end
    request()
end

local function attach()
    local ah = AuctionHouseFrame
    if not ah or (ah.IsForbidden and ah:IsForbidden()) then return end
    if auction ~= ah then
        stopDiscovery()
        auction = ah
        wrapped = false
        ah:HookScript("OnShow", opened)
        ah:HookScript("OnHide", stopDiscovery)
        ah:HookScript("OnSizeChanged", request)
        hooksecurefunc(ah, "SetScale", request)
        if ah.SetDisplayMode then hooksecurefunc(ah, "SetDisplayMode", request) end
    end
    opened()
end

events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("AUCTION_HOUSE_SHOW")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("UI_SCALE_CHANGED")
events:RegisterEvent("DISPLAY_SIZE_CHANGED")
events:SetScript("OnEvent", function(_, event)
    attach()
    if event == "AUCTION_HOUSE_SHOW" or
        (event == "PLAYER_REGEN_ENABLED" and auction and auction:IsVisible()) then
        -- Allow for independently loaded addons that create their tab one
        -- or two frames after the Blizzard frame becomes visible.
        C_Timer.After(0, function() C_Timer.After(0, attach) end)
    end
end)
