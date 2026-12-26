-- Optional AuctionDB history for WoW Forever. Never execute AppHelper data,
-- call the loader, modify TSM, or copy a login time into the price history.
local addon,P=...
local D=DarnastAddons
local key,market,pending,started,loaded,latest,previewReason
local budget=16*1024*1024
local function identify()
    local rules=Enum and Enum.GameRule
    local active=C_GameRules and C_GameRules.IsGameRuleActive
    local side=UnitFactionGroup("player")
    local region=GetCurrentRegion and GetCurrentRegion()
    if not region or not active or not rules or (side~="Horde" and side~="Alliance") then return end
    local pvp,rp=active(rules.PvPRuleset),active(rules.RPRuleset)
    local hc
    if rules.HardcoreRuleset then hc=active(rules.HardcoreRuleset) end
    if hc==nil and C_GameRules.IsHardcoreActive then hc=C_GameRules.IsHardcoreActive() end
    if type(pvp)~="boolean" or type(rp)~="boolean" or type(hc)~="boolean" then return end
    local realm=hc and "Hardcore" or rp and (pvp and "Roleplay PvP" or "Roleplay") or pvp and "PvP" or "Normal"
    market=realm.."-"..side
    key=region.."@"..market
end
-- The public price API has no timestamp. Observe just the matching realm
-- payload when it passes from AppHelper to TSM, after our settings load.
-- TradeSkillMaster is an optional dependency. AppHelper must load later.
local listener=CreateFrame("Frame")
listener:RegisterEvent("ADDON_LOADED")
listener:SetScript("OnEvent",function(self,_,name)
    if name~=addon then return end
    self:UnregisterEvent("ADDON_LOADED")
    local db=Darnast_BetterPriceTrackerDB
    if type(db)~="table" or db.source~="tsm" then return end
    previewReason="No dated TSM feed. Check AppHelper and sync, then /reload. If it loads too early, only previews are available."
    if type(TSM_APPHELPER_LOAD_DATA)~="function" or not hooksecurefunc then return end
    pcall(hooksecurefunc,"TSM_APPHELPER_LOAD_DATA",function(tag,realm,data)
        if started or tag~="AUCTIONDB_NON_COMMODITY_DATA" or type(realm)~="string"
            or type(data)~="string" or #data>4000000 then return end
        -- Faction can still be unavailable when our own ADDON_LOADED fires.
        if not key then pcall(identify) end
        if key and realm:lower()==market:lower() then pending=data end
    end)
end)

