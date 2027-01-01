-- Standalone Lua 5.1 regression. Run from the repository root.
local P={studyID=999999,db={source="auto",localHistory={untouched=true}}}
DarnastAddons={open=false,money=function(p)return tostring(p).."c" end}
UnitFactionGroup=function(which) assert(which=="player") return "Horde" end
local matched=true
P.sameMarket=function()return matched end
local count,value,secret=0,12345.6,nil
issecretvalue=function(v)return secret and v==secret end
local function provider(...)
    count=count+1
    assert(select("#",...)==1 and (...)==12360)
    return value,19,0.5
end
local function enabled() AucAdvanced={API={GetMarketValue=provider}} end
enabled()
assert(loadfile("Darnast_BetterPriceTracker/Auctioneer.lua"))("Darnast_BetterPriceTracker",P)
assert(P.auctioneerLabel(12360)=="")
P.db.auctioneer=false
assert(P.auctioneerLabel(12360)=="")
P.db.auctioneer=true
for _,id in ipairs({"12360",true,{},0,-1,0/0,10000001,1.5,P.studyID}) do
    assert(P.auctioneerLabel(id)=="")
end
assert(P.auctioneerLabel(nil)=="" and count==0)
for _,module in ipairs({false,{}, {API=1},{API={GetMarketValue="invalid"}}}) do
    AucAdvanced=module
    assert(P.auctioneerLabel(12360):match("unavailable"))
end
AucAdvanced=nil
assert(P.auctioneerLabel(12360):match("unavailable"))
AucAdvanced={API={GetMarketValue=function()error("mock provider failure") end}}
assert(P.auctioneerLabel(12360):match("unavailable"))
enabled()
assert(P.auctioneerLabel(12360)=="Auctioneer estimate   /   12346c   /   Age unknown" and count==1)
for _,v in ipairs({false,{},0,-1,"123",0/0,math.huge,-math.huge,1e15}) do
    value=v
    assert(P.auctioneerLabel(12360):match("no estimate"))
end
secret=30
value=30
assert(P.auctioneerLabel(12360):match("no estimate"))
value=nil
assert(P.auctioneerLabel(12360):match("no estimate"))
issecretvalue=nil
value=3
assert(P.auctioneerPrice(12360)==3)
local before=count
DarnastAddons.open=true
DarnastAddons.side="Neutral"
assert(P.auctioneerLabel(12360):match("Market match"))
DarnastAddons.side="Alliance"
assert(P.auctioneerLabel(12360):match("Market match"))
DarnastAddons.open=false
P.imported=true
matched=false
for _,source in ipairs({"auto","companion"}) do
    P.db.source=source
    assert(P.auctioneerLabel(12360):match("Market match"))
end
assert(count==before)
for _,source in ipairs({"tsm","local"}) do
    P.db.source=source
    assert(P.auctioneerPrice(12360)==3)
end
P.db.source="auto"
matched=true
assert(P.auctioneerPrice(12360)==3)
assert(P.db.localHistory.untouched and not P.db.localHistory[12360])
assert(P.db.source=="auto" and P.db.auctioneer==true)
print("Auctioneer comparison checks passed")
