-- Sales end at snapshot h. Attribute them to the starting hour on the map.
local _,P=...
local D=DarnastAddons
local fmt,floor,abs,max=string.format,math.floor,math.abs,math.max
local pattern="(%d+):(%d*):(%d*):(%d*),"
local function slot(h)
    local t=D.realmDate("*t",h*3600)
    return ((t.wday+5)%7)*24+t.hour+1
end
local function valid(n) return n and n>=0 and n<100000000000 end
function P.attachSales(a)
    local id=a.id
    -- The public API asks for a single item's sales without requesting a chart.
    if P.compact and not a.localData then
        local item=P.compactSeries(id,a.now)
        a.sold,a.sure,a.listed,a.lastSaleHour=item.sold,item.sure,item.listed,item.lastSaleHour
        return
    end
    a.sold,a.sure,a.listed={},{},{}
    if a.localData then return end
    local key=","..id..":(%d+),"
    for h=a.now-719,a.now do
        local row=P.salesMarket[h]
        if row then
            local s=row[id%64+1]:match(key)
            if s and #s<=11 then a.sold[h]=tonumber(s) end
        end
    end
    local detail=not a.localData and P.salesItem[id]
    if detail then
        for h,s,u,q in detail[1]:gmatch(pattern) do
            h,s,u,q=tonumber(h),tonumber(s),tonumber(u),tonumber(q)
            if h>a.now-720 and h<=a.now then
                -- Explicit gaps supersede provisional overview readings.
                a.sold[h]=valid(s) and s or nil
                a.sure[h]=valid(u) and s and u<=s and u or nil
                a.listed[h]=valid(q) and q or nil
            end
        end
    end
    for h=a.now,a.now-719,-1 do
        if a.sold[h] then a.lastSaleHour=h break end
    end
end

-- Both quantity bars and hours of supply use the same snapshot. Zero is
-- known stock. Only a missing quantity can fall back to the second feed.
function P.listedUnits(a,h)
    if h>a.now then return end
    return a.units and a.units[h] or a.listed and a.listed[h]
end
function P.metrics(a,h)
    if h>a.now then return end
    local sold=a.sold and a.sold[h]
    local sure=a.sure and a.sure[h]
    local q=P.listedUnits(a,h)
    local share,turn
    if sold and sold>0 then
        if sure and sure<=sold then share=sure/sold end
        if q then turn=q/sold end
    end
    return sold,share,q,turn
end
function P.confidence(x)
    if not x then return "-" end
    if x>0 and x<.005 then return "<1%" end
    if x<1 and x>=.995 then return ">99%" end
    return fmt("%.0f%%",100*x)
end
function P.explainEvidence(anchor)
    local t=GameTooltip
    if not t then return end
    t:SetOwner(anchor,"ANCHOR_LEFT")
    t:SetText("Strong evidence share",1,.82,.32)
    t:AddLine("Of all units estimated sold, what fraction had",1,1,1)
    t:AddLine("stronger evidence, such as a partially bought stack?",1,1,1)
    t:AddLine(" ")
    t:AddLine("0% means all estimated sales used weaker clues.",1,.69,.34)
    t:AddLine("Unknown means the evidence counts are incomplete.",.8,.73,1)
    t:AddLine("With no estimated sales, there is no share to report.",.82,.82,.82)
    t:AddLine(" ")
    t:AddLine("This percentage does not measure accuracy.",1,1,1)
    t:AddLine("Cancellations can look like sales. Trades between",.82,.82,.82)
    t:AddLine("snapshots can go unseen.",.82,.82,.82)
    t:Show()
end
function P.hoursText(v)
    if not v then return "-" end
    if v>0 and v<.005 then return "<.01" end
    if v>=1000 then return P.countText(v) end
    if v<10 then return fmt("%.2f",v) end
    return v>=100 and fmt("%.0f",v) or fmt("%.1f",v)
end
function P.countText(v)
    if not v then return "-" end
    if v>=1000000000 then return fmt("%.0fB",v/1000000000) end
    if v>=1000000 then return fmt("%.0fM",v/1000000) end
    if v>=10000 then return fmt("%.0fk",v/1000) end
    return tostring(v)
end
local function median(xs)
    table.sort(xs)
    return (xs[floor((#xs+1)/2)]+xs[floor((#xs+2)/2)])/2
end
-- Include observed zeros. Keep only the later reading on the autumn clock change.
function P.demand(a)
    local r={id=a.id,now=a.now,current=slot(a.now),cells={},n=0,covered=0,scale=1}
    local profile={}
    for i=1,168 do r.cells[i]={n=0,m=0,values={},total=0,volume=0,paired=0,sure=0} end
    local function add(h,s,u,q)
        if h>a.now or h<a.now-24*366 or not valid(s) then return end
        local c=r.cells[slot(h-1)]
        if c.last==h+1 then return end
        c.last=h
        c.n=c.n+1
        c.values[c.n]=s
        r.n=r.n+1
        c.total=c.total+s
        if q then c.volume=c.volume+q c.paired=c.paired+s c.m=c.m+1 end
        if u then c.sure=c.sure+u elseif s>0 then c.unknown=true end
    end
    for h=a.now,a.now-719,-1 do
        local sold,_,q=P.metrics(a,h)
        add(h,sold,a.sure[h],q)
    end
    -- If a loaded chart crosses an hour boundary, include aged-out recent
    -- readings once. Each archive string is sorted oldest to newest.
    local detail=not a.localData and P.salesItem[a.id]
    if detail then
        for part=1,2 do
            local old={}
            for h,s,u,q in (detail[part] or ""):gmatch(pattern) do
                if tonumber(h)<=a.now-720 then old[#old+1]={tonumber(h),tonumber(s),tonumber(u),tonumber(q)} end
            end
            for i=#old,1,-1 do local p=old[i] add(p[1],p[2],p[3],p[4]) end
        end
    end
    if r.n==0 then return r end
    for _,c in ipairs(r.cells) do
        if c.n>0 then
            c.mean=c.total/c.n
            c.median=median(c.values)
            if c.total>0 and not c.unknown then c.share=c.sure/c.total end
            if c.paired>0 then c.turn=c.volume/c.paired end
            if c.m>0 then c.stock=c.volume/c.m end
        end
        if c.n>=2 then
            r.covered=r.covered+1
            profile[#profile+1]=c.median
        end
    end
    if #profile==0 then return r end
    local base=median(profile)
    local strength={}
    for _,c in ipairs(r.cells) do
        if c.n>=2 then
            c.demand=c.median-base
            strength[#strength+1]=abs(c.demand)
        end
    end
    table.sort(strength)
    r.scale=max(1,strength[math.ceil(#strength*.9)] or 0)
    return r
end
