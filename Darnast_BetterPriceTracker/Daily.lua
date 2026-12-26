-- Completed UTC days from the optional recorder. The hourly data model
-- never sees these points, including in forecasts or either heatmap.
local _,P=...
local D=DarnastAddons
local floor=math.floor
local days=90
local function dayLabel(day,format)
    return date(format or "!%d %b %Y",day*86400)
end

-- Decode just the selected base item. A missing slot is a comma without
-- digits. Every slot, including the newest day, has a trailing comma.
local function decode(row,last,first)
    if type(row)~="string" or #row>days*12 or row:sub(-1)~="," then return end
    local _,length=row:gsub(",","")
    if length>days or length>last+1 then return end
    local result={values={},n=0}
    local sum,day=0,last-length
    for s in row:gmatch("([^,]*),") do
        day=day+1
        if s~="" then
            if #s>11 or not s:match("^[1-9]%d*$") then return end
            if day>=first then
                local p=tonumber(s)
                result.values[day]=p
                result.earliest=result.earliest or day
                result.latest=day
                result.n=result.n+1
                sum=sum+p
                result.low=math.min(result.low or p,p)
                result.high=math.max(result.high or p,p)
            end
        end
    end
    if result.n>0 then result.mean=floor(sum/result.n+.5) end
    return result
end

local invalid="Check the daily price export in the Windows recorder, then /reload."
function P.dailyFeed()
    local stop=floor(D.now()/86400)-1
    local src=P.db.source
    if src~="auto" and src~="companion" then return nil,"Choose Auto or Imported in /bpt settings." end
    if P.recorderStatus()=="pending" then return nil,"Use /reload to apply your new import market." end
    if src=="auto" and D.open and D.side and UnitFactionGroup and D.side~=UnitFactionGroup("player") then
        return nil,"This Auction House differs from your faction market. Choose Imported to view faction prices."
    end
    local data=Darnast_BPTData
    if type(data)~="table" then
        return nil,"Get the Windows recorder on CurseForge's Better Price Tracker page. After the first sync, restart WoW and enable Local Data.",true
    end
    if not P.imported then return nil,P.note or invalid end
    if data.schema~=1 or type(data.region)~="string" or type(data.house)~="number"
        or data.region.."-"..data.house~=P.marketKey then return nil,invalid end
    local daily=data.daily
    if daily==nil then
        return nil,"Daily history requires Windows recorder 2.4.0 or later. Check Status and coverage in the tray.",true
    end
    if type(daily)~="table" or type(daily.items)~="table"
        or type(daily.last)~="number" or daily.last<0 or daily.last>stop or daily.last%1~=0 then
        return nil,invalid
    end
    if daily.last<=stop-days then return nil,"Daily history is out of date. Check the recorder and /reload." end
    return daily
end
local function loadDaily(id,stop)
    local daily,reason,waiting=P.dailyFeed()
    if not daily then return nil,reason,waiting end
    if daily.items[id]==nil then return nil,"No daily prices for this item in the latest import. Try another listed item." end
    local a=decode(daily.items[id],daily.last,stop-days+1)
    if not a then return nil,invalid end
    if daily.last<stop then
        return a,"Daily import ends "..dayLabel(daily.last).." UTC. Check the recorder and /reload for newer days."
    end
    if a.n==0 then return a,"No prices were recorded for this item during the displayed period." end
    return a,"Each point is one day's market price. Missing days stay blank. Hourly history, heatmaps and forecasts are separate."
end

local function inspect(plot)
    if not plot.first or not plot:IsMouseOver() then return end
    local dx=GetCursorPosition()/plot:GetEffectiveScale()-plot:GetLeft()
    local offset=math.max(0,math.min(days-1,floor(dx/plot.w*(days-1)+.5)))
    local day=plot.first+offset
    if day==plot.hover then return end
    plot.hover=day
    plot.cursor:ClearAllPoints()
    plot.cursor:SetPoint("BOTTOMLEFT",plot.w*offset/(days-1),0)
    plot.cursor:Show()
    local v=plot.data.values
    local p,prior=v[day],v[day-1]
    local price=p and ("|cffffcf65Daily market price|r    "..D.money(p)) or "No daily price"
    local change=p and prior and ("     /     %+.1f%% from previous day"):format(100*(p/prior-1)) or ""
    plot.readout:SetText(dayLabel(day,"!%a %d %b %Y").." UTC     /     "..price..change)
