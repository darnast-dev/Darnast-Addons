local addon,bundle=...
local B=bundle.Multiple
local D,A=DarnastAddons,C_AuctionHouse
local metadata=(C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
local version=(metadata and metadata(addon,"Version")) or "2.2.3"
local windowTitle="Better Buy Multiple v"..version:gsub("^[vV]","")
local bus=CreateFrame("Frame")
local db,p,tab,category,lib,prepared
local item,offers,observed,listing,phase,deadline,order
local offset,hOffset,results=0,0,{}
local live,nextLive=false,0
local requestedAt,blockedSince
local redraw,updateHistory,refresh,open,bind
local edits={}
local poll={times={},misses=0,slowUntil=0}
local resultAt,searchMS,queryAt
local function interval(v)
    local n=tonumber(v)
    if n and n>=.60 and n<=5 then return math.floor(n*100+.5)/100 end
end
-- Shared across tab, item and AH changes. Leave room for manual and recovery searches.
local function usage(now)
    local t=poll.times
    while t[1] and now-t[1]>=60 do table.remove(t,1) end
    return #t
end
-- Display only. Report even a short throttle, but do not flash on it.
local warningDelay=1.5
local function indicator(now,hover)
    local n=usage(now)
    local b=p.health
    local combat=InCombatLockdown()
    if not combat and A.IsThrottledMessageSystemReady and not A.IsThrottledMessageSystemReady() then
        b.busySince=b.busySince or now
    else
        b.busySince=nil
    end
    local state
    if combat then state="Combat"
    elseif b.dropUntil and now<b.dropUntil then state="Dropped"
    elseif not A.IsThrottledMessageSystemReady then state="Unknown"
    elseif b.busySince and now-b.busySince>=warningDelay then state="AH busy"
    elseif b.busySince then state="Busy"
    elseif D.busy then state="Shared"
    elseif n>=94 then state="Near limit"
    elseif poll.slowUntil>now then state="Slower"
    else state="Ready" end
    local warning=state=="AH busy" or state=="Dropped"
    if state~=b.state then
        b.state=state
        local color=state=="Ready" and "|cffd6d6d6" or (state=="AH busy" or state=="Busy") and "|cff60adff"
            or state=="Dropped" and "|cffff4848" or "|cffffcc42"
        b.label:SetText(color..state.."|r")
        if db.preview then B.trace("AH STATUS",state.." searches="..n) end
    end
    if p.waitingInput and not b.busySince and not combat and not D.busy then
        p.waitingInput=nil
        if prepared and not phase then p.note.last=nil p.note:SetText("AH ready. Press Buy to request a quote.") end
    end
    local alpha=warning and math.floor(now*4)%2==1 and .33 or 1
    if b.alpha~=alpha then b.label:SetAlpha(alpha) b.alpha=alpha end
    if hover or (b.hover and GameTooltip.IsOwned and GameTooltip:IsOwned(b)
            and (b.lastState~=state or b.lastCount~=n or b.lastRate~=db.liveInterval)) then
        b.lastState,b.lastCount,b.lastRate=state,n,db.liveInterval
        GameTooltip:SetOwner(b,"ANCHOR_RIGHT")
        GameTooltip:AddLine("Auction house  -  "..state,1,.82,.3)
        GameTooltip:AddLine("Better Buy Multiple scans in 60s     "..n.." / 100",1,1,1)
        GameTooltip:AddLine("Auto Refresh target     "..db.liveInterval.."s     (~"..math.floor(60/db.liveInterval+.5).."/min)",1,1,1)
        GameTooltip:AddLine("100/min is a local budget. Other addons share the AH.",.8,.8,.8)
        GameTooltip:AddLine("Busy means a short AH wait. Shared means Better Buy is active.",.84,.84,.84)
        GameTooltip:AddLine("Short waits between scans are normal. Green shows a verified deal.",.84,.84,.84)
        GameTooltip:AddLine(db.waitForReady and "Buy waits for Ready. Press again when ready." or
            "Direct Buy requests one quote on your input.",.84,.84,.84)
        GameTooltip:AddLine("Yellow means caution. Auto Refresh waits at 94 searches.",1,.8,.3)
        GameTooltip:AddLine("AH busy means a continuous wait of 1.5s or more.",.38,.68,1)
        GameTooltip:AddLine("Dropped means WoW discarded an AH request.",1,.4,.4)
        GameTooltip:AddLine("Either can happen below the minute limit.",.8,.8,.8)
        GameTooltip:Show()
    end
end
local function shown() return p and p:IsVisible() and D.open end
local function status(s)
    if p and p.note.last~=s then p.note.last=s p.note:SetText(s) end
    if db and db.preview then B.trace("STATUS",s) end
end
local function active(s,timeout)
    phase=s
    deadline=s and GetTime()+timeout or nil
end
local function character()
    return D.market().." / "..(UnitName("player") or "")
end
-- A temporary pause must never edit the saved checkbox preference.

local scan={ids={},keys={},seen={},min={},pending={},checks={}}
-- Keep a small session summary even when the optional purchase log is closed.
local health={sent=0,ok=0,fail=0,recovered=0,foreign=0,timeouts=0,empty=0}
B.scanHealth=health
local function stale(now,check)
    return not check or check.missing or now-check.last>math.max(2,db.liveInterval*3)
end
-- A previous detail can only affect the priority of another check. It is
-- never a plan. A price change or old observation loses that priority hint.
local function held(id,now)
    local check=scan.checks[id]
    return check and check.bulkAt and check.bulkLow==scan.min[id] and
        now-check.bulkAt<=math.max(2,db.liveInterval*3)
end
-- Keep an unusable first-page price from hiding another item. A price
-- change cancels this hint. A repeated price still needs a quantity check.
local function deferredAt(id,price,now)
    local check=scan.checks[id]
    if not check then return end
    if price==scan.min[id] and held(id,now) then return check.bulkAt end
    if check.missAt and price==check.missLow and now-check.missAt<=math.max(2,db.liveInterval*3) then
        return check.missAt
    end
end
local function watchingSingle()
    local now=GetTime()
    for _,id in ipairs(scan.ids) do
        if held(id,now) then return true end
    end
end
local function clearWatch(id)
    local check=scan.checks[id]
    if check then
        check.bulkLow,check.bulkAt=nil,nil
        check.missLow,check.missAt,check.passed=nil,nil,nil
    end
    if B.recording then B.bulkSample(id,false,0) end
end
local function observe(id,price,now,rows)
    local entry=scan.checks[id]
    if not entry then
        entry={samples=0}
        scan.checks[id]=entry
    end
    if entry.last and now>entry.last then
        entry.gap=now-entry.last
        entry.samples=entry.samples+1
        entry.mean=(entry.mean or 0)+(entry.gap-(entry.mean or 0))/entry.samples
    end
    if rows then entry.rows=rows
    else B.recordLow(entry,price,now) end
    entry.last,entry.missing=now,nil
    scan.min[id]=price
end
-- Each entry is a real group result (or a direct check for a single item).
-- Detail lookups refine Low but never inflate the measured scan frequency.
function B.intervals()
    local gaps={}
    for i,id in ipairs(scan.ids) do
        local check=scan.checks[id]
        gaps[i]=check and check.gap and string.format("%.2f",check.gap) or "-"
    end
    return table.concat(gaps,"  ")
end
local editID,editing,watchPaint,rebuild,beginEdit,discard,lookup,service,checkTimeout
local icons={}
local function icon(id)
    if not id then return end
    if not icons[id] then
        local v=C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)
        if v and v~=0 then icons[id]=v end
    end
    return icons[id]
end
local function setLive(on)
    live=on and db.liveEnabled and shown() and not editing and not poll.review and #scan.ids>0 or false
    p.live:SetChecked(db.liveEnabled)
end
local function paused() return phase=="quote" or phase=="sent" end
-- A hint has no purchase quantity. Keep it separate from item and prepared
-- until the detail request is sent and its matching response is validated.
local function checking()
    if scan.job=="detail" or phase=="book" then return scan.pick end
end
local function pendingPrice(id)
    if not checking() then return false end
    for i=scan.index,#scan.pending do
        if scan.pending[i].id==id then return true end
    end
    return false
end
-- The deal signal observes completed plans only. It never searches or buys.
local tones={
    Coins=SOUNDKIT and SOUNDKIT.LOOT_WINDOW_COIN_SOUND or 120,
    ["Ready check"]=SOUNDKIT and SOUNDKIT.READY_CHECK or 8960,
    ["Map ping"]=SOUNDKIT and SOUNDKIT.MAP_PING or 3175,
}
local function playDealSound(bulk)
    local play=PlaySound or (C_Sound and C_Sound.PlaySound)
    if not play then return false end
    local tone=db.alertTone
    if bulk then tone=tone=="Ready check" and "Map ping" or "Ready check" end
    local ok,played=pcall(play,tones[tone],db.alertChannel)
    return ok and played~=false
end
local function makePulse(edge)
    local group=edge:CreateAnimationGroup()
    local fade=group:CreateAnimation("Alpha")
    fade:SetFromAlpha(1)
    fade:SetToAlpha(.34)
    fade:SetDuration(.52)
    fade:SetOrder(1)
    fade:SetSmoothing("IN_OUT")
    group:SetLooping("BOUNCE")
    return group
end
local function buildDealSignal(center,width,buyY)
    p.center=center
    local edge=CreateFrame("Frame",nil,center,"BackdropTemplate")
    edge:SetAllPoints(center)
    edge:SetFrameLevel(center:GetFrameLevel()+4)
    edge:EnableMouse(false)
    edge:SetBackdrop({edgeFile="Interface\\Tooltips\\UI-Tooltip-Border",edgeSize=18})
    edge:SetBackdropBorderColor(.16,1,.32,1)
    edge:Hide()
    p.dealEdge=edge
    -- WoW runs the animation natively. Older clients get a steady green edge.
    local ok,pulse=pcall(makePulse,edge)
    if ok then p.dealPulse=pulse end
    local compact=buyY<345 or width<240
    p.dealLabel=D.text(center,8,buyY-(compact and 25 or 32),width-16,"",
        compact and "GameFontNormal" or "GameFontNormalLarge","CENTER")
    p.dealLabel:Hide()
end
local function showDealVisual(on)
    if p.dealVisible==on then return end
    p.dealVisible=on
    if on then
        p.center:SetBackdropBorderColor(.07,.52,.18,1)
        p.dealLabel:Show()
        p.dealEdge:SetAlpha(1)
        p.dealEdge:Show()
        if p.dealPulse then p.dealPulse:Play() end
    else
        if p.dealPulse then p.dealPulse:Stop() end
        p.dealEdge:Hide()
        p.dealLabel:Hide()
        p.center:SetBackdropBorderColor(.89,.69,.39,1)
    end
end
local function holdDeal()
    -- Keep the verified rows in place. Only the call to action disappears.
    p.repeatAt=nil
    if p.dealVisible then
        p.dealLabel:Hide()
        if p.dealPulse then p.dealPulse:Stop() end
        p.dealEdge:SetAlpha(.68)
    end
    for _,row in ipairs(p.watch) do
        if row.id==order.id then row.bg:SetAlpha(.68) end
    end
    for _,row in ipairs(p.rows) do row.bg:SetAlpha(.68) end
end
local function clearDeal()
    if not p or not p.dealItem then return end
    p.dealItem,p.repeatAt,p.bulkDeal=nil,nil,nil
    if p.dealVisible then showDealVisual(false) end
