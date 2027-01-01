-- Passive Auction House history. No scan requests, polling or Auctionator dependency.
local _,P=...
local D,A=DarnastAddons,C_AuctionHouse
local floor,ceil=math.floor,math.ceil
local limit=200000
local byHour,total,oldest,lastHour={},0
local history,frame,active
local function market()
    -- Common.lua retains the last NPC side after close. Outside the AH,
    -- always show the player's own faction rather than a neutral book.
    local side=(D.open and D.side) or UnitFactionGroup("player") or "Unknown"
    return tostring(GetCurrentRegion and GetCurrentRegion() or 0).." / "..GetRealmName().." / "..side
end
local function count(h,n)
    byHour[h]=(byHour[h] or 0)+n
    total=total+n
    if not oldest or h<oldest then oldest=h end
end
local function trim(now,needed,protect)
    -- Discard whole hours across markets rather than arbitrarily dropping
    -- half of one scan. Never let a current-hour flood grow past the cap.
    while oldest and (oldest<now-719 or (total+(needed or 1)>limit and oldest<(protect or now))) do
        for key,hours in pairs(history) do
            hours[oldest]=nil
            if not next(hours) then history[key]=nil end
        end
        total=total-byHour[oldest]
        byHour[oldest],oldest=nil,nil
        for h in pairs(byHour) do if not oldest or h<oldest then oldest=h end end
    end
    lastHour=now
end
local function positive(n)
    return type(n)=="number" and n>0 and n<9007199254740992 and n%1==0
end
-- Keep the saved data compact. No links, owners, seller IDs or auction IDs.
local function unpackRow(row)
    if type(row)~="string" then return end
    local t,q,p,w=row:match("^(%d+):(%d+):(%d*):(%d*)$")
    return tonumber(t),tonumber(q),tonumber(p),tonumber(w)
end
local function save(key,id,t,q,p,w,scan)
    local h,now=P.hour(t),P.hour()
    if h<now-719 or h>now or not positive(id) or (q~=0 and not positive(q)) then return end
    if now~=lastHour then trim(now) end
    local hours=history[key]
    local data=hours and hours[h]
    local prior=data and data[id]
    if prior then
        local stamp,_,_,avg=unpackRow(prior)
        -- A slow full scan must not overwrite a newer manual lookup.
        -- Preserve a complete commodity book over a browse low in its slot.
        if stamp and (stamp>t or (scan and stamp==t and (avg or not w)) or (avg and not w and q>0)) then return end
    else
        if total>=limit then trim(now) end
        if total>=limit then return end
        hours=history[key] or {}
        history[key]=hours
        data=hours[h] or {}
        hours[h]=data
        count(h,1)
    end
    local row=t..":"..q..":"..(p or "")..":"..(w or "")
    if row==prior then return end
    data[id]=row
    return true
end
function P.localIDs()
    local ids,now={},P.hour()
    for h,data in pairs(history and history[market()] or {}) do
        if h>=now-719 and h<=now then for id in pairs(data) do ids[id]=true end end
    end
    return ids
end
function P.localSeries(id,now,minimumOnly)
    local a={id=id,now=now,values={},units={},stamp={},sold={},sure={},listed={},
        sourceLabel="Local Auction House",localData=true}
    local hours=history and history[market()]
    if not hours then return a end
    -- Pick one price definition for the entire plot and its statistics.
    -- A browse-only hour may still supply stock on a weighted chart.
    local weighted
    for h=now,now-719,-1 do
        local row=hours[h] and hours[h][id]
        if row then
            local t,q,p,w=unpackRow(row)
            a.units[h]=q
            if p and weighted==nil then
                weighted=not minimumOnly and w~=nil
                a.sourceLabel=weighted and "Local AH  /  Cheapest 15%" or "Local AH  /  Minimum buyout"
            end
            if weighted then p=w end
            if p then a.values[h],a.stamp[h],a.latest=p,t,a.latest or h end
        end
    end
    return a
end

local function add(book,q,p)
    book.q=book.q+q
    if not positive(p) then return end
    book.low=math.min(book.low or p,p)
    book.units=book.units+q
    book.levels[p]=(book.levels[p] or 0)+q
    if q>1 then book.stack=true end
