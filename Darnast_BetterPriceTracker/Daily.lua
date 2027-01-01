-- Completed days from one selected source at a time. The hourly data model
-- never sees these points, including in forecasts or either heatmap.
local _,P=...
local D=DarnastAddons
local floor=math.floor
local days=90
local function dayLabel(day,format,epoch)
    if epoch then return date((format or "!%d %b %Y"):sub(2),epoch+day*86400) end
    return date(format or "!%d %b %Y",day*86400)
end
local function summarize(values)
    local result={values=values,n=0}
    local sum=0
    for day,p in pairs(values) do
        result.earliest=math.min(result.earliest or day,day)
        result.latest=math.max(result.latest or day,day)
        result.n=result.n+1
        sum=sum+p
        result.low=math.min(result.low or p,p)
        result.high=math.max(result.high or p,p)
    end
    if result.n>0 then result.mean=floor(sum/result.n+.5) end
    return result
end

-- Auctionator's own history view uses base-item string keys, rawDay
-- offsets and the client's local epoch. This optional getter is not part
-- of its stable v1 API. Never read saved variables or request a scan.
function P.auctionatorDailyAvailable()
    local a=Auctionator
    if P.db.source=="tsm" or type(a)~="table" or type(a.Database)~="table" or type(a.State)~="table"
        or type(a.Constants)~="table" or type(a.Variables)~="table" or not a.State.Loaded
        or not a.Constants.IsForever or type(a.State.CurrentRealm)~="string"
        or type(a.Database.GetPriceHistory)~="function" or type(a.Constants.SCAN_DAY_0)~="number"
        or not (a.Constants.SCAN_DAY_0>0 and a.Constants.SCAN_DAY_0<time())
        or type(a.Variables.GetConnectedRealmRoot)~="function" then return false end
    if D.open and D.side and D.side~=UnitFactionGroup("player") then return false end
    local ok,key=pcall(a.Variables.GetConnectedRealmRoot)
    return ok and key==a.State.CurrentRealm
end
local function auctionatorDaily(id,stop)
    local db=Auctionator.Database
    local ok,rows=pcall(db.GetPriceHistory,db,tostring(id))
    if not ok or type(rows)~="table" then return nil,"Auctionator history is unavailable. Check for an Auctionator update." end
    local values={}
    for _,row in ipairs(rows) do
        if type(row)=="table" then
            local day,p=row.rawDay,row.minSeen
            if type(day)=="number" and day%1==0 and day>=0 and day<=stop and day>stop-days
                and type(p)=="number" and p>0 and p<1e11 then
                local low=math.max(1,floor(p+.5))
                values[day]=math.min(values[day] or low,low)
            end
        end
    end
    local result=summarize(values)
    if result.n==0 then return result,"No completed Auctionator days for this item. Today's prices appear after the day ends." end
    return result,"Daily lows from your Auctionator scans. Missing days stay blank. Heatmaps and forecasts use separate hourly observations."
end
local function auctionatorStudy(stop)
    -- Study requests only real essence IDs. Adapt the daily reader so all four
    -- series use Auctionator's rawDay keys, never the import's UTC dates.
    local items=setmetatable({},{__index=function(_,id) return id end})
    local a=P.studyDaily({items=items,last=stop},stop-days+1,auctionatorDaily)
    if not a then return nil,"Auctionator essence history is unavailable. Check for an Auctionator update." end
    if a.n==0 then return a,"No completed Auctionator day has lows for all four essences. Missing days stay blank." end
    return a,"Each estimate uses 3 times the average of all four Auctionator daily lows. Missing days stay blank."
end

-- Decode just the selected base item. A missing slot is a comma without
-- digits. Every slot, including the newest day, has a trailing comma.
local function decode(row,last,first)
    if type(row)~="string" or #row>days*12 or row:sub(-1)~="," then return end
    local _,length=row:gsub(",","")
    if length>days or length>last+1 then return end
    local values,day={},last-length
    for s in row:gmatch("([^,]*),") do
        day=day+1
        if s~="" then
            if #s>11 or not s:match("^[1-9]%d*$") then return end
            if day>=first then values[day]=tonumber(s) end
        end
    end
    return summarize(values)
end

