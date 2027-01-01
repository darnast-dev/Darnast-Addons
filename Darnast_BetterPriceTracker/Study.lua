-- SPDX-License-Identifier: GPL-3.0-only
-- A view of existing quotes. Never pass this key to an item API or save it as an item.
local _,P=...
local D=DarnastAddons
local floor=math.floor
P.studyID="study"
P.studyName="Dedicated Study"
local spellID=1225469
-- Assume a uniform essence type and an independent uniform stack size.
-- These are modelling assumptions. The underlying odds are unknown.
local rewards={
    {id=7082,name="Air"},
    {id=7078,name="Fire"},
    {id=7076,name="Earth"},
    {id=7080,name="Water"},
}
local meanUnits=(2+3+4)/3
local index={}
for _,r in ipairs(rewards) do index[r.id]=true end
function P.studyComponent(id) return index[id] end
function P.studyTexture()
    return (C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(spellID))
        or (GetSpellTexture and GetSpellTexture(spellID)) or 133740
end
-- Never fill a missing price with zero, or reweight toward available items.
-- Demand averages market sales rates. Stack size affects only the cast value.
local function aggregate(parts,k,sales)
    local sum,stamp=0,nil
    for i=1,#rewards do
        local x=parts[i]
        if sales then
            local rate=x.sold[k]
            if not rate then return end
            sum=sum+rate
        else
            local price=x.values[k]
            if not price or price<=0 then return end
            sum=sum+price
            if x.stamp then
                local t=x.stamp[k] or k*3600
                stamp=math.min(stamp or t,t)
            end
        end
    end
    if sales then return sum/#rewards end
    return floor(meanUnits*sum/#rewards+.5),stamp
end
-- Stock is a separate observation from price or estimated sales. Keep the
-- actual mean (including known zeros), without multiplying by stack size.
local function averageStock(parts,h)
    local sum=0
    for i=1,#rewards do
        local q=P.listedUnits(parts[i],h)
        if not q then return end
        sum=sum+q
    end
    return sum/#rewards
end
function P.studySeries(now)
    -- Choose one source for the entire basket. Auto must not fall back to
    -- local for just one stale ingredient in an otherwise imported series.
    local source=P.db.source
    if source=="auto" then
        local other=D.open and D.side and UnitFactionGroup and D.side~=UnitFactionGroup("player")
        source=P.imported and not other and "companion" or "local"
    end
    local a={id=P.studyID,study=true,now=now,values={},stamp={},units={},listed={},sold={},sure={},parts={},
        localData=source~="companion",tsm=source=="tsm",sourceLabel=source=="tsm" and "TSM minimum"
            or source=="local" and "Local AH minimum" or P.compact and "auctionhouse.tk.gg  /  Lowest ask" or "Umbral Market  /  Cheapest 15%"}
    for i,r in ipairs(rewards) do
        a.parts[i]=P.series(r.id,now,source)
        if a.parts[i].model then a.model={} end
    end
    for h=now-719,now do
        local p,t=aggregate(a.parts,h)
        if p then a.values[h],a.stamp[h],a.latest=p,t,h end
        if p and a.model then
            local sum=0
            for _,part in ipairs(a.parts) do
                local v=(part.model or part.values)[h]
                if not v then sum=nil break end
                sum=sum+v
            end
            if sum then a.model[h]=floor(meanUnits*sum/#rewards+.5) end
        end
        a.units[h]=averageStock(a.parts,h)
        if not a.localData then
            local sold=aggregate(a.parts,h,true)
            if sold then a.sold[h],a.lastSaleHour=sold,h end
        end
    end
    return a
end
function P.studyDaily(feed,first,decode)
    local a={study=true,parts={},values={},n=0}
    for i,r in ipairs(rewards) do
        local row=feed.items[r.id]
        if not row then return nil,"Missing daily prices for Essence of "..r.name..". Check your daily data source and /reload." end
        a.parts[i]=decode(row,feed.last,first)
        if not a.parts[i] then return nil,"Invalid daily prices for Essence of "..r.name..". Check the daily import." end
    end
    local sum=0
    for day=first,feed.last do
        local p=aggregate(a.parts,day)
        if p then
            a.values[day]=p
            a.n=a.n+1
            a.earliest,a.latest=a.earliest or day,day
            a.low,a.high=math.min(a.low or p,p),math.max(a.high or p,p)
            sum=sum+p
        end
    end
    if a.n>0 then a.mean=floor(sum/a.n+.5) end
    return a
end
function P.studyHint(a)
    if not a.latest then
        if a.tsm then return "Waiting for all four essences in a dated TSM snapshot. Sync the app and /reload." end
        if a.localData then return "Search for all four essences in the same hour or run an AH scan. Missing quotes stay blank." end
        if P.manual then return "The manual import needs prices for all four essences in the same hour. Check Daily history for completed days." end
        return P.note or "Waiting for all four essence prices in the same hour. Check the recorder and /reload."
    end
    if a.now-a.latest>2 then return "Older estimate. The latest complete hour needs all four prices. Check the source and refresh." end
    return "Estimated value at 300 in all five professions. Hover over Dedicated Study to see the assumptions."
end
local function explain(button)
    local t=GameTooltip
    if not t then return end
    t:SetOwner(button,"ANCHOR_LEFT")
    t:SetText("Dedicated Study",1,.82,.32)
    t:AddLine("One cast every 23 hours. Requires both primary and all",1,1,1)
    t:AddLine("three secondary professions at 300 for essence rewards.",1,1,1)
    t:AddLine(" ")
    t:AddLine("Assumed odds",1,.82,.32)
    t:AddDoubleLine("Air, Fire, Earth or Water","25% each",1,1,1,.9,.86,.74)
    t:AddDoubleLine("2, 3 or 4 units of that essence","1/3 each",1,1,1,.9,.86,.74)
    t:AddLine("We assume size is independent of type.",.85,.85,.85)
    t:AddLine("Actual odds and the full reward pool are unknown.",1,.72,.4)
    t:AddLine(" ")
    t:AddLine("Each estimate is 3 times the average unit price",1,1,1)
    t:AddLine("of the four essences, before auction fees.",1,1,1)
    t:AddLine("Min and max show how that estimate changed over time.",.85,.85,.85)
    t:AddLine("Bars average listed units across all four essences.",.85,.85,.85)
    t:AddLine("TSM counts auctions. Incomplete hours have no bar.",.85,.85,.85)
    local a=button.view
    if a and a.latest and a.parts then
        t:AddLine(" ")
        t:AddDoubleLine("Latest estimate per cast",D.money(a.values[a.latest]),1,.82,.32)
    end
    t:Show()
end
function P.makeStudy(f,choose)
    f.study=D.button(f,356,16,151,P.studyName,function(button)
        choose(P.studyID)
        if GameTooltip and GameTooltip:IsOwned(button) then explain(button) end
    end)
    f.study:SetScript("OnEnter",explain)
    f.study:SetScript("OnLeave",function() if GameTooltip then GameTooltip:Hide() end end)
    f.studyCredit=D.text(f,18,598,854,"","GameFontHighlightSmall","CENTER")
    -- Each card uses the latest complete price hour, including its stock.
    local strip=CreateFrame("Frame",nil,f.chartView)
    strip:SetPoint("TOPLEFT",f.chartView,"TOPLEFT",26,-422)
    strip:SetSize(838,50)
    strip.prices,strip.stock={},{}
    for i,r in ipairs(rewards) do
        local id,x=r.id,(i-1)*210
        local b=CreateFrame("Button",nil,strip)
        b:SetPoint("TOPLEFT",strip,"TOPLEFT",x,0)
        b:SetSize(207,49)
        local bg=D.fill(b,0,0,207,49,.115,.088,.063)
        local icon=D.fill(b,8,10,28,28,1,1,1)
        icon:SetTexture((C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id))
            or (GetItemIcon and GetItemIcon(id)) or 134400)
        D.text(b,42,8,77,r.name.."  25%","GameFontNormal")
        strip.stock[i]=D.text(b,119,9,81,"","GameFontHighlightSmall","RIGHT")
        strip.stock[i]:SetTextColor(.92,.71,.49)
        strip.prices[i]=D.text(b,42,27,158,"","GameFontHighlightSmall")
        b:SetScript("OnClick",function() choose(id) end)
        b:SetScript("OnEnter",function() bg:SetColorTexture(.23,.16,.08,1) end)
        b:SetScript("OnLeave",function() bg:SetColorTexture(.115,.088,.063,1) end)
    end
    f.studyStrip=strip
end
function P.showStudy(f,a)
    f.study.view=a.study and a or nil
    f.studyCredit:SetShown(a.study==true)
    f.studyStrip:SetShown(a.study==true)
    if not a.study then return end
    if f.mode=="daily" then
        f.studyCredit:SetText((P.compact and "Daily mean asks by auctionhouse.tk.gg" or "Daily prices by Umbral Market").."   /   Assumes equal odds   /   Before AH fees")
    elseif f.mode=="demand" then
        f.studyCredit:SetText("Sales estimates by auctionhouse.tk.gg   /   Equal weight for each essence")
    else
        f.studyCredit:SetText(a.sourceLabel.."   /   Assumes equal odds for each type and quantity   /   Before AH fees")
    end
    for i,label in ipairs(f.studyStrip.prices) do
        local part=a.parts[i]
        local q=a.latest and P.listedUnits(part,a.latest)
        f.studyStrip.stock[i]:SetText(P.countText(q)..(a.tsm and " auctions" or " listed"))
        label:SetText(D.money(part.values[a.latest]).."  / unit")
    end
end
