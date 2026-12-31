local addon,B=...
local D=DarnastAddons
local L,log=B.log,B.trace
local cfg,p,tab,lib,info,category,open
local name="DarnastBDS"
local title="Better Disenchanting Sniper"
local bus=CreateFrame("Frame")
local function button(parent,x,y,w,caption,cb,id) return D.button(parent,x,y,w,caption,cb,id) end
local function label(parent,x,y,w,s,gold)
    return D.text(parent,x,y,w,s,gold and "GameFontNormal" or "GameFontHighlightSmall")
end
function B.visible() return p and p:IsVisible() and D.open and not (info and info:IsShown()) end
local function covers(f,r)
    local s=f:GetEffectiveScale()/r:GetEffectiveScale()
    if not f:GetLeft() or not r:GetLeft() then return true end
    return f:GetLeft()*s<r:GetRight() and f:GetRight()*s>r:GetLeft()
        and f:GetTop()*s>r:GetBottom() and f:GetBottom()*s<r:GetTop()
end
function B.readOnly()
    local f=B.historyFrame
    if not f or not f:IsShown() or not p then return false end
    return covers(f,p.rows[1]) or covers(f,p.buynow)
end
function B.canBuy()
    return B.visible() and not p.popup and not p.editing and not B.readOnly()
end
local function bind()
    if not p or InCombatLockdown() then return end
    ClearOverrideBindings(p)
    if B.canBuy() then
        SetOverrideBindingClick(p,true,"ALT-MOUSEWHEELUP","DarnastBDSRefresh","LeftButton")
        SetOverrideBindingClick(p,true,"ALT-MOUSEWHEELDOWN","DarnastBDSWheel","LeftButton")
    end
end
local function safeStop(message)
    B.stop(message)
    bind()
    B.expireTip(true)
end
local function changed(restart)
    local was=B.running
    safeStop("Changed. Press Scan to start.")
    B.configure()
    if was and restart then B.start() end
end
local function check(parent,x,y,width,caption,callback)
    local b=CreateFrame("CheckButton",nil,parent,"UICheckButtonTemplate")
    b:SetPoint("TOPLEFT",parent,"TOPLEFT",x,-y); b:SetSize(24,24)
    label(parent,x+26,y+6,width-26,caption)
    b:SetScript("OnClick",function(self) callback(self:GetChecked() and true or false) end)
    return b
