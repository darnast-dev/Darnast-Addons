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
local function describe(f,i)
    local r=f.result
    local c=r.cells[i]
    local title=when(i)..fmt(" - %02d:00",i%24)
    if f.mode=="demand" then
        if c.n==0 then
            f.detail:SetText(title.."     /     No sales observations")
            f.sub:SetText("No estimate available. Grey hours are excluded from ranking.")
            f.extra:SetText("")
        else
            f.detail:SetText(fmt("%s     /     Median %.1f sold/h     /     Average %.1f sold/h",title,c.median,c.mean))
            f.sub:SetText(fmt("%d matching week%s    /    Confidence %s    /    Avg volume %s    /    Turnover %s",
                c.n,c.n==1 and "" or "s",P.confidence(c.share),c.stock and fmt("%.0f",c.stock) or "-",c.turn and P.hoursText(c.turn).." h" or "-"))
            local evidence=c.unknown and "Evidence breakdown incomplete" or fmt("%d of %d estimated units have stronger evidence",c.sure,c.total)
            f.extra:SetText(c.n<2 and "One observation so far. Two matching weeks are needed for colour." or
                (evidence.."    /    "..c.m.." paired stock readings"))
        end
        return
    end
    local tsm=f.source.tsm
    f.extra:SetText(tsm and "Buy favours lower minimum buyouts. Hours with more auctions get a small boost."
        or "Buy favours lower asks. A small adjustment gives more weight to well-stocked hours.")
    if not c.price then
        f.detail:SetText(title.."     /     Insufficient history")
        f.sub:SetText(tsm and "Hours without enough TSM observations stay grey. Use /reload after the TSM app updates."
            or "Hours without observations stay grey. Check the auction house at different times.")
        return
    end
    local value=c[f.mode]/r.scale
    local rating=value>.55 and "Very good" or value>.15 and "Favourable" or value<-.55 and "Poor"
        or value<-.15 and "Unfavourable" or "Typical"
    local q=c.supply and fmt(tsm and "Auctions %+.1f%%" or "Listed supply %+.1f%%",100*c.supply)
        or (tsm and "Auction count unknown" or "Supply unknown")
    f.detail:SetText(fmt("%s     /     %s     /     Ask %+.1f%%     /     %s",title,rating,100*c.price,q))
    f.sub:SetText(fmt("%d matching week%s   /   %d %s   /   %s",c.n,c.n==1 and "" or "s",c.m,
        tsm and "auction counts" or "supply readings",
        c.pooled and "Early estimate across weekdays at this hour" or "Compared with typical weekly levels"))
end
local function reset(f)
    f.selection:Hide()
    f.hover=nil
    if f.mode=="demand" and f.result.n==0 then
        f.detail:SetText("Waiting for hourly sales estimates")
        f.sub:SetText(f.source.localData and "Local searches record prices and listed units. This tab requires optional sales data."
            or "Check the optional recorder and /reload after it has synced.")
        f.extra:SetText("Price and stock changes alone cannot establish sales.")
    elseif f.mode=="buy" and f.result.covered==0 then
        f.extra:SetText("")
        f.detail:SetText("Waiting for more hourly prices")
        f.sub:SetText(f.source.tsm and "Use /reload after the TSM app updates. This map needs observations from different hours."
            or "Check this item at different hours. A few days of coverage usually reveal the first patterns.")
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
    f.heading=text(f,24,3,512,"","LEFT","GameFontNormal")
    f.count=text(f,539,4,212,"","RIGHT")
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
    text(f,24,278,50,"Worse")
    for j=-4,4 do D.fill(f,74+16*(j+4),278,15,11,colour(j/4)) end
    text(f,228,278,62,"Better")
    D.fill(f,304,278,15,11,colour(nil))
    text(f,327,278,115,"Too little data")
    f.legend=text(f,453,278,298,"","RIGHT")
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
    f.heading:SetText(a.tsm and "Buy   /   Lower minimum buyouts and more auctions"
        or buy and "Buy   /   Lower asking prices and more stock" or "Demand   /   Median estimated units sold per hour")
    f.count:SetText(fmt("%d observations   /   %d of 168 slots",r.n,r.covered))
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
            picks[j]=buy and fmt("|cffffd16a%d|r  %s  (%+.1f%%)",j,name,c.price*100)
                or fmt("|cffffd16a%d|r  %s  (%g/h)",j,name,c.median)
        else label:Hide() end
    end
    f.best:SetText(#picks>0 and ("Best hours      "..table.concat(picks,"        ")) or
        (r.covered>0 and (buy and "No clear price advantage yet" or "No clear demand peak yet") or "Building the weekly pattern"))
    for i,c in ipairs(r.cells) do
        local red,green,blue=colour(c[mode] and c[mode]/r.scale)
        f.tiles[i]:SetColorTexture(red,green,blue,1)
    end
    mark(f.current,r.current)
    f.legend:SetText("|cffffd16aGold outline   /   Now   "..when(r.current).."|r")
    reset(f)
end