end

function P.makeDaily(parent,drop)
    local f=CreateFrame("Frame",nil,parent)
    f:SetSize(890,415)
    f:SetPoint("TOPLEFT",parent,"TOPLEFT",0,-142)
    f.stats={}
    for i,title in ipairs({"Average across days","Lowest daily price","Highest daily price","Days with prices"}) do
        local x=25+(i-1)*211
        D.text(f,x,12,203,title,"GameFontNormal","CENTER")
        f.stats[i]=D.text(f,x,32,203,"","GameFontHighlight","CENTER")
        if i>1 then D.fill(f,x-4,14,1,32,.44,.34,.21) end
    end
    D.fill(f,24,58,840,1,.44,.34,.21)
    local plot=P.pricePlot(f,110,91,726,225,false)
    f.plot=plot
    D.text(f,110,70,726,"Last 90 completed days   /   UTC","GameFontNormal","CENTER")
    plot.earlier=D.text(plot,0,plot.h/2-7,200,"","GameFontDisableSmall","CENTER")
    plot.dates={}
    for i=0,8 do
        local offset=floor(i*(days-1)/8+.5)
        local x=plot.w*offset/(days-1)
        D.fill(plot,x-.5,plot.h,1,5,.62,.53,.35)
        plot.dates[i]=D.text(plot,x-33,plot.h+9,66,"","GameFontHighlightSmall","CENTER")
    end
    plot.readout=D.text(f,21,355,848,"","GameFontHighlight","CENTER")
    f.range=D.text(f,21,386,848,"","GameFontNormal","CENTER")
    plot:EnableMouse(true)
    plot:SetScript("OnReceiveDrag",drop)
    plot:SetScript("OnUpdate",inspect)
    plot:SetScript("OnLeave",function()
        plot.hover=nil
        plot.cursor:Hide()
        plot.readout:SetText(plot.default)
    end)
    return f
end

function P.paintDaily(f,window,id)
    local stop=floor(D.now()/86400)-1
    local first=stop-days+1
    local a,note,waiting=loadDaily(id,stop)
    a=a or {values={},n=0}
    a.id,a.now=id,stop
    f.note=note
    window.note:SetText(note)
    window.market:SetText("UTC   /   "..P.realm)
    window.basis:SetText("Umbral Market   /   Daily market price per unit")
    window.age:SetText(a.latest and ("Latest daily price   /   "..dayLabel(a.latest).." UTC") or "No daily price loaded")
    window.price:SetText(D.money(a.values[a.latest]))
    window.attribution:SetText("Data by Umbral Market")
    window.salesCredit:Hide()
    window.salesLink:Hide()
    f.stats[1]:SetText(D.money(a.mean))
    f.stats[2]:SetText(D.money(a.low))
    f.stats[3]:SetText(D.money(a.high))
    f.stats[4]:SetText(a.n.." / "..days)
    local plot=f.plot
    P.drawPrices(plot,a,first,stop)
    for i=0,8 do
        plot.dates[i]:SetText(dayLabel(first+floor(i*(days-1)/8+.5),"!%d %b"))
    end
    local gap=a.earliest and (a.earliest-first) or 0
    if gap>=28 then
        plot.earlier:SetWidth(plot.w*(gap-1)/(days-1))
        plot.earlier:SetText("No earlier prices for this item")
    else plot.earlier:SetText("") end
    plot.empty:SetText(a.n==0 and "No daily history available" or "")
    plot.syncHint:SetText(waiting and P.historyHint() or "")
    plot.default=a.n>0 and "Hover over a day to see its market price and change from the previous day." or "Only completed days with a reported price appear here."
    plot.readout:SetText(plot.default)
    f.range:SetText(dayLabel(first).."   -   "..dayLabel(stop).." UTC")
end
