local _,P=...
local D=DarnastAddons
local version="3.0.0"
local panel,tip,launcher,settings,hovered,lastSeen
local frame=CreateFrame("Frame")
local series
local amber="|cffffce68"
local ice="|cff65d4ff"
local function gold(f,x,y,w,s) return D.text(f,x,y,w,s,"GameFontNormal") end
local function small(f,x,y,w,s,right)
    return D.text(f,x,y,w,s,"GameFontHighlightSmall",right and "RIGHT" or "LEFT")
end
local function muted(f,x,y,w,s,right)
    local t=small(f,x,y,w,s,right)
    t:SetTextColor(.72,.68,.63)
    return t
end
local function icon(f,x,y,size)
    local t=D.fill(f,x,y,size,size,1,1,1)
    t:SetTexCoord(.06,.94,.06,.94)
    return t
end
local function itemName(id)
    if C_Item and C_Item.GetItemNameByID then return C_Item.GetItemNameByID(id) end
    if GetItemInfo then return (GetItemInfo(id)) end
end
local function behind()
    return P.lastRecorded and P.hour()>P.hour(P.lastRecorded) and D.now()%3600>=12*60
        or P.lastRecorded and P.hour()-P.hour(P.lastRecorded)>1
end
local function salesUrl(id)
    local r,h=(P.marketKey or ""):match("^(%a+)%-(%d+)$")
    return r and ("https://auctionhouse.tk.gg/m/"..r.."-2-"..h.."/"..id) or "https://auctionhouse.tk.gg/data/"
end
local function itemUrl(a,mode)
    if mode=="demand" or a.tk or P.compact or not P.imported then return salesUrl(a.id) end
    return "https://umbralmarket.com/forever/item/"..a.id
end
local function importUrl()
    return (P.compact or not P.imported) and "https://auctionhouse.tk.gg/data/" or "https://umbralmarket.com/forever"
end
local function hint(a)
    if a and a.tk and a.note then return a.note end
    if a and a.study then return P.studyHint(a) end
    if a and a.tsm then return a.note end
    if a and a.localData then
        if (Darnast_BPTData or Darnast_BPTManual) and not P.imported and P.db.source=="auto" and P.note then return P.note end
        if not a.latest then return "Search this item at the Auction House or run a full scan. Hours without observations stay blank." end
        if a.now-a.latest>2 then return "Older local price. Search this item at the Auction House to refresh it." end
        return "One local price per hour. Bars show units listed for sale. Missing hours stay blank."
    end
    if P.manual then return P.note end
    if behind() then return "Loaded through "..D.realmDate("%d %b %H:%M",P.lastRecorded)..". Check the recorder and /reload after sync." end
    if a and a.isolated then return "Hourly prices show actual lowest asks. The price heatmap, momentum and forecasts limit isolated low listings." end
    return P.note
end
-- Use the same anchors for prices in both charts. A change in
-- the number of gold digits must not move the following values.
local function priceFields(parent,y)
    local fields={}
    local widths={198,175,156,154}
    for i,x in ipairs({24,226,405,565}) do
        fields[i]=small(parent,x,y,widths[i],"")
    end
    return fields
end
local function showPrices(f,a,days)
    local n,avg,lo,hi=P.stats(a,days)
    local fields=f.prices
    fields[1]:SetText(amber..(a.study and "Est. / cast" or a.preview and "TSM preview" or "Current price").."|r  "..D.money(a.preview or a.values[a.latest]))
    fields[2]:SetText(amber.."Average|r  "..D.money(avg))
    fields[3]:SetText(amber.."Min|r  "..D.money(lo))
    fields[4]:SetText(amber.."Max|r  "..D.money(hi))
    return n
end
local function info(f,a)
    if f==panel and f.mode=="chart" then f.auctioneer:SetText(a.study and "" or P.auctioneerLabel(a.id)) end
    if a.study then
        f.item:SetText(P.studyName)
        f.icon:SetTexture(P.studyTexture())
    else
        f.item:SetText(itemName(a.id) or ("Item "..a.id))
        f.icon:SetTexture((C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(a.id)) or (GetItemIcon and GetItemIcon(a.id)) or 134400)
    end
    if f==panel and f.mode=="daily" then return end
    local t=a.latest and a.stamp[a.latest]
    local m=t and math.max(0,math.floor((D.now()-t)/60))
    local age=m and (m<60 and m.."m ago" or (math.floor(m/60).."h "..(m%60).."m ago"))
    local when=t and (D.realmDate("%d %b  %H:%M",t).."   /   "..age) or "No hourly price saved"
    if m and m>=120 then when="|cffff9955"..when.."|r" end
    if a.preview then when="TSM preview   /   Snapshot time unknown" end
    f.age:SetText(when)
    if f==tip then
        f.credit:SetText(a.localData and (a.sourceLabel or "Local Auction House") or a.tk and "auctionhouse.tk.gg / Lowest ask" or "Data by Umbral Market")
        f.sync:SetText(a.tsm and (a.preview or not a.latest or a.now-a.latest>2) and "Sync TSM + /reload"
            or not a.localData and behind() and "|cffffac66Check sync /reload|r" or "")
    else
        f.price:SetText(D.money(a.preview or a.values[a.latest]))
        if a.study then
            f.summary:SetText("Assumed average   /   3 essences per cast")
            return
        end
        if a.tsm then
            local n=a.preview and a.previewCount or (not a.preview and a.units[a.latest])
            f.summary:SetText(n and ("TSM auctions   /   "..n) or "TSM auction count unavailable")
            return
        end
        local stock=a.latest and P.listedUnits(a,a.latest)
        f.summary:SetText(stock and ("Listed units   /   "..stock) or "")
    end
end
local TIP_WIDTH,TIP_HEIGHT=740,246
local function makeTip()
    local f=D.panel(UIParent,0,0,TIP_WIDTH,TIP_HEIGHT)
    f:SetFrameStrata("TOOLTIP")
    f:SetClampedToScreen(true)
    f:EnableMouse(false)
    gold(f,14,12,168,"Better Price Tracker")
    f.credit=muted(f,165,13,274,"")
    f.sync=muted(f,446,13,149,"")
    f.range=muted(f,TIP_WIDTH-107,13,92,"",true)
    f.icon=icon(f,15,34,21)
    f.item=D.text(f,43,38,361,"")
    f.age=small(f,410,39,TIP_WIDTH-425,"",true)
    f.prices=priceFields(f,62)
    f.plot=P.chart(f,114,104,TIP_WIDTH-174,95,true)
    return f
end
local function getID(link)
    if issecretvalue and issecretvalue(link) then return end
    if type(link)=="number" then return link end
    if type(link)=="string" then return tonumber(link:match("item:(%d+)") or link:match("^%s*(%d+)%s*$")) end
end
local function cursorItem()
    local t=GameTooltip
    local id
    if t and t:IsShown() then
        if t.GetItem then
            local ok,_,link=pcall(t.GetItem,t)
            if ok then id=getID(link) end
        end
        if not id and t.GetTooltipData then
            local ok,d=pcall(t.GetTooltipData,t)
            if ok and d and Enum and Enum.TooltipDataType and d.type==Enum.TooltipDataType.Item then id=getID(d.id) end
        end
    end
    return id
