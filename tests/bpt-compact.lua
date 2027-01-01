-- SPDX-License-Identifier: GPL-3.0-only
-- From repository root: lua5.1 tests/bpt-compact.lua
-- Synthetic schema 2. Exercise the actual game import, not the encoder alone.
local addon="Darnast_BetterPriceTracker"
local P,now={},500000
local day=math.floor(now/24)-1
DarnastAddons={now=function() return now*3600 end,realmDate=function(fmt,t) return os.date("!"..fmt,t) end}
for _,file in ipairs({"Compact","Market","Demand","Timing","Model","Daily","Study","API"}) do
    assert(loadfile(addon.."/"..file..".lua"))(addon,P)
end
local function pack(...)
    local alphabet="ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"
    local s=""
    for _,n in ipairs({...}) do
        repeat
            local code=1+n%32+(n>=32 and 32 or 0)
            s=s..alphabet:sub(code,code)
            n=math.floor(n/32)
        until n==0
    end
    return s
end
assert(pack(0,1,31,32,63,64)=="ABfgB_BgC")
local dense={}
for i=0,719 do dense[i+1]=pack(i,100+(i%24),7,3,2,0) end
local row=table.concat(dense)
local thin=pack(0,30,1,1,1,1)..pack(714,0,1,1,1,0)..pack(716,10,2,0,0,1)
    ..pack(717,120,8,0,0,0)..pack(718,100,7,4,2,0)..pack(719,2,6,3,1,1)
local feed={schema=2,source="tk",region="eu",house=113,stamp=now,hours=string.rep("1",720),
    items={[1]=thin,[2]=row,[3]=pack(719,99999999999,100000000000,0,0,0)},
    daily={[1]=pack(day-89,12,day-1,80,day,50)}}
for _,id in ipairs({7082,7078,7076,7080}) do
    feed.items[id]=row
    feed.daily[id]=pack(day,120)
end
Darnast_BPTData=feed
local history={key="unchanged"}
Darnast_BetterPriceTrackerDB={source="companion",market="eu-113",localHistory=history}
P.init()
assert(P.imported and P.archived==720 and P.recorderStatus()=="fresh")
assert(next(P.compact.cache)==nil and P.db.localHistory==history)
local a=P.series(1,now)
assert(P.series(1,now)==a and a.tk and a.latest==now and a.lastSaleHour==now)
assert(a.isolated[now] and a.values[now]==2 and a.model[now]==100)
assert(a.values[now-3]==10 and not a.model[now-3] and not a.model[now-719])
assert(P.price(P.last,1)==2 and P.stats(a,1)==4 and a.stamp[now]==now*3600)
assert(a.units[now-5]==0 and not a.values[now-5] and a.sold[now-5]==0 and a.sure[now-5]==0)
assert(not a.sold[now-2] and not a.sure[now-2])
local sold,share,q,turn=P.metrics(a,now)
assert(sold==2 and share==0 and q==5 and turn==2.5)
assert(P.series(3,now).values[now]==99999999999 and P.series(3,now).units[now]==99999999999)
local d=P.dailyFeed()
assert(d.compact and d.last==day)
local prices=P.unpackDays(d.items[1],d.last,day-88)
assert(not prices[day-89] and prices[day-1]==80 and prices[day]==50)
assert(not P.unpackDays(pack(day,1,day,2),day,day-89))
assert(not P.unpackDays(pack(day+1,1),day,day-89))
assert(not P.unpackDays(pack(day-90,1),day,day-89))
assert(not P.unpackDays(pack(day,0),day,day-89))
local study=P.studyDaily(d,day-89,function(s,last,first) return {values=P.unpackDays(s,last,first)} end)
assert(study.n==1 and study.values[day]==360)
local mix=P.series(P.studyID,now)
assert(mix.values[now]==369 and mix.units[now]==6 and mix.sold[now]==2)
local b=P.series(2,now)
assert(P.stats(b,30)==720 and P.timing(b).covered==168 and P.demand(b).covered==168)
assert(P.predict(b,1) and P.predict(b,7))
local same=P.sameMarket
P.sameMarket=function() return true end
P.localSeries=function(id,t) return {id=id,now=t,localData=true,values={}} end
local api=DarnastBPT.GetItem(2)
assert(api.estimatedDailySales==48 and api.salesHours==168 and not api.price)
P.sameMarket=same
for i=4,15 do assert(not P.series(i,now).latest) end
assert(#P.compact.cache==6 and P.series(1,now)~=a and feed.items[1]==thin)
assert(not P.series(1,now+1).values[now-719])
-- Invalid rows are isolated. Never leak an earlier price from a truncated item.
for _,bad in ipairs({"%", "gAAAAAA", "_______", "________A", pack(720,3,1,1,1,0),
        pack(0,3,2,2,3,0),pack(0,1,2,1,1,2),pack(1,1,1,1,1,0,1,2,2,2,2,0),thin.."A"}) do
    feed.items[8]=bad
    P.loadImport()
    local r=P.series(8,now)
    assert(r.note and not r.latest and not next(r.values) and P.series(2,now).latest==now)
end
feed.hours="0"..string.rep("1",719)
P.loadImport()
assert(P.archived==719 and not P.rows[now-719] and P.series(1,now).note)
feed.hours=string.rep("1",720)
for k,v in pairs({source="umbral",region="us",house=111,stamp=now+1,items={},hours=string.rep("0",720)}) do
    local t=feed[k]
    feed[k]=v
    P.loadImport()
    assert(not P.imported and not P.compact and P.recorderStatus()=="invalid")
    feed[k]=t
end
P.loadImport()
P.setMarket("us-113")
assert(P.recorderStatus()=="pending" and not P.dailyFeed())
P.setMarket("eu-113")
local buckets={}
for i=1,64 do buckets[i]="," end
buckets[2]=",1:103:27,"
local old={schema=1,region="eu",house=113,salesAsOf=now,salesItem={},salesMarket={},
    prices={[now]={full=1,rows=buckets}},daily={last=day,items={[1]="109,"}}}
Darnast_BPTManual=old
P.setSource("manual")
assert(P.manual and not P.compact and P.series(1,now).values[now]==103 and P.dailyFeed()==old.daily)
P.setSource("recorder")
assert(not P.manual and P.compact and P.series(1,now).values[now]==2)
Darnast_BPTData=old
P.loadImport()
assert(P.imported and not P.manual and not P.compact and P.series(1,now).values[now]==103)
assert(P.db.localHistory==history and not P.db.items)
print("PASS: packed history, isolated asks, stock, sales, study, API, legacy imports and invalid data")
