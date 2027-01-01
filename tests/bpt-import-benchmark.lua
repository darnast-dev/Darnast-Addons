-- SPDX-License-Identifier: GPL-3.0-only
-- From repository root: lua5.1 tests/bpt-import-benchmark.lua path/to/Data.lua
-- Use only the trusted synthetic fixture produced by the recorder benchmark.
-- This loads Lua code. Never point it at an untrusted download or player data.
if not arg[1] then print("Supply the synthetic recorder benchmark Data.lua to run this benchmark.") return end
local addon,P="Darnast_BetterPriceTracker",{}
local now
DarnastAddons={now=function() return now*3600 end,realmDate=function(fmt,t) return os.date("!"..fmt,t) end}
for _,file in ipairs({"Compact","Market","Demand","Timing","Model","Daily","Study"}) do
    assert(loadfile(addon.."/"..file..".lua"))(addon,P)
end
local function heap()
    collectgarbage("collect")
    return collectgarbage("count")/1024
end
local function clock() return os.clock()*1000 end
local startHeap=heap()
local t=clock()
assert(loadfile(arg[1]))()
local loaded=clock()
local data=assert(Darnast_BPTData)
now=data.stamp
Darnast_BetterPriceTrackerDB={source="companion",market=data.region.."-"..data.house}
P.init()
local ready=clock()
assert(P.imported and P.compact and not next(P.compact.cache),P.note)
local ids={}
for id in pairs(data.items) do ids[#ids+1]=id end
table.sort(ids)
local importedHeap=heap()
assert(#ids>=120 and P.archived==720,"Expected a complete 30-day synthetic export")
local function get(i)
    local index=1+math.floor((i-1)*#ids/120)
    local a=P.series(ids[index],now)
    assert(not a.note and a.latest and a.lastSaleHour,"Invalid fixture item "..ids[index])
    return a
end
local samples=0
local t1=clock()
for i=1,120 do
    local a=get(i)
    samples=samples+P.stats(a,30)
end
local t2=clock()
local item=get(120)
for i=1,10000 do assert(P.series(item.id,now)==item) end
local t3=clock()
local afterHeap=heap()
assert(#P.compact.cache==6)
local t4=clock()
for i=1,10 do
    local a=get(i)
    P.timing(a)
    P.demand(a)
    P.predict(a,1)
end
local t5=clock()
print(string.format(
    "%s, %d items, %d hours, %d sampled prices. Load %.1f ms, init %.1f ms, heap %.2f MiB, cache %.2f MiB, cold + stats %.3f ms/item, cached %.3f us/item, cold + both heatmaps + forecast %.2f ms/item",
    _VERSION,#ids,P.archived,samples,loaded-t,ready-loaded,importedHeap-startHeap,afterHeap-importedHeap,
    (t2-t1)/120,(t3-t2)/10,(t5-t4)/10))
