-- Slow stochastic applied to hourly unit prices from one selected source.
-- Each hour has one quote, so the range uses those quotes, not intrahour highs/lows.
local _,P=...
local D=DarnastAddons
local gold,blue={1,.78,.34,1},{.37,.82,1,1}
local function average(t,h)
    if t[h] and t[h-1] and t[h-2] then return (t[h]+t[h-1]+t[h-2])/3 end
end
local function calculate(c,a)
    local raw,k,d={},{},{}
    local values=a.model or a.values
    local run,longest,latest=0,0
    -- Warm up before the visible range. A gap restarts both averages.
    for hour=c.first-17,a.now do
        local price=values[hour]
        run=price and price>0 and run+1 or 0
        if run>=14 then
            local low,high=price,price
            for i=hour-13,hour-1 do
                low=math.min(low,values[i])
                high=math.max(high,values[i])
            end
            -- A constant range has no relative position.
            if high>low then raw[hour]=100*(price-low)/(high-low) end
            k[hour]=average(raw,hour)
            d[hour]=average(k,hour)
        end
        if hour>=c.first then
            longest=math.max(longest,run)
            if k[hour] then latest=hour end
        end
    end
    c.k,c.d,c.latest,c.longest=k,d,latest,longest
end

local function stroke(c,x1,y1,x2,y2,colour,size)
    c.used=c.used+1
    local line=c.pool[c.used]
    if not line then
        line=c:CreateLine(nil,"ARTWORK")
        c.pool[c.used]=line
    end
    line:SetColorTexture(unpack(colour))
    line:SetThickness(size)
    line:SetStartPoint("BOTTOMLEFT",c,x1,y1)
    line:SetEndPoint("BOTTOMLEFT",c,x2,y2)
    line:Show()
end
local function trace(c,values,colour,size)
    local px,py
    for hour=c.first,c.stop do
        local v=values[hour]
        if v then
            local x,y=(hour-c.first)*c.dx,c.h*v/100
            if px then stroke(c,px,py,x,y,colour,size) end
            if not px and (hour==c.stop or not values[hour+1]) then
                stroke(c,x-size,y,x+size,y,colour,size*1.5)
            end
            px,py=x,y
        else px,py=nil,nil end
    end
end
local function describe(c,hour)
    local a=c.data
    local when=D.realmDate("%a %d %b  %H:%M",hour*3600).." realm time"
    if not a.values[hour] then return when.."     /     No hourly price" end
    local quote=when.."     /     "..D.money(a.values[hour])
    if a.isolated and a.isolated[hour] then quote=quote.." (isolated ask)" end
    if not c.k[hour] then return quote.."     /     Missing hours or a flat price range" end
    local k=("|cffffcf65%%K  %.1f|r"):format(c.k[hour])
    local d=c.d[hour] and ("|cff63d5ff%%D  %.1f|r"):format(c.d[hour]) or "%D pending"
    return quote.."     /     "..k.."     /     "..d
end
local function inspect(c)
    if not c.data or not c:IsMouseOver() then return end
    local dx=GetCursorPosition()/c:GetEffectiveScale()-c:GetLeft()
    local hour=math.max(c.first,math.min(c.stop,c.first+math.floor(dx/c.dx+.5)))
    if hour==c.hover then return end
    c.hover=hour
    c.cursor:ClearAllPoints()
    c.cursor:SetPoint("BOTTOMLEFT",c,"BOTTOMLEFT",(hour-c.first)*c.dx,0)
    c.cursor:Show()
    c.readout:SetText(describe(c,hour))
end
local function leave(c)
    c.hover=nil
    c.cursor:Hide()
    c.readout:SetText(c.default or "")
end

