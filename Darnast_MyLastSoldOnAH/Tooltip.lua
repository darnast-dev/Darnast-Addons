local _,M=...
local tip=GameTooltip
local added=false
local itemType=Enum.TooltipDataType.Item
local function price()
    if tip:IsForbidden() then return end
    local data=tip:GetPrimaryTooltipData()
    if not data or data.type~=itemType then return end
    local name,link=tip:GetItem()
    local id=data.id
    if issecretvalue and (issecretvalue(name) or issecretvalue(id) or issecretvalue(link)) then return end
    if not id and link then id=tonumber(link:match("item:(%d+)")) end
    if not name or name=="" then
        name=id and C_Item.GetItemNameByID(id)
        if issecretvalue and issecretvalue(name) then return end
    end
    return M.price(id,name)
end

-- Use the built-in money textures. Keep the lower denominations aligned
-- with the Auction and Vendor lines even when Auctionator isn't installed.
local gold=" |TInterface\\MoneyFrame\\UI-GoldIcon:12:12:0:0|t "
local silver=" |TInterface\\MoneyFrame\\UI-SilverIcon:12:12:0:0|t "
local copper=" |TInterface\\MoneyFrame\\UI-CopperIcon:12:12:0:0|t"
local function money(unit)
    local g,s,c=math.floor(unit/10000),math.floor(unit/100)%100,unit%100
    if g>0 then return g..gold..string.format("%02d",s)..silver..string.format("%02d",c)..copper end
    if s>0 then return s..silver..string.format("%02d",c)..copper end
    return c..copper
end

local function add(t)
    if t~=tip or added or not M.held() then return end
    local unit=price()
    if not unit then return end
    added=true
    t:AddDoubleLine("My Last Sold on AH:",money(unit),1,.82,0,1,1,1)
end

-- Only the regular hover tooltip. Never rewrite lines belonging to other addons.
tip:HookScript("OnTooltipCleared",function() added=false end)
if Auctionator and Auctionator.Tooltip and type(Auctionator.Tooltip.AddAuctionTip)=="function" then
    hooksecurefunc(Auctionator.Tooltip,"AddAuctionTip",add)
end
TooltipDataProcessor.AddTooltipPostCall(itemType,add)

-- Rebuild only when this line needs to appear or disappear. Query the
-- combined state so releasing one side still respects the other side.
function M.refresh()
    if tip:IsForbidden() or not tip:IsShown() then return end
    if M.held() then
        if added or not price() then return end
    elseif not added then return end
    tip:RefreshDataNextUpdate()
end

local frame=CreateFrame("Frame")
frame:RegisterEvent("MODIFIER_STATE_CHANGED")
frame:SetScript("OnEvent",function(_,_,key)
    if key=="L"..M.modifier() or key=="R"..M.modifier() then M.refresh() end
end)
