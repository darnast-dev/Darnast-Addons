-- SPDX-License-Identifier: GPL-3.0-only
-- Run from the repository root with lua5.1 tests/bpt-history.lua.
-- Synthetic hourly prices, listing snapshots and inferred sales only.
local addon="Darnast_BetterPriceTracker"
local P={salesMarket={},salesItem={},db={source="companion"}}
DarnastAddons={realmDate=function(fmt,t) return os.date("!"..fmt,t) end}
for _,file in ipairs({"Timing","Demand","Study"}) do
    assert(loadfile(addon.."/"..file..".lua"))(addon,P)
end
local now=500000
local function prices(invert)
    local a={id=100,now=now,values={},units={}}
    for h=now-719,now do
        local p=({[3]=85,[4]=88,[5]=91,[6]=95,[18]=104,[19]=109,[20]=112,[21]=115})[h%24] or 100
        a.values[h]=p
        a.units[h]=invert and 200-p or p
    end
    return P.timing(a)
end
local a,b=prices(false),prices(true)
assert(a.covered==168 and a.scale==b.scale)
for i,c in ipairs(a.cells) do
    assert(c.price==b.cells[i].price)
end
for _,low in ipairs({true,false}) do
    local list=P.priceHours(a,low)
    assert(#list==3)
    for j,i in ipairs(list) do
        assert(i==P.priceHours(b,low)[j])
        assert((i-1)%24==(low and 3 or 21))
        assert(math.abs(a.cells[i].price-(low and -.15 or .15))<1e-8)
        assert(a.cells[i].supply*b.cells[i].supply<0)
    end
end
local s={id=100,now=now,sold={},sure={},units={}}
for i=0,1 do
    local h=now-168*i
    s.sold[h],s.sure[h],s.units[h]=10,0,20
    s.sold[h-1],s.sure[h-1]=10,10
    s.sold[h-2]=10
    s.sold[h-3]=0
end
local r=P.demand(s)
local function cell(hoursAgo) return r.cells[(r.current-2-hoursAgo)%168+1] end
assert(r.covered==4 and cell(0).turn==2)
assert(cell(0).share==0 and cell(1).share==1 and cell(2).unknown and cell(3).median==0)
assert(cell(0).demand==cell(1).demand and cell(1).demand==cell(2).demand)
assert(not cell(4).median)
local stock={[7082]=0,[7078]=4,[7076]=8,[7080]=12}
function P.series(id,h,source)
    assert(source=="companion")
    return {id=id,now=h,values={[h]=100},units={[h]=stock[id]},stamp={},sold={}}
end
local t=P.studySeries(now)
assert(t.values[now]==300 and t.units[now]==6)
stock[7080]=nil
t=P.studySeries(now)
assert(t.values[now]==300 and not t.units[now])
print("PASS: price-only ranks, sales evidence, missing stock and Dedicated Study")