end
-- Everything is measured in UIParent coordinates. Fit against both
-- rectangles before anchoring so screen clamping cannot cause a collision.
function D.placePriceTip()
    if not tip or not hovered then return end
    local t=GameTooltip
    local l,r,top,b=t:GetLeft(),t:GetRight(),t:GetTop(),t:GetBottom()
    if not (l and r and top and b) then tip:Hide() return end
    local ratio=t:GetEffectiveScale()/UIParent:GetEffectiveScale()
    l,r,top,b=l*ratio,r*ratio,top*ratio,b*ratio
    local w,h=UIParent:GetWidth(),UIParent:GetHeight()
    local box=D.hfvBounds
    local layout=D.trackerPlacement.layout(l,r,top,b,w,h)
    if layout then
        local pos=layout.price
        if not pos then tip:Hide() return end
        if not tip:IsShown() or pos~=tip.placement then
            tip:ClearAllPoints()
            tip:SetScale(pos.s)
            tip:SetPoint("TOPLEFT",UIParent,"BOTTOMLEFT",pos.x/pos.s,pos.y/pos.s)
            tip.placement=pos
            tip:Show()
        end
        return
    end
    if tip.placement then tip.placement,tip.l=nil,nil end
    if tip:IsShown() and tip.l==l and tip.r==r and tip.t==top and tip.b==b and tip.w==w and tip.h==h and tip.box==box then return end
    tip.l,tip.r,tip.t,tip.b,tip.w,tip.h,tip.box=l,r,top,b,w,h,box
    local gap=5
    local best,x,y=0
    local function fit(left,right,low,high,anchor,alignRight,yt)
        local s=math.min(1,(right-left)/TIP_WIDTH,(high-low)/TIP_HEIGHT)
        if s<=best then return end
        local px=math.max(left,math.min(right-TIP_WIDTH*s,anchor-(alignRight and TIP_WIDTH*s or 0)))
        local py=math.max(low+TIP_HEIGHT*s,math.min(high,yt))
        if box and px<box.right+gap-.01 and px+TIP_WIDTH*s>box.x-gap+.01 and py>box.bottom-gap+.01 and py-TIP_HEIGHT*s<box.y+gap-.01 then return end
        best,x,y=s,px,py
    end
    fit(r+gap,w-gap,gap,h-gap,r+gap,false,top)
    if best<.8 then
        if box then
            -- Prefer a full-size stack on the HFV side near a screen edge.
            local leftSide=box.right<=l
            local left,right=leftSide and gap or r+gap,leftSide and l-gap or w-gap
            local anchor=leftSide and box.right or box.x
            fit(left,right,gap,box.bottom-gap,anchor,leftSide,box.bottom-gap)
            fit(left,right,box.y+gap,h-gap,anchor,leftSide,box.y+gap+TIP_HEIGHT)
            fit(gap,math.min(l,box.x)-gap,gap,h-gap,box.x-gap,true,top)
            fit(math.max(r,box.right)+gap,w-gap,gap,h-gap,box.right+gap,false,top)
            fit(gap,w-gap,gap,math.min(b,box.bottom)-gap,r,true,b-gap)
            fit(gap,w-gap,math.max(top,box.y)+gap,h-gap,r,true,top+gap+TIP_HEIGHT)
            fit(gap,box.x-gap,gap,b-gap,r,true,b-gap)
            fit(box.right+gap,w-gap,gap,b-gap,r,true,b-gap)
            fit(gap,box.x-gap,top+gap,h-gap,r,true,top+gap+TIP_HEIGHT)
            fit(box.right+gap,w-gap,top+gap,h-gap,r,true,top+gap+TIP_HEIGHT)
        end
        fit(gap,l-gap,gap,h-gap,l-gap,true,top)
        fit(gap,w-gap,gap,b-gap,r,true,b-gap)
        fit(gap,w-gap,top+gap,h-gap,r,true,top+gap+TIP_HEIGHT)
    end
    if best<=0 then tip:Hide() return end
    tip:ClearAllPoints()
    tip:SetScale(best)
    tip:SetPoint("TOPLEFT",UIParent,"BOTTOMLEFT",x/best,y/best)
    tip:Show()
end
-- Only the compact chart follows this preference. Item links still use
-- Shift-click and the full chart keeps its own override binding.
local hoverLabels={SHIFT="Shift",ALT="Alt",CTRL="Ctrl"}
local function hoverHeld()
    local key=P.db.hoverModifier
    if key=="ALT" then return IsAltKeyDown() end
    if key=="CTRL" then return IsControlKeyDown() end
    return IsShiftKeyDown()
end
local function inspect()
    local t=GameTooltip
    local held=hoverHeld()
    if not held and not hovered then return end
    local id=held and cursorItem()
    if not id or not t:GetRight() then
        if hovered then tip:Hide() end
        hovered=nil
        return
    end
    if not tip then tip=makeTip() end
    local now=P.hour()
    local days=P.db.days
    if hovered~=id or tip.now~=now or tip.days~=days then
        local a=P.series(id,now)
        tip.range:SetText(days==1 and "24 HOURS" or days.." DAYS")
        showPrices(tip,a,days)
        P.draw(tip.plot,a,now-days*24+1,now)
        tip.now,tip.days,tip.data=now,days,a
        hovered,lastSeen=id,id
        tip.minute=nil
    end
    local minute=math.floor(D.now()/60)
    if minute~=tip.minute then info(tip,tip.data) tip.minute=minute end
    D.placePriceTip()
end

local drop
local function mapNote(f)
    if f.mode=="momentum" then return f.momentum.note end
    if f.mode=="daily" then return f.daily.note end
    if series.study then
        if f.mode=="demand" and P.manual then return "Manual ZIP contains prices only. Estimated sales require the optional Windows recorder." end
        if f.mode=="demand" and not series.lastSaleHour then return "This view needs sales estimates for all four essences in the same hour. Check the recorder and /reload." end
        if f.mode=="demand" then return "Average market sales across the four essences. Only hours with estimates for all four count." end
        return "Green marks hours when the estimated reward was cheaper. Casting at a particular hour does not improve your odds."
    end
    if series.tsm then return hint(series) end
    if f.mode=="demand" then
        if series.localData then return "The local Auction House shows listings. Sales estimates require the Windows recorder." end
        if P.manual then return "Manual ZIP contains prices only. Estimated sales require the optional Windows recorder." end
        if not series.lastSaleHour then return "No recent sales loaded. Check the recorder and /reload after sync." end
        if series.now-series.lastSaleHour>2 then return "Older estimates only. Check the recorder and /reload after sync." end
        return "Sales are inferred from auction listings. Turnover estimates how many hours the listed stock would last."
    end
    if not series.localData and hint(series) then return hint(series) end
    if not series.latest or series.now-series.latest>2 then return "Historical pattern only. This item has no recent quote." end
    if f.heat.result.n<504 then return "Times without a weekday use the same hour across days. Higher asking prices do not guarantee a sale." end
    return "Hover a cell for its history. Percentages compare asks with weekly levels. Listed units do not show sales."
