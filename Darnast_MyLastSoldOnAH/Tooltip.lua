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

local function add(t)
    if t~=tip or added or not IsShiftKeyDown() then return end
    local unit=price()
    if not unit then return end
    added=true
    local g,s,c=math.floor(unit/10000),math.floor(unit/100)%100,unit%100
    t:AddDoubleLine("My Last Sold on AH:",g.."g "..s.."s "..c.."c",1,.82,0,1,1,1)
end

-- Only the regular hover tooltip. Never rewrite lines belonging to other addons.
tip:HookScript("OnTooltipCleared",function() added=false end)
if Auctionator and Auctionator.Tooltip and type(Auctionator.Tooltip.AddAuctionTip)=="function" then
    hooksecurefunc(Auctionator.Tooltip,"AddAuctionTip",add)
end
TooltipDataProcessor.AddTooltipPostCall(itemType,add)

-- Request a native rebuild for a stationary cursor. WoW may have rebuilt
-- it already, and either Shift key can keep the modifier active.
local frame=CreateFrame("Frame")
frame:RegisterEvent("MODIFIER_STATE_CHANGED")
frame:SetScript("OnEvent",function(_,_,key)
    if key~="LSHIFT" and key~="RSHIFT" then return end
    if tip:IsForbidden() or not tip:IsShown() then return end
    if IsShiftKeyDown() then
        if added or not price() then return end
    elseif not added then return end
    tip:RefreshDataNextUpdate()
end)
