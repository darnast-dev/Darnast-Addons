-- SPDX-License-Identifier: GPL-3.0-only
-- Recorder schema 2. Keep the market packed. Only decode a requested item.
local _,P=...
local byte,floor=string.byte,math.floor
local digits={}
local alphabet="ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"
for i=1,#alphabet do digits[byte(alphabet,i)]=i-1 end

-- Little-endian base 32, with a sixth continuation bit. Bound each field,
-- reject non-canonical values and discard the entire item on a bad record.
local function read(s,pos)
    local value,scale=0,1
    for _=1,8 do
        local digit=digits[byte(s,pos)]
        if not digit then return end
        pos=pos+1
        if digit<32 then
            if digit==0 and scale>1 then return end
            value=value+digit*scale
            if value<=100000000000 then return value,pos end
            return
        end
        value=value+(digit-32)*scale
        scale=scale*32
    end
end

local function validIndex(items,limit)
    if type(items)~="table" then return false end
    for id,s in pairs(items) do
        if type(id)~="number" or id<1 or id>10000000 or id~=floor(id)
            or type(s)~="string" or #s>limit then return false end
    end
    return true
end
function P.validCompact(t,now)
    return t.source=="tk" and type(t.stamp)=="number" and t.stamp==floor(t.stamp)
        and t.stamp>=719 and t.stamp<=now and type(t.hours)=="string"
        and #t.hours==720 and not t.hours:find("[^01]") and t.hours:sub(-1)=="1"
        and validIndex(t.items,720*35) and next(t.items)~=nil and validIndex(t.daily,90*16)
end

function P.unpackDays(s,stop,start)
    if type(s)~="string" or #s>90*16 then return end
    local prices,pos,last={},1,stop-90
    while pos<=#s do
        local day,price
        day,pos=read(s,pos)
        if not day or day<=last or day>stop then return end
        price,pos=read(s,pos)
        if not price or price==0 or price>=100000000000 then return end
        if day>=start then prices[day]=price end
        last=day
    end
    return prices
end

-- Isolated cheap listings are real quotes. Keep them for display and price
-- statistics. Limit their effect on derived views with a trailing median.
-- Never look ahead into the forecast test interval or fill a missing hour.
function P.filterAsks(a)
    if not a.isolated then return end
    local values,model=a.values,{}
    for h,p in pairs(values) do
        if not a.isolated[h] then
            model[h]=p
        else
            local x,y=values[h-1],values[h-2]
            if x and y then model[h]=math.max(math.min(x,y),math.min(math.max(x,y),p)) end
        end
    end
    a.model=model
end

local function decode(data,s,id,now)
    local a={id=id,now=now,tk=true,localData=false,sourceLabel="auctionhouse.tk.gg  /  Lowest ask",
        values={},stamp={},units={},listed={},sold={},sure={}}
    if not s then return a end
    local pos,previous=1,-1
    while pos<=#s do
        local offset,ask,stock,sold,sure,flag
        offset,pos=read(s,pos)
        if not offset or offset<=previous or offset>719 or byte(data.hours,offset+1)~=49 then return end
        ask,pos=read(s,pos)
        if not ask or ask>=100000000000 then return end
        stock,pos=read(s,pos)
        if not stock then return end
        sold,pos=read(s,pos)
        if not sold then return end
        sure,pos=read(s,pos)
        if not sure or sure>sold then return end
        flag,pos=read(s,pos)
        if not flag or flag>1 or (flag==1 and ask==0) then return end
        previous=offset
        local h=data.stamp-719+offset
        if h>=now-719 and h<=now then
            if ask>0 then a.values[h],a.stamp[h],a.latest=ask,h*3600,h end
            if stock>0 then a.units[h],a.listed[h]=stock-1,stock-1 end
            if sold>0 then a.sold[h],a.lastSaleHour=sold-1,h end
            if sure>0 then a.sure[h]=sure-1 end
            if flag==1 then
                a.isolated=a.isolated or {}
                a.isolated[h]=true
            end
        end
    end
    P.filterAsks(a)
    return a
end

-- A hover and the full chart can share a read. Never retain every item a
-- player has inspected. Switching imports drops this cache with the feed.
function P.openCompact(data,now)
    local first=data.stamp-719
    P.compact={data=data,cache={},index=0,
        daily={items=data.daily,last=floor(data.stamp/24)-1,compact=true}}
    for h=math.max(first,now-719),data.stamp do
        if byte(data.hours,h-first+1)==49 then
            P.rows[h]={stamp=h*3600,full=true}
            P.archived=P.archived+1
        end
    end
    P.last=P.rows[data.stamp]
    P.lastRecorded=P.last and P.last.stamp
    P.salesAsOf=data.stamp
end
function P.compactSeries(id,now)
    local c=P.compact
    for _,a in ipairs(c.cache) do
        if id==a.id and now==a.now then return a end
    end
    local a=decode(c.data,c.data.items[id],id,now)
    if not a then
        a=decode(c.data,nil,id,now)
        a.note="Invalid item history. Check the recorder export and /reload."
    end
    c.index=c.index%6+1
    c.cache[c.index]=a
    return a
end
