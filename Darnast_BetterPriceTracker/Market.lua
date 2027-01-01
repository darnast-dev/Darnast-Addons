local _,P=...
local D=DarnastAddons
local floor,find,sub=math.floor,string.find,string.sub
local legacy,legacyActive={},false
local loadedMarket,hasRecorder,fullHour
-- Share one list between automatic detection, the import allowlist and settings.
-- The house numbers are regional identifiers, not a sequence.
local houses={
    PvP={Horde=113,Alliance=110},
    Normal={Horde=114,Alliance=111},
    RP={Horde=120,Alliance=119},
    ["RP-PvP"]={Horde=124,Alliance=123}
}
local markets={}
P.marketChoices={{"auto","Automatic"}}
for _,region in ipairs({"eu","us"}) do
    for _,group in ipairs({"PvP","Normal","RP","RP-PvP"}) do
        for _,side in ipairs({"Horde","Alliance"}) do
            local key=region.."-"..houses[group][side]
            markets[key]=region:upper().." "..group.." "..side
            P.marketChoices[#P.marketChoices+1]={key,markets[key]}
        end
    end
end
local function detected()
    local region=GetCurrentRegion and GetCurrentRegion()
    region=region==3 and "eu" or region==1 and "us" or nil
    local side=UnitFactionGroup and UnitFactionGroup("player")
    if not region or (side~="Horde" and side~="Alliance") then return end
    local rules,active=Enum and Enum.GameRule,C_GameRules and C_GameRules.IsGameRuleActive
    if not rules or not active or not rules.RPRuleset or not rules.PvPRuleset then return end
    local hardcore=C_GameRules.IsHardcoreActive and C_GameRules.IsHardcoreActive()
    if rules.HardcoreRuleset then
        local flag=active(rules.HardcoreRuleset)
        if flag~=nil and flag~=false then return end
        if hardcore==nil then hardcore=flag end
    end
    if hardcore~=false then return end
    local pvp,rp=active(rules.PvPRuleset),active(rules.RPRuleset)
    if type(pvp)~="boolean" or type(rp)~="boolean" then return end
    local group=rp and (pvp and "RP-PvP" or "RP") or (pvp and "PvP" or "Normal")
    return region.."-"..houses[group][side]
end
function P.sameMarket()
    if not P.imported or P.db.market~=loadedMarket then return false end
    local ok,key=pcall(detected)
    return ok and key~=nil and key==P.marketKey
        and not (D.open and D.side and D.side~=UnitFactionGroup("player"))
end
local function validSource(key)
    return key=="auto" or key=="companion" or key=="local"
end
function P.setSource(key)
    if key=="tsm" then
        if P.db.source~="tsm" then P.db.beforeTSM=P.db.source end
        if P.cancelLocalScan then P.cancelLocalScan() end
        P.db.source="tsm"
        return true,"TradeSkillMaster selected. Use /reload after the TSM app syncs."
    end
    local explicit=key=="recorder" or key=="manual"
    if not explicit and not validSource(key) then return false,"Choose auto, local, recorder, manual, companion or tsm." end
    local choice=explicit and key or nil
    P.db.source=explicit and "companion" or key
    if choice~=P.db.importChoice then
        P.db.importChoice=choice
        P.loadImport()
    end
    local name=({recorder="Windows recorder",manual="Manual ZIP",["local"]="Local AH",companion="Imported",auto="Auto"})[key]
    if explicit and not P.imported then return true,name.." selected. "..P.note end
    return true,"Source set to "..name.."."
end
function P.setMarket(key)
    if key~="auto" and not markets[key] then
        return false,"Choose auto or an import market in /bpt settings, then /reload."
    end
    P.db.market=key
    return true,"Companion market set to "..(markets[key] or "auto")..". Use /reload to apply."
end
P.salesMarket,P.salesItem={},{}
function P.hour(t) return floor((t or D.now())/3600) end
-- Compatibility for a preloaded 1.x series. No legacy files are loaded
-- by the public TOC. Its unlabelled feed can only belong to EU house 113.
function P.umbral(hour,full,rows)
    legacy[hour]={full=full,rows=rows}
    if legacyActive and type(rows)=="table" and #rows==64 then
        rows.stamp,rows.full=hour*3600,full==1
        P.rows[hour]=rows
    end
end
function P.price(row,id)
    if not row then return end
    if P.compact then
        local a=P.compactSeries(id,P.hour())
        local h=P.hour(row.stamp)
        return a.values[h],a.units[h]
    end
    local s=row[id%64+1]
    local _,i=find(s,","..id..":",1,true)
    if not i then return end
    local last=find(s,",",i+1,true)
    if not last or last-i>24 then return end
    local part=sub(s,i+1,last-1)
    local p,q=part:match("^(%d+):(%d+)$")
    if not p then p=part:match("^(%d+)$") end
    if not p or #p>11 or q and #q>11 then return end
    return tonumber(p),tonumber(q)
end
local function integer(n,max)
    return type(n)=="number" and n>=0 and n<=max and n==floor(n)
end
local function buckets(row)
    if type(row)~="table" or #row~=64 then return false end
    for i=1,64 do
        local s=row[i]
        -- Check framing here and parse individual records only on demand.
        if type(s)~="string" or #s>1000000 or sub(s,1,1)~="," or sub(s,-1)~="," then return false end
    end
    return true
end
local function itemRows(items,detail)
    if type(items)~="table" then return false end
    for id,row in pairs(items) do
        if not integer(id,10000000) or id==0 then return false end
        if detail then
            if type(row)~="table" or type(row[1])~="string" or #row[1]>36000
                or type(row[2])~="string" or #row[2]>450000 then return false end
        elseif type(row)~="string" or #row>36000 then return false end
    end
    return true
end
local function validate(t,now)
    if type(t)~="table" or (t.schema~=1 and t.schema~=2) or (t.region~="us" and t.region~="eu")
        or not integer(t.house,124) or not markets[t.region.."-"..t.house] then return false end
    if not P.marketKey then return false,"Choose an import market in /bpt settings, then /reload." end
    if t.region.."-"..t.house~=P.marketKey then
        return false,(P.manual and "Ignored manual data for " or "Ignored companion data for ")..markets[t.region.."-"..t.house]..". Selected market is "..P.realm.."."
    end
    if t.schema==2 then return not P.manual and P.validCompact(t,now) end
    if type(t.prices)~="table" or type(t.salesMarket)~="table" or not integer(t.salesAsOf,now)
        or not itemRows(t.salesItem,true) then return false end
    local s=t.seasons
    -- Season summaries are built on the desktop clock. At an hour boundary
    -- it can roll over just before the realm clock. Ignore that summary only.
    if s~=nil and (type(s)~="table" or not integer(s.asof,now+1) or not integer(s.last,s.asof)
        or s.first~=nil and not integer(s.first,s.last) or s.begin~=nil and not integer(s.begin,s.last)
        or not itemRows(s.items) or not itemRows(s.edge)) then return false end
    for h,row in pairs(t.prices) do
        if not integer(h,now) or type(row)~="table" or (row.full~=0 and row.full~=1)
            or not buckets(row.rows) then return false end
    end
    for h,row in pairs(t.salesMarket) do
        if not integer(h,now) or not buckets(row) then return false end
    end
    return true
end
-- A full flag alone can describe 64 empty buckets. Check for a readable
-- price once at login, without unpacking the market on every UI refresh.
local function snapshotHour(row)
    for i=1,64 do
        local id=tonumber(row[i]:match("^,(%d+):"))
        if integer(id,10000000) and id>0 and (P.price(row,id) or 0)>0 then
            return P.hour(row.stamp)
        end
    end
end
function P.init()
    local old=type(Darnast_BetterPriceTrackerDB)=="table" and Darnast_BetterPriceTrackerDB or {}
    -- Keep 1.x realm data out of both histories. The recorder is read-only.
    local days=(old.days==7 or old.days==30) and old.days or 1
    local key=type(old.openKey)=="string" and old.openKey or "H"
    local id=integer(old.item,10000000) and old.item>0 and old.item or nil
    P.db={days=days,item=id,openKey=key,tooltipSide=old.tooltipSide,
        auctioneer=old.auctioneer==true,
        windowScale=type(old.windowScale)=="number" and old.windowScale>=.65 and old.windowScale<=2 and old.windowScale or 1,
        importChoice=(old.source=="companion" or old.source=="tsm")
            and (old.importChoice=="recorder" or old.importChoice=="manual") and old.importChoice or nil,
        hoverModifier=(old.hoverModifier=="ALT" or old.hoverModifier=="CTRL") and old.hoverModifier or "SHIFT",
        source=(validSource(old.source) or old.source=="tsm") and old.source or "auto",
        beforeTSM=validSource(old.beforeTSM) and old.beforeTSM or "auto",
        tsmHistory=type(old.tsmHistory)=="table" and old.tsmHistory or {},
        market=markets[old.market] and old.market or "auto",
        localHistory=type(old.localHistory)=="table" and old.localHistory or {}}
    Darnast_BetterPriceTrackerDB=P.db
    if P.db.market=="auto" then
        local ok,result=pcall(detected)
        P.marketKey=ok and result or nil
    else P.marketKey=P.db.market end
    P.realm=markets[P.marketKey] or "Market unknown"
    loadedMarket=P.db.market
    P.loadImport()
end
-- Never combine providers, imports or price bases. The manual ZIP and
-- older recorders use schema 1. The Auction House recorder uses schema 2.
function P.importData()
    local choice=P.db.importChoice
    if choice=="manual" then return Darnast_BPTManual,true end
    if choice=="recorder" then return Darnast_BPTData,false end
    return Darnast_BPTData or Darnast_BPTManual,Darnast_BPTData==nil and Darnast_BPTManual~=nil
end
function P.loadImport()
    local data,manual=P.importData()
    P.manual=manual
    hasRecorder,fullHour=data~=nil,nil
    legacyActive=false
    if data==nil and not P.db.importChoice and next(legacy) then
        data={schema=1,region="eu",house=113,prices=legacy,salesMarket=P.salesMarket,
            salesItem=P.salesItem,salesAsOf=P.salesAsOf or 0,seasons=P.seasons}
    end
    P.rows,P.salesMarket,P.salesItem,P.compact={},{},{},nil
    P.archived,P.imported=0,false
    P.seasons,P.last,P.lastRecorded,P.salesAsOf,P.note=nil,nil,nil,nil,nil
    if data==nil then
        P.note=P.manual and "No ZIP loaded. Install Darnast_BPTManual beside the addon and restart WoW."
            or "No import loaded. After the first sync, restart WoW and enable Better Price Tracker - Local Data."
        return
    end
    local now=P.hour()
    local valid,note=validate(data,now)
    if not valid then P.note=note or (P.manual and "Invalid ZIP data. Replace Darnast_BPTManual and restart WoW." or "Invalid or incompatible companion data. Check the export, then /reload.") return end
    P.imported=true
    if data.schema==2 then
        P.openCompact(data,now)
        if P.last then fullHour=data.stamp end
        if now-data.stamp>2 then P.note="Prices may be stale. Check the recorder, then /reload." end
        return
    end
    legacyActive=data.prices==legacy
    P.salesItem,P.salesAsOf=data.salesItem,data.salesAsOf
    if data.seasons and data.seasons.asof<=now then P.seasons=data.seasons end
    for h,row in pairs(data.salesMarket) do if h>=now-719 then P.salesMarket[h]=row end end
    for h,entry in pairs(data.prices) do
        if h>=now-719 then
            local row={stamp=h*3600,full=entry.full==1}
            for i=1,64 do row[i]=entry.rows[i] end
            P.rows[h]=row
            P.archived=P.archived+1
            if row.full and (not P.last or row.stamp>P.last.stamp) then P.last=row end
            P.lastRecorded=math.max(P.lastRecorded or 0,row.stamp)
        end
    end
    if P.last then fullHour=snapshotHour(P.last) end
    if P.manual then
        P.note="Manual snapshot. Replace Darnast_BPTManual for newer prices. Only the selected item has hourly history."
    elseif not P.lastRecorded then P.note="No companion prices loaded. Check the export, then /reload."
    elseif now-P.hour(P.lastRecorded)>2 then P.note="Prices may be stale. Check the companion, then /reload." end
end
-- WoW sees only the imported snapshot, independent of the chart source.
function P.recorderStatus()
    if P.db.market~=loadedMarket then
        return "pending","Reload required","Use /reload to apply your new import market."
    elseif not hasRecorder then
        if P.manual then return "missing","No ZIP loaded","Install Darnast_BPTManual beside the addon and restart WoW." end
        return "missing","No data loaded","Enable Darnast_BPTData and restart WoW after the first export."
    elseif not P.imported then
        if P.manual then return "invalid","Check ZIP","Check your ZIP market and replace the data folder. Restart WoW." end
        return "invalid","Check import","Check the recorder export and import market, then /reload."
    elseif P.manual and fullHour then
        local age=P.hour()-fullHour
        return age>2 and "stale" or "fresh","Manual ZIP   /   "..age.."h old","Replace Darnast_BPTManual and restart WoW to update."
    elseif P.manual then
        return "partial","No recent snapshot","Replace Darnast_BPTManual and restart WoW to update."
    elseif not P.lastRecorded then
        return "missing","No prices loaded","No prices in the last 30 days. Check the recorder and /reload."
    elseif not P.last then
        return "partial","Partial history","Only item history loaded. Check the recorder, then /reload."
    end
    local age=fullHour and P.hour()-fullHour
    if not age or age<0 then
        return "invalid","Check import","Check the recorder clock and price export, then /reload."
    elseif age>2 then
        return "stale","Last sync "..age.."h ago","Check the recorder, then /reload to load newer prices."
    end
    return "fresh",age==0 and "Synced this hour" or "Synced "..age.."h ago",
        "Full prices for "..P.realm..". Use /reload for updates."
end
local function otherHouse()
    return D.open and D.side and UnitFactionGroup and D.side~=UnitFactionGroup("player")
end
-- Auto can fall back to local prices before the first export. A blank chart
-- alone cannot tell us whether the desktop recorder is installed or running.
function P.historyHint()
    local source=P.db and P.db.source
    if source~="companion" and (source~="auto" or otherHouse()) then return "" end
    local status=P.recorderStatus()
    if status=="invalid" or status=="pending" then return "" end
    if P.manual then return P.note or "" end
    if source=="auto" and not P.imported then
        return "Using the recorder? It may still be downloading history. Try /reload later."
    end
    return "The recorder may still be downloading history. Try /reload later."
end
function P.series(id,now,forcedSource)
    if P.studyID and id==P.studyID then return P.studySeries(now) end
    local source=forcedSource or P.db.source
    if source=="tsm" then return P.tsmSeries(id,now) end
    -- Neutral/opposing auctioneers use a separate book. Only an explicit
    -- selection of the companion source should show faction prices there.
    if P.localSeries and (source=="local" or (source=="auto" and (not P.imported or otherHouse()))) then
        return P.localSeries(id,now,forcedSource=="local")
    end
    local a
    if P.compact then
        a=P.compactSeries(id,now)
    else
        a={id=id,now=now,values={},stamp={},units={},sourceLabel="Umbral Market",localData=false}
        for h=now-719,now do
            local p,q=P.price(P.rows[h],id)
            if p and p>0 then
                a.values[h],a.stamp[h]=p,P.rows[h].stamp
                a.units[h]=q
                a.latest=h
            end
        end
    end
    -- Select a whole series. Mixing snapshots would change the price basis
    -- mid-chart and attribute external sales to personally observed stock.
    if source=="auto" and P.localSeries and (not a.latest or now-a.latest>2) then
        local b=P.localSeries(id,now)
        if b.latest and (not a.latest or b.latest>a.latest) then return b end
        if not a.latest then
            if not a.tk then P.attachSales(a) end
            if a.note then return a end
            if not a.lastSaleHour and not next(a.listed) and not P.salesItem[id]
                and not (P.seasons and P.seasons.items[id]) then return b end
            return a
        end
    end
    if not a.tk then P.attachSales(a) end
    return a
end
function P.stats(a,days)
    local n,sum,lo,hi=0,0
    for h=a.now-days*24+1,a.now do
        local p=a.values[h]
        if p then
            n,sum=n+1,sum+p
            lo=math.min(lo or p,p)
            hi=math.max(hi or p,p)
        end
    end
    return n,n>0 and floor(sum/n+.5) or nil,lo,hi
end
