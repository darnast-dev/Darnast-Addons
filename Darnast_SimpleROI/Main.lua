-- Simple ROI reads the finished price block. No price lookups or fee adjustments.
local units
local function clean(s)
    return (s:gsub("|c%x%x%x%x%x%x%x%x",""):gsub("|cn[^:|]+:",""):gsub("|r",""))
end

-- Learn the client's gold, silver and copper tags, including atlas variants.
-- GetMoneyString uses the same formatting flags as Auctionator's recipe pane.
local icon="|[TA][^|]+|[ta]"
local function coinUnits()
    if units then return units end
    local tags={}
    for _,value in ipairs({10000,100,1}) do
        local tag=GetMoneyString(value,true):match(icon)
        if not tag or tags[tag] then return end
        tags[tag]=value
    end
    units=tags
    return tags
end

local function copper(s)
    local tags=coinUnits()
    if not tags then return end
    -- Remove number grouping before reading amount + coin pairs. Do not
    -- treat texture sizes, colours or warning text as monetary amounts.
    s=s:gsub("\194\160"," "):gsub("\226\128\175"," ")
    local sign=s:match("^%s*%-") and -1 or 1
    s=s:gsub("^%s*[%+%-]?%s*","")
    if s:match("^0%s*$") then return 0 end
    local sum,previous=0,10001
    while s~="" do
        local _,last,n,tag=s:find("^(%d[%d%s%.,']*)("..icon..")%s*")
        local value=tags[tag]
        if not value or value>=previous then return end
        n=tonumber((n:gsub("%D","")))
        if not n or (value<10000 and n>=100) then return end
        sum=sum+n*value
        previous=value
        s=s:sub(last+1)
    end
    if previous<10001 then return sign*sum end
end

local function field(line,label)
    if label and label~="" and line:sub(1,#label)==label then
        return line:sub(#label+1)
    end
end

local function withoutWarning(s,warning)
    if warning and warning~="" and s:sub(-#warning)==warning then
        return s:sub(1,-#warning-1),true
    end
    return s,false
end

local function calculate(text)
    if not text or text=="" then return end
    local cost,profit,missing
    for line in clean(text):gmatch("[^\r\n]+") do
        local c=field(line,AUCTIONATOR_L_TO_CRAFT_COLON)
        local p=field(line,AUCTIONATOR_L_PROFIT_COLON)
        if c then cost=copper(c) end
        if p then
            p,missing=withoutWarning(p,AUCTIONATOR_L_PROFIT_WARNING_MISSING)
            p=withoutWarning(p,AUCTIONATOR_L_PROFIT_WARNING_AGE)
            p=withoutWarning(p,AUCTIONATOR_L_PROFIT_WARNING_NOT_EXACT_ITEM)
            profit=copper(p)
        end
    end
    if not cost or not profit then return end
    if cost<=0 or missing then return "ROI: |cffaaaaaaN/A|r" end

    -- Round the magnitude once to hundredths of a percentage point.
    local points=math.floor((math.abs(profit)*10000+cost/2)/cost)
    local colour=profit>0 and "ff70e685" or profit<0 and "ffff6060" or "ffffffff"
    local sign=profit<0 and points>0 and "-" or ""
    return string.format("ROI: |c%s%s%.0f.%02d%%|r",colour,sign,math.floor(points/100),points%100)
end

local events=CreateFrame("Frame")
local function attach()
    local frame=AuctionatorCraftingInfoProfessionsFrame
    if not frame or not frame.Total or type(frame.UpdateTotal)~="function" then return end
    events:UnregisterEvent("TRADE_SKILL_SHOW")
    local row=frame:CreateFontString(nil,"OVERLAY","GameFontNormal")
    row:SetPoint("TOPLEFT",frame.Total,"BOTTOMLEFT",0,-2)
    row:SetJustifyH("LEFT")
    local function refresh()
        local text=calculate(frame.Total:GetText())
        row:SetText(text or "")
        row:SetShown(text~=nil)
    end
    hooksecurefunc(frame,"UpdateTotal",refresh)
    refresh()
end

-- Auctionator creates the professions frame on the first trade-skill show.
-- Wait for its handler regardless of which event listener runs first.
local pending=false
events:SetScript("OnEvent",function()
    if pending then return end
    pending=true
    C_Timer.After(0,function()
        pending=false
        attach()
    end)
end)
events:RegisterEvent("TRADE_SKILL_SHOW")
attach()
