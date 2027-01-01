local _,P=...
local D=DarnastAddons
local days={"Mon","Tue","Wed","Thu","Fri","Sat","Sun"}
local fmt=string.format
local function when(i)
    return fmt("%s %02d:00",days[math.floor((i-1)/24)+1],(i-1)%24)
end
local function colour(x)
    if not x then return .18,.19,.21 end
    local k=math.min(1,math.abs(x))
    if x>=0 then return .47-.38*k,.38+.48*k,.18+.21*k end
    return .47+.47*k,.38-.23*k,.18-.02*k
end
local function text(f,x,y,w,s,align,font)
    return D.text(f,x,y,w,s,font or "GameFontHighlightSmall",align or "LEFT")
end
local green,red,gold="|cff8bec9b","|cffff947c","|cffffd16a"
local function delta(v,buy)
    local shade=math.abs(v)<.05 and gold or (v<0)==buy and green or red
    return shade..fmt("%+.1f",v)..(buy and "%" or "").."|r"
end
local function priceHint(a)
    if a.study then
        if a.tsm then return "Sync TSM and /reload. All four essences need prices from the same hour." end
        if a.localData then return "Scan Air, Fire, Earth and Water in the same hour. Repeat at different times of day." end
        return "Load hourly prices for all four essences and /reload. Only complete hours count."
    end
    if a.tsm then return "Use /reload after each new TSM sync. Several reloads in the same hour count once." end
    if a.localData then return "One scan a day gives at most 7 prices a week. Scan this item at several different hours." end
    return "Load fresh hourly prices for this item and /reload. Repeated prices in the same hour count once."
end
local function priceProgress(r)
    return fmt("This realm week   %d prices      /      Last 7 days   %d      /      Baseline needs %d in either window",
        r.weekHours,r.recentHours,r.baselineHours)
end
local function repeatHint(r)
    return fmt("Sample the same weekday and hour in %d qualifying weeks, or that hour on %d days including this slot.",
        r.matchingWeeks,r.hourSamples)
end
local function describe(f,i)
    local r=f.result
    local c=r.cells[i]
    local title=when(i)..fmt(" - %02d:00",i%24)
    if f.mode=="demand" then
        if c.n==0 then
            f.detail:SetText(title.."     /     No sales estimate     /     0 of 2 matching weeks")
            f.sub:SetText("Import estimates for this weekday and hour in two different weeks. A measured zero counts.")
            f.extra:SetText(f.source.study and "This hour needs sales estimates for Air, Fire, Earth and Water."
                or "Local price scans cannot supply hourly sales estimates.")
        elseif f.source.study then
            local diff=c.demand and ("    /    "..delta(c.demand,false).." vs typical hour") or ""
            f.detail:SetText(fmt("%s    /    Median essence sales   %s%.2f units/h|r%s",title,gold,c.median,diff))
            f.sub:SetText(c.n<2 and "1 of 2 matching weeks. Import this weekday and hour from another week for colour."
                or fmt("%d matching weeks    /    Average %.2f units/h",c.n,c.mean))
            f.extra:SetText("Each hour gives equal weight to estimated unit sales for Air, Fire, Earth and Water.")
        else
            local diff=c.demand and ("    /    "..delta(c.demand,false).." vs typical hour") or ""
            f.detail:SetText(fmt("%s    /    Median est. sales   %s%.1f units/h|r%s",title,gold,c.median,diff))
            f.sub:SetText(fmt("%d matching week%s    /    Confidence %s    /    Avg volume %s    /    Turnover %s",
                c.n,c.n==1 and "" or "s",P.confidence(c.share),c.stock and fmt("%.0f",c.stock) or "-",c.turn and P.hoursText(c.turn).." h" or "-"))
            local evidence=c.unknown and "Evidence breakdown incomplete" or fmt("%d of %d estimated units have stronger evidence",c.sure,c.total)
            f.extra:SetText(c.n<2 and "1 of 2 matching weeks. Import this weekday and hour from another week for colour." or
                fmt("Average %.1f sold/h    /    %s    /    %d paired stock readings",c.mean,evidence,c.m))
        end
        return
    end
    local tsm=f.source.tsm
    if not c.price then
        f.detail:SetText(fmt("%s    /    %d of %d matching weeks    /    %d readings at this hour across days",
            title,c.n,r.matchingWeeks,c.sameHour))
        f.sub:SetText(c.sameHour>=r.hourSamples and "One price for this weekday and hour in a qualifying week will fill this slot."
            or repeatHint(r))
        f.extra:SetText(r.covered==0 and priceHint(f.source) or priceProgress(r))
        return
    end
    if f.source.study then
        f.detail:SetText(fmt("%s    /    Estimated value per cast %s vs weekly baseline",title,delta(100*c.price,true)))
        f.sub:SetText(fmt("%d matching week%s   /   %d complete prices at this hour across days",
            c.n,c.n==1 and "" or "s",c.sameHour))
        f.extra:SetText(c.pooled and "Early estimate across days at this hour. Repeat weeks give this weekday more weight."
            or "Each essence has equal weight. Lower values favour buyers and higher values favour sellers.")
        return
    end
    local q=c.supply and fmt(tsm and "Auctions %+.1f%%" or "Listed supply %+.1f%%",100*c.supply)
        or (tsm and "Auction count unknown" or "Supply unknown")
    f.detail:SetText(fmt("%s    /    %s %s vs weekly baseline    /    %s",title,tsm and "Min buyout" or "Ask",
        delta(100*c.price,true),q))
    f.sub:SetText(fmt("%d matching week%s   /   %d prices at this hour across days   /   %d %s",c.n,c.n==1 and "" or "s",
        c.sameHour,c.m,tsm and "auction counts" or "supply readings"))
    f.extra:SetText(c.pooled and "Early estimate across days at this hour. Repeat weeks give this weekday more weight."
        or "Lower prices favour buyers. Stock has a smaller effect. Stronger colours show larger relative differences.")