local invalidExport="Check the daily price export in the Windows recorder, then /reload."
function P.dailyFeed()
    local stop=floor(D.now()/86400)-1
    local src=P.db.source
    if src~="auto" and src~="companion" then return nil,"Choose Windows recorder or Manual ZIP in /bpt settings." end
    if P.recorderStatus()=="pending" then return nil,"Use /reload to apply your new import market." end
    if src=="auto" and D.open and D.side and UnitFactionGroup and D.side~=UnitFactionGroup("player") then
        return nil,"This Auction House differs from your faction market. Choose an import to view faction prices."
    end
    local data=P.importData()
    local invalid=P.manual and 'Check the ZIP market and replace Darnast_BPTManual.' or invalidExport
    if type(data)~="table" then
        if P.manual then return nil,P.note or invalid,true end
        return nil,"Get the Windows recorder on CurseForge's Better Price Tracker page. After the first sync, restart WoW and enable Local Data.",true
    end
    if not P.imported then return nil,P.note or invalid end
    if P.compact and P.compact.data==data then
        local daily=P.compact.daily
        if daily.last<=stop-days then return nil,"Daily history is out of date. Check the recorder and /reload." end
        if not next(daily.items) then return nil,"Waiting for a completed UTC day. Check the recorder and /reload.",true end
        return daily
    end
    if data.schema~=1 or type(data.region)~="string" or type(data.house)~="number"
        or data.region.."-"..data.house~=P.marketKey then return nil,invalid end
    local daily=data.daily
    if daily==nil then
        if P.manual then return nil,"No daily history in this ZIP. Download a fresh copy.",true end
        return nil,"Daily history requires Windows recorder 2.4.0 or later. Check Status and coverage in the tray.",true
    end
    if type(daily)~="table" or type(daily.items)~="table"
        or type(daily.last)~="number" or daily.last<0 or daily.last>stop or daily.last%1~=0 then
        return nil,invalid
    end
    if daily.last<=stop-days then return nil,P.manual and "Outdated ZIP. Replace Darnast_BPTManual and restart WoW." or "Daily history is out of date. Check the recorder and /reload." end
    return daily
end
local function unpackDay(s,last,first)
    local values=P.unpackDays(s,last,first)
    if values then return summarize(values) end
end
local function loadDaily(id,stop)
    local daily,reason,waiting=P.dailyFeed()
    if not daily then return nil,reason,waiting end
    local a
    local read=daily.compact and unpackDay or decode
    if P.studyID and id==P.studyID then
        a,reason=P.studyDaily(daily,stop-days+1,read)
        if not a then return nil,reason end
    else
        if daily.items[id]==nil then return nil,"No daily prices for this item in the latest import. Try another listed item." end
        a=read(daily.items[id],daily.last,stop-days+1)
    end
    if not a then return nil,P.manual and "Invalid daily prices. Replace the manual ZIP." or invalidExport end
    if daily.last<stop then
        return a,"Daily import ends "..dayLabel(daily.last)..(P.manual and " UTC. Replace the ZIP to update." or " UTC. Check the recorder and /reload for newer days.")
    end
    if a.study then return a,"Each day uses 3 times the average of all four essence prices. Days with missing prices stay blank." end
    if a.n==0 then return a,"No prices were recorded for this item during the displayed period." end
    if daily.compact then return a,"Each day averages the lowest asks recorded that UTC day. Missing hours and days stay blank." end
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
    local epoch=plot.data.auctionatorEpoch
    local label=plot.data.study and "Est. per cast" or epoch and "Auctionator daily low" or P.compact and "Daily mean ask" or "Daily market price"
    local price=p and ("|cffffcf65"..label.."|r    "..D.money(p)) or (plot.data.study and "Missing essence prices" or "No daily price")
    local change=p and prior and ("     /     %+.1f%% from previous day"):format(100*(p/prior-1)) or ""
    plot.readout:SetText(dayLabel(day,"!%a %d %b %Y",epoch)..(epoch and "" or " UTC").."     /     "..price..change)
end

