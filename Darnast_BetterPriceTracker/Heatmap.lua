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
local amber,violet="|cffffb050","|cffc2aaff"
local function priceDelta(v)
    if math.abs(v)<.0005 then return gold.."0.0%|r" end
    return (v<0 and green or red)..fmt("%+.1f%%",v*100).."|r"
end
local function whole(v) return math.floor(v+.5) end
local function salesDelta(v)
    if not v then return "" end
    local n=whole(math.abs(v))
    local s=n==0 and gold.."0" or (v>0 and green.."+" or red.."-")..n
    return "    /    "..s.."|r units/h vs typical hour"
end
local function evidence(c)
    if c.total==0 then return "N/A","No estimated sales" end
    if c.unknown then return violet.."Unknown|r",violet.."Evidence breakdown incomplete|r" end
    local share=(c.share<1 and amber or green)..P.confidence(c.share).."|r"
    local detail=c.sure==0 and amber.."All estimates use weaker evidence|r"
        or fmt("%d of %d estimated units have stronger evidence",c.sure,c.total)
    return share,detail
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
            f.detail:SetText(fmt("%s    /    Median essence sales   %s%d units/h|r%s",title,gold,whole(c.median),salesDelta(c.demand)))
            f.sub:SetText(c.n<2 and "1 of 2 matching weeks. Import this weekday and hour from another week for colour."
                or fmt("%d matching weeks    /    Average %d units/h",c.n,whole(c.mean)))
            f.extra:SetText("Each hour gives equal weight to estimated unit sales for Air, Fire, Earth and Water.")
        else
            local share,why=evidence(c)
            f.detail:SetText(fmt("%s    /    Median est. sales   %s%d units/h|r%s",title,gold,whole(c.median),salesDelta(c.demand)))
            f.sub:SetText(fmt("%d matching week%s    /    Strong evidence share  %s    /    Avg listed  %s    /    Turnover  %s",
                c.n,c.n==1 and "" or "s",share,c.stock and fmt("%.0f",c.stock) or "-",c.turn and P.hoursText(c.turn).." h" or "-"))
            f.extra:SetText(c.n<2 and "1 of 2 matching weeks. Import this weekday and hour from another week for colour." or
                fmt("Average %d units/h    /    %s    /    %d paired stock readings",whole(c.mean),why,c.m))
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
        f.detail:SetText(fmt("%s    /    Estimated value per cast %s vs weekly baseline",title,priceDelta(c.price)))
        f.sub:SetText(fmt("%d matching week%s   /   %d complete prices at this hour across days",
            c.n,c.n==1 and "" or "s",c.sameHour))
        f.extra:SetText(c.pooled and "Early estimate across days at this hour. Repeat weeks give this weekday more weight."
            or "Each essence has equal weight. The value per cast is estimated before auction fees.")
        return
    end
    local q=c.supply and fmt(tsm and "Auctions %+.1f%%" or "Listed supply %+.1f%%",100*c.supply)
        or (tsm and "Auction count unknown" or "Supply unknown")
    f.detail:SetText(fmt("%s    /    %s %s vs weekly baseline",title,tsm and "Min buyout" or "Ask",
        priceDelta(c.price))..(f.hover and "    /    "..q or ""))
    f.sub:SetText(fmt("%d matching week%s   /   %d prices at this hour across days",c.n,c.n==1 and "" or "s",c.sameHour)
        ..(f.hover and fmt("   /   %d %s",c.m,tsm and "auction counts" or "supply readings") or ""))
    f.extra:SetText(c.pooled and "Early estimate across days at this hour. Repeat weeks give this weekday more weight."
        or "Green marks lower prices for buyers. Red marks higher asking prices. Only prices affect the colours.")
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
    f.heading=text(f,24,3,472,"","LEFT","GameFontNormal")
    f.count=text(f,499,4,255,"","RIGHT")
    f.first=text(f,24,24,730,"","LEFT","GameFontHighlight")
    f.second=text(f,24,44,730,"","LEFT","GameFontHighlight")
    -- The key doubles as a hover target. No tooltip obscures the grid when
    -- inspecting a cell and the evidence explanation stays accessible.
    local key=CreateFrame("Frame",nil,f)
    f.key=key
    key:SetPoint("TOPLEFT",f,"TOPLEFT",24,-41)
    key:SetSize(730,19)
    D.fill(key,0,8,20,4,1,.62,.15)
    text(key,26,3,252,amber.."Bar length = share with weaker evidence|r")
    D.fill(key,277,8,20,4,.69,.53,1)
    text(key,303,3,196,violet.."Evidence unknown|r")
    text(key,500,3,230,gold.."Strong evidence share  [?]|r","RIGHT")
    key:EnableMouse(true)
    key:SetScript("OnEnter",P.explainEvidence)
    local function hideTip(self)
        if GameTooltip and GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end
    key:SetScript("OnLeave",hideTip)
    key:SetScript("OnHide",hideTip)
    D.fill(f,24,63,730,1,.36,.29,.19)
    text(f,24,72,52,"Realm","LEFT","GameFontNormalSmall")
    local grid=CreateFrame("Frame",nil,f)
    grid:SetPoint("TOPLEFT",f,"TOPLEFT",81,-91)
    grid:SetSize(672,182)
    f.tiles,f.bars={},{}
    for h=0,23 do
        local label=text(f,81+28*h,72,27,fmt("%02d",h),"CENTER")
        if h%6==0 then label:SetTextColor(1,.82,.39) end
    end
    for d,name in ipairs(days) do
        text(f,24,97+(d-1)*26,48,name,"LEFT","GameFontNormal")
        for h=0,23 do
            local i=(d-1)*24+h+1
            f.tiles[i]=D.fill(grid,h*28+1,(d-1)*26+1,25,22,.18,.19,.21)
        end
    end
    f.current=outline(grid,1,.82,.32)
    f.selection=outline(grid,1,1,1)
    f.low=text(f,24,283,96,"","RIGHT")
    for j=-4,4 do D.fill(f,129+14*(j+4),283,13,11,colour(j/4)) end
    f.high=text(f,264,283,96,"")
    D.fill(f,371,283,15,11,colour(nil))
    text(f,393,283,104,"Too little data")
    f.legend=text(f,502,283,252,"","RIGHT")
    D.fill(f,24,304,730,1,.36,.29,.19)
    f.detail=text(f,19,315,740,"","CENTER","GameFontHighlight")
    f.sub=text(f,19,339,740,"","CENTER")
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
local function priceList(r,study,lowest)
    local title=lowest and green.."Lowest " or red.."Highest "
    title=title..(study and "value per cast" or "price hours").."|r"
    local items={}
    for j,i in ipairs(P.priceHours(r,lowest)) do
        local c=r.cells[i]
        local name=c.pooled and fmt("%02d:00",(i-1)%24) or when(i)
        items[j]=name.."  "..priceDelta(c.price)
    end
    local none=lowest and "No hours below baseline" or "No hours above baseline"
    return title.."      "..(#items>0 and table.concat(items,"        ") or none)
end
local function evidenceBar(f,i,c,enabled)
    local bar=f.bars[i]
    if not enabled or not c.demand or c.total==0 or c.share==1 then
        if bar then bar:Hide() end
        return
    end
    if not bar then
        bar=D.fill(f.grid,((i-1)%24)*28+2,math.floor((i-1)/24)*26+19,23,3,1,.62,.15)
        bar:SetDrawLayer("OVERLAY")
        f.bars[i]=bar
    end
    -- Length encodes the fraction with weaker evidence, with a one-pixel
    -- minimum for visibility. Missing counts are a separate visual state.
    if c.unknown then
        bar:SetColorTexture(.69,.53,1,1)
        bar:SetWidth(23)
    else
        bar:SetColorTexture(1,.62,.15,1)
        bar:SetWidth(math.max(1,23*(1-c.share)))
    end
    bar:Show()
end
function P.paintHeatmap(f,a,mode)
    if a.tsm then mode="buy" end
    if f.source~=a then f.source,f.cache=a,{} end
    f.cache[mode]=f.cache[mode] or (mode=="buy" and P.timing(a) or P.demand(a))
    f.result=f.cache[mode]
    local r=f.result
    f.mode=mode
    local buy=mode=="buy"
    local basis=a.study and "Value per cast" or a.tsm and "Min buyout" or "Asking price"
    local heading=buy and ("Price heatmap   /   "..basis.." vs weekly baseline") or "Estimated sales heatmap   /   Units per hour"
    f.heading:SetText(heading.."   /   Realm time")
    f.count:SetText((r.covered>0 and fmt("%d readings   /   ",r.n) or "")..fmt("%d of 168 hours coloured",r.covered))
    f.low:SetText(red..(a.study and buy and "Higher value" or buy and "Higher prices" or "Fewer sales").."|r")
    f.high:SetText(green..(a.study and buy and "Lower value" or buy and "Lower prices" or "More sales").."|r")
    local showEvidence=not buy and not a.study
    f.key:SetShown(showEvidence)
    if buy then
        f.first:SetText(r.covered>0 and priceList(r,a.study,true) or priceProgress(r))
        f.second:SetText(r.covered>0 and priceList(r,a.study,false) or repeatHint(r))
    elseif a.study then
        f.first:SetText("Each hour averages estimated sales of Air, Fire, Earth and Water. All four estimates are required.")
        f.second:SetText("Colours compare the median for each hour with a typical hour across the week.")
    else
        f.first:SetText("Median estimated sales vs a typical hour. Cancelled auctions can look like sales.")
        f.second:SetText("")
    end
    for i,c in ipairs(r.cells) do
        local value=buy and c.price and -c.price or c.demand
        local red,green,blue=colour(value and value/r.scale)
        f.tiles[i]:SetColorTexture(red,green,blue,1)
        evidenceBar(f,i,c,showEvidence)
    end
    mark(f.current,r.current)
    f.legend:SetText(gold.."Gold outline   /   Now   "..when(r.current).." realm time|r")
    reset(f)
end