-- Keep only numeric base items and the two AuctionDB fields used by the
-- chart. A different schema falls back to the public API for display.
local function pack(raw,now)
    local stamp=tonumber(raw:sub(1,180):match('^return {downloadTime=(%d+),fields={"itemString","minBuyout","numAuctions","marketValueRecent"},data={'))
    if not stamp or stamp>D.now() or P.hour(stamp)<now-719 or raw:sub(-2)~="}}" then return end
    local row={stamp=stamp}
    for i=1,64 do row[i]={} end
    local n=0
    for id,p,q in raw:gmatch("{(%d+),([0-9A-V]+),([0-9A-V]+),[0-9A-V]+}") do
        if #id<=8 and tonumber(id)>0 and tonumber(id)<=10000000 and #p<=10 and p~="0" and #q<=7 then
            local bucket=row[tonumber(id)%64+1]
            bucket[#bucket+1]=id..":"..p..":"..q
            n=n+1
        end
    end
    if n==0 then return end
    for i=1,64 do row[i]=","..table.concat(row[i],",").."," end
    return row
end
local function size(row,h)
    if type(row)~="table" or type(row.stamp)~="number" or row.stamp>D.now()
        or P.hour(row.stamp)~=h or #row~=64 then return end
    local bytes=1024
    for i=1,64 do
        local s=row[i]
        if type(s)~="string" or #s>1000000 or s:sub(1,1)~="," or s:sub(-1)~="," then return end
        bytes=bytes+#s
    end
    return bytes
end
function P.startTSM()
    started=true
    if not key then pcall(identify) end
    P.tsmMarket=market
    local history,now=P.db.tsmHistory,P.hour()
    if pending and key and P.db.source=="tsm" then
        local row=pack(pending,now)
        if row then
            local h=P.hour(row.stamp)
            if type(history[key])~="table" then history[key]={} end
            local old=history[key][h]
            if not size(old,h) or old.stamp<row.stamp then history[key][h]=row end
            loaded=row.stamp
        else
            previewReason="Unrecognised or out-of-range TSM snapshot. Only undated previews are available. Check for updates."
        end
    end
    pending=nil
    -- Discard the oldest snapshots first, across markets. A reload of the
    -- same file neither advances the chart nor consumes another slot.
    local slots,bytes={},0
    for k,hours in pairs(history) do
        if type(hours)~="table" or type(k)~="string" then history[k]=nil
        else
            for h,row in pairs(hours) do
                local n=type(h)=="number" and h>=now-719 and h<=now and size(row,h)
                if n then
                    slots[#slots+1]={hours=hours,h=h,n=n,stamp=row.stamp}
                    bytes=bytes+n
                else hours[h]=nil end
            end
            if not next(hours) then history[k]=nil end
        end
    end
    if bytes>budget then
        table.sort(slots,function(a,b) return a.stamp<b.stamp end)
        for _,slot in ipairs(slots) do
            slot.hours[slot.h]=nil
            bytes=bytes-slot.n
            if bytes<=budget then break end
        end
    end
    latest=nil
    for _,row in pairs(history[key] or {}) do
        if not latest or row.stamp>latest.stamp then latest=row end
    end
end
local function number(s)
    if not s or #s>10 then return end
    -- WoW's base conversion is limited to a 32-bit word.
    local v=#s<=6 and tonumber(s,32) or tonumber(s:sub(1,-7),32)*1073741824+tonumber(s:sub(-6),32)
    if v>0 then return v end
end
local function quote(row,id)
    local bucket=row[id%64+1]
    local _,at=bucket:find(","..id..":",1,true)
    if not at then return end
    local p,q=bucket:sub(at+1,at+20):match("^([0-9A-V]+):([0-9A-V]+),")
    return number(p),number(q)
end
local function api()
    return type(TSM_API)=="table" and type(TSM_API.GetCustomPriceValue)=="function" and TSM_API.GetCustomPriceValue
end
local function value(get,source,id)
    local ok,v=pcall(get,source,"i:"..id)
    if ok and type(v)=="number" and v>0 and v<9007199254740992 and v%1==0 then return v end
end
function P.tsmStatus()
    if not api() then return "Enable TradeSkillMaster and its AppHelper, sync the TSM Desktop App, then /reload." end
    if not key then return "TSM market unknown. Only the current API quote is available." end
    if not loaded then return previewReason or "Sync the TSM Desktop App and /reload to load a dated snapshot. Undated prices stay out of history." end
    return "TSM snapshot   /   "..market.."   /   "..D.realmDate("%d %b %H:%M",loaded).." realm time. Use /reload after sync."
end
function P.tsmIDs()
    local ids={}
    if latest then
        for i=1,64 do for id in latest[i]:gmatch(",(%d+):") do ids[tonumber(id)]=true end end
    end
    if P.db.item then ids[P.db.item]=true end
    return ids
end
function P.tsmSeries(id,now)
    local a={id=id,now=now,values={},stamp={},units={},sold={},sure={},listed={},
        tsm=true,localData=true,sourceLabel="TSM  /  Minimum buyout"}
    local hours=P.db.tsmHistory[key]
    for h,row in pairs(hours or {}) do
        if h>=now-719 and h<=now then
            local p,q=quote(row,id)
            if p then
                a.values[h],a.units[h],a.stamp[h]=p,q,row.stamp
                if not a.latest or h>a.latest then a.latest=h end
            end
        end
    end
    -- First enable, earlier AppHelper load, or incompatible snapshot.
    -- A quote with unknown scan time is useful, but is never a chart point.
    local get=api()
    -- An older AppHelper download may fill a gap, but its API preview
    -- must not displace a newer dated price for this item.
    local older=loaded and a.latest and a.stamp[a.latest]>loaded
    if get and not older and (not loaded or not a.latest or a.stamp[a.latest]~=loaded) then
        a.preview=value(get,"DBMinBuyout",id)
        if a.preview then a.previewCount=value(get,"DBNumAuctions",id) end
    end
    if not loaded or not get then a.note=P.tsmStatus()
    elseif older then a.note="Showing a newer saved TSM price. Sync the TSM Desktop App, then /reload."
    elseif a.preview then a.note="TSM returned an undated quote only. This preview stays out of the chart and forecast."
    elseif not a.latest or a.stamp[a.latest]~=loaded then
        a.note="No minimum buyout for this item in the latest TSM snapshot. Earlier prices stay in history."
    elseif now-a.latest>2 then a.note="Older TSM price. Sync the TSM Desktop App, then /reload."
    else a.note="TSM auction counts are separate from sales. Use /reload after the TSM Desktop App updates." end
    return a
end
