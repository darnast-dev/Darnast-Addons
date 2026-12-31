-- In-game, single-item reads only. No provider price feed or saved tables escape.
local _,P=...
local D=DarnastAddons
local credit="Better Price Tracker by Darnast"
local api={version=1,credit=credit,url="https://www.curseforge.com/wow/addons/better-price-tracker"}
function api.FormatLabel(text)
    return tostring(text or "").."  |cff8ccfff"..credit.."|r"
end

-- Detail rows override market estimates, including explicit gaps. Reuse the
-- same merge as Demand, then count only observed hours, including zeros.
local function addSales(r,now)
    if P.db.source=="tsm" or P.db.source=="local" or not P.sameMarket() then return end
    local a={id=r.itemID,now=now}
    P.attachSales(a)
    if not a.lastSaleHour or now-a.lastSaleHour>24 then return end
    local total,n=0,0
    for h=now-167,now do
        if a.sold[h] then total,n=total+a.sold[h],n+1 end
    end
    if n<24 then return end
    r.estimatedDailySales=24*total/n
    r.salesHours,r.salesTimestamp=n,a.lastSaleHour*3600
    r.salesMarketMatches,r.salesMarket,r.salesSource=true,P.marketKey,"auctionhouse.tk.gg"
end
function api.GetItem(id)
    if type(id)~="number" or id<1 or id>10000000 or id%1~=0 or not P.db then return nil end
    local now=P.hour()
    local r={itemID=id,credit=credit,url=api.url,salesMarketMatches=false}
    local a=P.localSeries(id,now)
    if a.latest then
        r.price,r.timestamp,r.source=a.values[a.latest],a.stamp[a.latest],a.sourceLabel
        r.realm=GetRealmName()
        r.faction=(D.open and D.side) or UnitFactionGroup("player")
        r.hours24,r.average24h=P.stats(a,1)
        r.hours7d,r.average7d=P.stats(a,7)
        r.hours30d,r.average30d=P.stats(a,30)
    end
    addSales(r,now)
    if r.price or r.salesMarketMatches then return r end
end
DarnastBPT=api