end
-- Keep the WoW AddOns panel and the in-game guide in sync.
local switches={}
function B.tooltipSwitch(parent,x,y)
    local b=check(parent,x,y,196,"Show BDS on Shift-hover",function(on)
        cfg.itemTooltips=on
        for _,box in ipairs(switches) do box:SetChecked(on) end
        if not on then B.hideItemDetails() end
    end)
    b:SetChecked(cfg.itemTooltips)
    switches[#switches+1]=b
    return b
end
local function stamp(m)
    local days=B.age(m)
    return m.review.."  /  "..days.."d"..(days>=30 and "  |cffffa337Review due|r" or "")
end
local function hint(b,show)
    b:SetScript("OnEnter",function(self)
        GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
        show()
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave",function() GameTooltip:Hide() end)
end
local function reviews()
    GameTooltip:AddLine("Community estimates  /  "..B.revision(),1,.82,.3)
    GameTooltip:AddLine("Base drops    "..stamp(B.rules.drops),1,1,1)
    GameTooltip:AddLine("Arcane Salvager    "..stamp(B.rules.bonus),1,1,1)
    GameTooltip:AddLine("After 30 days or a patch, ask for a model review.",1,.8,.45)
    GameTooltip:AddLine("Sources and update steps in MODELS.md on GitHub.",.8,.8,.8)
end
local render
local function closeHistory()
    log("USER","History closed")
    bind()
    if B.visible() then render() end
end
local function history()
    if p and p.popup then p.popup:Hide() end
    if B.historyFrame and B.historyFrame:IsShown() then B.historyFrame:Hide();return end
    if info and info:IsShown() then info:Hide() end
    log("USER","Purchase history")
    L.hide()
    B.history(closeHistory,B.visible() and p or nil);bind()
    if B.visible() then render() end
end
local function settings()
    if p and p.popup then p.popup:Hide() end
    log("USER","Open settings")
    L.hide()
    if B.historyFrame then B.historyFrame:Hide() end
    safeStop("Paused for settings. Resume with Scan.")
    info=B.guide(bind)
    info.open();bind()
end
local function choose(parent,key,x,y,width)
    local options={}
    local levels=key=="levels"
    local grades=key=="grades"
    for i=levels and 1 or 2,levels and #B.bands or 4,(levels or grades) and 1 or 2 do
        options[#options+1]={i,levels and B.level(i) or grades and B.qualities[i] or i==2 and "Weapons" or "Armour"}
    end
    local btn=button(parent,x,y,width,"",function()
        if parent.popup then
            local same=parent.popup==parent[key].menu
            parent.popup:Hide()
            if same then bind();return end
        end
        log("USER","Open filter   "..key)
        parent.resumeMenu=B.running
        safeStop("Editing filters. Apply to continue.")
        local menu=parent[key].menu
        parent.popup=menu; menu:Show()
        menu.update();bind()
    end)
    parent[key]=btn
    local h=levels and 283 or 202
    local menu=D.panel(parent,x,38,286,h)
    btn.menu=menu;menu.owner=btn;menu:SetFrameLevel(parent:GetFrameLevel()+20);menu:EnableMouse(true)
    menu.boxes={}
    label(menu,13,12,260,levels and "Item levels" or grades and "Item quality" or "Equipment types",true)
    local function commit()
        if not next(menu.next) then return end
        cfg[key]=menu.next;menu:Hide()
        L.config("Apply "..key)
        changed(false)
        if parent.resumeMenu then B.start() end;bind()
    end
    local apply=button(menu,185,h-37,88,"Apply",commit)
    menu.apply=apply
    local function draw()
        for n,box in pairs(menu.boxes) do box:SetChecked(menu.next[n] and true or false) end
        apply:SetEnabled(next(menu.next)~=nil)
    end
    for j,e in ipairs(options) do
        local n=e[1]
        local left=levels and 12+((j-1)%2)*127 or 12
        local top=31+(levels and math.floor((j-1)/2) or j-1)*25
        menu.boxes[n]=check(menu,left,top,levels and 124 or 241,e[2],function(on)
            log("USER","%s %d   %s",key,n,on and "on" or "off")
            menu.next[n]=on or nil;draw()
        end)
    end
    if levels then
        menu.focus=button(menu,13,187,259,"Focus  /  Green armour 51-55",function()
            menu.next={[9]=true}
            cfg.types={[4]=true};cfg.grades={[2]=true}
            log("USER","Focus green armour iLvl 51-55")
            commit()
        end)
        hint(menu.focus,function()
            GameTooltip:AddLine("Apply green armour, iLvl 51-55",1,.82,.3)
            GameTooltip:AddLine("Prioritises required levels 46-50. Includes wider passes.",1,1,1)
            GameTooltip:AddLine("Keeps your profit, ROI, price cap, AH cut and Salvager choice.",1,1,1)
        end)
        label(menu,16,219,253,"Applies immediately. Keeps your limits.")
    elseif grades then
        label(menu,15,112,257,"Common (white) cannot be disenchanted.")
        label(menu,15,133,257,"Epic limits use the minimum yield.")
    elseif not levels then
        label(menu,15,91,256,"Armour includes jewellery, cloaks,")
        label(menu,15,110,256,"trinkets, shields and held off-hands.")
    end
    local function fill(set)
        menu.next={}
        for _,e in ipairs(options) do if set==true or set and set[e[1]] then menu.next[e[1]]=true end end
        draw()
    end
    menu.update=function() fill(cfg[key]) end
    button(menu,12,h-37,75,"All",function() log("USER","All "..key);fill(true) end)
    button(menu,90,h-37,79,"Clear",function() log("USER","Clear "..key);fill(nil) end)
    menu:SetScript("OnHide",function() parent.popup=nil;bind() end)
    menu:Hide()
end
local function example(parent)
    local f=D.panel(parent,0,0,253,249)
    f:ClearAllPoints();f:SetPoint("TOPLEFT",parent,"TOPRIGHT",7,-7)
    f:SetClampedToScreen(true);f:SetFrameLevel(parent:GetFrameLevel()+15)
    f.icon=f:CreateTexture(nil,"OVERLAY");f.icon:SetSize(30,30);f.icon:SetPoint("TOPLEFT",14,-14)
    f.icon:SetTexture("Interface\\Icons\\INV_Sword_04")
    label(f,53,13,185,"Example   /   green sword",true)
    label(f,53,31,185,"Illustration only. No order.")
    f.lines={}
    for i=1,10 do f.lines[i]=label(f,14,52+(i-1)*18,227,"",i==7 or i==10) end
    local function line(i,title,value) f.lines[i]:SetText(title.."   "..value) end
    -- Fictional iLvl 59 sword. Dust 20s, essence 2g, shard 1g.
    local values={}
    for _,boosted in ipairs({false,true}) do
        local m=B.model(2,2,59,boosted)
        local gross=0
        for i,price in ipairs({2000,20000,10000}) do gross=gross+m[i].p*m[i].avg*price end
        values[boosted]=gross
    end
    f.update=function()
        local c={fee=cfg.fee,boost=cfg.boost}
        for k,e in pairs(parent.fields) do
            local n=tonumber(e:GetText())
            c[k]=n and n>=e.minValue and n<=e.maxValue and n or cfg[k]
        end
        local gross,cost=values[c.boost],19000
        local v=B.proceeds(gross,c)
        local fee=math.floor(gross)-v.net
        local gain=v.net-cost
        line(1,"Buyout",B.money(cost))
        line(2,c.boost and "Boosted drops" or "Normal drops",B.money(math.floor(gross)))
        line(3,"AH cut "..c.fee.."%",B.money(-fee))
        line(4,"Est. net",B.money(v.net))
        line(5,"Min profit",B.money(c.minSilver*100))
        line(6,"Min ROI",c.roi.."%")
        line(7,"Profit",B.money(gain).."   ("..string.format("%.1f%% ROI",gain*100/cost)..")")
        line(8,"Max buy setting",B.money(c.capSilver*100))
        line(9,"Effective limit",B.money(math.max(0,v.cap)))
        local why=cost>c.capSilver*100 and "Max buy" or gain<=0 and "No profit" or
            gain<c.minSilver*100 and "Min profit" or cost>v.cap and "Min ROI"
        line(10,"",why and "|cffff9e80Skip   /   "..why.."|r" or "|cff8ef19aPasses your limits|r")
    end
    f:Hide();parent.example=f
end
local function amount(parent,key,x,y,w,labelText,min,max)
    local heading=label(parent,x,y,w,labelText,true)
    local box=D.edit(parent,x+5,y+17,w-14,7,true)
    parent.fields[key]=box
    box.heading=heading;box.minValue=min;box.maxValue=max
    box:SetText(tostring(cfg[key]))
    box:SetScript("OnEditFocusGained",function() parent.editing=true;safeStop("Editing limits. Press Enter and scan again.");parent.example:Show();parent.example.update() end)
    box:SetScript("OnTextChanged",function(_,user) if user then safeStop("Editing limits. Press Enter and scan again.");parent.example.update() end end)
    box:SetScript("OnEditFocusLost",function(self)
        local v=tonumber(self:GetText())
        if v and v>=min and v<=max and v==math.floor(v) then cfg[key]=v
        else log("WARN","Invalid input   "..key);D.say(labelText.." must be "..min.." to "..max) end
        log("SET","%s = %d",key,cfg[key])
        self:SetText(tostring(cfg[key]))
        parent.editing=nil;changed(false);parent.example.update();parent.example:SetShown(parent.pinned or false)
    end)
    return box
end
local function form(parent,x,y)
    parent.fields={}
    example(parent)
    local profit=amount(parent,"minSilver",x,y,124,"Min profit (s)",0,999999)
    hint(profit,function()
        GameTooltip:AddLine("Minimum expected profit after AH cut",1,.82,.3)
        GameTooltip:AddLine("Raise 20s to 25s to require 5s more per item. ROI still applies.",1,1,1)
    end)
    local roi=amount(parent,"roi",x+134,y,112,"Min ROI %",0,9999)
    hint(roi,function()
        GameTooltip:AddLine("Both limits apply",1,.82,.3)
        GameTooltip:AddLine("5s profit on a 1g buy is 5% ROI. A 10% minimum skips it.",1,1,1)
        GameTooltip:AddLine("The iLvl menu has a focused green armour scan.",1,1,1)
    end)
    local cap=amount(parent,"capSilver",x+256,y,126,"Max buy (s)",1,999999)
    hint(cap,function()
        GameTooltip:AddLine("Maximum per auction",1,.82,.3)
        GameTooltip:AddLine("100 silver = 1 gold. 10,000 silver = 100 gold per buy.",1,1,1)
        GameTooltip:AddLine("Profit and ROI limits still apply. There is no session spending limit.",1,1,1)
    end)
    parent.boost=check(parent,x+400,y-1,265,"Shared Arcane Salvager",function(on) cfg.boost=on;log("SET","Salvager "..(on and "on" or "off"));changed(true) end)
    hint(parent.boost,function()
        GameTooltip:AddLine("Arcane Salvager   /   Green armour and weapons",1,.82,.3)
        GameTooltip:AddLine("Estimated +1 on half of dust or essence rolls. No extra shards.",1,1,1)
        GameTooltip:AddLine("On assumes a free shared station when you disenchant.",1,1,1)
        GameTooltip:AddLine(cfg.itemTooltips and "Shift-hover gear to check the buff. Settings compares both yields."
            or "Settings compares both yields. Shift-hover is off.",1,1,1)
        reviews()
    end)
    parent.coins=check(parent,parent:GetWidth()-222,y+6,116,"Coin alert",function(on)
        cfg.coins=on;log("SET","Coin alert "..(on and "on" or "off"))
    end)
    hint(parent.coins,function()
        GameTooltip:AddLine("Plays when the best offer turns green. A new scroll buys one.",1,1,1)
        GameTooltip:AddLine("Plays once per auction each run. Wait for BUY before scrolling.",1,1,1)
    end)
    parent.limit=label(parent,x+402,y+26,296,"")
    parent.sample=button(parent,parent:GetWidth()-106,y+7,92,"Example",function()
        log("USER",parent.pinned and "Hide example" or "Show example")
        parent.pinned=not parent.pinned;parent.example:SetShown(parent.pinned)
        parent.example.update()
    end)
end
render=function()
    if not B.visible() then return end
    local t=GetTime()
    B.expireTip()
    local paused=B.readOnly()
    if p.wasPaused~=paused then p.wasPaused=paused;bind() end
    local queue=B.ranked(t)
    local checked=B.ready(queue)
    local busy=checked and not D.ready()
    local v=B.canBuy() and not busy and checked or nil
    local order=B.db.pending
    p.scan:SetText(B.running and "Stop" or "Scan")
    p.boost:SetChecked(cfg.boost)
    p.coins:SetChecked(cfg.coins~=false)
    p.limit:SetText((cfg.boost and "Free station" or "Normal drops").."   /   Cap "..B.money(cfg.capSilver*100)..
        (B.hasSnapshot() and "   /   Auctionator" or ""))
    p.fee:SetText("AH cut "..cfg.fee.."%")
    for _,field in ipairs({"levels","grades","types"}) do p[field]:SetText(B.summary(cfg[field],field)) end
    if p.example:IsShown() then p.example.update() end
    p.buynow:SetEnabled(v~=nil)
    p.buynow:SetText(v and "Buy  "..B.money(v.price) or busy and "AH busy" or "Waiting")
    p.review:SetShown(order~=nil)
    p.buynow:SetShown(order==nil and not paused)
    p.resume:SetShown(order==nil and paused)
    local top=queue[1]
    local leadAge=top and top.verified and string.format("    /    #1 mats %.0fs",top.val.age) or ""
    p.help:SetText(paused and "Move History clear of the first row and Buy." or "Alt + wheel down buys #1 marked BUY"..leadAge)
    local message=order and ("Unconfirmed #"..order.auction.."   Check mail and wallet.  "..B.money(order.price))
        or (v and "Green = verified. BUY targets the highest estimated profit.") or B.status or ""
    if v and v.baseGain then
        local normal=v.baseGain<0 and ("|cffff846eLoss without buff  "..B.money(-v.baseGain).."|r")
            or ("No buff "..B.money(v.baseGain).."  "..(v.basePass and "|cff84ec98Passes|r" or "|cffffab57Below limits|r"))
        message=normal.."   /   Boosted profit odds "..B.percent(v.chance)
    end
    local last=B.db.orders[1]
    if B.receipt and t<B.receipt and last and not order and not v then message="Confirmed   "..(last.link or D.name(last.id)).."   "..B.money(last.price) end
    if busy and not order then message="AH busy. Verified deals stay green. Wait for BUY." end
    if paused and not order then
        message="|cffffbe66Move or close History to uncover BDS and resume buying.|r"
    end
    p.last:SetText(last and ("Last buy    "..B.icon(last.id)..(last.link or D.name(last.id)).."    Paid "..B.money(last.price)..
        "    Est. profit "..B.money(last.net-last.price)) or "Green = verified. Amber = click to check. Only #1 marked BUY can spend gold.")
    p.status:SetText((B.running and B.bandNow and ("[Scan "..B.level(B.bandNow).."  "..B.position.."/"..B.total.."]  ") or "")..message)
    local j=B.current
    p.goal:SetText("Batch   "..j.bought.." / 100")
    p.browseStats:SetText(L.browseSummary)
    p.summary:SetText("Exact checks "..j.checked.."   Verified deals "..j.qualified..
        "    Bought "..j.bought.."    Spent "..B.money(j.spent).."    Est. profit "..B.money(j.expected))
    for i,cell in ipairs(p.mats) do
        local id=B.keys[i]
        local a=B.prices[id]
        local age=a and t-a.at
        local fresh=age and age<=B.quoteTTL and a.p
        cell.name:SetText(id and B.icon(id)..D.name(id) or "")
        cell.price:SetText(not id and "" or fresh and (B.money(a.p)..string.format("  %.1fs",age)..(a.ignored and " *" or "")) or "Awaiting price")
    end
    local n,drawn=0,{}
    local function draw(r,green,val)
        local armed=r==v
        if n>=#p.rows or drawn[r.code] or t-r.at>B.leadTTL then return end
        val=val or B.leadValue(r,t)
        if not val or val.cap<r.price then return end
        drawn[r.code]=true
        n=n+1
        local row=p.rows[n]
        if B.hover and B.hover.source==row and B.hover~=r then GameTooltip:Hide();B.hover=nil end
        row:Show();row.data=r;row.green:SetShown(green)
        row.icon:SetTexture(r.info.icon)
        row.item:SetText((green and "|cff7eff94" or "|cffffc360")..r.info.name.."|r")
        row.level:SetText(r.info.level)
        row.price:SetText(B.money(r.price));row.net:SetText(B.money(val.net))
        row.gain:SetText(B.money(val.net-r.price));row.roi:SetText(string.format("%.1f%%",100*(val.net-r.price)/r.price))
        row.age:SetText(string.format("%.1fs",t-r.at))
        row.state:SetText(armed and "BUY" or r.blocked and "Model ?" or r.price>GetMoney() and "Funds"
            or B.checking(r) and "Checking" or green and (n>1 and "Next" or busy and "AH busy" or "Checked")
            or "Recheck")
        if armed then B.displayed=r end
    end
    B.displayed=nil
    for _,entry in ipairs(queue) do
        if n>=#p.rows then break end
        draw(entry.row,entry.verified,entry.val)
    end
    B.notify(B.displayed,t)
    for i=n+1,#p.rows do
        local row=p.rows[i]
        if B.hover and B.hover.source==row then GameTooltip:Hide();B.hover=nil end
        row.data=nil;row:Hide()
    end
    p.empty:SetShown(n==0)
    p.empty:SetText(B.running and (B.reason or "Scanning selected filters...") or "Scan to find gear. Buy and Alt + wheel down spend gold.")
    p.nearest:SetShown(n==0 and B.running or false)
    p.nearest:SetText((B.missIcon and ("|T"..B.missIcon..":18:18|t  ") or "")..(B.detail or ""))
    p.assumptions:SetShown(n==0)
    p.assumptions:SetText("Min profit "..cfg.minSilver.."s   /   Min ROI "..cfg.roi.."%   /   Cap "..B.money(cfg.capSilver*100).."   /   "..(cfg.boost and "Free Salvager estimate" or "Normal drops"))
    local due=B.age(B.rules.drops)>=30 or B.age(B.rules.bonus)>=30
    p.dates:SetText((due and "|cffffb650Review due   " or "").."Drops "..B.rules.drops.review.."   /   Salvager "..B.rules.bonus.review..(due and "|r" or ""))
end
local function start(action)
    log("USER",action=="Scan" and "Scan" or "Refresh")
    if not B.visible() or B.db.pending or p.popup or p.editing then
        log("SKIP",B.db.pending and "Order lock" or p.popup and "Menu open" or p.editing and "Editing" or "Inactive")
        return
    end
    B.start();render()
end
local function build(ah)
    local available=math.floor(ah:GetWidth()-20)
    local w=math.max(855,available)
    local h=math.max(370,math.floor((ah:GetHeight()-36)/math.max(.5,math.min(1,available/w))))
    p=D.panel(ah,7,34,w,h)
    local function fit()
        local scale=math.max(.1,math.min(1,(ah:GetWidth()-20)/w,(ah:GetHeight()-36)/h))
        p:SetScale(scale)
        p:ClearAllPoints();p:SetPoint("TOPLEFT",ah,"TOPLEFT",10/scale,-34/scale)
    end
    fit()
    ah:HookScript("OnSizeChanged",fit)
    p:SetBackdropColor(.045,.033,.027,1)
    p:Hide(); p:SetFrameLevel(ah:GetFrameLevel()+10);p:EnableMouse(true)
    p.scan=button(p,14,12,74,"Scan",function()
        if p.popup then log("USER","Dismiss filter");p.popup:Hide();bind();return end
        if B.running then log("USER","Stop");safeStop() else start("Scan") end
    end)
    hint(p.scan,function()
        GameTooltip:AddLine("Scan   /   Live auction checks",1,.82,.3)
        GameTooltip:AddLine("Optional head start: run Auctionator Full Scan first, then return here.",1,1,1)
        GameTooltip:AddLine("Scans continuously. Checked includes repeat results. Watch the top rejection.",1,1,1)
        GameTooltip:AddLine("Leads still need live checks. Material prices last up to 4 min.",1,1,1)
        GameTooltip:AddLine("Stop and start for fresh prices. Only the first BUY can spend gold.",1,1,1)
    end)
    button(p,91,12,76,"Refresh",start,"DarnastBDSRefresh")
    choose(p,"levels",171,12,114)
    choose(p,"grades",289,12,108)
    choose(p,"types",401,12,101)
    p.fee=button(p,506,12,100,"",function() cfg.fee=cfg.fee==5 and 15 or 5;log("SET","Cut %d%%",cfg.fee);changed(true) end)
    p.logs=button(p,610,12,60,"Logs",function() L.toggle(p) end)
    hint(p.logs,function()
        GameTooltip:AddLine("Live scan diagnostics",1,.82,.3)
        GameTooltip:AddLine("Hold freezes the text. Use Stop to stop scanning.",1,1,1)
        GameTooltip:AddLine("Drag the panel to move it. Logs clear on reload.",1,1,1)
    end)
    local settingsBtn=button(p,w-87,12,74,"Settings",settings)
    hint(settingsBtn,reviews)
    form(p,18,47)
    p.reset=button(p,w-168,12,78,"Defaults",function()
        if p.popup then p.popup:Hide() end
        safeStop("Defaults restored. Press Scan when ready.")
        B.resetFilters(cfg)
        for k,e in pairs(p.fields) do e:SetText(tostring(cfg[k])) end
        B.configure();L.config("Defaults");render()
    end)
    hint(p.reset,function()
        GameTooltip:AddLine("Restore scan filters and limits",1,.82,.3)
        GameTooltip:AddLine("iLvl 51-60, uncommon armour and weapons, Salvager off.",1,1,1)
        GameTooltip:AddLine("20s profit, 15% ROI, 5g cap. Keeps the current AH cut.",1,1,1)
    end)
    D.fill(p,14,99,w-28,1,.56,.45,.29)
    p.mats={}
    local width=math.floor((w-32)/5)
    for i=1,5 do
        local x=17+(i-1)*width
        p.mats[i]={name=label(p,x,108,width-3,""),price=label(p,x,125,width-3,"")}
    end
    D.fill(p,14,146,w-28,22,.35,.25,.10,.55)
    local columns={{"item","Equipment",42,w-593},{"level","iLvl",w-550,38},{"price","Buyout",w-510,100},
        {"net","Est. net",w-408,98},{"gain","Profit",w-308,99},{"roi","ROI",w-207,58},
        {"age","Age",w-146,49},{"state","Status",w-94,79}}
    for _,a in ipairs(columns) do label(p,a[3],150,a[4],a[2],true) end
    p.rows={}
    for i=1,math.floor((h-289)/24) do
        local row=CreateFrame("Button",nil,p)
        row:SetPoint("TOPLEFT",p,"TOPLEFT",0,-169-(i-1)*24);row:SetSize(w-12,24)
        if i%2==0 then D.fill(row,14,0,w-28,24,.8,.7,.5,.05) end
        row.green=D.fill(row,14,0,w-28,24,.07,.44,.20,.72)
        row.icon=row:CreateTexture(nil,"OVERLAY");row.icon:SetSize(19,19);row.icon:SetPoint("TOPLEFT",17,-2)
        for _,a in ipairs(columns) do row[a[1]]=label(row,a[3],5,a[4],"") end
        row:SetScript("OnClick",function(self)
            if self.data and self.data~=B.displayed and not p.popup and not p.editing then
                B.recheck(self.data);render()
            end
        end)
        row:SetScript("OnEnter",function(self)
            local r=self.data
            if not r or not r.info.link then return end
            B.hover=r; r.source=self
            GameTooltip:SetOwner(self,"ANCHOR_RIGHT"); GameTooltip:SetHyperlink(r.info.link);GameTooltip:Show()
        end)
        row:SetScript("OnLeave",function() B.hover=nil;GameTooltip:Hide() end)
        row:Hide(); p.rows[i]=row
    end
    B.visibleRows=#p.rows
    p.empty=label(p,23,182,w-46,"")
    p.nearest=label(p,23,205,w-46,"",true)
    p.assumptions=label(p,23,228,w-46,"")
    p.last=label(p,17,h-104,w-273,"")
    p.goal=label(p,w-240,h-104,126,"",true)
    p.history=button(p,w-111,h-113,96,"History",history)
    hint(p.history,function()
        GameTooltip:AddLine("Confirmed purchases",1,.82,.3)
        GameTooltip:AddLine("Buying stays on while the first row and Buy are clear. Batch counts buys this run.",1,1,1)
        GameTooltip:AddLine("Forecasts use prices at purchase. Check /ledger de for actual proceeds.",1,1,1)
    end)
    D.fill(p,14,h-88,w-28,1,.56,.45,.29)
    p.status=label(p,17,h-81,w-232,"",true)
    p.browseStats=label(p,17,h-60,w-224,"")
    p.summary=label(p,17,h-41,w-224,"")
    p.dates=label(p,17,h-22,387,"")
    p.help=label(p,403,h-22,w-418,"")
    p.resume=button(p,w-200,h-75,184,"Close History",function()
        if B.readOnly() then B.historyFrame:Hide() end
    end)
    p.resume:SetHeight(35)
    p.buynow=button(p,w-200,h-75,184,"Waiting",B.buy,"DarnastBDSBuy")
    p.buynow:SetHeight(35)
    -- Keep the wheel available for lookups when the spend button is disabled.
    p.wheel=CreateFrame("Button","DarnastBDSWheel",p)
    p.wheel:SetSize(1,1);p.wheel:SetPoint("TOPLEFT");p.wheel:EnableMouse(false)
    p.wheel:SetScript("OnClick",B.wheel)
    p.review=button(p,w-200,h-75,184,"Review order",function(self)
        if not B.db.pending then return end
        if self.confirmID==B.db.pending.auction and self.untilTime>GetTime() then
            log("USER","Manually cleared order %d   no retry",B.db.pending.auction)
            L.orderAt=nil
            B.db.pending=nil;self.confirmID=nil;self:SetText("Review order");safeStop("Review cleared. No purchase retried.")
        else
            log("USER","Review order %d",B.db.pending.auction)
            self.confirmID=B.db.pending.auction;self.untilTime=GetTime()+5;self:SetText("Checked mail? Clear")
            C_Timer.After(5,function() self:SetText("Review order") end)
        end
    end)
    p.review:SetHeight(35); p.review:SetFrameLevel(p.buynow:GetFrameLevel()+2)
    p:SetScript("OnShow",function()
        fit();B.setSession(); B.configure(); bind();render()
        if PanelTemplates_SelectTab then PanelTemplates_SelectTab(tab) end
    end)
    p:SetScript("OnHide",function()
        log("USER","Tab hidden")
        if B.historyFrame then B.historyFrame:Hide() end
        L.hide()
        if p.popup then p.popup:Hide() end
        p.editing=nil;safeStop();B.hover=nil
        if PanelTemplates_DeselectTab then PanelTemplates_DeselectTab(tab) end
    end)
    local elapsed=0
    p:SetScript("OnUpdate",function(_,dt)
        elapsed=elapsed+dt
        if elapsed<.075 then return end
        elapsed=0
        if not B.visible() then return end
        local ok,err=pcall(B.tick)
        if not ok then L.failure("Tick",err);safeStop("Scan stopped. See chat.");D.say(tostring(err)) end
        render()
    end)
end
local function place()
    if not tab or InCombatLockdown() then return end
    local ah=AuctionHouseFrame
    local prior=_G.DarnastBetterBuyMultipleTab or _G.DarnastBetterBuyMultipleFallback or
        _G.DarnastBetterBuyTab or _G.DarnastBetterBuyFallback or ah.BuyTab or (ah.Tabs and ah.Tabs[1])
    local sell=ah.SellTab or (ah.Tabs and ah.Tabs[2])
    tab:ClearAllPoints()
    if prior and sell and prior~=sell then
        tab:SetPoint("TOPLEFT",prior,"TOPRIGHT",3,0)
        sell:ClearAllPoints();sell:SetPoint("TOPLEFT",tab,"TOPRIGHT",3,0)
    else tab:SetPoint("TOPLEFT",ah,"BOTTOMLEFT",95,-2) end
end
local function attach()
    local ah=AuctionHouseFrame
    if not D.open or not ah or InCombatLockdown() then return end
    if tab then place();return end
    build(ah)
    local l=LibStub and LibStub("LibAHTab-1-0",true)
    if l and l.CreateTab and ah.Tabs and pcall(l.CreateTab,l,name,p,"BDS",title) then
        lib=l
        local proxy=lib:GetButton(name)
        proxy:SetAlpha(0);proxy:EnableMouse(false);proxy:SetWidth(1)
    end
    local host=CreateFrame("Frame",nil,ah)
    host.Tabs={};host:SetSize(1,1);host:SetPoint("TOPLEFT",ah,"BOTTOMLEFT",0,0);host:EnableMouse(false)
    local ok,t=pcall(CreateFrame,"Button","DarnastBDSTab",host,"AuctionHouseFrameDisplayModeTabTemplate")
    tab=ok and t or CreateFrame("Button","DarnastBDSFallback",host,"CharacterFrameTabButtonTemplate")
    tab:SetText("BDS")
    if PanelTemplates_TabResize then PanelTemplates_TabResize(tab,18,nil,55) end
    place()
    tab:SetScript("OnClick",function() open() end)
    if PanelTemplates_DeselectTab then PanelTemplates_DeselectTab(tab) end
    local function leave() if p:IsShown() then p:Hide() end end
    if not lib and ah.SetDisplayMode then hooksecurefunc(ah,"SetDisplayMode",leave) end
    for _,btn in ipairs(ah.Tabs or {}) do if btn~=tab then btn:HookScript("OnClick",leave) end end
    for _,key in ipairs({"DarnastBetterBuyTab","DarnastBetterBuyFallback","DarnastBetterBuyMultipleTab","DarnastBetterBuyMultipleFallback"}) do
        if _G[key] then _G[key]:HookScript("OnClick",leave) end
    end
end
open=function()
    if not D.open then D.say("Visit the AH for BDS, or use /bds info.");return end
    attach()
    if not tab or p:IsShown() then return end
    if lib then lib:SetSelected(name)
    else
        local ah=AuctionHouseFrame
        if ah.SetDisplayMode then ah:SetDisplayMode({});ah.displayMode=nil end
        for _,b in ipairs(ah.Tabs or {}) do if PanelTemplates_DeselectTab then PanelTemplates_DeselectTab(b) end end
        if ah.SetTitle then ah:SetTitle(title) end
        p:Show()
    end
end
D.register(bus,[[ADDON_LOADED PLAYER_LOGIN GLOBAL_MOUSE_DOWN AUCTION_HOUSE_SHOW AUCTION_HOUSE_CLOSED PLAYER_REGEN_ENABLED
PLAYER_REGEN_DISABLED AUCTION_HOUSE_BROWSE_RESULTS_UPDATED AUCTION_HOUSE_BROWSE_RESULTS_ADDED
AUCTION_HOUSE_BROWSE_FAILURE COMMODITY_SEARCH_RESULTS_UPDATED COMMODITY_SEARCH_RESULTS_ADDED
ITEM_SEARCH_RESULTS_UPDATED ITEM_SEARCH_RESULTS_ADDED AUCTION_HOUSE_PURCHASE_COMPLETED AUCTION_HOUSE_SHOW_ERROR
AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED ADDON_ACTION_BLOCKED ADDON_ACTION_FORBIDDEN UI_ERROR_MESSAGE]])
bus:SetScript("OnEvent",function(_,event,a)
    if event=="ADDON_LOADED" and a==addon then
        DarnastBDSDB=DarnastBDSDB or {}; B.init(DarnastBDSDB);cfg=B.cfg
    elseif not cfg then return
    elseif event=="GLOBAL_MOUSE_DOWN" then
        local menu=p and p.popup
        if menu and not menu:IsMouseOver() and not menu.owner:IsMouseOver() then
            log("USER","Dismiss filter without applying")
            menu:Hide()
            B.status="Filters unchanged. Press Scan."
        end
    elseif event=="PLAYER_LOGIN" then
        SLASH_DARNASTBDS1="/bds"
        SlashCmdList.DARNASTBDS=function(s)
            if s=="info" or s=="stats" or s=="settings" then settings()
            elseif s=="history" then history()
            else
                open()
                if s=="logs" and B.visible() then L.toggle(p) end
            end
        end
        category=D.options(title,function(panel)
            button(panel,16,48,242,"Settings and personal data",settings)
            button(panel,16,83,242,"Confirmed purchases",history)
            label(panel,16,127,520,"The guide compares per-item drops and explains Salvager, fees and samples.")
            B.tooltipSwitch(panel,16,151)
        end)
        B.watchQueries();B.watchSnapshot()
    elseif event=="AUCTION_HOUSE_SHOW" then
        B.watchSnapshot()
        C_Timer.After(0,function() attach(); C_Timer.After(0,place) end)
    elseif event=="AUCTION_HOUSE_CLOSED" then
        B.clearSnapshot()
        if p then p:Hide() end
        safeStop()
    elseif event=="PLAYER_REGEN_DISABLED" then safeStop("Paused for combat.")
    elseif event=="PLAYER_REGEN_ENABLED" then bind(); if D.open then attach();C_Timer.After(0,place) end
    elseif event=="AUCTION_HOUSE_PURCHASE_COMPLETED" then B.confirm(a)
    elseif event=="ADDON_ACTION_BLOCKED" or event=="ADDON_ACTION_FORBIDDEN" then
        if a==addon then log("ERR",event) end
    elseif event=="UI_ERROR_MESSAGE" then
        if B.db.pending and B.visible() and type(a)=="number" then log("ERR","UI code %d   order pending",a) end
    elseif B.db.pending and event=="AUCTION_HOUSE_SHOW_ERROR" then
        log("ERR","AH error %s   order locked",type(a)=="number" and a or "-")
    elseif B.visible() then
        local ok,err=pcall(B.result,event,a)
        if not ok then L.failure(event,err);safeStop("Scan stopped. See chat.");D.say(tostring(err)) end
    end
end)