end
local function reset(f)
    f.selection:Hide()
    f.hover=nil
    local r=f.result
    if f.mode=="demand" and r.covered==0 then
        f.detail:SetText(r.n==0 and "Waiting for hourly sales estimates" or "Waiting for the same weekday and hour in another week")
        f.sub:SetText(f.source.study and "Import hourly sales estimates for Air, Fire, Earth and Water and /reload."
            or "Import hourly sales estimates and /reload. Local scans record listings and prices only.")
        f.extra:SetText("Measured zero sales count. Missing estimates stay grey. Hover a square to check its progress.")
    elseif f.mode=="buy" and r.covered==0 then
        if r.n==0 then
            local need=r.baselineHours-r.recentHours
            f.detail:SetText(fmt("Waiting for %d more hourly price%s in the last 7 days",need,need==1 and "" or "s"))
        else
            local best=1
            for i=2,24 do if r.cells[i].sameHour>r.cells[best].sameHour then best=i end end
            f.detail:SetText(fmt("Most sampled hour   %02d:00    /    %d of %d readings across days",
                best-1,r.cells[best].sameHour,r.hourSamples))
        end
        f.sub:SetText(priceHint(f.source))
        f.extra:SetText(repeatHint(r))
    else
        describe(f,f.result.current)
    end
end
local function outline(f,r,g,b)
    local o=CreateFrame("Frame",nil,f)
    o:SetSize(27,24)
    for _,p in ipairs({{0,0,27,2},{0,22,27,2},{0,0,2,24},{25,0,2,24}}) do
        D.fill(o,p[1],p[2],p[3],p[4],r,g,b)
    end
    o:Hide()
    return o
end
local function mark(o,i)
    o:ClearAllPoints()
    o:SetPoint("TOPLEFT",o:GetParent(),"TOPLEFT",((i-1)%24)*28,-math.floor((i-1)/24)*26)
    o:Show()