end
local function syncDeal()
    if paused() and order and shown() then holdDeal() return end
    if not prepared or phase or not shown() or not observed
        or (not live and GetTime()-observed>30) then
        clearDeal()
        return
    end
    local fresh=p.dealItem~=item
    local bulk=prepared.q>=2 and db.caps[item].bulk==true
    p.dealItem,p.bulkDeal=item,bulk
    if fresh or (bulk and p.dealQty~=prepared.q) then
        p.dealQty=prepared.q
        p.dealLabel:SetText("|TInterface\\COMMON\\Indicator-Green:17:17|t  |cff75ff8b"..
            (bulk and ("BULK  x"..prepared.q) or "DEAL AVAILABLE").."|r")
    end
    if db.alertVisual~=p.dealVisible then showDealVisual(db.alertVisual) end
    if db.alertSound and fresh then playDealSound(bulk) end
    if db.alertSound and db.alertRepeat then
        if fresh or not p.repeatAt then p.repeatAt=GetTime()+3 end
    else p.repeatAt=nil end
end
local names={}
local function itemName(id,hint)
    local fallback="Item "..id
    local n=hint or D.name(id)
    if n and n~="" and n~=fallback then names[id]=n end
    return names[id] or db.favoriteNames[id] or fallback
end
local function log(key)
    key=key or character()
    db.logs[key]=db.logs[key] or {}
    return db.logs[key]
end

local function limits(id)
    local c=db.caps[id or item]
    if not c or not c.enabled then return end
    return B.limits(c.q,c.g,c.s,c.c)
end
local function skipSingle(id,plan)
    return plan~=nil and db.caps[id].bulk==true and B.bulkHold(plan)
end
local function needsHigherLimit(id,q)
    return q==1 and db.caps[id].bulk==true
end
local function lock(on)
    for _,e in ipairs(edits) do
        if on then e:ClearFocus() e:Disable() else e:Enable() end
    end
    p.refresh:SetEnabled(not on)
    p.searchButton:SetEnabled(not on)
    p.add:SetEnabled(not on)
    p.live:SetEnabled(not on)
end
local function clearTarget()
    clearDeal()
    prepared,item,offers,observed,offset=nil,nil,nil,nil,0
    resultAt,searchMS,queryAt=nil,nil,nil
    scan.pick,scan.recheck=nil,nil
    p.waitingInput=nil
end
local function reset()
    clearTarget()
    active(nil)
    requestedAt,blockedSince=nil,nil
    scan.job,scan.expected,scan.pending,scan.index,scan.manual=nil,nil,{},0,nil
    scan.detected,scan.batch,scan.revisit,scan.direct=nil,nil,nil,nil
    scan.failedFrame,scan.failureQuery=nil,nil
    scan.found,scan.issue,scan.more,scan.pages=nil,nil,nil,0
    results,listing={},false
end
local function finish(note,reload,outcome,notice)
    local cancel=phase=="quote"
    local failed=live and phase=="sent" and outcome=="Failed"
    if order and outcome~="Unconfirmed" then db.review[order.owner]=nil end
    if outcome=="Unconfirmed" then
        poll.review=true
        db.review[order.owner]=true
    end
    if order and order.trace then B.timingEnd(order.trace,outcome or "Cancelled",reload) end
    if db.preview and phase then B.trace("END "..phase,note) end
    -- The old low can refer to the units just bought or a rejected quote.
    -- Keep scan timestamps for interval statistics, but retire that price.
    if order then scan.min[order.id]=nil end
    order=nil
    reset()
    if cancel and A.CancelCommoditiesPurchase then pcall(A.CancelCommoditiesPurchase) end
    lock(false)
    poll.notice,poll.untilTime=notice,notice and GetTime()+3
    setLive(reload)
    status(note)
    if reload and shown() then refresh(failed and "afterFailure" or "afterOrder") else redraw() end