end
local function redraw()
    local f,a=panel,series
    local dailyAllowed=P.db.source=="auto" or P.db.source=="companion"
        or (P.db.source=="local" and P.auctionatorDailyAvailable and P.auctionatorDailyAvailable()) or false
    if f.mode=="daily" and not dailyAllowed then f.mode="chart" end
    local demand=not a.localData and not P.manual
    if f.mode=="demand" and not demand then f.mode="buy" end
    if a.study and f.mode=="momentum" then f.mode="chart" end
    f.menu:Hide()
    f.tabs.momentum:SetShown(not a.study)
    local chart,daily=f.mode=="chart",f.mode=="daily"
    info(f,a)
    f.url:SetText((a.study or a.tsm) and "" or itemUrl(a,f.mode))
    f.basis:SetText(a.study and "Estimated value per cast   /   Before AH fees" or a.localData and (a.sourceLabel or "Local Auction House")
        or a.tk and "Auction House   /   Lowest ask per unit" or "Umbral Market   /   Cheapest 15% per unit")
    f.tabs.daily:SetShown(dailyAllowed)
    if f.dailyAllowed~=dailyAllowed then
        f.dailyAllowed=dailyAllowed
        f.tabs.buy:ClearAllPoints()
        f.tabs.buy:SetPoint("LEFT",dailyAllowed and f.tabs.daily or f.tabs.chart,"RIGHT",4,0)
    end
    f.tabs.demand:SetShown(demand)
    f.tabs.advanced:SetShown(demand or not a.study)
    f.tabs.demand:ClearAllPoints()
    f.tabs.demand:SetPoint("TOPLEFT",f.menu,"TOPLEFT",7,a.study and -7 or -37)
    f.menu:SetHeight((demand and not a.study) and 72 or 42)
    f.market:SetText(a.tsm and ("Realm time   /   TSM   /   "..(P.tsmMarket or "Player market"))
        or a.localData and "Realm time   /   Local observations" or ("Realm time   /   "..P.realm))
    for _,control in ipairs(f.marketLinks) do control:SetShown(not a.tsm and not a.study) end
    f.tsmCredit:SetShown(a.tsm==true and not a.study)
    if P.showStudy then P.showStudy(f,a) end
    local tk=P.compact or not P.imported
    f.attribution:SetText(a.localData and (tk and "Auction House link" or "Umbral Market link")
        or tk and "Data by auctionhouse.tk.gg" or "Data by Umbral Market")
    f.salesCredit:SetText(a.localData and "auctionhouse.tk.gg" or tk and "Estimated sales" or "Sales by auctionhouse.tk.gg")
    for key,tab in pairs(f.tabs) do
        local active=f.mode==key or (key=="advanced" and (f.mode=="momentum" or f.mode=="demand"))
        tab.bar:SetShown(active)
        if active then tab.title:SetTextColor(1,.84,.39) tab.bg:SetColorTexture(.25,.18,.08,1)
        else tab.title:SetTextColor(.83,.79,.71) tab.bg:SetColorTexture(.12,.095,.08,1) end
    end
    f.chartView:SetShown(chart)
    f.price:SetShown(not chart)
    f.basis:ClearAllPoints()
    f.basis:SetPoint("TOPLEFT",f,"TOPLEFT",530,chart and -76 or -89)
    if f.momentum then f.momentum:Hide() end
    if daily then
        if f.heat then f.heat:Hide() end
        if not f.daily then f.daily=P.makeDaily(f,drop) end
        P.paintDaily(f.daily,f,a.id)
        f.daily:Show()
        return
    end
    if f.daily then f.daily:Hide() end
    if f.mode=="momentum" then
        if f.heat then f.heat:Hide() end
        if not f.momentum then P.makeMomentum(f,drop) end
        P.drawMomentum(f,a)
        return
    end
    if not chart then
        if not f.heat then f.heat=P.makeHeatmap(f,drop) end
        P.paintHeatmap(f.heat,a,f.mode)
        f.heat:Show()
        f.note:SetText(mapNote(f))
        return
    end
    if f.heat then f.heat:Hide() end
    local span=f.days*24
    local n=showPrices(f,a,f.days)
    f.count:SetText(n.." / "..span.." hours")
    f.begin=a.now-span+1
    f.finish=a.now+(f.fc and span or 0)
    local page=f.zoom and 24 or (f.finish-f.begin+1)
    f.first=math.max(f.begin,math.min(f.first or f.begin,f.finish-page+1))
    local stop=f.first+page-1
    P.draw(f.plot,a,f.first,stop,f.fc)
    f.plot.default=amber.."Price per unit|r   /   |cffe2ab79"..(a.tsm and "TSM auctions" or "Listed units").."|r   /   Hover for exact values"..(f.fc and ice.."      - - -   Forecast|r" or "      Hour ends at tick")
    if a.study then
        f.plot.default="Latest complete hour   /   Price and "..(a.tsm and "auctions" or "listed units").." per essence   /   Click an essence for its history"
    end
    f.plot.readout:SetText(f.plot.default)
    f.note:SetText(f.message or hint(a) or "One price per hour. Bars show units listed for sale. Missing hours stay blank.")
    f.zoomBtn:SetText(f.zoom and "Overview" or "24h zoom")
    f.zoomBtn:SetEnabled(f.finish-f.begin>=24)
    f.back:SetEnabled(f.first>f.begin)
    f.next:SetEnabled(stop<f.finish)
    f.predict:SetShown(not a.study)
    f.predict:SetEnabled(not a.study and f.days~=30)
    f.predict:SetText(f.fc and "Hide forecast" or "Forecast")
    for k,b in pairs(f.periods) do b:SetEnabled(k~=f.days) end
    f.times:SetText(D.realmDate("%a %d %b  %H:%M",f.first*3600).."   -   "..D.realmDate("%a %d %b  %H:%M",stop*3600))
end
local function reset()
    local f=panel
    f.first,f.fc,f.message,f.zoom=nil,nil,nil,false
    redraw()
end
local function choose(id)
    local study=P.studyID and id==P.studyID
    if not study and (type(id)~="number" or id<1 or id>10000000) then
        panel.note:SetText("Enter a valid item ID.")
        return
    end
    local f=panel
    f.searchToken=(f.searchToken or 0)+1
    if not study then P.db.item=id end
    series=P.series(id,P.hour())
    f.search:SetText(study and P.studyName or itemName(id) or tostring(id))
    f.search:ClearFocus()
    reset()
end
local function nav(dir)
    local f=panel
    if not f.zoom then
        if f.finish-f.begin<24 then return end
        f.zoom=true
        f.first=series.now-23
    else f.first=f.first+dir*24 end
    redraw()
end
local function predict()
    local f=panel
    if series.study then return end
    if f.fc then reset() return end
    if P.hour()~=series.now then choose(series.id) end
    f.fc,f.message=P.predict(series,f.days)
    f.zoom,f.first=false,nil
    redraw()
end
drop=function()
    local kind,id=GetCursorInfo()
    if kind=="item" and id then ClearCursor() choose(id) end
