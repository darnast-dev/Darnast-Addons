-- Optional comparison for the selected base item on Price history.
-- Auctioneer's aggregate has no observation timestamp. Never add it
-- to a series, saved history, heatmap, forecast, or the public API.
local _,P=...
local D=DarnastAddons

function P.auctioneerPrice(id)
    if not P.db or P.db.auctioneer~=true then return nil end
    if type(id)~="number" or id<1 or id>10000000 or id%1~=0 or id==P.studyID then return nil end
    local api=type(AucAdvanced)=="table" and AucAdvanced.API
    if type(api)~="table" or type(api.GetMarketValue)~="function" then
        return nil,"Auctioneer unavailable. Enable it and /reload."
    end
    -- Query Auctioneer's own market only. Avoid comparing a neutral
    -- house or a different imported market to the character's prices.
    if (D.open and D.side and D.side~=UnitFactionGroup("player"))
        or (P.imported and (P.db.source=="auto" or P.db.source=="companion")
            and not P.sameMarket()) then
        return nil,"Auctioneer hidden. Market match unconfirmed."
    end
    -- The first return value is the market estimate in copper per unit.
    -- Numeric IDs let Auctioneer resolve the link using its own API.
    local ok,value=pcall(api.GetMarketValue,id)
    if not ok then return nil,"Auctioneer unavailable. Try again after a scan." end
    if (issecretvalue and issecretvalue(value)) or type(value)~="number"
        or value~=value or value<1 or value>1000000000000 then
        return nil,"Auctioneer has no estimate for this item."
    end
    return math.floor(value+.5)
end

function P.auctioneerLabel(id)
    local price,note=P.auctioneerPrice(id)
    if price then return "Auctioneer estimate   /   "..D.money(price).."   /   Age unknown" end
    return note or ""
end