end
local function scroll(list,len,at,delta)
    return math.min(math.max(0,len-#list),math.max(0,at-delta*3))
end
-- Only confirmed purchases enter this transient set. Track the entry itself
-- because new purchases and scrolling can reassign a row during its flash.
local flashing={}
local function flashPurchase(entry)
    flashing[entry]=true
    C_Timer.After(1,function()
        flashing[entry]=nil
        for _,row in ipairs(p.hist) do
            if row.entry==entry then row.flash:Hide() break end
        end
    end)
end
updateHistory=function()
    local rows=log()
    p.empty:SetShown(#rows==0)
    for i,b in ipairs(p.hist) do
        local h=rows[i+hOffset]
        b:SetShown(h~=nil)
        b.id=h and h.id
        b.entry=h
        b.flash:SetShown(flashing[h]==true)
        if h then
            if h.id and (not h.name or h.name=="Item "..h.id) then h.name=itemName(h.id) end

            local tex=icon(h.id)
            b.icon:SetShown(tex~=nil)
            b.name:SetShown(not tex)
            if tex then b.icon:SetTexture(tex) else b.name:SetText(h.name) end
            b.name:SetWidth(tex and 28 or math.max(28,66-7*#tostring(h.q)))
            b.qty:SetText(tostring(h.q))
            b.unit:SetText(B.coins(math.floor(h.total/h.q+.5)))
            b.total:SetText(B.coins(h.total))
        end
    end
end

redraw=function(verified)
    if not p then return end
    local q,cap=limits()
    local plan
    if q and offers and not editing and not poll.review and not phase and shown() then
        plan=verified or B.plan(offers,q,cap)
        if skipSingle(item,plan) then plan=nil end
    end
    if plan then
        local key=character()
        plan.average=db.averagePrice
        plan.id,plan.name,plan.log,plan.owner=item,itemName(item),log(key),key
        if B.recording then
            plan.detected=scan.detected or resultAt or B.clock()
            plan.armed=prepared and prepared.armed or B.clock()
            plan.searchMS,plan.batch,plan.detail=searchMS,scan.batch,searchMS
            if prepared then plan.trace=prepared.trace end
        end
    end
    prepared=plan
    syncDeal()
    local show=order or plan
    local checkingID=checking()
    local focus=checkingID or item
    p.lastIdle=not focus and not editing and not phase and not poll.review and B.mode or nil
    local name=focus and itemName(focus)
    p.item:SetText(listing and "Search results" or name or "Active deal")
    p.icon:SetTexture(icon(focus) or 134400)
    p.icon.id=focus
    p.icon:SetShown(focus~=nil)
    p.count:SetText(listing and "Choose an item" or (checkingID and ("Low  "..B.coins(scan.min[checkingID])) or
        show and ("Avg  "..B.coins(math.floor(show.total/show.q+.5))) or item and offers and
        (tostring(offers.available or 0).." listed") or phase=="book" and "Checking quantities..." or
        (B.mode or "Idle").."   /   "..#scan.ids.." enabled"))
    p.take:SetText(show and tostring(show.q) or "-")
    p.spend:SetText(show and B.money(show.total) or "-")
    p.limitInfo:SetText(poll.review and "Check mail, then Refresh." or
        (show and ((show.average and "Max avg  " or "Strict  ")..B.money(show.cap))) or
        (checkingID and ("|cffffb441Checking "..name.."...|r")) or
        (poll.notice and GetTime()<poll.untilTime and poll.notice) or
        (editing and "Scanning paused for editing" or "No verified deal"))
    p.buy:SetText(phase=="quote" and "Checking price..." or phase=="sent" and "Purchasing..." or
        db.preview and "Test limits" or plan and "Buy "..plan.q or "Buy")
    p.priceLabel:SetText(db.averagePrice and "Max average per unit" or "Max price per unit (strict)")
    p.buy:SetEnabled(plan~=nil)
    local standard=db.buyKey=="ALT-MOUSEWHEELDOWN" and db.refreshKey=="ALT-MOUSEWHEELUP"
    p.keys:SetText(standard and (p.shortKeys and "Alt+Wheel  Down Buy / Up Scan" or "Alt + Wheel   Down Buy / Up Refresh") or
        B.keyName(db.buyKey).." Buy / "..B.keyName(db.refreshKey).." Refresh")
    local book=listing and results or offers or {}
    offset=math.min(offset,math.max(0,#book-#p.rows))
    p.col1:SetText(listing and "Commodity" or "Unit price")
    p.col2:SetText(listing and "Listed" or "Available")
    for i,b in ipairs(p.rows) do
        local r=book[i+offset]
        b:SetShown(r~=nil)
        b.result=listing and r or nil
        if r then
            local ok=not listing and show and not r.own and r.p<=show.cap and r.q>0
            if ok then b.bg:SetAlpha(paused() and .68 or 1) end
            b.bg:SetShown(ok and true or false)
            b.stripe:SetShown(ok and i+offset<=show.lastRow or false)
            b.left:SetText(listing and r.name or (B.money(r.p)..(r.own and " *" or "")))
            b.right:SetText(tostring(r.q))
        end
    end
    watchPaint()
end

-- One outstanding search. Only the selected detail response can arm a buy.
-- The group price is a hint, never a source of quantities or an order.
local function mode()
    if #scan.ids==0 then return "Idle" end
    if #scan.ids==1 then return "Single" end
    return "Grouped"
end
rebuild=function()
    for _,id in ipairs(scan.ids) do clearWatch(id) end
    poll.notice,poll.untilTime=nil,nil
    scan.ids,scan.keys,scan.seen,scan.min,scan.checks={},{},{},{},{}
    poll.misses,poll.slowUntil=0,0
    health.waiting,health.coverage,health.lastGroup,health.interval,health.reply=nil,nil,nil,nil,nil
    for _,id in ipairs(db.watch) do
        if limits(id) and not scan.seen[id] then
            scan.ids[#scan.ids+1]=id
            scan.keys[#scan.keys+1]=A.MakeItemKey(id)
            scan.seen[id]=#scan.ids
        end
    end
    B.mode=mode()
    for _,b in ipairs(p.watch) do
        b.trend:SetText("-")
        b.trendLabel=nil
    end
    health.size=#scan.ids
end
local function report(id,key)
    if not B.recording then return end
    local st=B.stats
    st[key]=st[key]+1
    st.dirty=true
    if id then
        st.lastID=id
        st.lastResult=key
    end
end
-- A good deal can stop the group before other eligible prices are checked.
-- Count only leads still waiting in that group, never an assumed quantity.
local function passedOver()
    if not live or not scan.pick or scan.direct then return end
    for i=scan.index+1,#scan.pending do
        local other=scan.checks[scan.pending[i].id]
        other.passed=(other.passed or 0)+1
    end
end
local function failScan(why,detail)
    local group=phase=="group"
    local search=phase=="browse"
    local manual=scan.manual
    if phase=="book" and scan.pick and not scan.direct then
        local check=scan.checks[scan.pick]
        check.missLow,check.missAt=scan.min[scan.pick],GetTime()
        passedOver()
    end
    if not search then
        health.fail=health.fail+1
        health.waiting=true
        health.last=(group and "Group" or scan.pick and "Detail" or "Single").." "..D.realmDate("%H:%M:%S").."  "..why
        if detail then
            health.last=health.last.." "..tostring(detail):gsub("[|%c]"," "):sub(-38)
        end
        if B.recording then B.stats.dirty=true end
        B.trace("SCAN FAILED",health.last)
    end
    reset()
    if search then status(why.." Search again.") redraw() return end
    poll.misses=poll.misses+1
    -- Retry only whole scans. Even a failed verification never starts a sweep.
    if poll.misses==1 and (live or manual) and not detail then
        scan.manual=manual
        scan.job="cycle"
        report(nil,"retries")
    else
        local delay=math.max(db.liveInterval,math.min(5,2^math.min(3,poll.misses-1)))
        nextLive=GetTime()+delay
        poll.slowUntil=nextLive
    end
    status(why..((scan.job or live) and " Retrying." or " Press Refresh."))
    redraw()
end
local function recovered()
    if health.waiting then
        health.recovered=health.recovered+1
        health.waiting=nil
        report(nil,"recovered")
    end
    poll.misses,poll.slowUntil=0,0
end
local function nextCandidate()
    scan.index=scan.index+1
    local r=scan.pending[scan.index]
    if r then
        scan.pick=r.id
        scan.job="detail"
        service(GetTime())
        if scan.job=="detail" then
            if not blockedSince then status("Waiting to recheck quantity.") end
            redraw()
        end
    else
        scan.job,scan.manual=nil,nil
        clearTarget()
        if #scan.ids==1 and needsHigherLimit(scan.ids[1],limits(scan.ids[1])) then
            status("|cffffbf48Bulk needs max qty 2+.|r")
        elseif watchingSingle() then
            status(live and "|cffffbf48Bulk skipped 1. Scanning.|r" or "|cffffbf48Bulk skipped 1. Refresh.|r")
        elseif not live then status("Scan complete. Refresh to check again.")
        elseif B.mode=="Grouped" and health.coverage and health.coverage<#scan.ids then
            status("Prices returned for "..health.coverage.." / "..#scan.ids..".")
        else status("Watching "..#scan.ids.." commodities.") end
        if p.lastIdle and p.lastIdle==B.mode then watchPaint() else redraw() end
    end
end
local function better(a,b)
    -- Check fresh leads before a recently verified, unchanged single. The
    -- latter stays in the queue because more units can join the same low.
    if a.deferred~=b.deferred then
        if not a.deferred then return true end
        if not b.deferred then return false end
        return a.deferred<b.deferred
    end
    if a.turn~=b.turn then return a.turn>b.turn end
    if a.ratio==b.ratio then return scan.seen[a.id]<scan.seen[b.id] end
    return a.ratio<b.ratio
end
local function groupResults(added)
    if phase~="group" or not shown() or editing then return end
    -- UPDATED replaces the snapshot. ADDED can carry just the new rows.
    local rows=type(added)=="table" and added or A.GetBrowseResults()
    if not rows or #rows==0 then
        scan.more=nil
        health.empty=health.empty+1
        scan.issue="Empty reply."
        return
    end
    local found=added and scan.found or {}
    local matched,foreign=0,0
    for _,r in ipairs(rows) do
        local id=r.itemKey and r.itemKey.itemID
        if not scan.seen[id] then
            foreign=foreign+1
        elseif type(r.minPrice)=="number" and r.minPrice>0 and type(r.totalQuantity)=="number" and r.totalQuantity>0 then
            found[id]=math.min(found[id] or r.minPrice,r.minPrice)
            matched=matched+1
        end
    end
    if foreign>0 then health.foreign=health.foreign+1 end
    if matched==0 then
        scan.more=nil
        scan.issue=foreign>0 and "Unrelated reply." or "No usable prices."
        return
    end
    scan.found=found
    scan.more=nil
    local coverage=0
    for _ in pairs(found) do coverage=coverage+1 end
    if coverage<#scan.ids and A.HasFullBrowseResults and not A.HasFullBrowseResults() then
        scan.issue="Partial "..coverage.."/"..#scan.ids.."."
        -- Live can spend the next available search on verification instead
        -- of fetching another page. Manual scans still wait for full coverage.
        local verifyNow=false
        if live and not scan.manual and foreign==0 then
            local canPage=A.RequestMoreBrowseResults and scan.pages<2
            for id,price in pairs(found) do
                local q,cap=limits(id)
                -- An unchanged single on page one must not hide new leads
                -- from the remaining pages. Keep early checks for fresh lows.
                if q and price<=cap and not needsHigherLimit(id,q) and
                    not (canPage and deferredAt(id,price,GetTime())) then
                    verifyNow=true
                    break
                end
            end
        end
        if not verifyNow then
            if foreign==0 and A.RequestMoreBrowseResults and scan.pages<2 then
                scan.more=true
            end
            return
        end
    end
    local now=B.clock()
    local stamp=GetTime()
    scan.detected=now
    scan.batch=math.floor((now-queryAt)*1000+.5)
    health.coverage,health.ok=coverage,health.ok+1
    scan.found,scan.issue=nil,nil
    health.interval=health.lastGroup and math.floor((now-health.lastGroup)*1000+.5)
    health.lastGroup=now
    health.reply=scan.batch
    scan.pending,scan.index={},0
    for _,id in ipairs(scan.ids) do
        local price=found[id]
        if price then
            observe(id,price,stamp)
            local q,cap=limits(id)
            -- A maximum of one can never produce a bulk order. Save the detail
            -- slot for another item while still monitoring this row's low.
            if q and price<=cap and not needsHigherLimit(id,q) then
                local check=scan.checks[id]
                if price~=check.missLow then check.missLow,check.missAt=nil,nil end
                if check.bulkAt and price~=check.bulkLow then
                    check.bulkAt,check.bulkLow=nil,nil
                end
                local passed=live and check.passed or 0
                -- A full pass can outlast the short priority window on a
                -- long watchlist. Space repeats independently of priority.
                local repeatAt=check.bulkAt or check.missAt
                local repeated=repeatAt and stamp-repeatAt<=math.max(2,db.liveInterval*(#scan.ids+2))
                table.insert(scan.pending,{id=id,ratio=price/cap,deferred=deferredAt(id,price,stamp),
                    repeatLow=repeated,turn=passed>=2 and passed or 0})
            else clearWatch(id) end
        elseif scan.checks[id] then
            scan.checks[id].missing=true
            scan.min[id]=nil
            clearWatch(id)
        end
    end
    if B.recording then
        B.followReply(now)
        local st=B.stats
        st.latency,st.dirty=scan.batch,true
        st.candidates=st.candidates+#scan.pending
    end
    if db.preview then B.trace("GROUP",#rows.." rows, "..#scan.pending.." candidates in "..scan.batch.."ms") end
    table.sort(scan.pending,better)
    requestedAt,queryAt=nil,nil
    recovered()
    active(nil)
    nextCandidate()
end
local function moreResults(now)
    if phase~="group" or D.busy or not D.ready() then return end
    local count=usage(now)
    if count>=(scan.manual and 99 or 94) then return end
    scan.more=nil
    scan.pages=scan.pages+1
    poll.times[count+1]=now
    deadline=now+1.5
    local ok,ret=pcall(A.RequestMoreBrowseResults)
    if not ok or ret==false then failScan("Page rejected.",tostring(ret)) end
end
local function handleBook(id,recheck)
    if phase~="book" or not shown() or poll.review or editing or id~=scan.expected or id~=item then return end
    scan.failureQuery=nil -- A matching event ends the short silent-search window.
    local received=B.clock()
    local rows=D.book(id)
    local partial=rows and A.HasFullCommoditySearchResults and not A.HasFullCommoditySearchResults(id)
    if not rows or (#rows==0 and (partial or not recheck)) then
        if not recheck then
            scan.recheck=id
            report(nil,"partial")
        end
        return
    end
    scan.recheck,scan.expected=nil,nil
    searchMS=math.floor((received-queryAt)*1000+.5)
    if B.recording then
        B.followReply(received)
        local st=B.stats
        st.detail,st.latency,st.dirty=searchMS,searchMS,true
        if recheck then st.rescued=st.rescued+1 end
    end
    if db.preview then B.trace("DETAIL","id="..id.." rows="..#rows.." ms="..searchMS) end
    local hint=scan.min[id]
    local low=rows[1] and rows[1].p
    if scan.pick then
        if scan.direct and low then observe(id,low,GetTime()) else scan.min[id]=low end
    else
        observe(id,low,GetTime(),rows)
    end
    rows.available=A.GetCommoditySearchResultsQuantity(id)
    requestedAt,queryAt=nil,nil
    recovered()
    active(nil)
    local q,cap=limits(id)
    local plan=q and B.plan(rows,q,cap)
    local skip=skipSingle(id,plan)
    local check=scan.checks[id]
    if scan.pick and not scan.direct and (not plan or (skip and hint~=low)) then
        check.missLow,check.missAt=hint,GetTime()
    else
        check.missLow,check.missAt=nil,nil
    end
    -- Spend at most the next scheduled slot on a newly observed single.
    -- Finish checking the other candidates in this group before returning.
    if skip and scan.pick and live and not scan.direct and not scan.revisit and
        (not check.bulkAt or check.bulkLow~=low) then
        scan.revisit=id
    end
    check.bulkLow,check.bulkAt=skip and low or nil,skip and GetTime() or nil
    if B.recording then B.bookSample(id,rows,plan,skip) end
    if not plan or skip then
        if skip then
            if db.preview then B.trace("BULK","Skipped one id="..id.." low="..low) end
        elseif scan.pick then report(id,"missed") end
        -- Never retain these rows as offers. A redraw or a stray wheel
        -- event must not arm the skipped single while scanning continues.
        clearTarget()
        nextCandidate()
        return
    end
    passedOver()
    resultAt,offers,observed=received,rows,GetTime()
    scan.pending,scan.manual,scan.revisit={},nil,nil
    redraw(plan)
    status(live and "Auto Refresh paused." or "Ready for your input.")
end
service=function(now)
    if phase or not shown() or editing or poll.review or prepared then return end
    -- Reject a same-frame READY signal after a failed confirmation, too.
    if scan.failedFrame==now then return end
    if not scan.job then
        if not live or now<nextLive then return end
        scan.job="cycle"
    end
    local detail=scan.job=="detail"
    local paced=detail and live and not scan.manual and scan.pending[scan.index].repeatLow
    if paced and now<nextLive then return end
    local count=usage(now)
    local max=(detail or scan.manual) and 99 or 94
    if count>=max or D.busy or not D.ready() then
        if not blockedSince then
            blockedSince=now
            status(count>=max and "Waiting for a search slot." or "Waiting for the auction house.")
        end
        return
    end
    blockedSince=nil
    if paced then nextLive=now+db.liveInterval end
    scan.job=nil
    B.mode=mode()
    if B.mode=="Idle" then return end
    if not detail then
        clearTarget()
        scan.pending,scan.index={},0
        scan.batch,scan.detected=nil,nil
        nextLive=now+math.max(db.liveInterval,poll.slowUntil>now and 1 or 0)
        local id=scan.revisit
        scan.revisit,scan.direct=nil,nil
        if live and not scan.manual and id and B.mode=="Grouped" and held(id,now) then
            scan.pick,scan.direct,detail=id,true,true
            scan.pending,scan.index={{id=id}},1
            if db.preview then B.trace("BULK","One recheck id="..id) end
        end
    end
    local group=not detail and B.mode=="Grouped"
    scan.failureQuery=scan.failedFrame and live and not group and not detail
    scan.failedFrame=nil
    if group then
        scan.found,scan.issue,scan.more,scan.pages={},nil,nil,0
        if not A.SearchForItemKeys then
            active("group",1.5)
            failScan("Group API missing.","SearchForItemKeys")
            return
        end
        health.sent=health.sent+1
    else
        if detail then scan.checks[scan.pick].passed=nil end
        item=detail and scan.pick or scan.ids[1]
        scan.expected=item
    end
    poll.times[count+1]=now
    requestedAt,queryAt=now,B.clock()
    active(group and "group" or "book",1.5)
    if B.recording then
        B.followQuery(queryAt)
        local st=B.stats
        st.gap=st.lastQuery and math.floor((queryAt-st.lastQuery)*1000+.5)
        st.lastQuery,st.dirty=queryAt,true
    end
    local ok,ret
    if group then ok,ret=pcall(A.SearchForItemKeys,scan.keys,{})
    else ok,ret=pcall(D.query,item) end
    if not ok or ret==false then
        B.trace("QUERY FAILED",tostring(ret))
        failScan(group and "Group rejected." or "Search rejected.",tostring(ret))
    elseif group and phase=="group" and health.waiting then
        status("Retrying grouped scan...")
    elseif detail and phase=="book" then
        status("Checking available units...")
        redraw()
    end
end
refresh=function(reason)
    if not shown() or paused() then return end
    local manual=type(reason)~="string"
    if poll.review then
        if not manual then status("Check purchases, then press Refresh.") return end
        db.review[character()],poll.review=nil,nil
    end
    if editing then status("Save or cancel before refreshing.") return end
    if scan.job then
        if manual then scan.manual=true service(GetTime()) end
        return
    end
    if phase then
        if not manual or scan.pick or phase~="book" or not requestedAt or
           GetTime()-requestedAt<.65 or not D.ready() or usage(GetTime())>=99 then return end
    end
    reset()
    setLive(true)
    if #scan.ids==0 then
        status("Add or enable a commodity.")
        redraw()
        return
    end
    if reason=="afterFailure" then scan.failedFrame=GetTime() end
    scan.manual=manual or reason=="afterOrder" or reason=="afterFailure" or not live
    scan.job="cycle"
    service(GetTime())
    redraw()
end
checkTimeout=function(now)
    if not deadline then return end
    local early=phase=="book" and not scan.pick and poll.misses==0 and live and
        requestedAt and now-requestedAt>=math.max(scan.failureQuery and .65 or .90,db.liveInterval)
        and D.ready() and usage(now)<94
    if not early and now<deadline then return end
    if paused() then
        finish(phase=="sent" and "Unconfirmed. Check mail before retrying." or "Quote timed out.",
            phase=="quote" and live,phase=="sent" and "Unconfirmed" or "Quote timeout")
    else
        report(nil,"timeouts")
        if early then report(nil,"early") end
        if phase~="browse" then health.timeouts=health.timeouts+1 end
        failScan(scan.issue or (phase=="group" and "Group timeout." or "Search timeout."))
    end
end
local function buy(source)
    local inputAt,previous
    if B.recording and not db.preview then
        inputAt=B.clock()
        local s=B.stats
        previous=s.lastInput
        s.lastInput,s.inputs,s.dirty=inputAt,s.inputs+1,true
    end
    if phase or not prepared or not item or not offers or poll.review or not shown() then
        if inputAt then
            local s=B.stats
            s.ignored=s.ignored+1
            s.skip=poll.review and "Review" or phase or (scan.job and "Refresh") or "Idle"
            if not prepared and not phase and not scan.job and not editing and not poll.review and
               (source=="Wheel" or source=="Bind") and watchingSingle() then
                B.bulkSkip()
                s.skip="Bulk"
            end
            if order and order.trace then order.trace.extra=order.trace.extra+1 end
        end
        if db.preview and shown() then
            local q,cap=limits()
            B.trace("SKIP",(phase or "no eligible order").." id="..tostring(item).." maxQty="..tostring(q).." maxUnit="..tostring(cap))
            status(phase and "Test only. Waiting for results." or "Test only. No matching offer. See /bbm log.")
        end
        return
    end
    if D.busy or InCombatLockdown() or not D.open or not A then status("Buying unavailable.") return end
    -- In Live, use the fresh server quote to validate the held offer even after
    -- a long pause. Never issue a pre-buy search that competes with the quote.
    if not observed or (not live and GetTime()-observed>30) then refresh() status("Refreshing stale offers. Press Buy again.") return end
    local plan=prepared
    local q,cap=limits()
    if editing or not scan.seen[item] or plan.id~=item or plan.average~=db.averagePrice or
        q~=plan.limit or cap~=plan.cap or skipSingle(item,plan) then redraw() return end
    if db.preview then
        B.trace("TEST ONLY","id="..item.." maxQty="..q.." maxUnit="..cap.." qty="..plan.q.." maxTier="..plan.high.." total="..plan.total.." sent=false")
        status("Test only. Would buy "..plan.q.." for "..B.money(plan.total)..". No order sent.")
        return
    end
    if plan.total>GetMoney() then status("Not enough money.") return end
    if not (A.StartCommoditiesPurchase and A.ConfirmCommoditiesPurchase and A.CancelCommoditiesPurchase) then
        status("Commodity buying is unavailable on this client.") return
    end
    -- Only an actual click/binding can enter this path. The general throttle
    -- still gates all searches. Let WoW accept, delay or reject the single
    -- quote request. Never schedule a purchase on a ready event or timer.
    local ready
    if (db.waitForReady or inputAt) and A.IsThrottledMessageSystemReady then
        ready=A.IsThrottledMessageSystemReady()
    end
    local t=inputAt and B.timingInput(plan,inputAt,ready,db.waitForReady,live,source,previous)
    if db.waitForReady and ready==false then
        p.waitingInput=true
        status("AH busy. Press Buy again when ready.")
        return
    end
    p.waitingInput=nil
    order=plan
    scan.recheck=nil
    active("quote",4)
    -- Send on the original input stack before doing any UI or history work.
    if t then t.start,t.result=B.clock(),nil end
    local ok,accepted=pcall(A.StartCommoditiesPurchase,item,plan.q)
    if (not ok or accepted==false) and phase=="quote" then
        finish("Quote request blocked. Refresh to retry.",false,"Blocked") return
    end
    if paused() then holdDeal() end
    if phase~="quote" then return end
    lock(true)
    p.limitInfo:SetText(plan.q.." requested")
    status("Checking the server quote...")
    p.buy:Disable()
    p.buy:SetText("Checking price...")
end
local function quote(unit,total)
    if phase~="quote" or not order then return end
    local t=order.trace
    if t then
        t.quote=B.clock()
        if type(unit)=="number" and type(total)=="number" and total>0 and total<=99999999999 then
            t.unit,t.quoted=unit,total
        end
    end
    local okPrice,why=B.accept(order,unit,total)
    if not shown() then why="Tab closed"
    elseif InCombatLockdown() then why="Combat"
    elseif db.preview then why="Test mode"
    elseif item~=order.id then why="Item changed"
    elseif GetTime()>deadline then why="Expired"
    elseif okPrice and total>GetMoney() then why="Insufficient funds" end
    local n,cap=limits()
    if n~=order.limit or cap~=order.cap or db.averagePrice~=order.average or
        skipSingle(order.id,order) then why="Limits changed" end
    if why or not okPrice then
        local msg=why or "Invalid quote"
        if why=="Over average cap" or why=="Over unit cap" then
            msg=B.capNotice(order,unit,total)
        elseif why=="Price rose" then msg="Price rose. Strict mode skipped it."
        elseif why=="Lower / mixed risk" then msg="Mixed quote skipped in strict mode." end
        finish("Quote rejected. Updating offers...",true,why or "Invalid quote","|cffff905f"..msg.."|r")
        return
    end
    order.total=total
    active("sent",9)
    db.review[order.owner]=true
    if t then t.confirm=B.clock() end
    local ok,accepted=pcall(A.ConfirmCommoditiesPurchase,order.id,order.q)
    if (not ok or accepted==false) and phase=="sent" then
        active("quote",1)
        finish("Confirmation blocked. No retry sent.",false,"Blocked")
    elseif phase=="sent" then
        status("Waiting for purchase result...")
        p.buy:SetText("Purchasing...")
    end
end
local function bought()
    if phase~="sent" or not order then return end
    local boughtOrder=order
    finish("Bought. Updating offers...",true,"Bought")
    local h=boughtOrder.log
    boughtOrder.name=itemName(boughtOrder.id)
    table.insert(h,1,{id=boughtOrder.id,name=boughtOrder.name,t=D.now(),q=boughtOrder.q,total=boughtOrder.total})
    flashPurchase(h[1])
    if #h>100 then table.remove(h) end
    hOffset=0
    D.say("Bought "..boughtOrder.q.." x "..boughtOrder.name.." for "..B.money(boughtOrder.total)..".")
    updateHistory()
end
-- Override only inside Better Buy Multiple. Bindings never modify the player's saved keys.
local owner=CreateFrame("Frame")
bind=function()
    if InCombatLockdown() then return end
    ClearOverrideBindings(owner)
    if shown() then
        SetOverrideBindingClick(owner,true,db.refreshKey,"DarnastBBMRefresh","LeftButton")
        SetOverrideBindingClick(owner,true,db.buyKey,"DarnastBBMInput","LeftButton")
    end
end
local function checkHint(t)
    local check=scan.checks[t.id]
    GameTooltip:AddLine(" ")
    local cap=db.caps[t.id]
    if cap then
        local q,amount=B.limits(cap.q,cap.g,cap.s,cap.c)
        if q then GameTooltip:AddDoubleLine(db.averagePrice and "Max average" or "Max unit",B.money(amount)) end
        if cap.bulk==true then
            if not q or q<2 then
                GameTooltip:AddLine("Raise max quantity to 2+ or untick Bulk Sniping.",1,.72,.25)
            elseif held(t.id,GetTime()) then
                GameTooltip:AddLine("Single skipped. Waiting for 2+ within your cap.",1,.72,.25)
            else
                GameTooltip:AddLine("Bulk Sniping requires 2+ units within your cap.",.5,.8,1)
            end
        end
    end
    if scan.min[t.id] then GameTooltip:AddDoubleLine("Last low",B.money(scan.min[t.id])) end
    if not check then
        GameTooltip:AddLine(scan.seen[t.id] and "Waiting for a price" or "Monitoring off",.75,.8,.85)
        return
    end
    local now=GetTime()
    GameTooltip:AddDoubleLine("Last scan with price",string.format("%.2fs ago",now-check.last))
    if check.gap then
        GameTooltip:AddDoubleLine("Last interval",string.format("%.2fs",check.gap))
        GameTooltip:AddDoubleLine("Mean interval",string.format("%.2fs",check.mean))
    end
    GameTooltip:AddLine(check.lows and "Price trend compares median lows every 10s."
        or "Price trend compares up to 100 units every 10s, skipping tiers below 3 units.",.85,.85,.85,true)
    if live and (check.passed or 0)>=2 then
        GameTooltip:AddLine("Passed over twice. Higher priority if still in range.",1,.82,.3)
    end
    if pendingPrice(t.id) then
        GameTooltip:AddLine(checking()==t.id and "Checking available units." or "Waiting for a quantity check.",1,.71,.25)
    elseif check.missing then GameTooltip:AddLine("No price in the latest reply.",1,.74,.38)
    elseif not scan.min[t.id] then GameTooltip:AddLine("Waiting for a fresh price.",.75,.8,.85)
    elseif stale(now,check) then GameTooltip:AddLine("Older observation",1,.74,.38) end
    if prepared or paused() then
        if item and item~=t.id then
            GameTooltip:AddLine("Checks paused for "..itemName(item)..".",1,.82,.3)
            GameTooltip:AddLine("The next scan checks prices again.",.8,.8,.8)
        else
            GameTooltip:AddLine("Monitoring paused for this deal.",.8,.8,.8)
        end
    end
end
local function hint(t)
    if t.id then
        GameTooltip:SetOwner(t,"ANCHOR_RIGHT")
        GameTooltip:SetItemByID(t.id)
        if t.low then checkHint(t) end
        local h=t.entry
        if h then
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine(h.name.."   x"..h.q,1,.82,.33)
            GameTooltip:AddDoubleLine("Purchased",D.realmDate("%d %b   %H:%M:%S",h.t))
            GameTooltip:AddDoubleLine("Average per unit",B.money(math.floor(h.total/h.q+.5)))
            GameTooltip:AddDoubleLine("Total",B.money(h.total))
            GameTooltip:Show()
        end
        GameTooltip:Show()
    end
end
local function wheelHistory(_,delta)
    if B.wheel(delta) then return end
    hOffset=scroll(p.hist,#log(),hOffset,delta)
    updateHistory()
end
local function wheelBook(_,delta)
    if B.wheel(delta) then return end
    offset=scroll(p.rows,#(listing and results or offers or {}),offset,delta)
    if not paused() then redraw() end
end
function B.wheel(delta)
    local key=(IsAltKeyDown() and "ALT-" or "")..(IsControlKeyDown() and "CTRL-" or "")..(IsShiftKeyDown() and "SHIFT-" or "")..(delta>0 and "MOUSEWHEELUP" or "MOUSEWHEELDOWN")
    if key==db.buyKey then buy("Wheel") return true end
    if key==db.refreshKey then refresh() return true end
end
-- Shared by manual typing and item links. A new search must never leave the
-- previous commodity armed, even if the old search completes afterwards.

local function indexOf(id)
    for n,v in ipairs(db.watch) do if v==id then return n end end
end
local function enterEditor()
    if B.recording then B.stats.follow=nil end
    reset()
    editing=true
    setLive(false)
    p.editor:Show()
    p.live:Disable()
end
local function editSearch(name)
    if paused() or poll.review then return end
    enterEditor()
    editID=nil
    if name then p.search:SetText(name) end
    p.editName:SetText("Find a commodity")
    p.form:Hide()
    status("Press Enter, then choose a result.")
    redraw()
end
beginEdit=function(id)
    if not shown() or paused() or poll.review or not id then return end
    if not indexOf(id) and #db.watch>=10 then
        status("Remove a row first. Limit 10.")
        return
    end
    enterEditor()
    editID=id
    local c=db.caps[id] or {}
    local name=itemName(id)
    p.search:SetText(name)
    p.search:ClearFocus()
    p.editName:SetText(name)
    p.form:Show()
    p.qty:SetText(c.q or "")
    p.gold:SetText(c.g or "")
    p.silver:SetText(c.s or "")
    p.copper:SetText(c.c or "")
    p.bulk:SetChecked(c.bulk==true)
    p.remove:SetShown(indexOf(id)~=nil)
    p.qty:SetFocus()
    p.qty:HighlightText()
    status("Save to enable this commodity.")
    redraw()
end
discard=function(force)
    if paused() then return end
    for _,e in ipairs(edits) do e:ClearFocus() end
    editID,editing=nil,nil
    reset()
    p.editor:Hide()
    p.live:Enable()
    p.search:SetText("")
    rebuild()
    setLive(true)
    if force or live then refresh("edit") else status("Press Refresh to scan.") redraw() end
end
local function save()
    if not editID or paused() or not editing then return end
    local c={q=p.qty:GetText(),g=p.gold:GetText(),s=p.silver:GetText(),c=p.copper:GetText(),enabled=true}
    local q,cap=B.limits(c.q,c.g,c.s,c.c)
    if not q then status(cap) return end
    if p.bulk:GetChecked() then c.bulk=true end
    if not indexOf(editID) then
        if #db.watch>=10 then status("Only ten commodities can be saved.") return end
        table.insert(db.watch,editID)
    end
    db.favoriteNames[editID]=itemName(editID)
    db.caps[editID]=c
    discard()
end
local function remove()
    if not editing or paused() then return end
    local pos=indexOf(editID)
    if not pos then return end
    table.remove(db.watch,pos)
    db.caps[editID],db.favoriteNames[editID]=nil,nil
    discard()
end
local function search()
    if paused() or poll.review or not shown() or phase=="browse" then return end
    local text=p.search:GetText():match("^%s*(.-)%s*$")
    editSearch()
    if text=="" then status("Type a name or Shift-click an item.") return end
    if not D.ready() or D.busy or usage(GetTime())>=99 then status("AH busy. Press Search again.") return end
    p.search:ClearFocus()
    listing=true
    active("browse",6)
    table.insert(poll.times,GetTime())
    lookup=text:lower()
    status("Searching for commodities...")
    redraw()
    local ok,ret=pcall(A.SendBrowseQuery,{searchString=text,sorts={},filters={},itemClassFilters={}})
    if not ok or ret==false then failScan("Search unavailable.") end
end
local function matches()
    if not shown() or not editing or not listing or phase~="browse" then return end
    local rows,pending={},false
    for _,r in ipairs(A.GetBrowseResults() or {}) do
        local k=r.itemKey
        local info=k and A.GetItemKeyInfo(k)
        if not info or not info.itemName then pending=true
        elseif info.isCommodity and info.itemName:lower():find(lookup,1,true) then
            rows[#rows+1]={id=k.itemID,name=itemName(k.itemID,info.itemName),q=r.totalQuantity or 0}
        end
    end
    table.sort(rows,function(a,b) return a.name<b.name end)
    results=rows
    if pending and deadline and GetTime()<deadline-.5 then C_Timer.After(.25,matches)
    else
        active(nil)
        status(#rows>0 and "Select a result on the right." or "No commodity found. Search again.")
    end
    redraw()
end
local function canFill()
    if not shown() or poll.review or paused() or not IsShiftKeyDown() or IsControlKeyDown() then return false end
    local focus=GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus()
    if focus and focus~=p.search then
        for _,edit in ipairs(edits) do if edit==focus then return true end end
        return false
    end
    return true
end
local function fillItem(link,tooltipName)
    if not canFill() or type(link)~="string" then return end
    if issecretvalue and issecretvalue(link) then return end
    local id=tonumber(link:match("|Hitem:(%d+)") or link:match("^item:(%d+)"))
    if not id then return end
    local name=link:match("|h%[(.-)%]|h") or tooltipName
    if not name and C_Item and C_Item.GetItemNameByID then name=C_Item.GetItemNameByID(id) end
    if not name or name=="" then return end
    name=name:gsub("|A.-|a",""):gsub("|T.-|t",""):gsub("|c%x%x%x%x%x%x%x%x",""):gsub("|r",""):match("^%s*(.-)%s*$")
    if name=="" then return end
    if editing and not editID and not phase and not listing and p.search:GetText()==name then return end
    editSearch(name)
    if db.preview then B.trace("ITEM LINK","id="..id.." filled search only") end
    -- Focus after the source button finishes its own link handling.
    C_Timer.After(0,function()
        if shown() and not item and not phase and not listing and p.search:GetText()==name then
            local focus=GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus()
            if not focus or focus==p.search then p.search:SetFocus() end
        end
    end)
end
local function clickedItem(link)
    if not shown() or not IsShiftKeyDown() then return end
    local ok,err=pcall(fillItem,link)
    if not ok then B.trace("ERROR item link",err) end
end
local function installLookup()
    -- Listen to standard item links without overriding Blizzard's handlers.
    if ChatFrameUtil and ChatFrameUtil.InsertLink then
        hooksecurefunc(ChatFrameUtil,"InsertLink",clickedItem)
    elseif ChatEdit_InsertLink then
        hooksecurefunc(_G,"ChatEdit_InsertLink",clickedItem)
    end
    if HandleModifiedItemClick then hooksecurefunc(_G,"HandleModifiedItemClick",clickedItem) end
    -- Some profession icons skip the standard link path when Alt is held.

    p:SetScript("OnEvent",function(_,event,button)
        if event~="GLOBAL_MOUSE_DOWN" or button~="LeftButton" or not IsAltKeyDown()
            or not canFill() or (p.IsMouseOver and p:IsMouseOver()) then return end
        local tip=GameTooltip
        if not tip or not tip:IsShown() or not tip.GetItem then return end
        local ok,name,link=pcall(tip.GetItem,tip)
        if ok and link then
            local success,err=pcall(fillItem,link,name)
            if not success then B.trace("ERROR tooltip link",err) end
        end
    end)
end

local function wheel(_,delta) B.wheel(delta) end
-- The animation touches only the Low cell. An unchanged price still pulses
-- once per fresh reply. Redrawing an old row never starts another pulse.
local function lowPulse(tex)
    local anim=tex:CreateAnimationGroup()
    local fade=anim:CreateAnimation("Alpha")
    fade:SetFromAlpha(1)
    fade:SetToAlpha(0)
    fade:SetDuration(.25)
    fade:SetOrder(1)
    anim:SetScript("OnFinished",function() tex:Hide() end)
    return anim
end
local function ageRow(b,now)
    local check=scan.checks[b.id]
    local dim=stale(now,check)
    if dim~=b.dim then
        b.low:SetAlpha(dim and .42 or 1)
        b.trend:SetAlpha(dim and .55 or 1)
        b.dim=dim
    end
    if check and b.lastSeen~=check.last then
        b.lastSeen=check.last
        if b.pulse and not dim and scan.min[b.id] and not b.bg:IsShown() and not b.pending:IsShown() then
            b.pulse:Stop()
            b.glint:Show()
            b.pulse:Play()
        end
    end
end
watchPaint=function()
    local n=#db.watch
    p.watchTitle:SetText("Watchlist   "..n.." / 10")
    p.emptyList:SetShown(n==0)
    p.add:SetEnabled(n<10 and not paused() and not poll.review)
    local now=GetTime()
    p.capLabel:SetText(db.averagePrice and "Max avg" or "Max unit")
    for i,b in ipairs(p.watch) do
        local id=db.watch[i]
        b.id=id
        b:SetShown(id~=nil)
        if id then
            local c=db.caps[id]
            local q,cap=B.limits(c.q,c.g,c.s,c.c)
            local price=scan.min[id]
            local deal=(order or prepared) and (order or prepared).id==id
            local pending=pendingPrice(id)
            if b.paintID~=id or not c.enabled or deal or pending or not price then
                if b.pulse then b.pulse:Stop() b.glint:Hide() end
                if b.paintID~=id or not c.enabled then b.lastSeen=nil end
            end
            if deal then b.bg:SetAlpha(paused() and .68 or 1) end
            b.check:SetChecked(c.enabled)
            b.check:SetEnabled(not paused() and not editing and not poll.review)
            b.bg:SetShown(deal or false)
            b.pending:SetShown(pending)
            ageRow(b,now)
            if b.paintID~=id or b.unknown or b.bulk~=c.bulk then
                local name=itemName(id)
                b.unknown=name=="Item "..id
                b.bulk=c.bulk
                b.name:SetText((c.bulk==true and "|cff80ccffB|r " or "")..name)
            end
            local conflict=needsHigherLimit(id,q)
            if b.qtyValue~=q or b.conflict~=conflict then
                b.qty:SetText(conflict and "|cffffbf481 !|r" or tostring(q or "-"))
                b.conflict=conflict
            end
            if b.capValue~=cap then b.cap:SetText(q and B.coins(cap) or "-") end
            if b.paintID~=id or b.lowValue~=price or b.enabledValue~=c.enabled then
                b.low:SetText(c.enabled and price and B.coins(price) or "-")
            end
            b.paintID,b.lowValue,b.qtyValue,b.capValue,b.enabledValue=id,price,q,cap,c.enabled
            b:SetAlpha(c.enabled and 1 or .55)
        end
    end
end
local function enable(btn)
    local c=db.caps[btn.row.id]
    if paused() or editing or poll.review then btn:SetChecked(c.enabled) return end
    c.enabled=btn:GetChecked() and true or false
    discard()
end
local function watchList(frame,w,h)
    local f=D.panel(frame,0,0,w,h)
    p.watchTitle=D.text(f,12,13,w-102,"","GameFontNormal")
    p.add=D.button(f,w-82,8,72,"+ Add",function() editSearch("") p.search:SetFocus() end)
    p.emptyList=D.text(f,12,84,w-24,"Click + Add or Shift-click an item to get started.","GameFontHighlightSmall","CENTER")
    p.emptyList:SetWordWrap(true)
    local trend=65
    local price=math.floor(math.min(72,w*.184))
    local qty=math.floor(math.min(36,w*.105))
    local lowX=w-12-trend-5-price
    local x=lowX-price-qty-10
    D.text(f,34,43,x-34,"Item","GameFontNormalSmall")
    D.text(f,x,43,qty,"Qty","GameFontNormalSmall","RIGHT")
    p.capLabel=D.text(f,x+qty+5,43,price,"Max avg","GameFontNormalSmall","RIGHT")
    D.text(f,lowX,43,price,"Low","GameFontNormalSmall","RIGHT")
    D.text(f,w-12-trend,43,trend,"Price trend","GameFontNormalSmall","RIGHT")
    D.fill(f,10,60,w-20,1,.5,.37,.19)
    p.watch={}
    local rh=math.min(33,math.floor((h-98)/10))
    for i=1,10 do
        local b=CreateFrame("Button",nil,f)
        p.watch[i]=b
        b:SetPoint("TOPLEFT",6,-64-rh*(i-1))
        b:SetSize(w-12,rh)
        if i%2==1 then D.fill(b,0,0,w-12,rh,.95,.85,.60,.05) end
        b.bg=D.fill(b,0,0,w-12,rh,.02,.39,.14,.95)
        local y=math.floor((rh-12)/2)
        b.name=D.text(b,28,y,x-37,nil,"GameFontHighlightSmall")
        b.qty=D.text(b,x-6,y,qty,nil,"GameFontHighlightSmall","RIGHT")
        b.cap=D.text(b,x+qty-1,y,price,nil,"GameFontHighlightSmall","RIGHT")
        b.trend=D.text(b,w-18-trend,y,trend,"-","GameFontHighlightSmall","RIGHT")
        b.low=D.text(b,lowX-6,y,price,nil,"GameFontHighlightSmall","RIGHT")
        b.pending=D.fill(b,lowX-6,2,price+2,rh-4,.90,.45,.04,.48)
        b.pending:Hide()
        b.glint=D.fill(b,lowX-6,2,price+2,rh-4,.40,.74,1,.13)
        b.glint:Hide()
        local ok,pulse=pcall(lowPulse,b.glint)
        if ok then b.pulse=pulse end
        b.check=CreateFrame("CheckButton",nil,b,"UICheckButtonTemplate")
        b.check:SetSize(math.min(23,rh),math.min(23,rh))
        b.check:SetPoint("LEFT",1,0)
        b.check.row=b
        b.check:SetScript("OnClick",enable)
        b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight","ADD")
        b:SetScript("OnClick",function(t) beginEdit(t.id) end)
        b:SetScript("OnEnter",hint)
        b:SetScript("OnLeave",function() GameTooltip:Hide() end)
    end
    D.text(f,10,h-26,w-20,"Click to edit   /   Tick to monitor   /   |cff80ccffB|r = Bulk","GameFontDisableSmall","CENTER")
    local editor=D.panel(frame,0,0,w,h)
    p.editor=editor
    editor:SetFrameLevel(f:GetFrameLevel()+8)
    editor:EnableMouse(true)
    editor:Hide()
    p.editName=D.text(editor,16,18,w-32,"","GameFontNormalLarge")
    D.fill(editor,15,49,w-30,1,.5,.37,.19)
    D.text(editor,16,h-63,w-32,"Save enables the item. Cancel discards edits.","GameFontHighlightSmall","CENTER")
    D.button(editor,w-107,h-42,91,"Cancel",function() discard() end)
    local form=CreateFrame("Frame",nil,editor)
    p.form=form
    form:SetAllPoints(editor)
    D.text(form,16,75,w-132,"Max quantity per buy","GameFontNormal")
    p.qty=D.edit(form,w-103,69,81,6,true)
    p.priceLabel=D.text(form,16,117,w-30,"","GameFontNormal")
    local col=math.floor((w-26)/3)
    for i,key in ipairs({"gold","silver","copper"}) do
        local dx=20+(i-1)*col
        p[key]=D.edit(form,dx,143,col-28,i==1 and 7 or 2,true)
        D.text(form,dx+col-23,149,18,B.metal[i])
    end
    edits={p.qty,p.gold,p.silver,p.copper,p.search}
    for i=1,4 do
        local nextBox=edits[i%4+1]
        edits[i]:SetScript("OnTabPressed",function() nextBox:SetFocus() nextBox:HighlightText() end)
        edits[i]:SetScript("OnEnterPressed",save)
        edits[i]:SetScript("OnEscapePressed",function() discard() end)
    end
    local compact=h<350
    p.bulk=CreateFrame("CheckButton",nil,form,"UICheckButtonTemplate")
    p.bulk:SetSize(24,24)
    p.bulk:SetPoint("TOPLEFT",form,"TOPLEFT",14,compact and -174 or -183)
    D.text(form,42,compact and 179 or 188,w-54,"Bulk Sniping","GameFontNormal")
    local function bulkHint(t)
        GameTooltip:SetOwner(t,"ANCHOR_RIGHT")
        GameTooltip:AddLine("Bulk Sniping",1,.82,.3)
        GameTooltip:AddLine("Skip every single. At least two units must be within your price cap.",1,1,1,true)
        GameTooltip:AddLine("Set max quantity to 2 or more. Auto Refresh keeps scanning.",.8,.8,.8,true)
        GameTooltip:Show()
    end
    p.bulk:SetScript("OnEnter",bulkHint)
    p.bulk:SetScript("OnLeave",function() GameTooltip:Hide() end)
    if not compact then
        D.text(form,16,213,w-32,"Skip all singles. Set max quantity to 2 or more.","GameFontHighlightSmall"):SetWordWrap(true)
    end
    p.save=D.button(form,16,compact and 201 or 249,w-32,"Save and enable",save)
    p.remove=D.button(form,16,h-42,106,"Remove",remove)
    p.search:SetScript("OnEscapePressed",function() if editing then discard() else p.search:ClearFocus() end end)
end
local events=[[AUCTION_HOUSE_BROWSE_RESULTS_UPDATED AUCTION_HOUSE_BROWSE_RESULTS_ADDED
    COMMODITY_SEARCH_RESULTS_UPDATED COMMODITY_SEARCH_RESULTS_ADDED COMMODITY_PRICE_UPDATED
    COMMODITY_PRICE_UNAVAILABLE COMMODITY_PURCHASE_FAILED COMMODITY_PURCHASE_SUCCEEDED
    AUCTION_HOUSE_THROTTLED_SYSTEM_READY AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED
    AUCTION_HOUSE_THROTTLED_MESSAGE_SENT AUCTION_HOUSE_THROTTLED_MESSAGE_QUEUED
    UI_ERROR_MESSAGE ADDON_ACTION_BLOCKED ADDON_ACTION_FORBIDDEN AUCTION_HOUSE_BROWSE_FAILURE]]
local function tick(now)
    if poll.notice and now>=poll.untilTime then
        poll.notice,poll.untilTime=nil,nil
        if not phase and not prepared then redraw() end
    end
    indicator(now)
    if now>=(p.ageAt or 0) then
        p.ageAt=now+.25
        for _,b in ipairs(p.watch) do
            if b.id and scan.seen[b.id] then
                ageRow(b,now)
                local check=scan.checks[b.id]
                if check and not paused() and not editing then
                    B.sampleTrend(check,now)
                    if b.trendLabel~=check.label then
                        b.trendLabel=check.label
                        b.trend:SetText(check.label or "-")
                    end
                end
                if GameTooltip.IsOwned and GameTooltip:IsOwned(b) then hint(b) end
            end
        end
    end
    if B.recording then B.paintLog(now,p.health.state,#poll.times,live,phase,prepared~=nil) end
    if prepared and not live and now-observed>30 then
        if not phase then reset() redraw() status("Offer expired. Press Refresh.") end
    elseif p.dealItem and p.repeatAt and now>=p.repeatAt then
        p.repeatAt=now+3
        playDealSound(p.bulkDeal)
    end
end
local function build(ah)
    local w=math.max(735,math.floor(ah:GetWidth()-14))
    local h=math.max(350,math.floor(ah:GetHeight()-36))
    p=D.panel(ah,7,34,w,h)
    p:SetBackdropColor(.045,.033,.027,1)
    -- Pin the bottom edge above the tab strip even if the AH resizes.
    p:SetPoint("BOTTOMRIGHT",ah,"BOTTOMRIGHT",-7,2)
    p:Hide()
    p:SetFrameLevel(ah:GetFrameLevel()+10)
    p:EnableMouse(true)
    p:EnableMouseWheel(true)
    p:SetScript("OnMouseWheel",wheel)
    p:SetScript("OnUpdate",function()
        local now=GetTime()
        if scan.recheck then
            local id=scan.recheck
            scan.recheck=nil
            handleBook(id,true)
        end
        if deadline then checkTimeout(now) end
        if scan.more then moreResults(now) end
        if scan.job or (live and not prepared and not phase and now>=nextLive) then service(now) end
        if now>=(p.tickAt or 0) then
            p.tickAt=now+.1
            tick(now)
        end
    end)
    p:SetScript("OnShow",function()
        D.register(bus,events)
        D.register(p,"GLOBAL_MOUSE_DOWN")
        bind()
        B.resumeLog(ah)
        reset()
        editing,editID=nil,nil
        p.editor:Hide()
        p.search:SetText("")
        poll.review=db.review[character()]
        lock(false)
        rebuild()
        updateHistory()
        indicator(GetTime())
        setLive(true)
        redraw()
        refresh("return")
    end)
    p:SetScript("OnHide",function()
        B.closeLog()
        -- Purchase result events are shared and have no reliable order token.
        -- Never attribute another tab's receipt to an unresolved transaction.
        if paused() then finish("Tab closed.",false,phase=="sent" and "Unconfirmed" or "Cancelled") end
        reset()
        setLive(false)
        bind()
        for event in events:gmatch("%S+") do bus:UnregisterEvent(event) end
        p:UnregisterEvent("GLOBAL_MOUSE_DOWN")
        p.health.busySince,p.health.dropUntil,p.health.hover=nil,nil,nil
        for _,e in ipairs(edits) do e:ClearFocus() end
    end)
    local left=math.floor(w*.285)
    -- Keep enough space for the deal signal on compact auction frames.
    local mid=math.min(math.floor(w*.392)+30,w-left-226)
    local right=w-left-mid-32
    local x=left+16
    p.search=D.edit(p,20,11,w-549,96,false)
    p.live=CreateFrame("CheckButton",nil,p,"UICheckButtonTemplate")
    p.live:SetPoint("TOPLEFT",p,"TOPLEFT",w-520,-7)
    p.live:SetScript("OnClick",function(t)
        if paused() then t:SetChecked(db.liveEnabled) return end
        db.liveEnabled=t:GetChecked() and true or false

        setLive(true)
        if not live then scan.revisit=nil end
        if live then nextLive=GetTime()
        elseif scan.job=="cycle" and not scan.manual then scan.job=nil end
        redraw()
    end)
    D.text(p,w-487,17,99,"Auto Refresh","GameFontNormal")
    p.health=CreateFrame("Frame",nil,p)
    p.health:SetPoint("TOPLEFT",w-387,-11)
    p.health:SetSize(67,24)
    p.health.label=D.text(p.health,0,6,67,"","GameFontHighlightSmall","CENTER")
    p.health:EnableMouse(true)
    p.health:SetScript("OnEnter",function(t) t.hover=true indicator(GetTime(),true) end)
    p.health:SetScript("OnLeave",function(t) t.hover=nil GameTooltip:Hide() end)
    indicator(GetTime())
    p.search:SetScript("OnEnterPressed",search)
    p.search:SetScript("OnTextChanged",function(_,user)
        if user then editSearch() end
    end)
    p.searchButton=D.button(p,w-319,11,74,"Search",search)
    p.refresh=D.button(p,w-241,11,78,"Refresh",refresh,"DarnastBBMRefresh")
    D.button(p,w-159,11,76,"Settings",function() if category then Settings.OpenToCategory(category:GetID()) end end)
    p.logs=D.button(p,w-79,11,67,"Logs",function()
        B.toggleLog(ah)
    end)

    local hist=D.panel(p,9,46,left,h-57)
    D.text(hist,11,12,left-22,"Purchases","GameFontNormal")
    D.text(hist,11,13,left-22,"Newest first","GameFontDisableSmall","RIGHT")
    local width=left-22
    local moneyW=math.floor((width-70)/2)
    local nameW=width-2*moneyW-42
    local function columns(parent,x,y,font)
        return D.text(parent,x,y,nameW,nil,font),
               D.text(parent,x+nameW+2,y,36,nil,font,"RIGHT"),
               D.text(parent,x+nameW+40,y,moneyW,nil,font,"RIGHT"),
               D.text(parent,x+nameW+42+moneyW,y,moneyW,nil,font,"RIGHT")
    end
    local title,num,unit,total=columns(hist,11,36,"GameFontNormalSmall")
    title:SetText("Item")
    num:SetText("Qty")
    unit:SetText("Avg. unit")
    total:SetText("Total")
    p.empty=D.text(hist,11,68,left-22,"No purchases yet.","GameFontDisableSmall")
    p.hist={}
    hist:EnableMouseWheel(true)
    hist:SetScript("OnMouseWheel",wheelHistory)
    for i=1,math.floor((h-122)/24) do
        local b=CreateFrame("Button",nil,hist)
        b:SetPoint("TOPLEFT",7,-55-(i-1)*24)
        b:SetSize(left-14,24)
        if i%2==1 then D.fill(b,0,0,left-14,24,.95,.85,.60,.045) end
        b.flash=D.fill(b,0,0,left-14,24,1,.23,.58,.46)
        b.flash:Hide()
        b.name,b.qty,b.unit,b.total=columns(b,4,6,"GameFontHighlightSmall")

        b.icon=b:CreateTexture(nil,"ARTWORK")
        b.icon:SetPoint("TOPLEFT",6,-2)
        b.icon:SetSize(20,20)
        b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight","ADD")
        b:SetScript("OnClick",function(t) if not paused() then beginEdit(t.id) end end)
        b:SetScript("OnEnter",hint)
        b:SetScript("OnLeave",function() GameTooltip:Hide() end)
        b:EnableMouseWheel(true)
        b:SetScript("OnMouseWheel",wheelHistory)
        p.hist[i]=b
    end

    local middle=CreateFrame("Frame",nil,p)
    middle:SetPoint("TOPLEFT",x,-46)
    middle:SetSize(mid,h-57)
    watchList(middle,mid,h-57)
    local center=D.panel(p,x+mid+7,46,right,h-57)
    local by=h-120
    local compact=h<445
    local top=compact and 116 or 162
    p.icon=center:CreateTexture(nil,"ARTWORK")
    p.icon:SetPoint("TOPLEFT",12,-12)
    p.icon:SetSize(32,32)
    local tip=CreateFrame("Frame",nil,center)
    tip:SetAllPoints(p.icon)
    tip:EnableMouse(true)
    tip:SetScript("OnEnter",function(t) t.id=p.icon.id hint(t) end)
    tip:SetScript("OnLeave",function() GameTooltip:Hide() end)
    p.item=D.text(center,50,13,right-60,nil,"GameFontNormal")
    p.count=D.text(center,50,33,right-60,nil,"GameFontHighlightSmall")
    D.fill(center,11,53,right-22,1,.5,.37,.19)
    D.text(center,13,62,66,"Quantity","GameFontNormalSmall")
    p.take=D.text(center,79,62,right-92,"-",nil,"RIGHT")
    D.text(center,13,82,66,"Est. total","GameFontNormalSmall")
    p.spend=D.text(center,79,82,right-92,"-",nil,"RIGHT")
    p.limitInfo=D.text(center,9,102,right-18,"","GameFontHighlightSmall","CENTER")
    local book=D.panel(center,6,top,right-12,by-top-38)
    p.note=D.text(center,9,compact and by-54 or 122,right-18,"","GameFontHighlightSmall","CENTER")
    p.note:SetWordWrap(not compact)
    if compact then book:SetHeight(by-top-58) end
    -- No disabled-button gap. The binding is scoped to this tab and has
    -- no pointer hit area. An idle gesture is discarded in the same call.
    p.input=CreateFrame("Button","DarnastBBMInput",p)
    p.input:SetSize(1,1)
    p.input:SetPoint("TOPLEFT",p,"TOPLEFT",0,0)
    p.input:EnableMouse(false)
    p.input:SetScript("OnClick",function() buy("Bind") end)
    p.buy=D.button(center,16,by,right-32,"Buy",function(t)
        local down=t.downPlan
        t.downPlan=nil
        if down and (not prepared or down.id~=prepared.id or down.q~=prepared.q or
            down.total~=prepared.total or down.cap~=prepared.cap or down.limit~=prepared.limit or
            down.average~=prepared.average) then
            status("Offer changed. Click again.")
            return
        end
        buy("Click")
    end,"DarnastBBMBuy")
    p.buy:HookScript("OnMouseDown",function(t) t.downPlan=prepared end)
    p.buy:SetHeight(30)
    p.shortKeys=right<235
    p.keys=D.text(center,10,by+40,right-20,"","GameFontNormalSmall","CENTER")

    buildDealSignal(center,right,by)
    right=right-12
    p.col1=D.text(book,13,13,right-91,"Unit price","GameFontNormal")
    p.col2=D.text(book,right-82,13,69,"Available","GameFontNormal","RIGHT")
    book:EnableMouseWheel(true)
    book:SetScript("OnMouseWheel",wheelBook)
    p.rows={}
    for i=1,math.max(1,math.floor((by-top-(compact and 118 or 98))/20)) do
        local b=CreateFrame("Button",nil,book)
        b:SetPoint("TOPLEFT",8,-35-20*(i-1))
        b:SetSize(right-16,20)
        if i%2==1 then D.fill(b,0,0,right-16,20,.95,.85,.60,.045) end
        b.bg=D.fill(b,0,0,right-16,20,.02,.39,.14,.95)
        b.stripe=D.fill(b,0,0,3,20,.32,1,.45)
        b.left=D.text(b,6,3,right-91,nil,"GameFontHighlightSmall")
        b.right=D.text(b,right-85,3,62,nil,"GameFontHighlightSmall","RIGHT")
        b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight","ADD")
        b:SetScript("OnClick",function(t) if t.result then beginEdit(t.result.id) end end)
        b:EnableMouseWheel(true)
        b:SetScript("OnMouseWheel",wheelBook)
        p.rows[i]=b
    end
    p.pages=D.text(book,12,by-top-(compact and 79 or 59),right-24,"","GameFontNormalSmall","CENTER")
    if by-top<135 then p.pages:Hide() end
    installLookup()
end

local function position(ah)
    if not tab or InCombatLockdown() then return end
    local buyTab=_G.DarnastBetterBuyTab or _G.DarnastBetterBuyFallback or ah.BuyTab or (ah.Tabs and ah.Tabs[1])
    local sell=ah.SellTab or (ah.Tabs and ah.Tabs[2])
    tab:ClearAllPoints()
    if buyTab and sell and sell~=buyTab then
        tab:SetPoint("TOPLEFT",buyTab,"TOPRIGHT",3,0)
        sell:ClearAllPoints()
        sell:SetPoint("TOPLEFT",tab,"TOPRIGHT",3,0)
    else
        tab:SetPoint("TOPLEFT",ah,"BOTTOMLEFT",98,-2)
    end
end
local function attach()
    local ah=AuctionHouseFrame
    if not ah or not D.open or not A then return end
    if tab then position(ah) return end
    build(ah)
    -- Let Auctionator's tab library run its normal display-mode transitions.
    -- A visible proxy beside Buy keeps the native tab IDs and ordering intact.
    local l=LibStub and LibStub("LibAHTab-1-0",true)
    if l and l.CreateTab and ah.Tabs and pcall(l.CreateTab,l,"DarnastBetterBuyMultiple",p,"Better Buy Multiple",windowTitle) then
        lib=l
        local proxy=l:GetButton("DarnastBetterBuyMultiple")
        proxy:SetAlpha(0)
        proxy:EnableMouse(false)
        proxy:SetWidth(1)
    end
    -- Forever's display-mode template registers on its parent during OnLoad.
    -- Isolate that registration so Better Buy Multiple cannot close itself when clicked.
    local host=CreateFrame("Frame",nil,ah)
    host.Tabs={}
    host:SetSize(1,1)
    host:SetPoint("TOPLEFT",ah,"BOTTOMLEFT",0,0)
    host:EnableMouse(false)
    local ok,b=pcall(CreateFrame,"Button","DarnastBetterBuyMultipleTab",host,"AuctionHouseFrameDisplayModeTabTemplate")
    if not ok then b=CreateFrame("Button","DarnastBetterBuyMultipleFallback",host,"CharacterFrameTabButtonTemplate") end
    tab=b
    tab:SetText("Better Buy Multiple")
    if PanelTemplates_TabResize then PanelTemplates_TabResize(tab,18,nil,137) end
    position(ah)
    tab:SetScript("OnClick",function()
        if not shown() then open() end
    end)
    if PanelTemplates_DeselectTab then PanelTemplates_DeselectTab(tab) end
    p:HookScript("OnShow",function() if PanelTemplates_SelectTab then PanelTemplates_SelectTab(tab) end end)
    p:HookScript("OnHide",function() if PanelTemplates_DeselectTab then PanelTemplates_DeselectTab(tab) end end)
    if not lib and ah.SetDisplayMode then
        hooksecurefunc(ah,"SetDisplayMode",function() if p:IsShown() then p:Hide() end end)
    end
    for _,t in ipairs(ah.Tabs or {}) do
        if t~=tab then
            t:HookScript("OnClick",function(clicked)
                if clicked~=tab and p:IsShown() then p:Hide() end
            end)
        end
    end
end
open=function()
    if not D.open then D.say("Visit the auction house to use Better Buy Multiple.") return end
    if not tab then attach() end
    if not tab then return end
    if shown() then return end
    if lib then lib:SetSelected("DarnastBetterBuyMultiple")
    else
        local ah=AuctionHouseFrame
        if ah.SetDisplayMode then ah:SetDisplayMode({}) ah.displayMode=nil end
        for _,t in ipairs(ah.Tabs or {}) do if PanelTemplates_DeselectTab then PanelTemplates_DeselectTab(t) end end
        if ah.SetTitle then ah:SetTitle(windowTitle) end
        p:Show()
    end
end
local function options(panel)
    D.text(panel,16,50,460,"Click a binding, then press a key or scroll over the button.")
    D.text(panel,16,70,460,"Only active in Better Buy Multiple. Escape cancels a change.")
    local capture
    local buttons={}
    local function done()
        if capture then capture:EnableKeyboard(false) capture=nil end
        for key,b in pairs(buttons) do b:SetText(B.keyName(db[key])) end
    end
    local function assign(btn,key)
        if capture~=btn then return end
        if key=="ESCAPE" then done() return end
        if key:match("^[LR]SHIFT$") or key:match("^[LR]ALT$") or key:match("^[LR]CTRL$") then return end
        key=(IsAltKeyDown() and "ALT-" or "")..(IsControlKeyDown() and "CTRL-" or "")..(IsShiftKeyDown() and "SHIFT-" or "")..key
        if key~=db.buyKey and key~=db.refreshKey then db[btn.field]=key end
        done()
        bind()
        if p then redraw() end
    end
    for i,key in ipairs({"refreshKey","buyKey"}) do
        local y=96+(i-1)*33
        D.text(panel,16,y+6,120,i==1 and "Refresh" or "Buy","GameFontNormal")
        local b=D.button(panel,150,y,230,"",function(t)
            done()
            capture=t
            t:SetText("Press a key...")
            t:EnableKeyboard(true)
            t:SetPropagateKeyboardInput(false)
        end)
        b.field=key
        buttons[key]=b
        b:SetScript("OnKeyDown",assign)
        b:EnableKeyboard(false)
        b:EnableMouseWheel(true)
        b:SetScript("OnMouseWheel",function(t,d) assign(t,d>0 and "MOUSEWHEELUP" or "MOUSEWHEELDOWN") end)
    end
    panel:SetScript("OnHide",done)
    local test=CreateFrame("CheckButton",nil,panel,"UICheckButtonTemplate")
    test:SetPoint("TOPLEFT",12,-164)
    test:SetChecked(db.preview)
    test:SetScript("OnClick",function(t)
        if paused() then t:SetChecked(db.preview) D.say("Wait for the current order to finish.") return end
        if db.preview then B.trace("TEST","disabled") end
        db.preview=t:GetChecked() and true or false
        if B.recording then B.stats.watches,B.stats.follow={},nil end
        if db.preview then
            B.trace("TEST","enabled. Purchases disabled.")
            if item and p then
                local q,cap=limits()
                B.trace("SELECTED","id="..item.." maxQty="..tostring(q).." maxUnit="..tostring(cap))
            end
        end
        if p then redraw() end
    end)
    D.text(panel,48,174,415,"Test mode (calculate only, never place a new order)")
    D.text(panel,16,201,485,"One gesture can spend gold. Each new order reuses both limits.","GameFontNormal")
    D.button(panel,16,228,160,"Reset bindings",function()
        B.keys(db,true)
        done() bind() if p then redraw() end
    end)
    D.button(panel,188,228,136,"View test log",B.logWindow)
    D.button(panel,335,228,130,"Clear test log",B.clearLog)
    local policy=CreateFrame("CheckButton",nil,panel,"UICheckButtonTemplate")
    policy:SetPoint("TOPLEFT",12,-254)
    policy:SetChecked(db.averagePrice)
    policy.field="averagePrice"
    D.text(panel,46,257,455,"Maximum average price (default)   /   Untick for strict pricing","GameFontNormal")
    D.text(panel,46,274,470,"Some units may cost more if the order average stays within your cap.","GameFontHighlightSmall")
    policy:SetScript("OnClick",function(t)
        if paused() then t:SetChecked(db.averagePrice) D.say("Finish the current order first.") return end
        db.averagePrice=t:GetChecked() and true or false
        poll.notice=nil
        if p then redraw() end
    end)
    D.text(panel,16,303,155,"Auto Refresh (sec)","GameFontNormal")
    local speed=D.edit(panel,175,297,64,5,false)
    speed:SetText(tostring(db.liveInterval))
    local function saveSpeed()
        local value=interval((speed:GetText():gsub(",",".")))
        if not value then D.say("Enter an Auto Refresh interval from 0.60 to 5 seconds.") end
        db.liveInterval=value or db.liveInterval
        speed:SetText(tostring(db.liveInterval))
        speed:ClearFocus()
    end
    speed:SetScript("OnEnterPressed",saveSpeed)
    speed:SetScript("OnEscapePressed",function(t) t:SetText(tostring(db.liveInterval)) t:ClearFocus() end)
    D.button(panel,252,297,78,"Apply",saveSpeed)
    D.button(panel,338,297,116,"Default 0.65",function() speed:SetText("0.65") saveSpeed() end)
    D.text(panel,16,331,485,"0.60 to 5 seconds. Auto Refresh pauses on a deal.","GameFontHighlightSmall")
    D.fill(panel,16,350,450,1,.5,.37,.19)
    D.text(panel,16,357,450,"Deal alerts","GameFontNormalLarge")
    local function toggle(x,y,field,label,w)
        local b=CreateFrame("CheckButton",nil,panel,"UICheckButtonTemplate")
        b:SetPoint("TOPLEFT",x,-y)
        b:SetChecked(db[field])
        b.field=field
        D.text(panel,x+33,y+10,w,label)
        b:SetScript("OnClick",function(t)
            db[field]=t:GetChecked() and true or false
            if shown() then syncDeal() end
        end)
    end
    toggle(12,376,"alertSound","Sound",82)
    toggle(125,376,"alertRepeat","Repeat every 3s",134)
    toggle(295,376,"alertVisual","Label and border",152)
    local function cycle(x,w,field,values)
        D.button(panel,x,410,w,db[field],function(t)
            for i,v in ipairs(values) do
                if v==db[field] then
                    db[field]=values[i%#values+1]
                    t:SetText(db[field])
                    return
                end
            end
        end)
    end
    cycle(16,146,"alertTone",{"Coins","Ready check","Map ping"})
    cycle(170,130,"alertChannel",{"Master","SFX"})
    D.button(panel,309,410,156,"Test sound",function()
        if not playDealSound() then D.say("Could not play the alert. Check your sound settings.") end
    end)
    D.text(panel,16,440,465,"Bulk Sniping uses a different sound for 2+ eligible units.","GameFontHighlightSmall")
    toggle(12,454,"waitForReady","Wait for AH readiness before Buy",435)
    D.text(panel,16,488,485,"Open Logs on the Better Buy Multiple tab to record real purchase timings.","GameFontHighlightSmall")
    done()

    D.text(panel,16,503,485,"With 2+ items, Price trend estimates the change in median scan lows.","GameFontHighlightSmall")
    D.text(panel,16,518,485,"Trends round to 0.1%. A dash alone means no comparison yet.","GameFontHighlightSmall")
    D.text(panel,16,537,485,"Bulk Sniping   /   Click a watchlist row to enable it for that item.","GameFontNormal")
    D.text(panel,16,555,485,"Skip every single. Two or more units within your cap enable Buy.","GameFontHighlightSmall")
    D.text(panel,16,571,485,"Set max quantity to 2 or more. Auto Refresh keeps scanning.","GameFontHighlightSmall")
end
local function init()
    if not B.prepareWatchlist() then return end
    Darnast_BetterBuyWatchDB=Darnast_BetterBuyWatchDB or {caps={},logs={},buyKey="ALT-MOUSEWHEELDOWN",preview=false}
    db=Darnast_BetterBuyWatchDB
    B.keys(db)
    db.caps,db.logs=db.caps or {},db.logs or {}
    db.review=db.review or {}
    db.liveEnabled=db.liveEnabled~=false
    db.averagePrice=db.averagePrice~=false
    db.rotate=nil -- Retire the previous setting, including saved opt-ins.
    db.watch=db.watch or {}
    db.favoriteNames=db.favoriteNames or {}
    db.liveInterval=interval(db.liveInterval) or .65
    db.alertSound=db.alertSound~=false
    db.alertVisual=db.alertVisual~=false
    db.alertRepeat=db.alertRepeat==true
    db.waitForReady=db.waitForReady==true
    if not tones[db.alertTone] then db.alertTone="Coins" end
    if db.alertChannel~="SFX" then db.alertChannel="Master" end
    B.diagnostics(db)
    category=D.options("Better Buy Multiple",options)
    SLASH_DARNASTBBM1="/bbm"
    SlashCmdList.DARNASTBBM=function(s)
        if s=="log" then B.logWindow()
        elseif s=="clearlog" then B.clearLog()
        elseif s=="config" and category then Settings.OpenToCategory(category:GetID())
        else open() end
    end

    D.register(bus,"AUCTION_HOUSE_SHOW AUCTION_HOUSE_CLOSED PLAYER_REGEN_ENABLED PLAYER_REGEN_DISABLED")
    if D.open then C_Timer.After(0,attach) end
end
bus:RegisterEvent("PLAYER_LOGIN")
local function handleEvent(_,e,arg,amount)
    if e=="COMMODITY_PRICE_UPDATED" then quote(arg,amount)
    elseif e=="COMMODITY_PURCHASE_SUCCEEDED" then bought()
    elseif e=="COMMODITY_PRICE_UNAVAILABLE" or e=="COMMODITY_PURCHASE_FAILED" then
        if paused() then
            local unavailable=e=="COMMODITY_PRICE_UNAVAILABLE"
            local note=unavailable and "No quote available" or
                (phase=="sent" and "Failed after confirm" or "Quote request failed")
            finish("No purchase. Refreshing offers...",true,unavailable and "No quote" or "Failed",
                "|cffff905f"..note.."|r")
        end
    elseif e=="COMMODITY_SEARCH_RESULTS_UPDATED" or e=="COMMODITY_SEARCH_RESULTS_ADDED" then
        handleBook(arg)
    elseif e=="AUCTION_HOUSE_THROTTLED_MESSAGE_SENT" then
        if B.recording then B.signal("sent",order) end
    elseif e=="AUCTION_HOUSE_THROTTLED_MESSAGE_QUEUED" then
        if B.recording then B.signal("queue",order) end
    elseif e=="AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED" then
        if B.recording then
            B.stats.drops=B.stats.drops+1
            B.stats.dirty=true
            B.signal("drop",order)
        end
        -- This event is shared across addons. Never infer an order outcome.
        if shown() then p.health.dropUntil=GetTime()+warningDelay end
    elseif e=="AUCTION_HOUSE_THROTTLED_SYSTEM_READY" then
        if B.recording then B.signal("readyAt",order) end
        if p then p.health.busySince=nil end

        if shown() and scan.job then service(GetTime()) end
    elseif e=="AUCTION_HOUSE_BROWSE_FAILURE" and (phase=="browse" or phase=="group") then
        failScan("Browse failed.")
    elseif e=="UI_ERROR_MESSAGE" then
        if B.recording and type(arg)=="number" then
            B.stats.error,B.stats.errorTime=arg,D.now()
            B.stats.sample=0
        end
        if db.preview and shown() then B.trace("UI ERROR",amount or arg) end
    elseif e=="ADDON_ACTION_BLOCKED" or e=="ADDON_ACTION_FORBIDDEN" then
        if db.preview and arg==addon then B.trace(e,amount) end
    elseif e=="AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" or e=="AUCTION_HOUSE_BROWSE_RESULTS_ADDED" then
        if phase=="group" then groupResults(e=="AUCTION_HOUSE_BROWSE_RESULTS_ADDED" and arg or nil)
        else matches() end
    elseif e=="AUCTION_HOUSE_SHOW" then C_Timer.After(0, function()
        if db.preview then
            local ok,err=pcall(attach)
            if not ok then B.trace("ERROR attach",err) D.say("Tab setup failed. See /bbm log.") end
        else attach() end
        C_Timer.After(0,function() if D.open and tab then position(AuctionHouseFrame) end end)
    end)
    elseif e=="AUCTION_HOUSE_CLOSED" then
        if p then p:Hide() end
        bind()
    elseif e=="PLAYER_REGEN_ENABLED" then bind() if D.open and tab then position(AuctionHouseFrame) end
    elseif e=="PLAYER_REGEN_DISABLED" and phase=="quote" then finish("Cancelled in combat.")
    elseif e=="PLAYER_LOGIN" then init() end
end
bus:SetScript("OnEvent",function(...)
    if db and db.preview then
        local ok,err=pcall(handleEvent,...)
        if not ok then B.trace("LUA ERROR",err) D.say("Better Buy Multiple error. See /bbm log.") end
    else handleEvent(...) end
end)