end
local function average(book)
    if book.units==0 then return end
    local prices={}
    for p in pairs(book.levels) do prices[#prices+1]=p end
    table.sort(prices)
    local depth=ceil(book.units*15/100)
    local remaining,sum=depth,0
    for _,p in ipairs(prices) do
        local n=math.min(remaining,book.levels[p])
        sum,remaining=sum+p*n,remaining-n
        if remaining==0 then return floor(sum/depth+.5) end
    end
end
local function detail(arg,commodity)
    local id=commodity and arg or type(arg)=="table" and arg.itemID
    if not positive(id) then return end
    local full,n,read,quantity
    if commodity then
        full,n,read,quantity=A.HasFullCommoditySearchResults,A.GetNumCommoditySearchResults,
            A.GetCommoditySearchResultInfo,A.GetCommoditySearchResultsQuantity
    else
        full,n,read,quantity=A.HasFullItemSearchResults,A.GetNumItemSearchResults,
            A.GetItemSearchResultInfo,A.GetItemSearchResultsQuantity
    end
    if not (full and n and read and full(arg)) then return end
    local size=n(arg)
    if size~=0 and not positive(size) then return end
    local book={q=0,units=0,levels={}}
    for i=1,size do
        local r=read(arg,i)
        if not r or (r.itemID and r.itemID~=id) or (r.itemKey and r.itemKey.itemID~=id) then return end
        local q=r.quantity or (not commodity and 1)
        if not positive(q) then return end
        if commodity then
            if not positive(r.unitPrice) then return end
            add(book,q,r.unitPrice)
        else
            add(book,q,positive(r.buyoutAmount) and ceil(r.buyoutAmount/q))
        end
    end
    if quantity and quantity(arg)~=book.q then return end
    if save(market(),id,D.now(),book.q,book.low,commodity and average(book) or nil) then P.changed(id) end
end
local lastScan,reading,pricing,summary,observing
function P.localScanStatus()
    if P.db.source=="tsm" then return "Local scans paused in TSM mode. Select /bpt source local before scanning." end
    local note=lastScan or "No completed local scan this session. Keep the AH open until the scan finishes."
    if P.db.source=="companion" then note=note.." Imported hides local scans. Use /bpt source local."
    elseif P.db.source=="auto" and P.imported then note=note.." Auto can prefer recent imports. Use /bpt source local for scans." end
    return note
end

-- Commit in one pass after every batch has been read and priced. Never
-- expose a partial scan if the buffer expires or the source changes.
local function commit(all,key,t,label,scan)
    if P.db.source=="tsm" then return end
    local h,now=P.hour(t),P.hour()
    if h<now-719 or h>now then return end
    local existing=history[key] and history[key][h]
    local needed,prices=0,0
    for id,b in pairs(all) do
        if not b.invalid then
            if not (existing and existing[id]) then needed=needed+1 end
            if b.low then prices=prices+1 end
        end
    end
    if needed+(byHour[h] or 0)>limit then
        lastScan=label.." exceeds the local history limit."
        return
    end
    trim(now,needed,h)
    if total+needed>limit then lastScan="Local history full. Try again next hour." return end
    local dirty=false
    for id,b in pairs(all) do
        if not b.invalid then dirty=save(key,id,t,b.q,b.low,b.weighted,scan) or dirty end
    end
    local count=prices==1 and "1 item with a buyout" or (prices.." items with buyouts")
    lastScan=label.."   /   "..count.."   /   "..key
    if dirty then P.changed() end
end
local function browseRows(rows,key,t,fromScan)
    if type(rows)~="table" or #rows==0 then return end
    local all={}
    for _,r in ipairs(rows) do
        if type(r)~="table" then return end
        local id=type(r.itemKey)=="table" and r.itemKey.itemID
        if r.totalQuantity~=0 then
            if not (positive(id) and positive(r.totalQuantity)) then return end
            local row=all[id] or {q=0}
            all[id]=row
            row.q=row.q+r.totalQuantity
            if positive(r.minPrice) then row.low=math.min(row.low or r.minPrice,r.minPrice) end
        end
    end
    if not next(all) then return end
    commit(all,key,t,fromScan and "Auctionator summary" or "AH browse",fromScan)
    return true
end
local function browse()
    if not (A.GetBrowseResults and A.HasFullBrowseResults and A.HasFullBrowseResults()) then return end
    local key=market()
    local scan=summary and summary.key==key and summary
    local rows=A.GetBrowseResults()
    if browseRows(rows,key,scan and scan.t or D.now(),not not scan) and scan then scan.captured=#rows end
end

-- Auctionator processes its summary in pages. On some clients the final
-- browse buffer is unavailable by the time the last page arrives. Read the
-- completed array as a fallback, never the addon's undated price database.
local function observeAuctionator()
    local a=Auctionator
    if observing or type(a)~="table" or type(a.IncrementalScan)~="table" then return end
    local bus,events=a.EventBus,a.IncrementalScan.Events
    if type(bus)~="table" or type(bus.Register)~="function" or type(events)~="table"
        or not (events.ScanStart and events.ScanComplete and events.ScanFailed) then return end
    local function receive(event,rows)
        if P.db.source=="tsm" then return end
        if event==events.ScanStart then
            summary={key=market(),t=D.now()}
            lastScan="Auctionator summary in progress. Keep the AH open."
        elseif summary and event==events.ScanFailed then
            summary=nil
            lastScan="Auctionator summary interrupted. Keep the AH open until completion."
        elseif summary and event==events.ScanComplete then
            local scan=summary
            summary=nil
            if scan.key~=market() then
                lastScan="Auctionator summary completed for another AH. Check the source and faction."
            elseif not scan.captured or (type(rows)=="table" and #rows>scan.captured) then
                if not browseRows(rows,scan.key,scan.t,true) then lastScan="No usable Auctionator summary rows." end
            end
        end
    end
    local listener={}
    function listener:ReceiveEvent(event,rows)
        -- A changed third-party event format must not break its scan.
        if not pcall(receive,event,rows) then summary=nil lastScan="Auctionator summary format unavailable." end
    end
    observing=pcall(bus.Register,bus,listener,{events.ScanStart,events.ScanComplete,events.ScanFailed})
end

-- The replicate buffer is only safe to read while the AH remains open.
-- Once copied, finish the pricing batches even if the player closes it.
local generation=0
function P.cancelLocalScan()
    generation=generation+1
    if reading or pricing or summary then lastScan="Local scan cancelled." end
    reading,pricing,summary=nil,nil,nil
end
local function replicate()
    generation=generation+1
    reading,pricing=nil,nil
    if not (A.GetNumReplicateItems and A.GetReplicateItemInfo) then return end
    local token,size,key,t=generation,A.GetNumReplicateItems(),market(),D.now()
    if not positive(size) then lastScan="Empty AH scan buffer." return end
    reading=true
    lastScan="Reading AH scan. Keep the AH open."
    local all,i,cursor={},0
    local function finish()
        if generation~=token then return end
        for _=1,120 do
            local id,b=next(all,cursor)
            if not id then
                pricing=nil
                commit(all,key,t,"AH full scan",true)
                return
            end
            cursor=id
            if not b.invalid then
                local commodity=b.stack
                if not commodity and A.GetItemKeyInfo and A.MakeItemKey then
                    local info=A.GetItemKeyInfo(A.MakeItemKey(id))
                    commodity=info and info.isCommodity
                end
                b.weighted=commodity and average(b) or nil
                b.levels=nil
            end
        end
        C_Timer.After(.01,finish)
    end
    local function collect()
        if generation~=token then return end
        if market()~=key or A.GetNumReplicateItems()~=size then
            reading=nil
            lastScan="AH scan interrupted. Market or results changed."
            return
        end
        local stop=math.min(size,i+500)
        while i<stop do
            local _,_,q,_,_,_,_,_,_,buyout,_,_,_,_,_,_,id=A.GetReplicateItemInfo(i)
            if not positive(id) and A.GetReplicateItemLink then
                local link=A.GetReplicateItemLink(i)
                if type(link)=="string" then id=tonumber(link:match("item:(%d+)")) end
            end
            if positive(id) then
                local b=all[id] or {q=0,units=0,levels={}}
                all[id]=b
                if positive(q) and buyout~=nil then add(b,q,positive(buyout) and ceil(buyout/q))
                else b.invalid=true end
            end
            i=i+1
        end
        if i<size then C_Timer.After(.01,collect) else
            reading,pricing=nil,true
            lastScan="Pricing completed AH scan."
            finish()
        end
    end
    collect()
end
function P.startLocal()
    if frame then return end
    history=P.db.localHistory
    local now=P.hour()
    for key,hours in pairs(history) do
        if type(hours)~="table" then history[key]=nil
        else
            for h,data in pairs(hours) do
                if type(h)~="number" or h<now-719 or h>now or type(data)~="table" then hours[h]=nil
                else
                    local n=0
                    for _ in pairs(data) do n=n+1 end
                    if n>0 then count(h,n) else hours[h]=nil end
                end
            end
            if not next(hours) then history[key]=nil end
        end
    end
    trim(now)
    if not A then return end
    active=market()
    observeAuctionator()
    frame=CreateFrame("Frame")
    D.register(frame,[[AUCTION_HOUSE_SHOW AUCTION_HOUSE_CLOSED
        AUCTION_HOUSE_BROWSE_RESULTS_UPDATED AUCTION_HOUSE_BROWSE_RESULTS_ADDED
        ITEM_SEARCH_RESULTS_UPDATED ITEM_SEARCH_RESULTS_ADDED
        COMMODITY_SEARCH_RESULTS_UPDATED COMMODITY_SEARCH_RESULTS_ADDED REPLICATE_ITEM_LIST_UPDATE]])
    local closed=false
    frame:SetScript("OnEvent",function(_,event,arg)
        if event=="AUCTION_HOUSE_SHOW" or event=="AUCTION_HOUSE_CLOSED" then
            closed=event=="AUCTION_HOUSE_CLOSED"
            if reading then
                generation=generation+1
                reading=nil
                lastScan="AH scan interrupted. Keep the AH open until all results are read."
            end
            if not closed then
                observeAuctionator()
                if summary and summary.key~=market() then summary=nil end
            end
            local key=market()
            if key~=active then active=key P.changed() end
        elseif closed or P.db.source=="tsm" then return
        elseif event=="REPLICATE_ITEM_LIST_UPDATE" then replicate()
        elseif event:find("BROWSE_RESULTS") then browse()
        elseif event:find("COMMODITY_SEARCH") then detail(arg,true)
        elseif event:find("ITEM_SEARCH") then detail(arg,false) end
    end)
end