end
-- Run name lookups only during an explicit search. Yield between small batches.
local function search()
    local f=panel
    local s=f.search:GetText():lower():match("^%s*(.-)%s*$")
    if P.studyID and (s=="dedicated study" or s=="study") then choose(P.studyID) return end
    local id=getID(s)
    if id then choose(id) return end
    if s=="" then choose(lastSeen or P.db.item) return end
    f.searchToken=f.searchToken+1
    local token=f.searchToken
    local bucket,iter,candidate,ambiguous=0
    local tsm=P.db.source=="tsm"
    if tsm and C_Item and C_Item.GetItemInfoInstant then
        local ok,found=pcall(C_Item.GetItemInfoInstant,f.search:GetText())
        if ok and type(found)=="number" and found>0 then choose(found) return end
    end
    -- A daily item can be absent from the current hourly snapshot. Walk
    -- that index lazily, keeping name lookups within the same batch limit.
    local auctionDaily=f.mode=="daily" and f.daily and f.daily.useAuctionator
    if auctionDaily and C_Item and C_Item.GetItemInfoInstant then
        local ok,found=pcall(C_Item.GetItemInfoInstant,f.search:GetText())
        if ok and type(found)=="number" and found>0 then choose(found) return end
    end
    local daily=f.mode=="daily" and not auctionDaily and P.dailyFeed()
    local dailyID
    local useImport=not daily and not tsm and P.db.source~="local"
    local snap=useImport and not P.compact and P.last
    local compact=useImport and P.compact and P.compact.data.items
    local packedID
    local localIDs=not daily and (tsm and P.tsmIDs() or P.db.source~="companion" and P.localIDs and P.localIDs())
    local ids,at={},0
    if localIDs then for id in pairs(localIDs) do ids[#ids+1]=id end end
    local function batch()
        if f.searchToken~=token or not f:IsShown() then return end
        if daily and (f.mode~="daily" or daily~=P.dailyFeed()) then return end
        for j=1,96 do
            local k=iter and iter()
            if daily then
                dailyID=next(daily.items,dailyID)
                k=dailyID
            elseif compact then
                packedID=next(compact,packedID)
                k=packedID
                if not k then compact=nil end
            end
            while not k and snap and bucket<64 do
                bucket=bucket+1
                iter=snap[bucket]:gmatch(",(%d+):")
                k=iter()
            end
            if k==nil then at=at+1 k=ids[at] end
            if k==nil then
                if candidate and not ambiguous then choose(candidate)
                else f.note:SetText(ambiguous and "Several matches. Type the full name or drop an item here." or "Name not found. Drop an item or enter the item ID.") end
                return
            end
            local num=tonumber(k)
            local name=num and num>=1 and num<=10000000 and num%1==0 and itemName(num)
            if name then
                local text=name:lower()
                if text==s then choose(num) return end
                if text:find(s,1,true) then
                    if candidate and candidate~=num then ambiguous=true end
                    candidate=num
                end
            end
        end
        C_Timer.After(.015,batch)
    end
    f.note:SetText(daily and "Searching daily history..." or tsm and "Searching TSM item names..."
        or compact and "Searching imported history..." or "Searching local item names...")
    batch()
end
local tabInfo={
    chart={"Hourly history","One price per hour in realm time. Choose 1, 7 or 30 days. Gaps mean a reading is missing."},
    daily={"Daily history","One price per completed day, up to 90 days. Imports use UTC. Auctionator lows follow its scan days."},
    buy={"Price heatmap","See when asking prices tend to be low or high in realm time.",
        "|cff67df89Green|r means cheaper hours for buying. |cffff887bRed|r means higher prices for listing. A sale is never guaranteed.",
        "Stronger colours show larger price differences from the weekly median. Grey means too little history."},
    advanced={"Advanced","Explore price momentum or estimated sales when the selected source supports them."},
    momentum={"Momentum","See how close prices are to their low or high over the last 14 hourly prices.",
        "Below 20 is near the low. Above 80 is near the high. Yellow reacts faster than blue.",
        "Slow Stochastic (14, 3, 3) describes recent prices. It cannot predict a reversal."},
    demand={"Estimated sales heatmap","Compare typical units sold by weekday and hour. These estimates come from changes in auction listings.",
        "Green means more estimated sales. Red means fewer. Cancellations can resemble sales."}
}
local function makeTabs(f)
    local tabs=f.tabs
    local menu=D.panel(f,0,0,222,72)
    f.menu=menu
    menu:ClearAllPoints()
    menu:SetFrameLevel((f:GetFrameLevel() or 0)+20)
    menu:EnableMouse(true)
    menu:Hide()
    local function add(key,parent,w)
        local desc=tabInfo[key]
        local tab=CreateFrame("Button",nil,parent)
        tabs[key]=tab
        tab:SetSize(w,28)
        tab.bg=D.fill(tab,0,0,w,28,.13,.10,.08)
        tab.bar=D.fill(tab,0,26,w,2,1,.77,.29)
        tab.title=D.text(tab,0,7,w,desc[1],"GameFontNormal","CENTER")
        local function leave()
            if GameTooltip:IsOwned(tab) then GameTooltip:Hide() end
            if not tab.bar:IsShown() then tab.title:SetTextColor(.83,.79,.71) end
        end
        tab:SetScript("OnLeave",leave)
        tab:SetScript("OnHide",leave)
        tab:SetScript("OnEnter",function()
            tab.title:SetTextColor(1,.91,.56)
            GameTooltip:SetOwner(tab,"ANCHOR_RIGHT")
            GameTooltip:SetText(desc[1])
            if series and series.study and key=="buy" then
                GameTooltip:AddLine("Compare the estimated reward per cast by realm hour. Green means lower value and red means higher value. Casting time does not change the odds.",1,.93,.78,true)
            else
                for i=2,#desc do GameTooltip:AddLine(desc[i],1,.93,.78,true) end
            end
            GameTooltip:Show()
        end)
        tab:SetScript("OnClick",function()
            leave()
            if key=="advanced" then
                menu:SetShown(not menu:IsShown())
            else
                f.mode=key
                redraw()
            end
        end)
        return tab
    end
    for i,key in ipairs({"chart","daily","buy"}) do
        local tab=add(key,f,134)
        tab:SetPoint("TOPLEFT",f,"TOPLEFT",24+(i-1)*138,-111)
    end
    local advanced=add("advanced",f,134)
    advanced:SetPoint("LEFT",tabs.buy,"RIGHT",4,0)
    local arrow=advanced:CreateTexture(nil,"OVERLAY")
    arrow:SetTexture("Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-Up")
    arrow:SetPoint("RIGHT",advanced,"RIGHT",-6,0)
    arrow:SetSize(20,20)
    menu:SetPoint("TOPLEFT",advanced,"BOTTOMLEFT",0,-2)
    add("momentum",menu,208):SetPoint("TOPLEFT",menu,"TOPLEFT",7,-7)
    add("demand",menu,208)
end
local function makePanel()
    local f=CreateFrame("Frame","DarnastBetterPriceWindow",UIParent,"BackdropTemplate")
    f:SetFrameStrata("DIALOG")
    f:SetSize(890,626)
    P.initScale(f)
    f:SetPoint("CENTER")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart",function(self) self.moved=true self:StartMoving() end)
    f:SetScript("OnDragStop",f.StopMovingOrSizing)
    f:SetScript("OnReceiveDrag",drop)
    f:SetBackdrop({bgFile="Interface\\Buttons\\WHITE8X8",edgeFile="Interface\\DialogFrame\\UI-DialogBox-Border",edgeSize=24,insets={left=6,right=6,top=6,bottom=6}})
    f:SetBackdropColor(.045,.033,.025,.99)
    f:SetBackdropBorderColor(1,.85,.61,1)
    table.insert(UISpecialFrames,"DarnastBetterPriceWindow")
    D.text(f,23,20,297,"Better Price Tracker","GameFontNormalLarge")
    muted(f,237,23,112,"v"..version)
    local close=CreateFrame("Button",nil,f,"UIPanelCloseButton")
    close:SetPoint("TOPRIGHT",-5,-5)
    close:SetScript("OnClick",function() f:Hide() end)
    f.search=D.edit(f,521,16,237,160)
    f.search:SetScript("OnReceiveDrag",drop)
    f.search:SetScript("OnEnterPressed",search)
    f.search:SetScript("OnTextChanged",function(_,user) if user then f.searchToken=(f.searchToken or 0)+1 end end)
    D.button(f,765,16,84,"Search",search)
    D.fill(f,23,49,844,1,.44,.34,.21)
    f.icon=icon(f,24,63,37)
    f.item=D.text(f,72,63,335,"","GameFontNormalLarge")
    f.age=muted(f,72,87,325,"")
    f.price=D.text(f,522,54,335,"","GameFontHighlightLarge","RIGHT")
    f.basis=muted(f,530,74,327,"Price per unit",true)
    f.mode="chart"
    f.tabs={}
    local chart=CreateFrame("Frame",nil,f)
    chart:SetPoint("TOPLEFT",f,"TOPLEFT",0,-34)
    chart:SetSize(890,530)
    f.chartView=chart
    f.auctioneer=muted(chart,415,57,442,"",true)
    if P.makeStudy then P.makeStudy(f,choose) end
    makeTabs(f)
    f.market=muted(f,590,120,274,"",true)
    f.prices=priceFields(chart,116)
    f.count=muted(chart,736,116,124,"",true)
    f.periods={}
    for i,d in ipairs({1,7,30}) do
        f.periods[d]=D.button(chart,22+(i-1)*79,142,76,d==1 and "1 day" or d.." days",function() f.days=d reset() end)
    end
    f.zoomBtn=D.button(chart,619,142,100,"24h zoom",function()
        if f.zoom then f.zoom=false f.first=nil redraw() else nav(-1) end
    end)
    f.predict=D.button(chart,726,142,139,"Forecast",predict)
    f.summary=small(chart,288,148,312,"")
    f.plot=P.chart(chart,115,194,702,183,false)
    f.plot:EnableMouseWheel(true)
    f.plot:SetScript("OnMouseWheel",function(_,v) nav(v>0 and -1 or 1) end)
    f.plot.readout=D.text(chart,18,481,854,"","GameFontHighlightSmall","CENTER")
    f.back=D.button(chart,24,505,80,"<  24h",function() nav(-1) end)
    f.next=D.button(chart,783,505,80,"24h  >",function() nav(1) end)
    f.times=D.text(chart,112,510,666,"","GameFontNormal","CENTER")
    f.note=D.text(f,18,569,854,"","GameFontHighlightSmall","CENTER")
    f.url=D.edit(f,238,591,355,96)
    f.url:SetFontObject(GameFontHighlightSmall)
    local function showLink()
        if series then
            f.url:SetText(itemUrl(series,f.mode))
        end
        f.url:SetFocus() f.url:HighlightText()
    end
    f.url:SetScript("OnMouseUp",function(t) t:HighlightText() end)
    f.url:SetScript("OnEnterPressed",function(t) t:ClearFocus() end)
    local link=CreateFrame("Button",nil,f)
    link:SetPoint("TOPLEFT",f,"TOPLEFT",70,-60)
    link:SetSize(334,23)
    link:SetScript("OnClick",showLink)
    link:SetScript("OnEnter",function() f.note:SetText("Click the item name to select its market link for copying.") end)
    link:SetScript("OnLeave",function() f.note:SetText(f.mode~="chart" and mapNote(f) or f.message or hint(series) or "Shift-click another item to change the chart.") end)
    f.attribution=muted(f,22,598,200,"",true)
    local credit=CreateFrame("Button",nil,f)
    credit:SetPoint("TOPLEFT",f,"TOPLEFT",22,-591)
    credit:SetSize(200,24)
    credit:SetScript("OnClick",function()
        f.url:SetText(importUrl())
        f.url:SetFocus() f.url:HighlightText()
    end)
    f.salesCredit=muted(f,611,598,250,"Sales by auctionhouse.tk.gg")
    local salesLink=CreateFrame("Button",nil,f)
    f.salesLink=salesLink
    salesLink:SetPoint("TOPLEFT",f,"TOPLEFT",611,-591)
    salesLink:SetSize(250,24)
    salesLink:SetScript("OnClick",function()
        f.url:SetText(salesUrl(series.id))
        f.url:SetFocus() f.url:HighlightText()
    end)
    f.marketLinks={f.url,link,credit,salesLink,f.attribution,f.salesCredit}
    f.tsmCredit=D.text(f,18,598,854,"TradeSkillMaster AuctionDB   /   Minimum buyout and auction count   /   No hourly sales estimates","GameFontHighlightSmall","CENTER")
    f:SetScript("OnHide",function() f.menu:Hide() f.search:ClearFocus() f.url:ClearFocus() end)
    f:Hide()
    return f
end
local function open(id)
    if not panel then panel=makePanel() end
    P.applyScale(panel)
    if not panel.moved and launcher and launcher:IsVisible() then
        local ah=launcher:GetParent()
        local right=ah:GetRight()
        panel:ClearAllPoints()
        if right and UIParent:GetWidth()-right*ah:GetEffectiveScale()/UIParent:GetEffectiveScale()>=894*panel:GetScale() then
            panel:SetPoint("TOPLEFT",ah,"TOPRIGHT",4,0)
        else panel:SetPoint("RIGHT",UIParent,"RIGHT",-6,0) end
    end
    if not panel:IsShown() then panel.mode="chart" end
    panel.days=P.db.days
    panel:Show()
    choose(id and id>0 and id<=10000000 and id or lastSeen or P.db.item or 13454)
end
local function toggle()
    if panel and panel:IsShown() then panel:Hide() else open(cursorItem()) end
end
local function attach()
    local ah=AuctionHouseFrame or AuctionFrame
    if not ah or not ah:IsShown() then return end
    if not launcher then
        launcher=CreateFrame("Button",nil,ah,"UIPanelButtonTemplate")
        launcher:SetSize(26,23)
        launcher:SetFrameLevel(ah:GetFrameLevel()+12)
        for i,height in ipairs({5,10,14}) do
            D.fill(launcher,4+5*(i-1),18-height,3,height,1,.79,.31)
        end
        launcher:SetScript("OnClick",toggle)
        launcher:SetScript("OnEnter",function(self)
            GameTooltip:SetOwner(self,"ANCHOR_LEFT")
            GameTooltip:SetText("Better Price Tracker")
            GameTooltip:AddLine("Open the last item viewed in the hover chart.",1,1,1)
            GameTooltip:Show()
        end)
        launcher:SetScript("OnLeave",function() GameTooltip:Hide() end)
    end
    launcher:SetParent(ah)
    launcher:ClearAllPoints()
    local close=ah.CloseButton or (ah:GetName() and _G[ah:GetName().."CloseButton"])
    if close then launcher:SetPoint("RIGHT",close,"LEFT",-3,0)
    else launcher:SetPoint("TOPRIGHT",ah,"TOPRIGHT",-35,-7) end
    launcher:Show()
end
-- Inspect only 24 completed hours, only when the user asks for status.
local function coverage()
    local now=P.hour()
    local id=P.db.item
    local a=id and P.series(id,now)
    if a and a.localData then
        local n=0
        for h=now-24,now-1 do if a.values[h] then n=n+1 end end
        D.say("Local Auction House   /   "..n.." of the last 24 completed hours observed. Search this item to update it.")
        return
    end
    local missing,absent={},{}
    for h=now-24,now-1 do
        local when=D.realmDate("%d %H:%M",h*3600)
        local row=P.rows[h]
        if not row or (not row.full and (not id or not P.price(row,id))) then missing[#missing+1]=when
        elseif id and not P.price(row,id) then absent[#absent+1]=when end
    end
    D.say("Last 24 completed hours  /  "..(24-#missing).." covered hours (full or selected item)")
    if #missing>0 then D.say("Missing hours (day, realm time)  "..table.concat(missing,", ")) end
    if id and #absent>0 then
        D.say((itemName(id) or ("Item "..id)).." absent from full snapshots  "..table.concat(absent,", "))
    end
    D.say("Use /reload to read optional imported updates. Local prices refresh when the Auction House supplies results.")
end
local keyButton, keyLabel, capturing, deferred
local function focused()
    return GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus()
end
local function labelKey()
    if not keyLabel then return end
    local key=P.db.openKey
    keyLabel:SetText(capturing and "Press a key..." or key=="" and "Unbound" or key)
end
local function applyKey()
    if InCombatLockdown and InCombatLockdown() then deferred=true return end
    deferred=nil
    ClearOverrideBindings(keyButton)
    local key=P.db.openKey
    if key~="" then
        local ok,accepted=pcall(SetOverrideBindingClick,keyButton,true,key,"DarnastBPTOpen","LeftButton")
        if not ok or accepted==false then
            P.db.openKey=""
            D.say("Shortcut unavailable. Choose another key in /bpt settings.")
        end
    end
    labelKey()
end
local function keySettings(p)
    gold(p,18,132,174,"Toggle full chart")
    local function stop(key)
        capturing=false
        keyLabel:EnableKeyboard(false)
        if key~=nil then
            P.db.openKey=key
            applyKey()
            if deferred then D.say("Chart shortcut will update after combat.") end
        end
        labelKey()
    end
    keyLabel=D.button(p,201,125,162,"",function()
        if capturing then stop() return end
        if InCombatLockdown and InCombatLockdown() then D.say("Change the shortcut after combat.") return end
        local focus=focused()
        if focus then focus:ClearFocus() end
        capturing=true
        keyLabel:EnableKeyboard(true)
        if keyLabel.SetPropagateKeyboardInput then keyLabel:SetPropagateKeyboardInput(false) end
        labelKey()
    end)
    keyLabel:SetScript("OnKeyDown",function(_,key)
        if not capturing then return end
        if key=="ESCAPE" then stop() return end
        if key=="UNKNOWN" or key:match("^[LR]SHIFT$") or key:match("^[LR]CTRL$") or key:match("^[LR]ALT$") then return end
        if key=="ENTER" or key=="PRINTSCREEN" then return end
        local combo=(IsAltKeyDown() and "ALT-" or "")..(IsControlKeyDown() and "CTRL-" or "")..(IsShiftKeyDown() and "SHIFT-" or "")..key
        stop(combo)
    end)
    keyLabel:SetScript("OnHide",function() if capturing then stop() end end)
    keyLabel:EnableKeyboard(false)
    D.button(p,369,125,78,"Clear",function() stop("") end)
    D.button(p,452,125,87,"Reset H",function() stop("H") end)
    labelKey()
    small(p,18,152,536,"Press a key to override its WoW action. Escape cancels. Clear releases the key.")
end
local function useLink(link)
    if not panel or not panel:IsShown() or not IsShiftKeyDown() or IsControlKeyDown() or IsAltKeyDown() then return end
    local focus=focused()
    if focus and focus~=panel.search and focus~=panel.url then return end
    local id=getID(link)
    if not id or id<1 or id>10000000 then return end
    -- Chat and container hooks can see the same click within one frame.
    local token=GetTime()
    if panel.linkAt==token and panel.linkID==id then return end
    panel.linkAt,panel.linkID=token,id
    panel.url:ClearFocus()
    choose(id)
end
-- Invalidate only the visible item. A full scan sends one refresh for the batch.
function P.changed(id)
    if tip and (not id or id==hovered) then tip.now=nil end
    if panel and panel:IsShown() and series and (not id or series.id==id or (series.study and P.studyComponent(id))) then
        series=P.series(series.id,P.hour())
        if panel.fc then panel.fc,panel.message,panel.first=nil,nil,nil end
        redraw()
    end
end
local sourceNames={auto="Auto",["local"]="Local AH",companion="Imported",tsm="TSM"}
local markets=P.marketChoices
local function cycle(list,current,reverse)
    local step=reverse and -1 or 1
    for i,item in ipairs(list) do
        if item[1]==current then return list[(i-1+step)%#list+1][1] end
    end
    return "auto"
end
local function updateChoice(key,value)
    local ok,message
    if key=="source" then
        ok,message=P.setSource(value)
        if ok then
            if panel then
                panel.searchToken=(panel.searchToken or 0)+1
                panel.message=nil
                panel.url:ClearFocus()
            end
            P.changed()
        end
    else
        ok,message=P.setMarket(value)
        if ok and panel and panel:IsShown() and panel.mode=="daily" then redraw() end
    end
    if message then D.say(message) end
    if P.syncChoices then P.syncChoices() end
end
-- The setup buttons and slash command share one decision. Nothing changes
-- (including in-flight local scans) until the player explicitly accepts.
local popup="DARNAST_BPT_ENABLE_TSM"
local function requestSource(value)
    if value~="tsm" or P.db.source=="tsm" then
        if StaticPopup_Hide and StaticPopupDialogs and StaticPopupDialogs[popup] then StaticPopup_Hide(popup) end
        updateChoice("source",value)
        return
    end
    if P.syncChoices then P.syncChoices() end
    if not StaticPopupDialogs or not StaticPopup_Show then
        D.say("Could not show the TSM warning. Your price source is unchanged.")
        return
    end
    StaticPopupDialogs[popup]=StaticPopupDialogs[popup] or {
        text="|cffff6565Switch to TradeSkillMaster only?|r\n\n"..
            "TSM shows minimum buyouts and auction counts. The recorder shows lowest asks and listed quantities. Older imports average the cheapest 15%% of units.\n\nLocal tracking pauses and recorder data stays out of the charts.\n\n"..
            "|cffff8686Missed hours stay blank. Demand estimates and turnover are unavailable.|r\n\n"..
            "Your history is safe. Select another setup to leave TSM mode.",
        button1="Use TSM",button2=CANCEL or "Cancel",
        OnAccept=function() updateChoice("source","tsm") end,
        timeout=0,whileDead=true,hideOnEscape=true,
    }
    if not StaticPopup_Show(popup) then D.say("Close other dialogs and try again. Your price source is unchanged.") end
end

local function makePulse(halo)
    local pulse=halo:CreateAnimationGroup()
    if not pulse then return end
    local fade=pulse:CreateAnimation("Alpha")
    fade:SetFromAlpha(1)
    fade:SetToAlpha(.15)
    fade:SetDuration(1.2)
    fade:SetOrder(1)
    fade:SetSmoothing("IN_OUT")
    pulse:SetLooping("BOUNCE")
    return pulse
end
local function recorderOptions(p)
    local card=D.panel(p,12,365,544,119)
    card:EnableMouse(true)
    local heading=gold(card,14,8,241,"Import status")
    small(card,14,25,246,"for Better Price Tracker addon by Darnast")
    local halo=D.fill(card,268,8,16,16,0,1,0,.3)
    local light=D.fill(card,272,12,8,8,0,1,0)
    local label=D.text(card,290,9,236,"")
    local usage=small(card,290,25,236,"")
    local help=D.text(card,14,44,515,"")
    local features=small(card,14,64,516,"")
    local setup=small(card,14,80,516,"")
    local download=small(card,14,96,516,"Find the recorder or manual history ZIP on the Better Price Tracker page on CurseForge.")
    download:SetTextColor(1,.82,.42)
    -- Keep the text and steady light available on clients without animation support.
    local ok,pulse=pcall(makePulse,halo)
    if not ok then pulse=nil end
    local function refresh()
        local state,title,detail=P.recorderStatus()
        heading:SetText(P.manual and "Manual ZIP status" or "Windows recorder status")
        features:SetText(P.manual and "Extract Darnast_BPTManual into AddOns beside Better Price Tracker with WoW closed."
            or "Green indicates a recent snapshot. Earlier hours may still be missing.")
        setup:SetText(P.manual and "Select a market and optional item online. Replace only the data folder."
            or "Recovery runs automatically. Use /reload after the next sync.")
        local fresh=state=="fresh"
        local red=(state=="missing" and P.db.source=="companion") or state=="invalid"
        local r,g,b=1,.75,.23
        if fresh then r,g,b=.32,.95,.55
        elseif red then r,g,b=1,.38,.36 end
        label:SetText(title)
        label:SetTextColor(r,g,b)
        light:SetColorTexture(r,g,b,1)
        halo:SetColorTexture(r,g,b,.32)
        if state=="missing" and P.db.source~="companion" then
            detail=P.db.source=="tsm" and "No recorder needed for TSM. Sync its desktop app and /reload."
                or "No import needed for local prices. Search at the Auction House to start."
        end
        help:SetText(detail)
        local source=P.db.source
        usage:SetText(source=="tsm" and "TSM only" or source=="local" and "Local AH only"
            or source=="companion" and "Imports only" or "Auto source")
        if pulse then
            if fresh and card:IsVisible() then
                if not pulse:IsPlaying() then pulse:Play() end
            else pulse:Stop() end
        end
    end
    card:SetScript("OnEnter",function(self)
        GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
        GameTooltip:SetText("Imported price history")
        local function line(t) GameTooltip:AddLine(t,.95,.90,.78,true) end
        line("Manual ZIP option: extract Darnast_BPTManual into AddOns and restart WoW. Select Manual ZIP to use it even when the recorder is enabled.")
        line("Green means the full price snapshot is from this hour or the previous two hours. WoW cannot check whether the app is running.")
        line("Amber means older or partial prices, an optional import is missing or a market change is pending. Red means the selected import is missing or invalid.")
        if P.last and P.imported and P.recorderStatus()~="invalid" then
            line("Latest full snapshot for "..P.realm.."   /   "..D.realmDate("%d %b %H:%M",P.last.stamp).." realm time")
        elseif P.note then line(P.note) end
        line("For all features, use the native Windows recorder with TSM mode off.")
        line(P.imported and not P.compact and "Hourly import prices average the cheapest 15% of listed units."
            or "The Windows recorder imports the lowest listed price per unit from auctionhouse.tk.gg for all available items.")
        line("Open /bpt and select Daily history for up to 90 completed UTC days, where available.")
        line("Advanced > Estimated sales heatmap uses separate estimates from auctionhouse.tk.gg. Strong evidence share counts units with clearer signs of a purchase. Turnover estimates hours of supply.")
        line("Install the optional Windows recorder separately from the CurseForge description. Enable Darnast_BPTData and restart WoW after the first export. Use /reload for later updates.")
        GameTooltip:Show()
    end)
    card:SetScript("OnLeave",function() GameTooltip:Hide() end)
    -- Only age the loaded price hour while the settings are actually visible.
    local elapsed=0
    card:SetScript("OnShow",refresh)
    card:SetScript("OnHide",function()
        if pulse then pulse:Stop() end
        if GameTooltip:IsOwned(card) then GameTooltip:Hide() end
    end)
    card:SetScript("OnUpdate",function(_,dt)
        elapsed=elapsed+dt
        if elapsed>=15 then elapsed=0 refresh() end
    end)
    return refresh
end

-- Keep these labels local. High Frequency Tracker may have registered
-- the shared placement helper first and still uses Shift for its own chart.
local function choiceRow(p,y,title,field,choices)
    local wide=field=="tooltipSide"
    local x,step,width=wide and 164 or 201,wide and 78 or 112,wide and 74 or 106
    gold(p,18,y+6,x-20,title)
    local buttons={}
    local function sync()
        for key,b in pairs(buttons) do b:SetEnabled(key~=P.db[field]) end
    end
    for i,choice in ipairs(choices) do
        local key=choice[1]
        buttons[key]=D.button(p,x+step*(i-1),y,width,choice[2],function()
            P.db[field]=key
            sync()
            if field=="hoverModifier" then inspect() end
        end)
    end
    sync()
end
local function options(root)
    muted(root,182,21,62,"v"..version,true)
    local p=CreateFrame("Frame",nil,root)
    local controls=CreateFrame("Frame",nil,root)
    p:SetAllPoints(root)
    controls:SetAllPoints(root)
    local sourcesTab,controlsTab
    local function page(charts)
        p:SetShown(not charts)
        controls:SetShown(charts)
        sourcesTab:SetEnabled(charts)
        controlsTab:SetEnabled(not charts)
    end
    sourcesTab=D.button(root,250,11,130,"Price sources",function() page(false) end)
    controlsTab=D.button(root,384,11,162,"Charts & controls",function() page(true) end)
    page(false)
    gold(p,18,46,536,"Choose one setup. All four use the Better Price Tracker addon.")
    local choices={
        {"local","Addon only","Build hourly prices from Auction House searches and scans.",
            "No extra software. Missed hours stay blank. No sales data."},
        {"recorder","Windows recorder","|cff77ee99Recommended|r   /   Automatic hourly and daily prices.",
            "All available items. Lowest asks and estimated sales."},
        {"tsm","TradeSkillMaster","TSM + AppHelper + desktop app. Sync, then log in or /reload.",
            "Minimum buyouts and auction counts. No sales or backfill."},
        {"manual","Manual ZIP","Snapshot and daily prices. Optional hourly data for one item.",
            "No desktop app. Replace the ZIP data to refresh. No sales."},
    }
    local buttons={}
    for i,v in ipairs(choices) do
        local key,y=v[1],69+(i-1)*47
        buttons[key]=D.button(p,18,y+1,155,v[2],function() requestSource(key) end)
        small(p,184,y,363,v[3])
        small(p,184,y+15,363,v[4])
    end
    D.fill(p,18,252,526,1,.44,.34,.21)
    local current=gold(p,18,260,528,"")
    buttons.auto=D.button(p,18,279,80,"Auto",function() requestSource("auto") end)
    small(p,109,279,437,"Auto picks the recorder export first, then a ZIP if no export is loaded.")
    small(p,109,293,437,"It can fall back to local prices. Each chart uses one price series.")
    gold(p,18,319,114,"Import market")
    local market=D.button(p,135,312,176,"",function(_,button)
        updateChoice("market",cycle(markets,P.db.market,button=="RightButton"))
    end)
    market:RegisterForClicks("LeftButtonUp","RightButtonUp")
    small(p,321,319,225,"Left/right-click, then /reload.")
    local prompt=small(p,18,343,536,"")
    local refreshRecorder=recorderOptions(p)
    local compare=CreateFrame("CheckButton",nil,p,"UICheckButtonTemplate")
    compare:SetPoint("TOPLEFT",p,"TOPLEFT",14,-488)
    compare:SetSize(30,30)
    compare:SetHitRectInsets(0,-400,0,0)
    gold(p,48,496,496,"Show Auctioneer estimate on Hourly history")
    small(p,18,518,536,"Optional comparison only. Requires Auctioneer. It adds no points to your charts.")
    compare:SetScript("OnClick",function(self)
        P.db.auctioneer=self:GetChecked() and true or false
        P.changed()
    end)
    choiceRow(controls,41,"Default hourly range","days",{{1,"1 day"},{7,"7 days"},{30,"30 days"}})
    choiceRow(controls,69,"Hover chart key","hoverModifier",{
        {"SHIFT",hoverLabels.SHIFT},{"ALT",hoverLabels.ALT},{"CTRL",hoverLabels.CTRL}})
    choiceRow(controls,97,"Hover chart position","tooltipSide",{
        {"dynamic","Dynamic"},{"left","Left"},{"right","Right"},{"top","Top"},{"bottom","Bottom"}})
    keySettings(controls)
    P.scaleOptions(controls,18,180)
    gold(controls,18,252,310,"Dedicated Study   /   Assumed odds")
    small(controls,318,253,222,"Average of 3 essences per cast",true)
    small(controls,18,269,536,"Air, Fire, Earth or Water (25% each)   /   For any type, 2, 3 or 4 units (1/3 each)")
    local dataCredit=gold(controls,18,295,200,"")
    local url=D.edit(controls,209,289,320,90)
    url:SetScript("OnMouseUp",function(t) t:SetText(importUrl()) t:HighlightText() end)
    function P.syncChoices()
        dataCredit:SetText((P.compact or not P.imported) and "Data by auctionhouse.tk.gg" or "Data by Umbral Market")
        url:SetText(importUrl())
        local source=P.db.source
        local key=source=="companion" and (P.db.importChoice or (P.manual and "manual" or "recorder")) or source
        local label=key=="auto" and "Auto" or "Imported"
        for _,v in ipairs(choices) do if v[1]==key then label=v[2] end end
        for name,b in pairs(buttons) do b:SetEnabled(name~=key or (source=="companion" and not P.db.importChoice)) end
        current:SetText("Selected   /   "..label..(source=="companion" and not P.db.importChoice and "   (automatic import choice)" or ""))
        compare:SetChecked(P.db.auctioneer==true)
        local imports=source=="auto" or source=="companion"
        market:SetEnabled(imports)
        for _,v in ipairs(markets) do if v[1]==(P.db.market or "auto") then market:SetText(imports and v[2] or "Off") end end
        prompt:SetText(source=="tsm" and "TSM only. Local tracking paused. Choose another setup to resume."
            or source=="local" and "Only your local observations are used. Import status below is for reference."
            or ("Import market   /   "..(P.realm or "none").."   /   "..(P.manual and "Darnast_BPTManual" or "Darnast_BPTData")))
        refreshRecorder()
    end
    P.syncChoices()
end
local function init()
    local firstRun=not (type(Darnast_BetterPriceTrackerDB)=="table" and Darnast_BetterPriceTrackerDB.localHistory)
    P.init()
    D.trackerPlacement.register("price",P.db,TIP_WIDTH,TIP_HEIGHT)
    if P.startTSM then P.startTSM() end
    if firstRun and not P.imported and P.db.source~="tsm" then
        D.say("Better Price Tracker   /   Search at the Auction House, then hold "..(hoverLabels[P.db.hoverModifier] or "Shift").." over an item or type /bpt for history.")
    end
    if P.startLocal then P.startLocal() end
    settings=D.options("Better Price Tracker",options)
    SLASH_DARNASTBETTERPRICE1="/bpt"
    SlashCmdList.DARNASTBETTERPRICE=function(s)
        local cmd,value=s:lower():match("^%s*(%a+)%s+([%w%-]+)%s*$")
        if cmd=="source" then requestSource(value) return end
        if cmd=="market" then updateChoice(cmd,value) return end
        if s=="market" then D.say("Use /bpt settings to choose an import market, then /reload.") return end
        if s=="source" then D.say("Choose /bpt source local, recorder, tsm, manual or auto.") return end
        if s=="status" then
            if P.localScanStatus then D.say(P.localScanStatus()) end
            D.say("Source   /   "..(P.db.source=="companion" and P.db.importChoice or sourceNames[P.db.source] or "Auto").."   /   /bpt settings")
            local _,syncLabel,syncDetail=P.recorderStatus()
            D.say("Import   /   "..syncLabel.."   /   "..syncDetail)
            if P.db.source=="tsm" then
                D.say("Better Price Tracker "..version.."   /   "..P.tsmStatus())
                if P.db.item then
                    local a=P.series(P.db.item,P.hour())
                    D.say((itemName(a.id) or ("Item "..a.id)).."   /   "..P.stats(a,7).." dated TSM prices in 168 hours.")
                    if a.preview then D.say("Undated TSM minimum   /   "..D.money(a.preview).."   /   Auctions   "..(a.previewCount or "-")) end
                    if a.note~=P.tsmStatus() then D.say(a.note) end
                end
                return
            end
            D.say("Better Price Tracker "..version.."  /  "..P.realm.."  /  Realm time  /  "..P.archived.." archived hours")
            if P.db.item then
                local series=P.series(P.db.item,P.hour())
                local n=P.stats(series,7)
                local count,sales,evidence=0,0,0
                for h=series.now-167,series.now do
                    if series.units[h] then count=count+1 end
                    if series.sold[h] then sales=sales+1 end
                    if series.sure[h] then evidence=evidence+1 end
                end
                D.say(sales.." / 168 sales readings, "..evidence.." with evidence counts. Latest sales snapshot  "..
                    (series.lastSaleHour and D.realmDate("%d %b %H:%M",series.lastSaleHour*3600) or "none"))
                D.say((itemName(P.db.item) or ("Item "..P.db.item)).."  /  "..n.." prices and "..count.." volume readings in 168 hours")
            end
            D.say("Latest full snapshot  "..(P.last and D.realmDate("%d %b %Y  %H:%M",P.last.stamp) or "none"))
            D.say("Latest imported price  "..(P.lastRecorded and D.realmDate("%d %b %Y  %H:%M",P.lastRecorded) or "none"))
            if P.note then D.say(P.note) elseif hint() then D.say(hint()) end
            coverage()
        elseif s=="settings" and settings then Settings.OpenToCategory(settings:GetID())
        elseif s=="" then toggle()
        else
            local id=getID(s)
            open(id)
            if not id then panel.search:SetText(s) search() end
        end
    end
    keyButton=CreateFrame("Button","DarnastBPTOpen",UIParent)
    keyButton:SetSize(1,1)
    keyButton:SetPoint("TOPLEFT",UIParent,"TOPLEFT",-8,8)
    keyButton:EnableMouse(false)
    keyButton:RegisterForClicks("LeftButtonUp")
    keyButton:SetScript("OnClick",function()
        if capturing or focused() then return end
        if panel and panel:IsShown() then panel:Hide()
        else open(cursorItem() or P.db.item or lastSeen) end
    end)
    applyKey()
    frame:RegisterEvent("PLAYER_REGEN_ENABLED")
    if hooksecurefunc then
        if HandleModifiedItemClick then hooksecurefunc("HandleModifiedItemClick",useLink) end
        if ChatFrameUtil and ChatFrameUtil.InsertLink then hooksecurefunc(ChatFrameUtil,"InsertLink",useLink)
        elseif ChatEdit_InsertLink then hooksecurefunc("ChatEdit_InsertLink",useLink) end
    end
    frame:RegisterEvent("GLOBAL_MOUSE_DOWN")
    C_Timer.NewTicker(.12,function()
        if panel and panel:IsShown() and series and panel.minute~=math.floor(D.now()/60) then
            panel.minute=math.floor(D.now()/60)
            if not series.study and not series.localData and panel.mode~="demand" and panel.mode~="daily" and panel.mode~="momentum" and behind() and (panel.mode~="chart" or not panel.message) then panel.note:SetText(hint()) end
            if series.now~=P.hour() then series=P.series(series.id,P.hour()) reset() end
            info(panel,series)
        end
        inspect()
    end)
    frame:RegisterEvent("AUCTION_HOUSE_SHOW")
    frame:RegisterEvent("AUCTION_HOUSE_CLOSED")
end
frame:RegisterEvent("PLAYER_LOGIN")
frame:SetScript("OnEvent",function(_,e,button)
    if e=="PLAYER_LOGIN" then init()
    elseif e=="PLAYER_REGEN_ENABLED" and deferred then applyKey()
    elseif e=="GLOBAL_MOUSE_DOWN" and panel and panel:IsShown() then
        if panel.menu:IsShown() and not panel.menu:IsMouseOver() and not panel.tabs.advanced:IsMouseOver() then
            panel.menu:Hide()
        end
        if button=="LeftButton" and IsShiftKeyDown() and not panel:IsMouseOver() then useLink(cursorItem()) end
    elseif e=="AUCTION_HOUSE_SHOW" or e=="AUCTION_HOUSE_CLOSED" then
        if e=="AUCTION_HOUSE_SHOW" then C_Timer.After(0,attach) C_Timer.After(.4,attach) end
        if panel and panel:IsShown() then
            if series and series.study then P.changed()
            elseif panel.mode=="daily" then redraw() end
        end
    end
end)
