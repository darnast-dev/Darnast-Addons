-- SPDX-License-Identifier: GPL-3.0-only
-- From the repository root run lua5.1 tests/ah_tabs.lua.
-- Self-contained simulated Forever buttons. No Auctionator, LibStub or TSM.
local callbacks, frames, combat = {}, {}, false
C_Timer = {After = function(_, f) callbacks[#callbacks + 1] = f end}
function InCombatLockdown() return combat end
function wipe(t) for key in pairs(t) do t[key] = nil end end
local function flush()
    for i=1,10 do
        if #callbacks == 0 then return end
        local work = callbacks
        callbacks = {}
        for _,f in ipairs(work) do f() end
    end
    error("recursive layout")
end
function hooksecurefunc(t, name, fn)
    local old = assert(t[name])
    t[name] = function(...) old(...); fn(...) end
end
local frame = {}
frame.__index = frame
function CreateFrame()
    local b=setmetatable({w=80, h=30, left=0, top=220, scale=1, shown=true,
                          scripts={}, events={}, writes=0},frame)
    frames[#frames+1]=b
    return b
end
function frame:GetLeft() return self.left end
function frame:GetTop() return self.top end
function frame:GetWidth() return self.w end
function frame:GetHeight() return self.h end
function frame:GetParent() return self.parent end
function frame:GetFrameLevel() return self.level or 5 end
function frame:SetFrameLevel(value)
    assert(not combat and value >= 0, "unsafe frame level write")
    self.level, self.levelWrites=value, (self.levelWrites or 0)+1
end
function frame:GetScale() return self.scale end
frame.GetEffectiveScale = frame.GetScale
function frame:GetAlpha() return self.alpha or 1 end
function frame:IsVisible() return self.shown end
function frame:RegisterEvent(e) self.events[e] = true end
function frame:SetScript(s, fn) self.scripts[s] = fn end
function frame:HookScript(s, fn) assert(not self.scripts[s]); self.scripts[s] = fn end
function frame:SetScale(scale) self.scale=scale end
function frame:ClearAllPoints() self.point=nil end
function frame:GetPoint() return unpack(self.point or {}) end
function frame:SetPoint(p,b,q,x,y)
    assert(not combat and self~=b and p=="TOPLEFT" and q=="TOPLEFT")
    self.point={p,b,q,x,y}
    self.left=b.left*b.scale/self.scale+x
    self.top=b.top*b.scale/self.scale+y
    self.writes=self.writes+1
end
local function emit(event)
    for _,f in ipairs(frames) do if f.events[event] then f.scripts.OnEvent(f,event) end end
    flush()
end
assert(loadfile("Darnast_AHBottomTabsWrapper/Main.lua"))("Darnast_AHBottomTabsWrapper",{})
emit("PLAYER_LOGIN")
local ah,buy,sell,auctions=CreateFrame(),CreateFrame(),CreateFrame(),CreateFrame()
AuctionHouseFrame=ah
ah.Tabs={buy,sell,auctions}
ah.left,ah.w=24,800
buy.left,sell.left,auctions.left=45,134,226
-- The native tab and addon tabs can have different parents. A bottom
-- button created later can start above the selected top button.
buy.level,sell.level,auctions.level=6,7,9
emit("AUCTION_HOUSE_SHOW")
assert(buy.writes+sell.writes+auctions.writes==0, "preserve a row that already fits")
assert(not buy.levelWrites and not sell.levelWrites and not auctions.levelWrites)
local function resize(w)
    ah.w=w
    ah.scripts.OnSizeChanged(ah)
    flush()
end
-- At exactly 246 usable units all three fit. At 245 the third must wrap.
resize(274)
assert(auctions.left==buy.left and buy.top-auctions.top==28)
assert(buy.level>auctions.level and sell.level>auctions.level, "selected lip behind wrapped row")
assert(not auctions.levelWrites, "do not lower the last row")
local raisedBuy, raisedSell=buy.levelWrites,sell.levelWrites
for i=1,10 do emit("AUCTION_HOUSE_SHOW") end
assert(buy.levelWrites==raisedBuy and sell.levelWrites==raisedSell, "repeated level changes")
-- A 32-unit selected frame shares only its lower four units with
-- the following row, whose label starts well inside the top border.
sell.h=32
sell.scripts.OnSizeChanged(sell)
flush()
assert(buy.top-auctions.top==28 and auctions.top-(sell.top-sell.h)==4)
assert(auctions.top-8 < sell.top-sell.h, "keep the next label clear")
resize(275)
assert(auctions.left==211 and auctions.top==buy.top)
assert(buy.level==6 and sell.level==7 and auctions.level==9, "restore original levels")
resize(274)
sell.h=48
sell.scripts.OnSizeChanged(sell)
flush()
assert(buy.top-auctions.top==44, "limit overlap on a taller tab to four units")
sell.h=30
sell.shown=false
sell.scripts.OnHide(sell)
flush()
assert(auctions.top==buy.top and auctions.left==128)
assert(sell.level==7 and buy.level==6, "restore hidden and unwrapped tabs")
sell.shown=true
sell.scripts.OnShow(sell)
flush()
assert(auctions.top<buy.top)
-- A tab with a different local scale still occupies its real physical width.
auctions.scale=0.5
emit("UI_SCALE_CHANGED")
assert(auctions.left*0.5==211 and auctions.top*0.5==buy.top)
auctions.scale=1
auctions.point=nil
auctions.left=0
emit("UI_SCALE_CHANGED")
assert(auctions.left==buy.left)
local extra=CreateFrame()
extra.w=100
extra.level=12
ah.Tabs[4]=extra
emit("ADDON_LOADED")
assert(extra.top==auctions.top and extra.left==128)
assert(buy.level>extra.level and sell.level>extra.level, "respect the highest lower tab")
local function hit(x,down)
    local best
    for _,b in ipairs(ah.Tabs) do
        local y=buy.top-down
        if x>=b.left and x<b.left+b.w and y<=b.top and y>b.top-b.h
            and (not best or best.level<b.level) then best=b end
    end
    return best
end
buy.h=32
assert(hit(buy.left+15,30)==buy, "front edge visible")
assert(hit(buy.left+15,36)==auctions and hit(sell.left+15,42)==extra, "lower labels clickable")
extra:SetFrameLevel(14)
flush()
assert(buy.level>14 and sell.level>14, "external frame level reset")
local old=extra.writes
combat=true
resize(150)
assert(extra.writes==old)
combat=false
emit("PLAYER_REGEN_ENABLED")
assert(buy.top>sell.top and sell.top>auctions.top and auctions.top>extra.top)
assert(buy.top-extra.top==3*28, "apply the same compact pitch on every row")
assert(buy.level>sell.level and sell.level>auctions.level and auctions.level>extra.level)
resize(800)
assert(buy.level==6 and sell.level==7 and auctions.level==9 and extra.level==14)
-- Reopening or resizing must never ratchet levels up.
for i=1,20 do
    resize(150)
    assert(buy.level==17 and extra.level==14)
    resize(800)
    assert(buy.level==6 and extra.level==14)
end
assert(buy.writes==0 and #callbacks==0)
-- A parent can raise all its children when the window is brought forward.
for _,tab in ipairs(ah.Tabs) do tab.parent=ah end
resize(150)
ah.level=ah:GetFrameLevel()+3
for _,tab in ipairs(ah.Tabs) do tab.level=tab.level+3 end
emit("AUCTION_HOUSE_SHOW")
assert(buy.level==20 and extra.level==17)
resize(800)
assert(buy.level==9 and sell.level==10 and auctions.level==12 and extra.level==17)
-- No dependencies or scripts that poll the Auction House.
for _,f in ipairs(frames) do assert(not f.scripts.OnUpdate) end