end
function P.makeHeatmap(parent,drop)
    local f=CreateFrame("Frame",nil,parent)
    f:SetPoint("TOP",parent,"TOP",0,-147)
    f:SetSize(778,411)
    f.heading=text(f,24,3,468,"","LEFT","GameFontNormal")
    f.count=text(f,499,4,252,"","RIGHT")
    f.best=text(f,24,28,730,"","LEFT","GameFontHighlight")
    D.fill(f,24,52,730,1,.36,.29,.19)
    text(f,24,64,52,"Realm","LEFT","GameFontNormalSmall")
    local grid=CreateFrame("Frame",nil,f)
    grid:SetPoint("TOPLEFT",f,"TOPLEFT",81,-84)
    grid:SetSize(672,182)
    f.tiles={}
    for h=0,23 do
        local label=text(f,81+28*h,64,27,fmt("%02d",h),"CENTER")
        if h%6==0 then label:SetTextColor(1,.82,.39) end
    end
    for d,name in ipairs(days) do
        text(f,24,90+(d-1)*26,48,name,"LEFT","GameFontNormal")
        for h=0,23 do
            local i=(d-1)*24+h+1
            f.tiles[i]=D.fill(grid,h*28+1,(d-1)*26+1,25,22,.18,.19,.21)
        end
    end
    f.current=outline(grid,1,.82,.32)
    f.selection=outline(grid,1,1,1)
    f.rank={}
    for i=1,3 do
        f.rank[i]=text(grid,0,0,25,tostring(i),"CENTER","GameFontNormalSmall")
        f.rank[i]:SetTextColor(1,1,1)
    end
    f.low=text(f,24,278,96,"","RIGHT")
    for j=-4,4 do D.fill(f,129+14*(j+4),278,13,11,colour(j/4)) end
    f.high=text(f,264,278,96,"")
    D.fill(f,371,278,15,11,colour(nil))
    text(f,393,278,104,"Too little data")
    f.legend=text(f,502,278,249,"","RIGHT")
    D.fill(f,24,299,730,1,.36,.29,.19)
    f.detail=text(f,19,310,740,"","CENTER","GameFontHighlight")
    f.sub=text(f,19,333,740,"","CENTER")
    f.sub:SetTextColor(.82,.78,.71)
    f.extra=text(f,19,366,740,"","CENTER")
    f.extra:SetTextColor(.83,.79,.71)
    grid:EnableMouse(true)
    grid:SetScript("OnReceiveDrag",drop)
    grid:SetScript("OnLeave",function() reset(f) end)
    grid:SetScript("OnUpdate",function(self)
        if not self:IsMouseOver() then return end
        local x,y=GetCursorPosition()
        local s=self:GetEffectiveScale()
        local h=math.floor((x/s-self:GetLeft())/28)
        local d=math.floor((self:GetTop()-y/s)/26)
        if h<0 or h>23 or d<0 or d>6 then return end
        local i=d*24+h+1
        if i==f.hover then return end
        f.hover=i
        mark(f.selection,i)
        describe(f,i)
    end)
    f.grid=grid
    return f
end
function P.paintHeatmap(f,a,mode)
    if a.tsm then mode="buy" end
    if f.source~=a then f.source,f.cache=a,{} end
    f.cache[mode]=f.cache[mode] or (mode=="buy" and P.timing(a) or P.demand(a))
    f.result=f.cache[mode]
    local r=f.result
    f.mode=mode
    local buy=mode=="buy"
    local studyHeading=a.study and (buy and "Buy   /   Estimated value per cast" or "Demand   /   Average essence sales per hour")
    f.heading:SetText((studyHeading or a.tsm and "Buy   /   Minimum buyouts and auctions"
        or buy and "Buy   /   Asking price vs weekly baseline" or "Demand   /   Estimated units sold per hour").."   /   Realm time")
    f.count:SetText((r.covered>0 and fmt("%d readings   /   ",r.n) or "")..fmt("%d of 168 hours coloured",r.covered))
    f.low:SetText(red..(a.study and buy and "Higher value" or a.tsm and "Higher buyouts" or buy and "Higher asks" or "Fewer sales").."|r")
    f.high:SetText(green..(a.study and buy and "Lower value" or a.tsm and "Lower buyouts" or buy and "Lower asks" or "More sales").."|r")
    local best=P.bestTimes(r,mode)
    local picks={}
    for j,label in ipairs(f.rank) do
        local i=best[j]
        if i then
            local c=r.cells[i]
            label:ClearAllPoints()
            label:SetPoint("CENTER",f.tiles[i],"CENTER",0,0)
            label:SetShown(not c.pooled)
            local name=c.pooled and fmt("%02d:00",(i-1)%24) or when(i)
            local amount=buy and delta(c.price*100,true) or green..fmt(a.study and "%.2f/h" or "%g/h",c.median).."|r"
            picks[j]=fmt("%s%d|r  %s  %s",gold,j,name,amount)
        else label:Hide() end
    end
    if #picks>0 then
        f.best:SetText((buy and "Best hours to buy" or "Best hours by est. sales").."     "..table.concat(picks,"      "))
    elseif r.covered>0 then
        f.best:SetText(buy and "No clear price advantage yet" or "No clear demand peak yet")
    elseif buy then
        f.best:SetText(priceProgress(r))
    else
        f.best:SetText(fmt("%d hourly estimates      /      %d of 2 matching weeks      /      Same weekday and realm hour",
            r.n,r.n==0 and 0 or 1))
    end
    for i,c in ipairs(r.cells) do
        local red,green,blue=colour(c[mode] and c[mode]/r.scale)
        f.tiles[i]:SetColorTexture(red,green,blue,1)
    end
    mark(f.current,r.current)
    f.legend:SetText(gold.."Gold outline   /   Now   "..when(r.current).." realm time|r")
    reset(f)
end