function P.makeDaily(parent,drop)
    local f=CreateFrame("Frame",nil,parent)
    f:SetSize(890,415)
    f:SetPoint("TOPLEFT",parent,"TOPLEFT",0,-142)
    f.stats,f.labels={},{}
    for i,title in ipairs({"Average across days","Lowest daily price","Highest daily price","Days with prices"}) do
        local x=25+(i-1)*211
        f.labels[i]=D.text(f,x,12,203,title,"GameFontNormal","CENTER")
        f.stats[i]=D.text(f,x,32,203,"","GameFontHighlight","CENTER")
        if i>1 then D.fill(f,x-4,14,1,32,.44,.34,.21) end
    end
    D.fill(f,24,58,840,1,.44,.34,.21)
    local plot=P.pricePlot(f,110,91,726,225,false)
    f.plot=plot
    f.title=D.text(f,190,69,510,"","GameFontNormal","CENTER")
    f.switch=D.button(f,708,62,155,"Auctionator lows",function()
        f.useAuctionator=not f.useAuctionator
        P.changed()
    end)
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
    local available=P.auctionatorDailyAvailable()
    if f.dailySource~=(P.db.importChoice or P.db.source) or not available then
        f.dailySource=P.db.importChoice or P.db.source
        f.useAuctionator=available and P.db.source=="local"
    end
    local epoch=f.useAuctionator and Auctionator.Constants.SCAN_DAY_0
    local stop=epoch and floor((time()-epoch)/86400)-1 or floor(D.now()/86400)-1
    local first=stop-days+1
    local a,note,waiting
    local study=P.studyID and id==P.studyID
    if epoch and study then a,note=auctionatorStudy(stop)
    elseif epoch then a,note=auctionatorDaily(id,stop)
    else a,note,waiting=loadDaily(id,stop) end
    a=a or {values={},n=0}
    a.id,a.now,a.auctionatorEpoch=id,stop,epoch
    a.study=study
    if study then
        window.study.view=a
        window.studyCredit:SetText((epoch and "Auctionator daily lows" or P.compact and "Daily mean asks by auctionhouse.tk.gg" or "Daily prices by Umbral Market").."   /   Assumes equal odds   /   Before AH fees")
    end
    local zone=epoch and "Auctionator days" or "UTC"
    f.title:SetText("Last 90 completed days   /   "..(epoch and "Auctionator daily lows" or "UTC"))
    f.switch:SetShown(available and P.db.source~="local")
    f.switch:SetText(epoch and "Imported prices" or "Auctionator lows")
    f.note=note
    window.note:SetText(note)
    window.market:SetText(epoch and (zone.."   /   "..Auctionator.State.CurrentRealm) or ("UTC   /   "..P.realm))
    window.basis:SetText(study and "Estimated value per cast   /   Before AH fees" or epoch and "Auctionator   /   Daily low per unit" or P.compact and "Auction House   /   Daily mean lowest ask" or "Umbral Market   /   Daily market price per unit")
    f.labels[2]:SetText(a.study and "Lowest daily estimate" or "Lowest daily price")
    f.labels[3]:SetText(a.study and "Highest daily estimate" or "Highest daily price")
    window.age:SetText(a.latest and ("Latest daily price   /   "..dayLabel(a.latest,nil,epoch)..(epoch and "" or " UTC")) or "No daily price loaded")
    window.price:SetText(D.money(a.values[a.latest]))
    if epoch then
        for _,control in ipairs(window.marketLinks) do control:Hide() end
        if not study then window.attribution:Show() end
    end
    window.attribution:SetText(epoch and "Data from Auctionator" or P.compact and "Data by auctionhouse.tk.gg" or "Data by Umbral Market")
    window.salesCredit:Hide()
    window.salesLink:Hide()
    f.stats[1]:SetText(D.money(a.mean))
    f.stats[2]:SetText(D.money(a.low))
    f.stats[3]:SetText(D.money(a.high))
    f.stats[4]:SetText(a.n.." / "..days)
    local plot=f.plot
    P.drawPrices(plot,a,first,stop)
    for i=0,8 do
        plot.dates[i]:SetText(dayLabel(first+floor(i*(days-1)/8+.5),"!%d %b",epoch))
    end
    local gap=a.earliest and (a.earliest-first) or 0
    if gap>=28 then
        plot.earlier:SetWidth(plot.w*(gap-1)/(days-1))
        plot.earlier:SetText("No earlier prices for this item")
    else plot.earlier:SetText("") end
    plot.empty:SetText(a.n==0 and "No daily history available" or "")
    plot.syncHint:SetText(waiting and P.historyHint() or "")
    plot.default=a.n>0 and "Hover over a day to see its price and change from the previous day." or "Only completed days with a reported price appear here."
    if a.study then plot.default="Hover a day for its estimated reward value and change from the previous day." end
    plot.readout:SetText(plot.default)
    f.range:SetText(dayLabel(first,nil,epoch).."   -   "..dayLabel(stop,nil,epoch).." "..zone)
end
