local _,B=...
local D,tip=DarnastAddons,GameTooltip
local added,expires,watchBuff,lastBuff
local function buffState()
    local read=D.deObserver and D.deObserver.boosted
    if not read then return end
    local ok,on=pcall(read)
    if ok and not (issecretvalue and issecretvalue(on)) and type(on)=="boolean" then return on end
end
local function marker(m)
    if m.q~=2 then
        tip:AddLine("Arcane Salvager   /   No extra yield modelled for this quality.",.75,.75,.75)
        return
    end
    watchBuff=true
    lastBuff=buffState()
    local icon="|T986482:16:16|t "
    local status=lastBuff==true and "|cff83ef9dBuff active|r" or lastBuff==false and
        "|cffffbf61Buff missing|r" or "|cffffbf61Check buff in game|r"
    local title=m.disputed and "Arcane Salvager   /   Uncertain yield" or "Use Arcane Salvager   /   Estimated bonus"
    tip:AddDoubleLine(icon..title,status,1,.84,.4,1,1,1)
    if m.disputed then return end
    if lastBuff==true then
        tip:AddLine("Boosted Disenchanting active. Extra dust or essence is possible.",.65,1,.72)
    else
        tip:AddLine("For extra dust or essence, wait for Boosted Disenchanting.",1,.83,.54)
    end
end
local function percent(x)
    local s=string.format("%.3f",100*x):gsub("0+$",""):gsub("%.$","")
    return s.."%"
end
B.percent=percent
function B.range(o)
    if o.lo==o.hi then return "x"..o.lo end
    local list={}
    for n=o.lo,o.hi do list[#list+1]=n.." ("..percent(o.p*o.qty[n])..")" end
    return table.concat(list," / ")
end
local function item()
    if not B.cfg or tip:IsForbidden() then return end
    local name,link=tip:GetItem()
    if not link or (issecretvalue and issecretvalue(link)) then return end
    local x=B.describe(link)
    if not x then return end
    return B.model(x.q,x.class,x.level,B.cfg.boost),x
end
local function add(t)
    if t~=tip or not B.cfg or not B.cfg.itemTooltips or added or not IsShiftKeyDown() then return end
    local m,x=item()
    if not m then return end
    added=true
    B.tipLink=x.link
    B.inspect(m,x)
    local now=GetTime()
    local function pair(l,r) tip:AddDoubleLine(l,r,1,.82,.35,1,1,1) end
    pair("BDS   Expected drops  /  iLvl "..x.level,m.boost and "Salvager estimate" or "Normal estimate")
    marker(m)
    tip:AddLine("Quantity odds are per disenchant. Each row adds up to its material chance.",.82,.82,.8)
    for _,o in ipairs(m) do pair(percent(o.p).."  "..D.name(o.id),B.range(o)) end
    if m.disputed then tip:AddLine(m.disputed,1,.6,.25) end
    if m.epic then tip:AddLine("Epic estimate. Buy limit uses the lowest yield.",1,.72,.32) end
    local v=B.visible() and B.value(m,B.prices,now,B.cfg)
    if v then
        local data=tip:GetPrimaryTooltipData()
        local guid=data and data.guid
        local inv=guid and not (issecretvalue and issecretvalue(guid)) and D.deObserver.invoice and D.deObserver.invoice(guid)
        local cost,label
        if inv and inv.id==x.id then cost,label=inv.cost,"invoice"
        elseif B.hover and B.hover.info.id==x.id and now-B.hover.at<=B.leadTTL then
            local fresh=B.verified(B.hover,now)
            cost,label=B.hover.price,fresh and "verified buyout" or "last ask"
            expires=B.hover.at+(fresh and B.offerTTL or B.leadTTL)
        elseif B.comparison and B.comparison.link==x.link and now-B.comparison.at<=B.gearTTL then
            cost,label=B.comparison.price,"lowest checked ask"
            expires=B.comparison.at+B.gearTTL
        end
        pair("Est. net after AH cut",B.money(v.net))
        if cost then
            pair("Est. profit vs "..label.." ("..B.money(cost)..")",B.money(v.net-cost))
            pair("Chance of profit",percent(B.chance(m,cost,B.prices,B.cfg)))
            if m.q==2 and not m.disputed then
                local alt=B.value(B.model(x.q,x.class,x.level,not m.boost),B.prices,now,B.cfg)
                if alt then
                    pair(m.boost and "Without Salvager" or "With a free Salvager (est.)",B.money(alt.net-cost).." profit")
                end
            end
        else tip:AddLine("Profit needs a known buyout or invoice.",.8,.8,.8) end
        expires=math.min(expires or math.huge,now+B.quoteTTL-v.age)
    else
        tip:AddLine("No live quote. Open BDS and scan iLvl "..B.level(m.band)..".",.75,.75,.75)
        for _,o in ipairs(B.db.orders) do
            if o.id==x.id then
                pair("Last BDS buy of this item ID",D.realmDate("%d %b %H:%M",o.at).."   "..B.money(o.price))
                pair("Estimate at purchase  /  "..(o.boost and "Salvager" or "normal"),B.money(o.net-o.price).." profit")
                break
            end
        end
    end
    pair("Reviewed  /  drops "..B.rules.drops.review,"Salvager "..B.rules.bonus.review)
end
local function refresh()
    if not tip:IsShown() or tip:IsForbidden() then return end
    if B.hover and B.hover.source and tip:IsOwned(B.hover.source) then
        tip:SetHyperlink(B.hover.info.link)
        tip:Show()
    else tip:RefreshDataNextUpdate() end
end
function B.expireTip(force)
    if added and (force or (expires and GetTime()>=expires)) then
        expires=nil
        refresh()
    end
end
local function resetTip()
    added=nil;expires=nil;B.tipLink=nil;watchBuff=nil;lastBuff=nil
end
-- Let Blizzard rebuild an open item so other add-ons' lines are preserved.
function B.hideItemDetails()
    local rebuild=added
    resetTip()
    B.endInspection()
    if rebuild then refresh() end
end
tip:HookScript("OnTooltipCleared",resetTip)
TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item,add)
local f=CreateFrame("Frame")
f:RegisterEvent("MODIFIER_STATE_CHANGED")
if f.RegisterUnitEvent then f:RegisterUnitEvent("UNIT_AURA","player") else f:RegisterEvent("UNIT_AURA") end
f:SetScript("OnEvent",function(_,event,key)
    if not B.cfg or not B.cfg.itemTooltips then return end
    if event=="UNIT_AURA" then
        if added and watchBuff and key=="player" and IsShiftKeyDown() and tip:IsShown() and not tip:IsForbidden() then
            local current=buffState()
            if current~=lastBuff then lastBuff=current;refresh() end
        end
        return
    end
    if key~="LSHIFT" and key~="RSHIFT" then return end
    if tip:IsForbidden() or not tip:IsShown() then return end
    if IsShiftKeyDown() then
        if added or not item() then return end
    elseif not added then return end
    refresh()
end)
