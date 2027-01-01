local _,P=...
local D=DarnastAddons
local gold={1,.78,.34,1}
local blue={.37,.82,1,1}
local muted={.68,.64,.58,1}
local rule={.29,.24,.19,.8}
local salesHeadings={"Est. sold / h","Confidence","Turnover (h)"}
local auctionHeadings={"Auctions"}
local function unit(p)
    if p>=10000 then return ("%.2fg"):format(p/10000) end
    if p>=100 then return ("%.2fs"):format(p/100) end
    return math.floor(p+.5).."c"
end
local function row(t,x,y,w,txt,alignment)
    local s=D.text(t,x,y,w,txt,"GameFontHighlightSmall",alignment)
    s:SetTextColor(unpack(muted))
    return s
end
-- The two timelines share a price scale and stroke pool only.
function P.pricePlot(parent,x,y,w,h,mini)
    local c=CreateFrame("Frame",nil,parent)
    c:SetPoint("TOPLEFT",parent,"TOPLEFT",x,-y)
    c:SetSize(w,h)
    c.w,c.h,c.mini,c.pool=w,h,mini,{}
    local bg=c:CreateTexture(nil,"BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(.065,.066,.078,.96)
    c.labels={}
    c.priceTitle=row(c,-90,-21,82,"Price / unit","RIGHT")
    c.priceTitle:SetTextColor(unpack(gold))

    for i=0,4 do
        c.labels[i]=row(c,-72,h*(1-i/4)-6,64,"","RIGHT")
        if not mini or i%2==0 then
            local grid=c:CreateTexture(nil,"BORDER")
            grid:SetPoint("BOTTOMLEFT",0,h*i/4)
            grid:SetSize(w,1)
            grid:SetColorTexture(unpack(rule))
        end
    end
    c.empty=D.text(c,0,h/2-7,w,"","GameFontDisableSmall","CENTER")
    c.syncHint=D.text(c,0,h/2+11,w,"","GameFontHighlightSmall","CENTER")
    c.syncHint:SetTextColor(unpack(gold))
    c.cursor=D.fill(c,0,0,1,h,1,1,1,.48)
    c.cursor:Hide()
    return c
end
function P.chart(parent,x,y,w,h,mini)
    local c=P.pricePlot(parent,x,y,w,h,mini)
    c.qtyLabels,c.bars,c.dividers={},{},{}
    c.volumeTitle=row(c,w-84,-21,138,"Volume (listed units)","RIGHT")
    c.volumeTitle:SetTextColor(.92,.71,.49)
    for i=0,4 do
        c.qtyLabels[i]=row(c,w+6,h*(1-i/4)-6,54,"","LEFT")
        c.qtyLabels[i]:SetTextColor(.88,.65,.44)
    end
    c.hours,c.dates={},{}
    local steps=mini and 5 or 8
    for i=0,steps do
        local dx=w*i/steps
        c.hours[i]=row(c,dx-31,h+6,62,"","CENTER")
        c.dates[i]=row(c,dx-39,h+21,78,"","CENTER")
    end
    -- One reusable label per bucket in the day view. The date sits under
    -- the group, so it doesn't compete with the hour for horizontal space.
    c.dayAxis=CreateFrame("Frame",nil,c)
    c.dayAxis:SetAllPoints()
    c.tick,c.clock,c.dayName={},{},{}
    local step=w/23
    for i=0,23 do
        c.clock[i]=row(c.dayAxis,i*step-step/2,h+7,step,"","CENTER")
        c.tick[i]=D.fill(c.dayAxis,i*step-.5,h,1,4,.62,.53,.35)
    end
    for i=1,3 do c.dayName[i]=row(c.dayAxis,0,h+23,92,"","CENTER") end
    
    -- The Shift chart needs only the graph and its axes. The H window
    -- reuses these cells when switching between day and longer ranges.
    if not mini then c.columns,c.headings={},{} end
    for r,name in ipairs(mini and {} or salesHeadings) do
        local y=h+45+(r-1)*16
        local heading=row(c,-103,y,78,name,"RIGHT")
        c.headings[r]=heading
        heading:SetTextColor(.93,.80,.55)
        if r==1 then
            local sep=c:CreateTexture(nil,"BORDER")
            sep:SetPoint("TOPLEFT",c,"TOPLEFT",-96,-y+4)
            sep:SetSize(w+118,1)
            sep:SetColorTexture(unpack(rule))
        end
        for i=0,23 do
            local col=c.columns[i] or {}
            c.columns[i]=col
            col[r]=row(c,0,y,40,"","CENTER")
            if r==1 then col[r]:SetTextColor(.89,.83,.75)
            elseif r==2 then col[r]:SetTextColor(.65,.85,.95)
            else col[r]:SetTextColor(.98,.76,.44) end
        end
    end
    if not mini then
        c:EnableMouse(true)
        c:SetScript("OnLeave",function()
            c.cursor:Hide()
            c.readout:SetText(c.default)
            c.hover=nil
        end)
        c:SetScript("OnUpdate",function()
            if not c.first or not c:IsMouseOver() then return end
            local dx=GetCursorPosition()/c:GetEffectiveScale()-c:GetLeft()
            local k=c.first+math.floor(dx/w*(c.stop-c.first)+.5)
            k=math.max(c.first,math.min(k,c.stop))
            if k==c.hover then return end
            c.hover=k
            c.cursor:ClearAllPoints()
            c.cursor:SetPoint("BOTTOMLEFT",w*(k-c.first)/(c.stop-c.first),0)
            c.cursor:Show()
            local future=k>c.data.now
            local p
            if future then p=c.fc and c.fc[k] else p=c.data.values[k] end
            local tag=future and ("|cff63d5ffForecast  +"..(k-c.data.now).."h|r") or "|cffffcf65Price|r"
            local when=c.data.stamp[k] or k*3600
            local gap=future and "No forecast" or not c.data.localData and P.rows[k] and P.rows[k].full and "No item price" or "No saved hourly price"
            local values=""
            if not future then
                if c.data.study then
                    tag="|cffffcf65Estimated value / cast|r"
                    gap="Missing one or more essence prices"
                    values="    Before AH fees"
                elseif c.data.tsm then
                    values="    TSM auctions "..(c.data.units[k] or "-")
                else
                    local sold,share,q,turn=P.metrics(c.data,k)
                    values="    Est. sold / h "..(sold or "-").."    Conf. "..P.confidence(share)
                        .."    Listed "..(q or "-").."    Turnover "..(turn and ("%.2fh"):format(turn) or "-")
                end
            end
            c.readout:SetText(D.realmDate("%a %d %b  %H:%M",when).."    "..tag.."  "..(p and D.money(p) or gap)..values)
        end)
    end
    return c
end
local function centre(font,parent,x,y,width,txt)
    font:ClearAllPoints()
    font:SetPoint("TOP",parent,"TOPLEFT",x,-y)
    font:SetWidth(width)
    font:SetText(txt)
    if font.GetUnboundedStringWidth and font.GetFont and font.SetFont then
        local face,size,flags=font:GetFont()
        if face and size then
            size=font.baseSize or size
            font.baseSize=size
            font:SetFont(face,size,flags)
            local actual=font:GetUnboundedStringWidth()
            if actual and actual>width-1 then font:SetFont(face,size*(width-1)/actual,flags) end
        end
    end
end
local function axis(c,first,stop)
    local daily=stop-first==23
    local steps=daily and 23 or #c.hours
    local span=stop-first
    -- AuctionDB counts auctions. It cannot fill the recorder's three sales rows.
    local headings=c.data.study and {} or c.data.tsm and auctionHeadings or salesHeadings
    if c.headings then
        for i,label in ipairs(c.headings) do
            label:SetText(headings[i] or "")
            label:SetShown(i<=#headings)
        end
    end
    -- Snap once to an actual hour, so labels and data always share the
    -- same centre even when a long history does not divide evenly.
    for i=0,23 do
        local col=c.columns and c.columns[i]
        if i<=steps then
            local k=first+math.floor(span*i/steps+.5)
            local x=(k-first)*c.w/span
            if col then
                col.hour=k
                local values
                if c.data.study then
                    values={}
                elseif c.data.tsm then
                    values={P.countText(c.data.units[k])}
                else
                    local sold,share,_,turn=P.metrics(c.data,k)
                    values={P.countText(sold),P.confidence(share),P.hoursText(turn)}
                end
                for r=1,#values do
                    centre(col[r],c,x,c.h+45+(r-1)*16,daily and c.w/23-1 or 46,values[r])
                    col[r]:Show()
                end
                for r=#values+1,#salesHeadings do col[r]:Hide() end
            end
            if not daily then
                centre(c.hours[i],c,x,c.h+6,62,D.realmDate("%H:%M",k*3600))
                centre(c.dates[i],c,x,c.h+21,70,D.realmDate(c.mini and "%d %b" or "%a %d",k*3600))
            end
        elseif col then
            col.hour=nil
            for r=1,3 do col[r]:Hide() end
        end
    end
    for i=0,#c.hours do
        c.hours[i]:SetShown(not daily)
        c.dates[i]:SetShown(not daily)
    end
    if not daily then c.dayAxis:Hide() return end
    c.dayAxis:Show()
    for _,label in ipairs(c.dayName) do label:Hide() end
    local step,start,group=c.w/23,0,1
    local function caption(last)
        local label=c.dayName[group]
        local mid=math.max(35,math.min(c.w-35,(start+last)*step/2))
        label:ClearAllPoints()
        label:SetPoint("TOP",c.dayAxis,"TOPLEFT",mid,-c.h-23)
        label:SetText(D.realmDate("%a %d %b",(first+start)*3600))
        label:Show()
    end
    local prev
    for i=0,23 do
        local t=(first+i)*3600
        local hour,day=D.realmDate("%H",t),D.realmDate("%d",t)
        local boundary=prev and prev~=day
        if boundary then
            caption(i-1)
            group,start=group+1,i
        end
        prev=day
        centre(c.clock[i],c.dayAxis,i*c.w/23,c.h+7,step,hour)
        if hour=="00" then c.clock[i]:SetTextColor(1,.79,.35)
        elseif tonumber(hour)%3==0 then c.clock[i]:SetTextColor(.99,.93,.8)
        else c.clock[i]:SetTextColor(.77,.75,.71) end
    end
    caption(23)
end
local function stroke(c,x1,y1,x2,y2,color,size)
    local i=c.used+1
    c.used=i
    local line=c.pool[i]
    if not line then
        line=c:CreateLine(nil,"ARTWORK")
        c.pool[i]=line
    end
    line:SetColorTexture(unpack(color))
    line:SetThickness(size or 1.6)
    line:SetStartPoint("BOTTOMLEFT",c,x1,y1)
    line:SetEndPoint("BOTTOMLEFT",c,x2,y2)
    line:Show()
end
local function dash(c,x1,y1,x2,y2)
    -- Split by horizontal distance, keeping the pattern continuous across
    -- adjacent hours even when one hour is only two pixels wide.
    local start=math.floor(x1/9)*9
    local slope=(y2-y1)/(x2-x1)
    for x=start,x2,9 do
        local u,v=math.max(x,x1),math.min(x+5.5,x2)
        if v>u then stroke(c,u,y1+(u-x1)*slope,v,y1+(v-x1)*slope,blue,2) end
    end
end
-- Each bar uses the same hour as the price, axis and table, even at month scale.
local function volume(c,a,first,stop)
    c.volumeTitle:SetText(a.study and "" or a.tsm and "TSM auctions" or "Volume (listed units)")
    local peak,n=0,0
    for k=first,math.min(stop,a.now) do
        local q=P.listedUnits(a,k)
        if q then peak=math.max(peak,q) n=n+1 end
    end
    local step=1
    while peak>40*step do step=step*10 end
    local top=4*step*math.max(1,math.ceil(peak/(4*step)))
    for i=0,4 do
        local val=top*i/4
        local label=val>=1000000 and ("%gM"):format(val/1000000) or val>=10000 and ("%gk"):format(val/1000) or tostring(val)
        c.qtyLabels[i]:SetText(n>0 and (not c.mini or i%2==0) and label or "")
    end
    local dx=c.w/(stop-first)
    local used=0
    for k=first,math.min(stop,a.now) do
        local q=P.listedUnits(a,k)
        if q then
            used=used+1
            local bar=c.bars[used]
            if not bar then
                bar=c:CreateTexture(nil,"BACKGROUND",nil,2)
                if bar.SetSnapToPixelGrid then bar:SetSnapToPixelGrid(false) end
                if bar.SetTexelSnappingBias then bar:SetTexelSnappingBias(0) end
                c.bars[used]=bar
            end
            bar:ClearAllPoints()
            bar:SetPoint("BOTTOM",c,"BOTTOMLEFT",(k-first)*dx,0)
            -- A short grey tick means a measured zero. A blank column is unavailable.
            local width=(k==first or k==stop) and math.min(dx,12) or dx
            if q==0 then
                bar:SetColorTexture(.68,.66,.63,.82)
                bar:SetSize(math.max(.5,width*.32),1.5)
            else
                bar:SetColorTexture(.60,.37,.20,.54)
                bar:SetSize(math.max(.5,width*.78),math.max(2,c.h*q/top))
            end
            bar:Show()
        end
    end
    for i=used+1,#c.bars do c.bars[i]:Hide() end
    c.volumeCount=n
end
-- Use realm dates for the boundaries, including daylight saving changes.
local function midnights(c,first,stop)
    local used=0
    local prev=D.realmDate("%d",first*3600)
    local i=first+1
    while i<=stop do
        local day=D.realmDate("%d",i*3600)
        if day~=prev then
            used=used+1
            local col=c.dividers[used]
            if not col then
                col=CreateFrame("Frame",nil,c)
                col:SetSize(1,c.h)
                for y=1,c.h-2,7 do
                    D.fill(col,0,y,1.2,2.5,.97,.85,.66,.52)
                end
                c.dividers[used]=col
            end
            col:ClearAllPoints()
            col:SetPoint("TOPLEFT",c,"TOPLEFT",(i-first)*c.w/(stop-first),0)
            col:Show()
        end
        prev=day
        -- Skip uneventful daytime hours. Check either side of midnight
        -- separately in case the realm clock shifts during the day.
        i=i+math.max(1,22-tonumber(D.realmDate("%H",i*3600)))
    end
    for i=used+1,#c.dividers do c.dividers[i]:Hide() end
end
function P.drawPrices(c,a,first,stop,fc)
    local w,h=c.w,c.h
    c.priceTitle:SetText(a.study and "Value / cast" or "Price / unit")
    c.data,c.first,c.stop,c.fc,c.hover,c.used=a,first,stop,fc,nil,0
    c.cursor:Hide()
    local lo,hi
    local function value(i)
        if i>a.now then return fc and fc[i] end
        return a.values[i]
    end
    for i=first,stop do
        local p=value(i)
        if p then lo,hi=math.min(lo or p,p),math.max(hi or p,p) end
    end
    local pad=lo and math.max((hi-lo)*.11,hi*.003,1) or 0
    if lo then lo,hi=math.max(0,lo-pad),hi+pad end
    for i=0,4 do
        c.labels[i]:SetText(lo and (not c.mini or i%2==0) and unit(lo+(hi-lo)*i/4) or "")
    end
    local dx=w/(stop-first)
    if fc and first<=a.now and a.now<=stop then
        local x=(a.now-first)*dx
        stroke(c,x,0,x,h,muted,1)
    end
    local px,py
    for i=first,stop do
        local p=value(i)
        if p then
            local x,y=(i-first)*dx,h*(p-lo)/(hi-lo)
            if px then
                if i>a.now then dash(c,px,py,x,y)
                else stroke(c,px,py,x,y,gold) end
            end
            if (not px and not value(i+1)) or first==stop or dx>=8 or i==a.latest or (not px and i==stop) then
                local r=dx>=8 and 2 or 1.35
                stroke(c,x-r,y,x+r,y,i>a.now and blue or gold,2*r)
            end
            px,py=x,y
        else px,py=nil,nil end
    end
    for i=c.used+1,#c.pool do c.pool[i]:Hide() end
    return lo~=nil
end
function P.draw(c,a,first,stop,fc)
    local hasPrice=P.drawPrices(c,a,first,stop,fc)
    axis(c,first,stop)
    volume(c,a,first,stop)
    midnights(c,first,stop)
    local empty=not hasPrice and c.volumeCount==0
    c.empty:SetText(not empty and "" or
        a.study and "No complete set of essence prices in this window" or
        a.tsm and "No TSM observations in this window" or "No price or listed volume in this window")
    -- A gap in the selected window or a future forecast is not a first sync.
    c.syncHint:SetText(empty and not a.tsm and not a.latest and first<=a.now and P.historyHint() or "")
end
