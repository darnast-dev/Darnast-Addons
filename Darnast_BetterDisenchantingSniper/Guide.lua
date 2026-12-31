-- Guide, tooltip setting and receipts. No auction or purchase calls here.
local _,B=...
local D=DarnastAddons
local function text(p,x,y,w,s,gold)
    return D.text(p,x,y,w,s,gold and "GameFontNormal" or "GameFontHighlightSmall")
end
local function window(w,h)
    local f=D.panel(UIParent,0,0,w,h)
    f:ClearAllPoints();f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG");f:SetClampedToScreen(true)
    f:SetScale(math.min(1,(UIParent:GetWidth()-20)/w,(UIParent:GetHeight()-20)/h))
    f:EnableMouse(true);f:SetMovable(true);f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart",function(self) self:StartMoving() end)
    f:SetScript("OnDragStop",function(self) self:StopMovingOrSizing() end)
    D.button(f,w-94,12,80,"Close",function() f:Hide() end)
    f:Hide()
    return f
end
function B.icon(id)
    if not id then return "" end
    local icon=C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)
    return icon and ("|T"..icon..":16:16|t ") or ""
end
local function quantities(o)
    local a={}
    for n=o.lo,o.hi do a[#a+1]=n.."x "..B.percent(o.p*o.qty[n]) end
    return table.concat(a,"   ")
end
local function guide(f)
    local s=CreateFrame("ScrollFrame",nil,f,"UIPanelScrollFrameTemplate")
    s:SetPoint("TOPLEFT",f,"TOPLEFT",17,-92);s:SetSize(742,382)
    local p=CreateFrame("Frame",nil,s)
    p:SetSize(740,850);s:SetScrollChild(p)
    local lines,bars={},{}
    for j=1,3 do
        local c=({{.35,.72,.98},{.68,.46,.97},{.98,.72,.29}})[j]
        bars[j]={D.fill(p,6,0,190,4,.23,.19,.15),D.fill(p,6,0,190,4,c[1],c[2],c[3])}
    end
    local function fill()
        local q,class,level=f.grade,f.kind,f.level
        local normal,boost=B.model(q,class,level,false),B.model(q,class,level,true)
        f.lvl:SetText("iLvl "..level.."   /   "..B.level(B.band(level)))
        f.quality:SetText(B.qualities[q])
        f.typeBtn:SetText(class==2 and "Weapon" or "Armour")
        f.less:SetEnabled(level>5);f.more:SetEnabled(level<65)
        for _,bar in ipairs(bars) do bar[1]:Hide();bar[2]:Hide() end
        local i,y=0,0
        local function at(x,w,caption,heading)
            i=i+1
            local l=lines[i]
            if not l then l=text(p,x,y,w,"");lines[i]=l end
            l:ClearAllPoints();l:SetPoint("TOPLEFT",p,"TOPLEFT",x,-y);l:SetWidth(w)
            l:SetFontObject(heading and "GameFontNormal" or "GameFontHighlightSmall")
            l:SetText(caption);l:Show()
        end
        local function line(c,heading)
            if heading then y=y+8 end
            at(heading and 4 or 14,720,c,heading)
            y=y+(heading and 23 or 19)
        end
        line("Chance per disenchant    /    Each quantity is a separate outcome",true)
        if normal then
            at(6,200,"Material and total chance",true)
            at(218,243,"Normal",true)
            at(478,252,"With Arcane Salvager",true)
            y=y+24
            for n,o in ipairs(normal) do
                local b=boost[n]
                local bar=bars[n]
                for _,part in ipairs(bar) do
                    part:ClearAllPoints();part:SetPoint("TOPLEFT",p,"TOPLEFT",6,-y-21);part:Show()
                end
                bar[2]:SetWidth(math.max(1,o.p*190))
                at(6,210,B.icon(o.id)..B.percent(o.p).."  "..D.name(o.id))
                at(218,250,quantities(o))
                if b.avg==o.avg then
                    at(478,252,"Same yield")
                else
                    -- Split the longest quantity list to preserve three decimal places.
                    local parts={}
                    for k=b.lo,b.hi do parts[#parts+1]=k.."x "..B.percent(b.p*b.qty[k]) end
                    at(478,252,table.concat(parts,"   ",1,math.min(3,#parts)))
                    if #parts>3 then y=y+16;at(478,252,table.concat(parts,"   ",4)) end
                end
                y=y+19
                at(218,250,string.format("|cff9bc8d8%.3f units per item|r",o.p*o.avg))
                at(478,252,string.format("|cff9bc8d8%.3f units per item|r",b.p*b.avg))
                y=y+23
            end
            if normal.disputed then line("|cffffad56"..normal.disputed.."|r") end
            if normal.epic then line("Epic buy limits use the lowest yield.") end
        else line("No epic model below iLvl 40. Choose another level or grade.") end
        local note="No bonus modelled"
        if not normal then note="No model for this selection"
        elseif normal.disputed then note="Uncertain table, preview only"
        elseif q==2 then note="Potential extra dust or essence" end
        line("Arcane Salvager    /    "..note,true)
        line("- Shared Arcane Salvager assumes free access. Leave it off for normal yields. Buying your own costs extra.")
        line("- With Shift-hover enabled, inspect gear and check Boosted Disenchanting independently of the scan setting.")
        line("- The model adds 1 unit on half of green dust or essence rolls. A bonus is never guaranteed.")
        line("- No extra shards or crystals assumed. Rare and epic gear use the same estimates with either setting.")
        line("Item levels and types    /    Community estimates, no confirmed cutoff",true)
        line("- Uncommon armour, iLvl 5-60. Includes cloaks, jewellery, shields, trinkets and held off-hands.")
        line("- Uncommon weapons, iLvl 5-20 and 31-60. Weapons usually favour essence. Armour usually favours dust.")
        line("- Preview only for uncommon weapons 21-30 and all greens 61-65. These drop tables are disputed.")
        line("- A player tested 211 green armour pieces at iLvl 26-30. Other bands and weapons have less evidence.")
        line("- Use item level. Character requirements differ. Grey and white items are excluded. Some equipment is ineligible.")
        line("Which campfire station?",true)
        line("- Arcane Salvager (140 to place) provides the disenchanting effect. Check for Boosted Disenchanting.")
        line("- Arcane Forge (300 to place) enables recipes. Both grant the Lute benefit. No Salvager bonus listed for Forge.")
        line("Buying and prices",true)
        line("- Scanning continues until stopped. Checked counts browse results. Leads must still pass live checks.")
        line("- Top rejection shows which rule rejects the most results. Repeated listings can appear on later pages.")
        line("- Amber rows are leads. Click to recheck for free. Only Buy or Alt + wheel down sends a real order.")
        line("- One order at a time. Alt + wheel up starts or refreshes scanning. Stop clears the live list.")
        line("- Green = verified. Alt + wheel down buys the top row only when marked BUY. AH busy or Checking means wait.")
        line("- Gear rechecks run in the background. Green expires after 18s without confirmation. Leads last up to 30s.")
        line("- Material quotes last up to 4 min. Stop and restart for new quotes. Prices can move before the next check.")
        line("- Optional head start: Auctionator Full Scan, then Scan in BDS immediately. Each deal still needs live checks.")
        line("- Prices use this AH. We skip own tiers and require 3 units within 3% of the low.")
        line("- * skips a lone unit over 10% below the next tier only with 10 units within 3% of that next tier.")
        line("- Thin markets and partial pages can hide deals. A changed or missing offer need not be a sale.")
        line("How to read a result",true)
        line("- Gross = sum of material chance x mean quantity on a hit x unit ask. Base quantities are equally likely.")
        line("- Net = gross after AH cut, rounded down. Verify 5% or 15% each visit. No placement cost is deducted.")
        line("- Profit = net less price paid. ROI = profit / price paid. Profit chance counts outcomes that beat your cost.")
        line("- Defaults use iLvl 51-60 greens, both types, 20s profit, 15% ROI, 5g cap and normal yields.")
        line("- Max pay is the lowest limit from minimum profit, ROI and max buy. 100 silver = 1 gold per item.")
        line("- Rank by estimated profit. Rare 56+ caps exclude the 0.5% crystal premium. Epic caps use minimum yield.")
        line("- All materials must sell. Relist losses, campfire cost and time are excluded. History records forecasts.")
        line("Your samples    /    "..B.cohort().."     Missed casts "..B.db.skipped,true)
        line("- Shown for the selected grade, type and bracket. Build or model changes automatically separate samples.")
        line("- After a hotfix, New sample period starts a separate group. Older records stay saved. Models never auto-adjust.")
        local found=false
        for _,mode in ipairs({"normal","boosted","unknown"}) do
            local g=B.stats(q,class,B.band(level),mode)
            if g then
                found=true
                for id,m in pairs(g.materials) do
                    line(string.format("%s   n=%d     %s     %.1f%%     %.2f units per hit",mode,g.count,
                        D.name(id),100*m.hits/g.count,m.units/m.hits))
                end
            end
        end
        if not found then line("No samples in this group yet.") end
        line("Recent disenchants    /    All groups",true)
        for n=1,6 do
            local a=B.db.recent[n]
            if a then line(D.name(a.id).."   >   "..a.n.." "..D.name(a.mat).."   ("..a.mode..")") end
        end
        line("Evidence   /   "..B.revision().."   /   Review after 30 days or a hotfix",true)
        for _,k in ipairs({"drops","bonus"}) do
            local a=B.rules[k]
            line((k=="drops" and "Base drops" or "Salvager").."    "..a.review.."   /   "..B.age(a).." days ago")
        end
        line("Community estimates. See MODELS.md on GitHub for sources and exceptions.")
        for n=i+1,#lines do lines[n]:Hide() end
        p:SetHeight(y+12)
    end
    local function change(level)
        f.level=math.max(5,math.min(65,level))
        fill();s:SetVerticalScroll(0)
    end
    f.less=D.button(f,18,50,36,"-",function() change(f.level-1) end)
    f.lvl=D.button(f,56,50,157,"",function()
        change(B.bands[B.band(f.level)%#B.bands+1][2])
    end)
    f.more=D.button(f,215,50,36,"+",function() change(f.level+1) end)
    f.quality=D.button(f,263,50,116,"",function()
        f.grade=f.grade==4 and 2 or f.grade+1
        change(f.level)
    end)
    f.typeBtn=D.button(f,384,50,110,"",function() f.kind=6-f.kind;change(f.level) end)
    text(f,510,55,260,"Click the level to skip a bracket.")
    f.period=D.button(f,571,493,208,"New sample period",function(self)
        if not self.untilTime or self.untilTime<GetTime() then
            self.untilTime=GetTime()+5;self:SetText("Confirm new period")
            C_Timer.After(5,function() self.untilTime=nil;self:SetText("New sample period") end)
        else
            B.epoch();fill();self.untilTime=nil;self:SetText("New sample period")
        end
    end)
    text(f,20,499,545,"After a hotfix only. Keeps previous samples and starts a separate group.")
    f.open=function()
        f.grade=B.list(B.cfg.grades,2,4)[1] or 2
        f.kind=B.cfg.types[4] and 4 or 2
        f.period.untilTime=nil;f.period:SetText("New sample period")
        change(B.bands[B.bandNow or B.selections()[1] or 10][2])
        f:Show()
    end
end
function B.guide(onHide)
    if not B.guideFrame then
        local f=window(800,532)
        B.guideFrame=f
        text(f,18,18,465,"BDS   /   Drop guide and settings    |cffa7d3dcPreview leaves filters unchanged.|r",true)
        f.itemTooltips=B.tooltipSwitch(f,497,12)
        guide(f)
        f:SetScript("OnHide",onHide)
    end
    return B.guideFrame
end

local function history(f)
    local rows={}
    local page=1
    local count=8
    text(f,16,18,565,"BDS    /    Confirmed purchases",true)
    text(f,16,44,665,"Alt + wheel down buys #1 marked BUY. With only amber leads it rechecks. Sales in /ledger de.")
    D.fill(f,14,69,681,22,.38,.29,.12,.6)
    for _,col in ipairs({{18,260,"Equipment"},{286,92,"Paid"},{385,95,"Est. net"},{486,99,"Profit"},{595,88,"ROI"}}) do
        text(f,col[1],74,col[2],col[3],true)
    end
    for i=1,count do
        local y=96+(i-1)*43
        if i%2==0 then D.fill(f,14,y-2,681,42,.8,.7,.5,.05) end
        rows[i]={text(f,18,y,261),text(f,286,y,96),text(f,385,y,99),text(f,486,y,104),text(f,595,y,91),
            text(f,20,y+21,668)}
    end
    local caption=text(f,17,452,352)
    local function draw()
        local orders=B.db.orders
        local pages=math.max(1,math.ceil(#orders/count))
        page=math.max(1,math.min(pages,page))
        f.prev:SetEnabled(page>1);f.next:SetEnabled(page<pages)
        caption:SetText(#orders.." confirmed    /    Page "..page.." of "..pages)
        for i,row in ipairs(rows) do
            local a=orders[(page-1)*count+i]
            if a then
                row[1]:SetText(B.icon(a.id)..(a.link or D.name(a.id)))
                row[2]:SetText(B.money(a.price));row[3]:SetText(B.money(a.net))
                row[4]:SetText(B.money(a.net-a.price))
                row[5]:SetText(string.format("%.1f%%",100*(a.net-a.price)/a.price))
                local mode=a.shared and "Free Salvager" or a.batch and ("Kit share "..B.money(a.kit).." ("..a.batch.." greens)")
                    or a.boost and "Salvager selected" or "Normal"
                local legacy=a.buffer and ("   Buffer "..a.buffer.."%") or ""
                row[6]:SetText(D.realmDate("%d %b %H:%M",a.at).."    "..mode.."    AH "..(a.fee or "?")..
                    "%"..legacy..(a.chance and ("    Profit odds "..B.percent(a.chance)) or "")..
                    (a.boost and a.normalNet and ("   Normal profit "..B.money(a.normalNet-a.price)) or ""))
            else
                for _,l in ipairs(row) do l:SetText("") end
                if i==1 then row[1]:SetText("No confirmed BDS purchases yet.") end
            end
        end
    end
    f.prev=D.button(f,488,445,98,"Previous",function() page=page-1;draw() end)
    f.next=D.button(f,590,445,98,"Next",function() page=page+1;draw() end)
    f.rows=rows
    B.refreshHistory=function() page=1;draw() end
end
function B.history(onHide,owner)
    if not B.historyFrame then
        local f=window(710,485)
        B.historyFrame=f
        history(f)
        f:SetScript("OnHide",onHide)
    end
    B.refreshHistory()
    local f=B.historyFrame
    f:ClearAllPoints()
    local scale=math.min(1,(UIParent:GetWidth()-20)/710,(UIParent:GetHeight()-20)/485)
    if owner and owner:GetRight() then
        local right=owner:GetRight()*owner:GetEffectiveScale()/UIParent:GetEffectiveScale()
        local space=UIParent:GetWidth()-right-16
        scale=math.min(scale,math.max(.65,space/710))
        f:SetScale(scale)
        f:SetPoint("RIGHT",UIParent,"RIGHT",-7,0)
    else
        f:SetScale(scale);f:SetPoint("CENTER")
    end
    f:Show()
end