function P.makeMomentum(window,drop)
    local f=CreateFrame("Frame",nil,window)
    window.momentum=f
    f:SetSize(890,415)
    f:SetPoint("TOPLEFT",window,"TOPLEFT",0,-142)
    local label=CreateFrame("Frame",nil,f)
    label:SetPoint("TOPLEFT",f,"TOPLEFT",25,-10)
    label:SetSize(226,26)
    D.text(label,0,4,226,"Momentum   [?]","GameFontNormal")
    label:EnableMouse(true)
    label:SetScript("OnEnter",function(self)
        GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
        GameTooltip:SetText("Slow Stochastic (14, 3, 3)")
        GameTooltip:AddLine("Each hourly price gets a score from 0 at the 14-hour low to 100 at the high.",1,.94,.82,true)
        GameTooltip:AddLine("Yellow (%K) averages three scores. Blue (%D) averages three yellow readings.",1,.94,.82,true)
        GameTooltip:AddLine("Missing hours or a flat range interrupt the lines. Prices can stay high or low for hours.",1,.94,.82,true)
        GameTooltip:Show()
    end)
    local function hide(self)
        if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end
    label:SetScript("OnLeave",hide)
    label:SetScript("OnHide",hide)
    D.text(f,25,40,840,"Each point shows how close prices were to the low or high of the previous 14 hours, including that hour.")
    D.text(f,280,15,400,"|cffffcf65Faster line  (%K)|r         |cff63d5ffSlower line  (%D)|r","GameFontHighlightSmall","CENTER")
    f.days,f.buttons=7,{}
    for i,v in ipairs({1,7}) do
        local days=v
        f.buttons[days]=D.button(f,696+(i-1)*86,8,80,days==1 and "24 hours" or "7 days",function()
            f.days=days
            P.drawMomentum(window,f.plot.data)
        end)
    end
    local c=CreateFrame("Frame",nil,f)
    f.plot=c
    c.w,c.h,c.pool,c.ticks=740,194,{},{}
    c:SetPoint("TOPLEFT",f,"TOPLEFT",84,-76)
    c:SetSize(c.w,c.h)
    local bg=c:CreateTexture(nil,"BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(.065,.066,.078,.96)
    for _,v in ipairs({0,20,50,80,100}) do
        local y=c.h*(1-v/100)
        D.text(c,-60,y-6,51,tostring(v),"GameFontHighlightSmall","RIGHT")
        local grid=c:CreateTexture(nil,"BORDER")
        grid:SetPoint("TOPLEFT",c,"TOPLEFT",0,-y)
        grid:SetSize(c.w,1)
        grid:SetColorTexture(.51,.46,.38,(v==20 or v==80) and .80 or .37)
    end
    for i=0,7 do
        c.ticks[i]=D.text(c,0,0,106,"","GameFontHighlightSmall","CENTER")
    end
    c.empty=D.text(c,0,c.h/2-22,c.w,"","GameFontNormal","CENTER")
    c.hint=D.text(c,0,c.h/2+10,c.w,"","GameFontHighlightSmall","CENTER")
    c.cursor=D.fill(c,0,0,1,c.h,1,1,1,.50)
    c.cursor:Hide()
    c.readout=D.text(f,24,313,842,"","GameFontHighlight","CENTER")
    D.fill(f,24,340,842,1,.44,.34,.21)
    D.text(f,24,353,842,"Below 20 means prices were near their recent low. Above 80 means they were near their high.","GameFontHighlight","CENTER")
    D.text(f,24,375,842,"The |cffffcf65yellow line|r responds faster to price changes. The |cff63d5ffblue line|r smooths out short swings.","GameFontHighlightSmall","CENTER")
    D.text(f,24,396,842,"Prices can stay near either end for hours. This chart cannot predict when a price will turn.","GameFontHighlightSmall","CENTER")
    c:EnableMouse(true)
    c:SetScript("OnReceiveDrag",drop)
    c:SetScript("OnUpdate",inspect)
    c:SetScript("OnLeave",leave)
    return f
end

function P.drawMomentum(window,a)
    local f=window.momentum
    local c=f.plot
    for days,button in pairs(f.buttons) do button:SetEnabled(days~=f.days) end
    c.data,c.first,c.stop,c.used=a,a.now-f.days*24+1,a.now,0
    c.dx=c.w/(c.stop-c.first)
    calculate(c,a)
    -- A wider signal line remains visible when the two series coincide.
    trace(c,c.d,blue,3.5)
    trace(c,c.k,gold,1.7)
    for i=c.used+1,#c.pool do c.pool[i]:Hide() end
    for i=0,7 do
        local offset=math.floor(i*(c.stop-c.first)/7+.5)
        local label=c.ticks[i]
        label:ClearAllPoints()
        label:SetPoint("TOP",c,"BOTTOMLEFT",offset*c.dx,-9)
        label:SetText(D.realmDate(f.days==1 and "%H:%M" or "%a %d  %H:%M",(c.first+offset)*3600))
    end
    if c.latest then
        c.empty:SetText("")
        c.hint:SetText("")
        local lag=a.now-c.latest
        local status="Latest reading"
        if lag>2 or (a.latest and c.latest<a.latest) then
            status="|cffffaa55Older reading  /  "..lag.."h ago|r"
        end
        c.default=status.."     /     "..describe(c,c.latest)
    else
        c.empty:SetText("Waiting for consecutive hourly prices")
        c.hint:SetText(c.longest<16 and ("Longest run %d of 16 hours for %%K. Both lines need 18 hours."):format(c.longest)
            or "The price range was flat during the lookback. A reading needs a price change.")
        c.default="Only dated hourly prices count. Daily averages and forecasts stay out of this chart."
    end
    f.note="Hover for hourly readings in realm time. Missing hours and flat 14-hour ranges leave gaps."
    if c.latest and a.latest and c.latest<a.latest then
        f.note="|cffffaa55Newer prices available.|r The yellow line needs 16 consecutive prices and the blue line needs 18. Flat ranges leave gaps."
    end
    window.note:SetText(f.note)
    leave(c)
    f:Show()
end
