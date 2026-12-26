-- Optional, session-local head start. Auctionator's modern Full Scan event
-- supplies raw replicate rows. Only read them, and never use its price DB.
local _,B=...
local D,A=DarnastAddons,C_AuctionHouse
local registered,started,snapshot,pass
function B.clearSnapshot()
    started,snapshot,pass=nil,nil,nil
end
local function valid(t,at)
    return at and t>=at and t-at<B.leadTTL
end
function B.hasSnapshot()
    return snapshot and (pass or #snapshot.rows>0) and valid(GetTime(),snapshot.at)
end
local function capture(event,rows,events)
    if event==events.ScanStart then
        B.clearSnapshot()
        if D.open then started=GetTime() end
    elseif event==events.ScanComplete then
        if D.open and valid(GetTime(),started) and type(rows)=="table" and #rows>0 then
            snapshot={at=started,rows=rows}
            local current=snapshot
            C_Timer.After(B.leadTTL,function()
                if snapshot==current and not valid(GetTime(),current.at) then B.clearSnapshot() end
            end)
        end
        started=nil
    end
end
function B.watchSnapshot()
    if registered then return end
    local a=Auctionator
    local events=a and a.FullScan and a.FullScan.Events
    if not (a and a.EventBus and a.EventBus.Register and events and events.ScanStart and events.ScanComplete) then return end
    local listener={ReceiveEvent=function(_,event,rows)
        if not pcall(capture,event,rows,events) then B.clearSnapshot() end
    end}
    registered=pcall(a.EventBus.Register,a.EventBus,listener,{events.ScanStart,events.ScanComplete})
end
function B.beginSnapshot()
    pass=nil
    if B.hasSnapshot() then
        pass={index=1,bands={},done={},count=0}
        B.trace("SCAN","Auctionator   %d raw rows   age %.1fs",#snapshot.rows,GetTime()-snapshot.at)
    end
end
-- Index only while BDS is scanning. Bound work per frame, coalesce copies
-- by item key and preserve random suffixes. No equipment load requests.
local function build(data,cache)
    local p=data and data.replicateInfo
    local link=data and data.itemLink
    if not p or p[3]~=1 or type(p[10])~="number" or p[10]<=0 or p[10]>B.cfg.capSilver*100
        or not B.cfg.grades[p[4]] or type(link)~="string" then return end
    local id=p[17]
    if type(id)~="number" or tonumber(link:match("item:(%d+)"))~=id then return end
    local x=cache[id] or B.describe(id)
    if not x then return end
    cache[id]=x
    local band=B.band(x.level)
    if not band or not B.accepts(x,band) then return end
    local suffix=tonumber(link:match("item:%d+:[^:]*:[^:]*:[^:]*:[^:]*:[^:]*:([%-0-9]+)")) or 0
    local code=table.concat({id,x.level,suffix,0},":")
    local list=pass.bands[band] or {}
    pass.bands[band]=list
    local old=list[code]
    if old then old.price=math.min(old.price,p[10]);return end
    if pass.count>=12000 then return end
    local k=A.MakeItemKey(id,x.level,suffix)
    if not k or k.itemID~=id or k.itemLevel~=x.level or (k.itemSuffix or 0)~=suffix then return end
    pass.count=pass.count+1
    list[code]={key=k,code=code,at=snapshot.at,info=x,price=p[10],probe=true}
end
local function index(cache)
    local a=snapshot.rows
    local finish=math.min(#a,pass.index+1999)
    for i=pass.index,finish do build(a[i],cache) end
    pass.index=finish+1
    if finish==#a then
        pass.complete=true
        B.trace("SCAN","Auctionator   %d possible equipment keys",pass.count)
        snapshot.rows={} -- release the raw scan, never persist or modify it
    end
end
function B.indexSnapshot(t,cache)
    if not pass then return end
    if not valid(t,snapshot.at) then B.clearSnapshot();return end
    if not pass.complete and not pcall(index,cache) then
        B.trace("SKIP","Auctionator data unavailable   using live browse")
        B.clearSnapshot()
    end
end
local function seed(band,t,rows,recent)
    pass.done[band]=true
    local used,leads={},{}
    for _,list in ipairs({rows,B.offers}) do for _,r in ipairs(list) do used[r.code]=true end end
    local values={}
    for code,r in pairs(pass.bands[band] or {}) do
        local x=r.info
        local n=x.level*100+x.q*10+x.class
        if values[n]==nil then
            local m=B.model(x.q,x.class,x.level,B.cfg.boost)
            values[n]=m and not m.disputed and B.value(m,B.prices,t,B.cfg) or false
        end
        local v=values[n]
        if not used[code] and v and v.cap>=r.price and (recent[code] or 0)<=t then
            r.gain=v.net-r.price
            leads[#leads+1]=r
        end
    end
    table.sort(leads,function(a,b) return a.gain>b.gain end)
    local count=math.min(#leads,12,math.max(0,80-#rows))
    for i=1,count do rows[#rows+1]=leads[i] end
    B.trace("SCAN","Auctionator   %d optional live checks   band %d",count,band)
end
function B.seedBand(band,t,rows,recent)
    if not pass or not pass.complete or pass.done[band] then return end
    if not valid(t,snapshot.at) or not pcall(seed,band,t,rows,recent) then B.clearSnapshot() end
end
