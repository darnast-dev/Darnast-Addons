local addon,B=...
local D,A=DarnastAddons,C_AuctionHouse
local metadata=(C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
local version=(metadata and metadata(addon,"Version")) or "2.3.0"
local windowTitle="Better Buy v"..version:gsub("^[vV]","")
local bus=CreateFrame("Frame")
local db,p,tab,category,lib,prepared
local item,offers,observed,listing,phase,deadline,order,refreshAt
local offset,hOffset,results=0,0,{}
local live,nextLive=false,0
local lastNative,liveRequest,requestedAt,blockedSince
local redraw,updateHistory,refresh,choose,open,bind
local edits={}
local poll={times={},misses=0,slowUntil=0}
local resultAt,searchMS,queryAt
local favOffset=0
local updateFavorites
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
-- Display the actual throttle, including brief waits. Flash only prolonged waits.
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
    elseif n>=94 then state="Near limit"
    elseif refreshAt then state="Waiting"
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
    if p.waitingInput and not b.busySince and not combat then
        p.waitingInput=nil
        if prepared and not phase then p.note:SetText("AH ready. Press Buy to request a quote.") end
    end
    local alpha=warning and math.floor(now*4)%2==1 and .33 or 1
    if b.alpha~=alpha then b.label:SetAlpha(alpha) b.alpha=alpha end
    if hover or (b.hover and GameTooltip.IsOwned and GameTooltip:IsOwned(b)
            and (b.lastState~=state or b.lastCount~=n or b.lastRate~=db.liveInterval)) then
        b.lastState,b.lastCount,b.lastRate=state,n,db.liveInterval
        GameTooltip:SetOwner(b,"ANCHOR_RIGHT")
        GameTooltip:AddLine("Auction house  -  "..state,1,.82,.3)
        GameTooltip:AddLine("Better Buy item searches in 60s     "..n.." / 100",1,1,1)
        GameTooltip:AddLine("Auto Refresh target     "..db.liveInterval.."s     (~"..math.floor(60/db.liveInterval+.5).."/min)",1,1,1)
        GameTooltip:AddLine("100/min is a local budget. Other addons share the AH.",.8,.8,.8)
        GameTooltip:AddLine("Busy = AH throttle. Waiting = search pending. Ready does not guarantee stock.",.84,.84,.84)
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
    if p then p.note:SetText(s) end
    if db and db.preview then B.trace("STATUS",s) end
end
local function active(s,timeout)
    phase=s
    deadline=s and GetTime()+timeout or nil
    D.busy=s~=nil
end
local function character()
    return D.market().." / "..(UnitName("player") or "")
end
-- A temporary pause must never edit the saved checkbox preference.
local function setLive(on)
    live=on and db.liveEnabled and item~=nil and shown() and not poll.review or false
    D.liveBuy=live
    nextLive=GetTime()
    p.live:SetChecked(db.liveEnabled)
    if db.preview then B.trace("AUTO REFRESH",live and "on" or "paused") end
end
local function paused() return phase=="quote" or phase=="sent" end
-- The deal signal observes completed plans only. It never searches or buys.
local tones={
    Coins=SOUNDKIT and SOUNDKIT.LOOT_WINDOW_COIN_SOUND or 120,
    ["Ready check"]=SOUNDKIT and SOUNDKIT.READY_CHECK or 8960,
    ["Map ping"]=SOUNDKIT and SOUNDKIT.MAP_PING or 3175,
}
local function playDealSound(bulk)
    local play=PlaySound or (C_Sound and C_Sound.PlaySound)
    if not play then return false end
    local tone=bulk and (db.alertTone=="Ready check" and "Map ping" or "Ready check") or db.alertTone
    local ok,played=pcall(play,tones[tone],db.alertChannel)
    return ok and played~=false
end
local function makePulse(edge)
    local group=edge:CreateAnimationGroup()
    local fade=group:CreateAnimation("Alpha")
    fade:SetFromAlpha(1)
    fade:SetToAlpha(.12)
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
    edge:EnableMouse(false)
    edge:SetBackdrop({edgeFile="Interface\\Tooltips\\UI-Tooltip-Border",edgeSize=14})
    edge:SetBackdropBorderColor(.16,1,.32,1)
    edge:Hide()
    p.dealEdge=edge
    -- WoW runs the animation natively. Older clients get a steady green edge.
    local ok,pulse=pcall(makePulse,edge)
    if ok then p.dealPulse=pulse end
    local compact=buyY<345
    p.dealLabel=D.text(center,8,buyY-(compact and 25 or 35),width-16,
        "|TInterface\\COMMON\\Indicator-Green:17:17|t  |cff75ff8bDEAL AVAILABLE|r",
        compact and "GameFontNormal" or "GameFontNormalLarge","CENTER")
    p.dealLabel:Hide()
end
local function showDealVisual(on)
    if p.dealVisible==on then return end
    p.dealVisible=on
    if on then
        p.center:SetBackdropBorderColor(.07,.52,.18,1)
        p.dealLabel:Show()
        p.dealEdge:Show()
        if p.dealPulse then p.dealPulse:Play() end
    else
        if p.dealPulse then p.dealPulse:Stop() end
        p.dealEdge:Hide()
        p.dealLabel:Hide()
        p.center:SetBackdropBorderColor(.89,.69,.39,1)
    end
end
local function clearDeal()
    if not p or not p.dealItem then return end
    p.dealItem,p.dealBulk,p.repeatAt=nil,nil,nil
    if p.dealVisible then showDealVisual(false) end
end
local function syncDeal()
    if not prepared or phase or refreshAt or not shown() or not observed
        or (not live and GetTime()-observed>30) then
        clearDeal()
        return
    end
    local bulk=prepared.bulk and prepared.q>=2 or false
    local fresh=p.dealItem~=item or p.dealBulk~=bulk
    if fresh or (bulk and p.dealQty~=prepared.q) then
        p.dealLabel:SetText("|TInterface\\COMMON\\Indicator-Green:17:17|t  |cff75ff8b"..
            (bulk and ("BULK  x"..prepared.q) or "DEAL AVAILABLE").."|r")
    end
    p.dealItem,p.dealBulk,p.dealQty=item,bulk,prepared.q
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
local function limits()
    return B.limits(p.qty:GetText(),p.gold:GetText(),p.silver:GetText(),p.copper:GetText())
end
local function bulkEnabled(id)
    local c=db.caps[id]
    return c~=nil and c.bulk==true
end
local function setFields()
    local last=db.caps[item] or {}
    p.qty:SetText(last.q or "")
    p.gold:SetText(last.g or "")
    p.silver:SetText(last.s or "")
    p.copper:SetText(last.c or "")
    p.bulk:SetChecked(last.bulk==true)
    p.bulk:SetEnabled(item~=nil and not paused())
    if db.preview and item then
        local q,cap=limits()
        B.trace("RESTORE","id="..item.." maxQty="..tostring(q).." maxUnit="..tostring(cap))
    end
end
local function lock(on)
    for _,e in ipairs(edits) do
        if on then e:ClearFocus() e:Disable() else e:Enable() end
    end
    p.bulk:SetEnabled(item~=nil and not on)
    p.refresh:SetEnabled(not on)
    p.searchButton:SetEnabled(not on)
end
-- Read only a fresh, already sorted snapshot on the existing UI ticker.
local trend={}
local function trendTick(now)
    if paused() or not item or listing then return end
    if trend.at and now-trend.at>15 then
        trend={}
        p.trend:SetText(offers and "Price trend  -" or "")
    end
    if not offers or not observed or now-observed>2 or
        (trend.at and (now-trend.at<10 or observed<=trend.at)) then return end
    local current=B.depthPrice(offers)
    local label="Price trend  "..B.trendText(trend.price,current)
    trend.at,trend.price=now,current
    if label~=trend.label then
        trend.label=label
        p.trend:SetText(label)
    end
end

local function reset()
    if B.recording then
        if item then B.bulkSample(item,false,0) end
        B.stats.follow=nil
    end
    if p then p.waitingInput=nil end
    resultAt,searchMS,queryAt=nil,nil,nil
    poll.notice,poll.untilTime,poll.failedFrame=nil,nil,nil
    prepared,poll.held=nil,nil
    clearDeal()
    poll.stale,poll.misses,poll.recheck,poll.partial=nil,0,nil,nil
    requestedAt,blockedSince=nil,nil
    offers,observed,listing,offset=nil,nil,false,0
    results={}
end
local function finish(note,reload,outcome,notice)
    local cancel=phase=="quote"
    local failed=live and phase=="sent" and outcome=="Failed"
    if order and outcome~="Unconfirmed" then db.review[order.owner]=nil end
    if outcome=="Unconfirmed" then
        poll.review=true
        db.review[order.owner]=true
    end
    local trace=order and order.trace
    if db.preview and phase then B.trace("END "..phase,note) end
    order=nil
    active(nil)
    liveRequest,requestedAt,blockedSince=nil,nil,nil
    if not reload then setLive(false) end
    if cancel and A.CancelCommoditiesPurchase then pcall(A.CancelCommoditiesPurchase) end
    local previous=offers

    reset()
    if trace then B.timingEnd(trace,outcome or "Cancelled",reload) end
    if reload then poll.stale=previous end
    if notice then poll.notice,poll.untilTime=notice,GetTime()+3 end
    refreshAt=reload and shown() and GetTime() or nil
    -- A same-frame query following COMMODITY_PURCHASE_FAILED repeatedly
    -- went silent in live logs. Leave just this search to the next ready frame.
    if failed and refreshAt then poll.failedFrame=refreshAt end
    if refreshAt and not failed then refresh("afterOrder") else status(note) redraw() end
    lock(false)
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
local historyIcons={}
local function historyIcon(id)
    if not id then return end
    if not historyIcons[id] and C_Item and C_Item.GetItemIconByID then
        local tex=C_Item.GetItemIconByID(id)
        if tex and tex~=0 then historyIcons[id]=tex end
    end
    return historyIcons[id]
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
            local tex=historyIcon(h.id)
            b.icon:SetShown(tex~=nil)
            b.name:SetShown(not tex)
            if tex then b.icon:SetTexture(tex) else b.name:SetText(h.name) end
            b.qty:SetText(tostring(h.q))
            b.unit:SetText(B.coins(math.floor(h.total/h.q+.5)))
            b.total:SetText(B.coins(h.total))
        end
    end
end
redraw=function()
    if not p then return end
    local q,cap=limits()
    local book=listing and results or offers or poll.stale or {}
    local name=item and itemName(item)
    local plan=q and offers and B.plan(offers,q,cap)
    local bulk=bulkEnabled(item)
    local limitOne=bulk and q==1
    local held=bulk and B.bulkHold(plan)
    if B.recording and item and offers then
        if resultAt then B.bookSample(item,offers,plan,held)
        else B.bulkSample(item,held,plan and plan.q or 0,offers[1] and offers[1].p) end
    end
    -- A skipped single is display-only. No input path receives a purchase plan.
    if plan and (held~=poll.held or (not held and not prepared)) then offset=0 end
    if held then plan=nil end
    -- Publish a complete order before formatting or painting the price ladder.
    if plan then
        local ownerKey=character()
        plan.bulk,plan.average=bulk,db.averagePrice
        plan.id,plan.name,plan.log,plan.owner=item,name,log(ownerKey),ownerKey
        refreshAt=nil
        if B.recording and not db.preview then
            local same=prepared and prepared.id==item and prepared.q==plan.q and
                prepared.total==plan.total and prepared.average==plan.average and prepared.limit==q and prepared.cap==cap
            plan.detected=same and prepared.detected or resultAt or B.clock()
            plan.armed=same and prepared.armed or B.clock()
            plan.searchMS=same and prepared.searchMS or searchMS
            if same then plan.trace=prepared.trace end
        end
    end
    if poll.held and not held and not phase and offers then
        p.note:SetText(plan and "Ready for your input." or "Check your limits.")
    end
    prepared,poll.held=plan,held
    p.waitingInput=nil
    resultAt=nil
    syncDeal()
    p.col1:SetText(listing and "Choose a commodity" or poll.stale and "Last price" or "Unit price")
    p.col2:SetText(poll.stale and "Old qty" or "Available")
    local count=offers and (offers.available or 0) or 0
    if p.trend.hasBook~=(offers~=nil) then
        p.trend.hasBook=offers~=nil
        p.trend:SetText(offers and (trend.label or "Price trend  -") or "")
    end
    p.count:SetText(listing and (#book.." matches") or (offers and (count.." listed") or poll.stale and "|cffffc354Previous prices|r" or ""))
    offset=math.min(offset,math.max(0,#book-#p.rows))
    for i,b in ipairs(p.rows) do
        local r=book[i+offset]
        b:SetShown(r~=nil)
        if r then
            local faded=poll.stale~=nil
            if b.faded~=faded then b:SetAlpha(faded and .52 or 1) b.faded=faded end
            b.result=listing and r or nil
            local watch=held and i+offset==1
            local eligible=plan~=nil and not listing and not r.own and r.q>0 and r.p>0 and r.p<=cap
            local stripe=eligible and i+offset<=plan.lastRow
            if b.striped~=stripe then b.stripe:SetShown(stripe) b.striped=stripe end
            if b.eligible~=eligible then b.bg:SetShown(eligible) end
            if b.watch~=watch or b.eligible~=eligible or b.price~=r.p or b.own~=r.own or b.title~=r.name then
                if eligible then
                    local price=B.money(r.p)
                    b.left:SetText("|cff9cffab"..price.."|r")
                elseif watch then
                    b.left:SetText("|cffffbf48"..B.money(r.p).."|r")
                else
                    b.left:SetText(listing and r.name or (B.money(r.p)..(r.own and "  *" or "")))
                end
                b.price,b.own,b.title=r.p,r.own,r.name
            end
            if b.eligible~=eligible or b.amount~=r.q then
                b.right:SetText(eligible and ("|cff9cffab"..r.q.."|r") or r.q)
                b.amount=r.q
            end
            b.eligible,b.watch=eligible,watch
        end
    end
    p.pages:SetText(#book>0 and string.format("%d-%d / %d",offset+1,math.min(offset+#p.rows,#book),#book) or "")
    p.needsName=name and name=="Item "..item
    if name and p.search:GetText()=="Item "..item and name~="Item "..item then
        p.search:SetText(name)
        updateFavorites()
        updateHistory()
    end
    p.item:SetText(name or "Select a commodity")
    p.icon:SetTexture(item and C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(item) or 134400)
    p.icon.id=item
    if p.star.id~=item then updateFavorites() end
    p.take:SetText(plan and tostring(plan.q) or "-")
    p.spend:SetText(plan and B.money(plan.total) or "-")
    local waiting=limitOne and "Set max quantity to 2+" or held and (live and "Waiting for 2+" or "Refresh for 2+")
    p.buy:SetText(phase=="quote" and "Checking price..." or phase=="sent" and "Purchasing..." or
        waiting or (db.preview and "Test limits" or (plan and ("Buy "..plan.q) or "Buy")))
    local canTest=db.preview and not bulk and item~=nil and not poll.stale
    p.buy:SetEnabled((plan~=nil or canTest) and phase==nil and not refreshAt)
    p.totalLabel:SetText(db.averagePrice and "Est. total" or "Total price")
    p.priceLabel:SetText(db.averagePrice and "Max average / unit" or "Max unit (strict)")
    p.limitInfo:SetText(poll.review and "Check purchases, then press Refresh." or
        not item and "Search or choose a recent purchase." or not q and cap or
        (poll.notice and not plan and not paused() and GetTime()<poll.untilTime and poll.notice) or
        poll.stale and "Waiting for fresh prices to enable Buy." or
        limitOne and "Raise the limit or untick Bulk Sniping." or
        held and "|cffffbf48One unit within your cap|r" or
        (plan and (live and "Auto Refresh paused  /  "..plan.q.." ready" or
        ("Up to "..q.." at "..B.money(cap)..(db.averagePrice and " avg" or " each"))) or "No eligible offers at this limit."))
    local standard=db.buyKey=="ALT-MOUSEWHEELDOWN" and db.refreshKey=="ALT-MOUSEWHEELUP"
    local key=(standard and "Down" or B.keyName(db.buyKey))..(db.preview and "  Test" or "  Buy")
    p.keys:SetText(waiting and "|cffffbf48Bulk Sniping skips all singles|r" or standard and ("Alt + Wheel     "..key.."   /   Up  Refresh")
        or (key.."   /   "..B.keyName(db.refreshKey).."  Refresh"))
end
local function handleBook(id,recheck)
    if not shown() or poll.review or id~=item or listing or paused() or phase=="browse"
        or (refreshAt and not requestedAt and not offers and poll.misses==0) then return end
    -- The first price-sorted page can already contain a short-lived bargain.
    -- Never rely on unloaded rows or wait for higher price tiers to buy it.
    local received=B.recording and B.clock()
    local rows=D.book(id)
    local partial=rows and A.HasFullCommoditySearchResults and not A.HasFullCommoditySearchResults(id)
    if not rows or (partial and #rows==0) then
        -- A results event can precede a readable first page. Retry the
        -- local read once on the next frame, never send a query for it.
        if requestedAt and not poll.partial then
            poll.partial=true
            poll.recheck=id
            if received then B.stats.partial=B.stats.partial+1 B.stats.dirty=true end
        end
        return
    end
    rows.available=A.GetCommoditySearchResultsQuantity(id)
    if received then
        local s=B.stats
        if recheck then s.rescued=s.rescued+1 end
        if poll.misses>0 then s.recovered=s.recovered+1 end
    end
    poll.partial,poll.recheck=nil,nil
    liveRequest,refreshAt,poll.stale,poll.misses=nil,nil,nil,0
    offers,observed=rows,GetTime()
    if poll.slowUntil>0 then
        poll.slowUntil=0
        nextLive=math.min(nextLive,(requestedAt or observed)+db.liveInterval)
    end
    if received then
        if queryAt then B.followReply(received) end
        resultAt=received
        searchMS=queryAt and (received-queryAt)*1000
        B.stats.latency=searchMS and math.floor(searchMS+.5)
        B.stats.dirty=true
    end
    queryAt=nil
    if db.preview then
        local elapsed=requestedAt and string.format("%.1fms",(observed-requestedAt)*1000) or "external"
        B.trace("RESULT","id="..id.." levels="..#rows.." low="..tostring(rows[1] and rows[1].p)..
            " response="..elapsed.." partial="..tostring(partial))
    end
    requestedAt=nil
    active(nil)
    redraw()
    local info=partial and "Loaded offers only." or "Green rows meet the cap."
    if poll.held then info="|cffffbf48Bulk needs 2+|r" end
    status(D.realmDate("%H:%M:%S").."   "..info)
    if db.preview then
        local q,cap=limits()
        B.trace("LIMITS","maxQty="..tostring(q).." maxUnit="..tostring(cap).." eligible="..(prepared and prepared.q or 0))
        if poll.held then
            B.trace("BULK","Skipped 1 id="..item.." live="..tostring(live))
        elseif live and prepared then B.trace("HOLD","Polling paused for eligible order") end
    end
end
refresh=function(reason)
    if not shown() or paused() or phase=="browse" then return end
    if not item then status("Search for a commodity first.") return end
    reason=type(reason)=="string" and reason or "manual"
    if poll.review then
        if reason~="manual" then status("Purchase unconfirmed. Check mail, then press Refresh.") return end
        db.review[character()],poll.review=nil,nil
        setLive(true)
    end
    if reason=="manual" and not live and db.liveEnabled then setLive(true) end
    if reason=="live" and (prepared or not live) then return end
    local now=GetTime()
    if poll.failedFrame==now then return end
    -- Merge duplicate wheel ticks. A stalled request can be replaced manually.
    if phase=="book" or liveRequest then
        if reason~="manual" or not requestedAt or now-requestedAt<.65 then return end
        if not D.ready() or usage(now)>=99 then return end
        liveRequest=nil
        active(nil)
    end
    local n=usage(now)
    local full=n>=(reason=="live" and 94 or 99)
    if full or not D.ready() then
        if not blockedSince then
            blockedSince=now
            if db.preview then B.trace("WAIT",full and "Search limit" or "AH unavailable or throttled") end
        end
        if reason=="live" then
            nextLive=full and poll.times[1]+60 or now
        elseif not prepared then
            refreshAt=full and poll.times[1]+60 or now
            status(full and "Search limit near. Waiting for a slot..." or "Waiting for the auction house...")
            redraw()
        end
        return
    end
    -- Readiness already paces a busy AH. Only repeated missing replies
    -- warrant extra delay, and a valid result clears it immediately.
    blockedSince,refreshAt=nil,nil
    -- Readiness was confirmed above, even if the gap fell between UI ticks.
    p.health.busySince=nil
    requestedAt,poll.recheck,poll.partial=now,nil,nil
    nextLive=now+math.max(db.liveInterval,poll.slowUntil>now and 1 or 0)
    if reason=="manual" then poll.misses=0 end
    if db.preview then B.trace("QUERY","id="..item.." source="..reason.." searches="..(n+1)) end
    -- An ordinary refresh leaves a prepared order usable until its reply.
    -- Post-order searches have only poll.stale, which can never create a plan.
    if offers then liveRequest=now+1.5 else active("book",1.5) end
    -- One faster replacement only on a silent first search. A fresh result
    -- clears requestedAt before another frame can submit a replacement.
    -- One silent post-failure search can use the next normal scan slot.
    poll.earlyAt=now+math.max(poll.failedFrame and live and .65 or .90,db.liveInterval)
    poll.failedFrame=nil
    poll.times[n+1]=now
    if B.recording then
        queryAt=B.clock()
        B.followQuery(queryAt)
        local s=B.stats
        if reason=="retry" or (reason=="waiting" and poll.misses>0) then s.retries=s.retries+1 end
        s.gap=s.lastQuery and math.floor((queryAt-s.lastQuery)*1000+.5)
        s.lastQuery,s.dirty=queryAt,true
    end
    local ok,err=pcall(D.query,item)
    if not ok then
        B.trace("ERROR query",err)
        finish("Search unavailable. Refresh to retry.")
    elseif phase=="book" then
        status(reason=="retry" and "Slow response. Retrying search..." or "Refreshing offers...")
        redraw()
    end
end
local function searchTimeout(now)
    if B.recording then
        local s=B.stats
        s.timeouts=s.timeouts+1
        if poll.partial then s.incomplete=s.incomplete+1 end
        s.dirty=true
    end
    poll.recheck,poll.partial=nil,nil
    liveRequest,requestedAt,queryAt=nil,nil,nil
    active(nil)
    poll.stale=offers or poll.stale
    offers,prepared,observed,poll.held=nil,nil,nil,nil
    poll.misses=poll.misses+1
    if db.preview then B.trace("TIMEOUT","Item search "..poll.misses) end
    if poll.misses==1 then
        refresh("retry")
    else
        -- A delayed result is still usable for this item. Never resubmit an order.
        poll.slowUntil=now+5
        nextLive=now+math.max(db.liveInterval,1)
        status(live and "Slow response. Auto Refresh will retry." or "Search timed out. Refresh to retry.")
        redraw()
    end
end
choose=function(id)
    if not shown() or paused() or not id then return end
    active(nil)
    liveRequest,refreshAt=nil,nil
    reset()
    trend={}
    p.trend.hasBook=nil
    item=id
    setLive(true)
    db.last[character()]=item
    p.search:SetText(itemName(item))
    for _,edit in ipairs(edits) do edit:ClearFocus() end
    setFields()
    refresh("select")
end
local function search()
    if phase or not shown() then return end
    local text=p.search:GetText():match("^%s*(.-)%s*$")
    if text=="" then status("Enter an item name.") return end
    if not D.ready() then status("Auction house busy. Retry Search.") return end
    p.search:ClearFocus()
    liveRequest=nil
    setLive(false)
    reset()
    refreshAt,item=nil,nil
    setFields()
    listing=true
    status("Finding commodities...")
    active("browse",9)
    D.blockUntil=GetTime()+3
    redraw()
    local ok,err=pcall(A.SendBrowseQuery,{searchString=text,sorts={},filters={},itemClassFilters={}})
    if not ok then B.trace("ERROR browse",err) finish("Cannot search. Try the regular Buy tab.") end
end
local function matches()
    if not shown() or not listing then return end
    local rows={}
    local pending=false
    for _,r in ipairs(A.GetBrowseResults() or {}) do
        local k=r.itemKey
        local info=A.GetItemKeyInfo(k)
        if not info or not info.itemName then pending=true end
        if info and info.isCommodity then
            rows[#rows+1]={id=k.itemID,name=itemName(k.itemID,info.itemName),q=r.totalQuantity or 0}
        end
    end
    table.sort(rows,function(a,b) return a.name<b.name end)
    results=rows
    if pending and phase=="browse" and deadline and GetTime()<deadline-.5 then
        C_Timer.After(.25,matches)
    else
        active(nil)
        status(#rows>0 and "Choose a commodity on the right." or "No commodity found. Try a more specific name.")
    end
    redraw()
end
local function buy(source)
    local inputAt,previous
    if B.recording and not db.preview then
        inputAt=B.clock()
        local s=B.stats
        previous=s.lastInput
        s.lastInput,s.inputs,s.dirty=inputAt,s.inputs+1,true
    end
    if poll.held and not phase and not refreshAt and not poll.review and shown() then
        if inputAt then
            B.stats.ignored,B.stats.skip=B.stats.ignored+1,"Bulk"
            B.bulkSkip()
        end
        if db.preview then B.trace("SKIP","Bulk single id="..item) end
        return
    end
    if phase or refreshAt or not prepared or not item or not offers or poll.review or not shown() then
        if inputAt then
            local s=B.stats
            s.ignored=s.ignored+1
            s.skip=poll.review and "Review" or phase or (refreshAt and "Refresh") or "Idle"
            if order and order.trace then order.trace.extra=order.trace.extra+1 end
        end
        if db.preview and shown() then
            local q,cap=limits()
            B.trace("SKIP",(phase or "no eligible order").." id="..tostring(item).." maxQty="..tostring(q).." maxUnit="..tostring(cap))
            status(phase and "Test only. Waiting for results." or "Test only. No matching offer. See /bb log.")
        end
        return
    end
    if InCombatLockdown() or not D.open or not A then status("Buying unavailable.") return end
    -- In Live, use the fresh server quote to validate the held offer even after
    -- a long pause. Never issue a pre-buy search that competes with the quote.
    if not observed or (not live and GetTime()-observed>30) then refresh() status("Refreshing stale offers. Press Buy again.") return end
    local plan=prepared
    local q,cap=limits()
    if plan.id~=item or plan.average~=db.averagePrice or q~=plan.limit or cap~=plan.cap or
        (bulkEnabled(item) and B.bulkHold(plan)) then redraw() return end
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
    liveRequest,poll.recheck=nil,nil
    active("quote",4)
    -- Send on the original input stack before doing any UI or history work.
    if t then t.start,t.result=B.clock(),nil end
    local ok,accepted=pcall(A.StartCommoditiesPurchase,item,plan.q)
    if (not ok or accepted==false) and phase=="quote" then
        finish("Quote request blocked. Refresh to retry.",false,"Blocked") return
    end
    if paused() then clearDeal() end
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
        (bulkEnabled(order.id) and B.bulkHold(order)) then why="Limits changed" end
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
    -- A normal UI reload before the result must still require manual review.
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
-- Override only inside Better Buy. Bindings never modify the player's saved keys.
local owner=CreateFrame("Frame")
bind=function()
    if InCombatLockdown() then return end
    ClearOverrideBindings(owner)
    if shown() then
        SetOverrideBindingClick(owner,true,db.refreshKey,"DarnastBBRefresh","LeftButton")
        SetOverrideBindingClick(owner,true,db.buyKey,"DarnastBBInput","LeftButton")
    end
end
local function hint(t)
    if t.id then
        GameTooltip:SetOwner(t,"ANCHOR_RIGHT")
        GameTooltip:SetItemByID(t.id)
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
    offset=scroll(p.rows,#(listing and results or offers or poll.stale or {}),offset,delta)
    redraw()
end
function B.wheel(delta)
    local key=(IsAltKeyDown() and "ALT-" or "")..(IsControlKeyDown() and "CTRL-" or "")..(IsShiftKeyDown() and "SHIFT-" or "")..(delta>0 and "MOUSEWHEELUP" or "MOUSEWHEELDOWN")
    if key==db.buyKey then buy("Wheel") return true end
    if key==db.refreshKey then refresh() return true end
end
-- Shared by manual typing and item links. A new search must never leave the
-- previous commodity armed, even if the old search completes afterwards.
local function editSearch(name)
    if paused() then return end
    active(nil)
    liveRequest,requestedAt,blockedSince=nil,nil,nil
    setLive(false)
    reset()
    item,refreshAt=nil,nil
    setFields()
    if name then p.search:SetText(name) end
    status("Press Enter or click Search.")
    redraw()
end
local function canFill()
    if not shown() or paused() or not IsShiftKeyDown() or IsControlKeyDown() then return false end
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
    if not item and not phase and not listing and p.search:GetText()==name then return end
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
    D.register(p,"GLOBAL_MOUSE_DOWN")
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
local function favoriteIndex()
    for i,id in ipairs(db.favorites) do if id==item then return i end end
end
updateFavorites=function()
    local favs=db.favorites
    p.star.id=item
    p.star:SetShown(item~=nil)
    B.favoriteIcon(p.star.icon,favoriteIndex()~=nil)
    favOffset=math.max(0,math.min(favOffset,#favs-#p.favs))
    p.noFav:SetShown(#favs==0)
    p.favTitle:SetText(#favs>#p.favs and ("Favourites  "..(favOffset+1).."-"..(favOffset+#p.favs).."/"..#favs) or "Favourites")
    for i,b in ipairs(p.favs) do
        local id=favs[i+favOffset]
        b.id=id
        b:SetShown(id~=nil)
        if id then
            local c=db.caps[id] or {}
            local q,cap=B.limits(c.q,c.g,c.s,c.c)
            b.active:SetShown(id==item)
            local name=itemName(id)
            if name~="Item "..id then db.favoriteNames[id]=name end
            b.name:SetText(id==item and ("|cffffb567"..name.."|r") or name)
            b.qty:SetText(q and tostring(q) or "-")
            b.unit:SetText(q and B.coins(cap) or "-")
        end
    end
end
local function toggleFavorite()
    if not item or paused() then return end
    local index=favoriteIndex()
    if index then table.remove(db.favorites,index) db.favoriteNames[item]=nil
    else table.insert(db.favorites,1,item) favOffset=0 end
    updateFavorites()
    GameTooltip:Hide()
end
local function wheelFavorites(_,delta)
    if B.wheel(delta) then return end
    favOffset=scroll(p.favs,#db.favorites,favOffset,delta)
    updateFavorites()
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
    -- Only wake Live on visible frames. Submit on the first ready frame.
    p:SetScript("OnUpdate",function()
        if poll.recheck then
            local id=poll.recheck
            poll.recheck=nil
            handleBook(id,true)
        end
        if requestedAt and poll.misses==0 and not prepared and not poll.partial and
            (phase=="book" or liveRequest) and (live or poll.stale) and
            GetTime()>=poll.earlyAt and D.ready() and usage(GetTime())<94 then
            if B.recording then B.stats.early=B.stats.early+1 end
            searchTimeout(GetTime())
            return
        end
        -- Recover on the first ready frame even without a READY event.
        if refreshAt and not phase and GetTime()>=refreshAt and D.ready() then
            refresh("waiting")
            return
        end
        if live and not prepared and not phase and not refreshAt and not liveRequest and GetTime()>=nextLive
            and (not blockedSince or D.ready()) then
            refresh("live")
        end
    end)
    p:SetScript("OnShow",function()
        bind()
        B.resumeLog(ah)
        updateHistory()
        indicator(GetTime())
        if not paused() then
            local key=character()
            item=lastNative or db.last[key]
            if item then db.last[key]=item end
            lastNative=nil
            poll.review=db.review[key]
            p.search:SetText(item and itemName(item) or "")
            reset()
            setFields()
        end
        setLive(true)
        redraw()
        if item and not paused() then refresh("return") end
    end)
    p:SetScript("OnHide",function()
        B.closeLog()
        trend={}
        p.trend.hasBook=nil
        clearDeal()
        p.health.busySince,p.health.dropUntil,p.health.hover=nil,nil,nil
        refreshAt,liveRequest=nil,nil
        setLive(false)
        bind()
        if phase~="sent" then finish("Ready.") end
        for _,e in ipairs(edits) do e:ClearFocus() end
    end)
    local left=math.max(266,math.floor(w*.35))
    local mid=math.max(281,math.floor(w*.355))
    local right=w-left-mid-32
    local x=left+16
    B.modeBar(p,w,"Single")
    p.live=CreateFrame("CheckButton",nil,p,"UICheckButtonTemplate")
    p.live:SetPoint("TOPLEFT",p,"TOPLEFT",w-463,-7)
    p.live:SetScript("OnClick",function(t)
        if paused() then t:SetChecked(db.liveEnabled) return end
        db.liveEnabled=t:GetChecked() and true or false
        setLive(true)
        if not item then status("Choose a commodity to start scanning.") end
        redraw()
    end)
    D.text(p,w-430,17,88,"Auto Refresh","GameFontNormal")
    p.health=CreateFrame("Frame",nil,p)
    p.health:SetPoint("TOPLEFT",w-342,-11)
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
    p.searchButton=D.button(p,w-272,11,63,"Search",search)
    p.refresh=D.button(p,w-207,11,70,"Refresh",refresh,"DarnastBBRefresh")
    D.button(p,w-135,11,72,"Settings",function() if category then Settings.OpenToCategory(category:GetID()) end end)
    p.logs=D.button(p,w-61,11,51,"Logs",function()
        queryAt,searchMS=nil,nil
        B.toggleLog(ah)
    end)
    local hist=D.panel(p,9,46,left,h-181)
    local fav=D.panel(p,9,h-131,left,120)
    p.favTitle=D.text(fav,11,11,left-151,"Favourites","GameFontNormalSmall")
    D.text(fav,left-140,11,49,"Max qty","GameFontNormalSmall","RIGHT")
    D.text(fav,left-89,11,78,"Max unit","GameFontNormalSmall","RIGHT")
    p.noFav=D.text(fav,11,46,left-22,"Click the star beside an item to save it.","GameFontDisableSmall","CENTER")
    p.noFav:SetWordWrap(true)
    fav:EnableMouseWheel(true)
    fav:SetScript("OnMouseWheel",wheelFavorites)
    p.favs={}
    for i=1,4 do
        local b=CreateFrame("Button",nil,fav)
        b:SetPoint("TOPLEFT",7,-28-(i-1)*21)
        b:SetSize(left-14,21)
        b.active=D.fill(b,0,0,left-14,21,1,.42,.06,.22)
        b.name=D.text(b,4,4,left-150,nil,"GameFontHighlightSmall")
        b.qty=D.text(b,left-146,4,48,nil,"GameFontHighlightSmall","RIGHT")
        b.unit=D.text(b,left-96,4,78,nil,"GameFontHighlightSmall","RIGHT")
        b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight","ADD")
        b:SetScript("OnClick",function(t)
            if paused() then return end
            if t.id==item then refresh("select") else choose(t.id) end
        end)
        b:SetScript("OnEnter",hint)
        b:SetScript("OnLeave",function() GameTooltip:Hide() end)
        b:EnableMouseWheel(true)
        b:SetScript("OnMouseWheel",wheelFavorites)
        p.favs[i]=b
    end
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
    for i=1,math.floor((h-246)/24) do
        local b=CreateFrame("Button",nil,hist)
        b:SetPoint("TOPLEFT",7,-55-(i-1)*24)
        b:SetSize(left-14,24)
        if i%2==1 then D.fill(b,0,0,left-14,24,.95,.85,.60,.045) end
        b.flash=D.fill(b,0,0,left-14,24,1,.23,.58,.46)
        b.flash:Hide()
        b.icon=b:CreateTexture(nil,"ARTWORK")
        b.icon:SetPoint("TOPLEFT",6,-2)
        b.icon:SetSize(20,20)
        b.name,b.qty,b.unit,b.total=columns(b,4,6,"GameFontHighlightSmall")
        b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight","ADD")
        b:SetScript("OnClick",function(t) if not phase then choose(t.id) end end)
        b:SetScript("OnEnter",hint)
        b:SetScript("OnLeave",function() GameTooltip:Hide() end)
        b:EnableMouseWheel(true)
        b:SetScript("OnMouseWheel",wheelHistory)
        p.hist[i]=b
    end
    local center=D.panel(p,x,46,mid,h-57)
    p.icon=center:CreateTexture(nil,"ARTWORK")
    p.icon:SetPoint("TOPLEFT",14,-16)
    p.icon:SetSize(40,40)
    local hover=CreateFrame("Frame",nil,center)
    hover:SetAllPoints(p.icon)
    hover:EnableMouse(true)
    hover:SetScript("OnEnter",function(t) t.id=item hint(t) end)
    hover:SetScript("OnLeave",function() GameTooltip:Hide() end)
    p.item=D.text(center,64,18,mid-105,nil,"GameFontNormalLarge")
    p.star=CreateFrame("Button",nil,center,"BackdropTemplate")
    p.star:SetPoint("TOPLEFT",mid-36,-10)
    p.star:SetSize(23,23)
    p.star.icon=p.star:CreateTexture(nil,"ARTWORK")
    p.star:SetBackdrop({bgFile="Interface\\Buttons\\WHITE8X8",edgeFile="Interface\\Tooltips\\UI-Tooltip-Border",edgeSize=10})
    p.star:SetBackdropColor(.055,.04,.025,1)
    p.star:SetBackdropBorderColor(.78,.63,.35,1)
    p.star.icon:SetSize(16,16)
    p.star.icon:SetPoint("CENTER")
    p.star:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square","ADD")
    p.star:SetScript("OnClick",toggleFavorite)
    p.star:SetScript("OnEnter",function(t)
        GameTooltip:SetOwner(t,"ANCHOR_RIGHT")
        GameTooltip:AddLine(favoriteIndex() and "Remove from favourites" or "Save to favourites")
        GameTooltip:AddLine("Only the selected item uses Auto Refresh. Limits are saved per item.",1,1,1)
        GameTooltip:Show()
    end)
    p.star:SetScript("OnLeave",function() GameTooltip:Hide() end)
    updateFavorites()
    p.count=D.text(center,65,43,mid-202,nil,"GameFontHighlightSmall")
    p.trend=D.text(center,mid-137,43,124,"","GameFontHighlightSmall","RIGHT")
    local short=h<401
    D.fill(center,13,short and 60 or 71,mid-26,1,.5,.37,.19)
    D.text(center,16,short and 73 or 91,mid-115,"Max quantity per buy","GameFontNormal")
    p.qty=D.edit(center,mid-93,short and 66 or 84,73,6,true)
    local labelY=short and 99 or 124
    p.priceLabel=D.text(center,16,labelY,mid-141,"","GameFontNormal")
    p.bulk=CreateFrame("CheckButton",nil,center,"UICheckButtonTemplate")
    p.bulk:SetPoint("TOPLEFT",center,"TOPLEFT",mid-124,10-labelY)
    p.bulk:SetSize(30,30)
    p.bulk:Disable()
    D.text(center,mid-94,labelY,90,"Bulk Sniping","GameFontNormalSmall")
    p.bulk:SetScript("OnEnter",function(t)
        GameTooltip:SetOwner(t,"ANCHOR_RIGHT")
        GameTooltip:AddLine("Bulk Sniping   /   This commodity only",1,.82,.3)
        GameTooltip:AddLine("Skip every single. Auto Refresh keeps looking for 2+.",1,1,1)
        GameTooltip:AddLine("Units at different prices count together within your cap.",1,1,1)
        GameTooltip:AddLine("Set max quantity to at least 2. Untick to buy singles.",.82,.82,.82)
        GameTooltip:Show()
    end)
    p.bulk:SetScript("OnLeave",function() GameTooltip:Hide() end)
    p.bulk:SetScript("OnClick",function(t)
        if not item or paused() then
            t:SetChecked(item and db.caps[item] and db.caps[item].bulk or false)
            return
        end
        local saved=db.caps[item] or {}
        db.caps[item]=saved
        saved.bulk=t:GetChecked() and true or nil
        if B.recording then B.bulkSample(item,false,0) end
        if db.preview then B.trace("BULK","id="..item.." enabled="..tostring(saved.bulk==true)) end
        redraw()
        if poll.held then status("Bulk Sniping needs 2+ units.")
        elseif prepared then status("Ready for your input.") end
    end)
    local moneyY=short and 117 or 145
    p.gold=D.edit(center,21,moneyY,76,7,true)
    D.text(center,101,moneyY+6,22,B.metal[1])
    p.silver=D.edit(center,128,moneyY,42,2,true)
    D.text(center,175,moneyY+6,22,B.metal[2])
    p.copper=D.edit(center,201,moneyY,42,2,true)
    D.text(center,249,moneyY+6,22,B.metal[3])
    edits={p.qty,p.gold,p.silver,p.copper,p.search}
    for i=1,4 do
        local nextBox=edits[i%4+1]
        edits[i]:SetScript("OnTabPressed",function() nextBox:SetFocus() nextBox:HighlightText() end)
        edits[i]:SetScript("OnTextChanged",function(_,user)
            if user and item then
                local saved=db.caps[item] or {}
                db.caps[item]=saved
                saved.q,saved.g,saved.s,saved.c=p.qty:GetText(),p.gold:GetText(),p.silver:GetText(),p.copper:GetText()
                if B.recording then B.bulkSample(item,false,0) end
                if favoriteIndex() then updateFavorites() end
                if db.preview then
                    local q,cap=limits()
                    B.trace("EDIT","id="..item.." maxQty="..tostring(q).." maxUnit="..tostring(cap))
                end
                redraw()
            end
        end)
    end
    D.fill(center,13,short and 145 or 183,mid-26,1,.5,.37,.19)
    D.text(center,16,short and 152 or 199,100,"Quantity","GameFontNormal")
    p.take=D.text(center,118,short and 152 or 199,mid-135,"-",nil,"RIGHT")
    p.totalLabel=D.text(center,16,short and 170 or 225,95,"Total price","GameFontNormal")
    p.spend=D.text(center,107,short and 170 or 225,mid-124,"-",nil,"RIGHT")
    p.limitInfo=D.text(center,12,256,mid-24,"","GameFontHighlightSmall","CENTER")
    local by=short and h-120 or math.max(281,h-141)
    -- No disabled-button gap. The binding is scoped to this tab and has
    -- no pointer hit area. An idle gesture is discarded in the same call.
    p.input=CreateFrame("Button","DarnastBBInput",p)
    p.input:SetSize(1,1)
    p.input:SetPoint("TOPLEFT",p,"TOPLEFT",0,0)
    p.input:EnableMouse(false)
    p.input:SetScript("OnClick",function() buy("Bind") end)
    p.buy=D.button(center,16,by,mid-32,"Buy",function(t)
        local down=t.downPlan
        t.downPlan=nil
        -- A refresh between mouse down and release must not change the order.
        if down and (not prepared or down.id~=prepared.id or down.q~=prepared.q or
            down.total~=prepared.total or down.cap~=prepared.cap or down.limit~=prepared.limit or
            down.average~=prepared.average) then
            status("Offer changed. Check and click again.")
            return
        end
        buy("Click")
    end,"DarnastBBBuy")
    p.buy:HookScript("OnMouseDown",function(t) t.downPlan=prepared end)
    p.buy:SetHeight(30)
    p.keys=D.text(center,10,by+40,mid-20,"","GameFontNormalSmall","CENTER")
    p.note=D.text(center,11,280,mid-22,"Type a name or Shift + Alt-click an item.","GameFontHighlightSmall","CENTER")
    p.note:SetWordWrap(true)
    if by<345 then
        p.note:ClearAllPoints()
        p.note:SetPoint("TOPLEFT",center,"TOPLEFT",11,-by+(by<300 and 42 or 55))
        if by<300 then p.note:SetWordWrap(false) end
        p.limitInfo:Hide()
    end
    buildDealSignal(center,mid,by)
    local book=D.panel(p,x+mid+7,46,right,h-57)
    p.col1=D.text(book,13,13,right-91,"Unit price","GameFontNormal")
    p.col2=D.text(book,right-82,13,69,"Available","GameFontNormal","RIGHT")
    book:EnableMouseWheel(true)
    book:SetScript("OnMouseWheel",wheelBook)
    p.rows={}
    for i=1,math.floor((h-127)/20) do
        local b=CreateFrame("Button",nil,book)
        b:SetPoint("TOPLEFT",8,-35-20*(i-1))
        b:SetSize(right-16,20)
        if i%2==1 then D.fill(b,0,0,right-16,20,.95,.85,.60,.045) end
        b.bg=D.fill(b,0,0,right-16,20,.02,.39,.14,.95)
        b.stripe=D.fill(b,0,0,3,20,.32,1,.45)
        b.left=D.text(b,6,3,right-91,nil,"GameFontHighlightSmall")
        b.right=D.text(b,right-85,3,62,nil,"GameFontHighlightSmall","RIGHT")
        b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight","ADD")
        b:SetScript("OnClick",function(t) if t.result then choose(t.result.id) end end)
        b:EnableMouseWheel(true)
        b:SetScript("OnMouseWheel",wheelBook)
        p.rows[i]=b
    end
    p.pages=D.text(book,12,h-82,right-24,"","GameFontNormalSmall","CENTER")
    installLookup()
end

local function position(ah)
    if not tab or InCombatLockdown() then return end
    local buyTab=ah.BuyTab or (ah.Tabs and ah.Tabs[1])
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
-- One display-mode frame for both pages. The panels retain their existing
-- OnHide/OnShow lifecycle, including binding handoff and scan suspension.
local surface,watch
local function showMode()
    if watch and db.lastMode=="Multiple" then
        p:Hide()
        watch:Show()
    else
        if watch then watch:Hide() end
        p:Show()
    end
end
local function attach()
    local ah=AuctionHouseFrame
    if not ah or not D.open or not A then return end
    if tab then position(ah) return end
    build(ah)
    if B.Multiple.buildPage then watch=B.Multiple.buildPage(ah) end
    surface=CreateFrame("Frame",nil,ah)
    surface:SetAllPoints(ah)
    surface:EnableMouse(false)
    surface:Hide()
    surface:SetScript("OnShow",showMode)
    surface:SetScript("OnHide",function()
        p:Hide()
        if watch then watch:Hide() end
    end)
    -- Let Auctionator's tab library run its normal display-mode transitions.
    -- A visible proxy beside Buy keeps the native tab IDs and ordering intact.
    local l=LibStub and LibStub("LibAHTab-1-0",true)
    if l and l.CreateTab and ah.Tabs and pcall(l.CreateTab,l,"DarnastBetterBuy",surface,"Better Buy",windowTitle) then
        lib=l
        local proxy=l:GetButton("DarnastBetterBuy")
        proxy:SetAlpha(0)
        proxy:EnableMouse(false)
        proxy:SetWidth(1)
    end
    -- Forever's display-mode template registers on its parent during OnLoad.
    -- Isolate that registration so Better Buy cannot close itself when clicked.
    local host=CreateFrame("Frame",nil,ah)
    host.Tabs={}
    host:SetSize(1,1)
    host:SetPoint("TOPLEFT",ah,"BOTTOMLEFT",0,0)
    host:EnableMouse(false)
    local ok,b=pcall(CreateFrame,"Button","DarnastBetterBuyTab",host,"AuctionHouseFrameDisplayModeTabTemplate")
    if not ok then b=CreateFrame("Button","DarnastBetterBuyFallback",host,"CharacterFrameTabButtonTemplate") end
    tab=b
    tab:SetText("Better Buy")
    if PanelTemplates_TabResize then PanelTemplates_TabResize(tab,18,nil,84) end
    position(ah)
    tab:SetScript("OnClick",function()
        open(db.lastMode)
    end)
    if PanelTemplates_DeselectTab then PanelTemplates_DeselectTab(tab) end
    surface:HookScript("OnShow",function() if PanelTemplates_SelectTab then PanelTemplates_SelectTab(tab) end end)
    surface:HookScript("OnHide",function() if PanelTemplates_DeselectTab then PanelTemplates_DeselectTab(tab) end end)
    if not lib and ah.SetDisplayMode then
        hooksecurefunc(ah,"SetDisplayMode",function() if surface:IsShown() then surface:Hide() end end)
    end
    for _,t in ipairs(ah.Tabs or {}) do
        if t~=tab then
            t:HookScript("OnClick",function(clicked)
                if clicked~=tab and surface:IsShown() then surface:Hide() end
            end)
        end
    end
end
open=function(mode)
    if not D.open then D.say("Visit the auction house to use Better Buy.") return end
    if not tab then attach() end
    if not tab then return end
    local multiple=watch and mode=="Multiple"
    if (multiple and paused()) or (not multiple and watch and B.Multiple.orderPending()) then
        D.say("Wait for the current purchase to finish before switching modes.")
        return
    end
    if watch then db.lastMode=multiple and "Multiple" or "Single" end
    if surface:IsShown() then showMode() return end
    if lib then lib:SetSelected("DarnastBetterBuy")
    else
        local ah=AuctionHouseFrame
        if ah.SetDisplayMode then ah:SetDisplayMode({}) ah.displayMode=nil end
        for _,t in ipairs(ah.Tabs or {}) do if PanelTemplates_DeselectTab then PanelTemplates_DeselectTab(t) end end
        if ah.SetTitle then ah:SetTitle(windowTitle) end
        surface:Show()
    end
end
B.openMode=open
local function options(panel)
    D.text(panel,16,50,460,"Click a binding, then press a key or scroll over the button.")
    D.text(panel,16,70,460,"Only active in Single mode. Escape cancels a change.")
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
    D.text(panel,16,327,495,"Bulk Sniping skips all singles. Set max quantity to 2 or more.","GameFontHighlightSmall")
    D.text(panel,16,342,495,"Auto Refresh keeps looking until 2+ units fit your cap, even across prices.","GameFontHighlightSmall")
    D.fill(panel,16,359,450,1,.5,.37,.19)
    D.text(panel,16,373,450,"Deal alerts","GameFontNormalLarge")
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
    toggle(12,396,"alertSound","Sound",82)
    toggle(125,396,"alertRepeat","Repeat every 3s",134)
    toggle(295,396,"alertVisual","Label and border",152)
    local function cycle(x,w,field,values)
        D.button(panel,x,440,w,db[field],function(t)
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
    D.button(panel,309,440,156,"Test sound",function()
        if not playDealSound() then D.say("Could not play the alert. Check your sound settings.") end
    end)
    D.text(panel,16,475,465,"Bulk 2+ uses Ready check, or Map ping if Ready check is your usual tone.","GameFontHighlightSmall")
    toggle(12,493,"waitForReady","Wait for AH readiness before Buy (v1.1.6 behaviour)",435)
    D.text(panel,16,533,485,"Open Logs in Single mode to record real purchase timings.","GameFontHighlightSmall")
    done()
end
local function init()
    Darnast_BetterBuyDB=Darnast_BetterBuyDB or {caps={},logs={},buyKey="ALT-MOUSEWHEELDOWN",preview=false}
    db=Darnast_BetterBuyDB
    B.keys(db)
    db.last=db.last or {}
    db.review=db.review or {}
    db.liveEnabled=db.liveEnabled~=false
    db.averagePrice=db.averagePrice~=false
    db.favorites=db.favorites or {}
    db.favoriteNames=db.favoriteNames or {}
    db.liveInterval=interval(db.liveInterval) or .65
    db.alertSound=db.alertSound~=false
    db.alertVisual=db.alertVisual~=false
    db.alertRepeat=db.alertRepeat==true
    db.waitForReady=db.waitForReady==true
    if not tones[db.alertTone] then db.alertTone="Coins" end
    if db.alertChannel~="SFX" then db.alertChannel="Master" end
    B.diagnostics(db)
    category=D.options("Better Buy",options)
    SLASH_DARNASTBB1="/bb"
    SlashCmdList.DARNASTBB=function(s)
        if s=="log" then B.logWindow()
        elseif s=="clearlog" then B.clearLog()
        elseif s=="config" and category then Settings.OpenToCategory(category:GetID())
        else open("Single") end
    end
    D.register(bus,[[AUCTION_HOUSE_SHOW AUCTION_HOUSE_CLOSED AUCTION_HOUSE_BROWSE_RESULTS_UPDATED
        AUCTION_HOUSE_BROWSE_RESULTS_ADDED COMMODITY_SEARCH_RESULTS_UPDATED COMMODITY_SEARCH_RESULTS_ADDED
        COMMODITY_PRICE_UPDATED COMMODITY_PRICE_UNAVAILABLE COMMODITY_PURCHASE_FAILED COMMODITY_PURCHASE_SUCCEEDED
        AUCTION_HOUSE_THROTTLED_SYSTEM_READY AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED
        AUCTION_HOUSE_THROTTLED_MESSAGE_SENT AUCTION_HOUSE_THROTTLED_MESSAGE_QUEUED
        PLAYER_REGEN_ENABLED PLAYER_REGEN_DISABLED
        UI_ERROR_MESSAGE ADDON_ACTION_BLOCKED ADDON_ACTION_FORBIDDEN AUCTION_HOUSE_BROWSE_FAILURE]])
    if D.open then C_Timer.After(0,attach) end
    C_Timer.NewTicker(.1,function()
        local now=GetTime()
        if (phase=="book" and now>=deadline) or (liveRequest and now>=liveRequest) then
            searchTimeout(now)
        elseif deadline and now>deadline then
            finish(phase=="sent" and "Unconfirmed. Check purchases before retrying." or "Timed out. Refresh to retry.",
                phase=="quote" and live,phase=="sent" and "Unconfirmed" or "Quote timeout")
        end
        if shown() then
            if p.needsName and item and not paused() and now>=(p.nameAt or 0) then
                p.nameAt=now+1
                if itemName(item)~="Item "..item then redraw() end
            end
            if poll.notice and now>=poll.untilTime then
                poll.notice,poll.untilTime=nil,nil
                if not phase and not prepared then redraw() end
            end
            indicator(now)
            trendTick(now)
            if B.recording then B.paintLog(now,p.health.state,#poll.times,live,phase,prepared~=nil) end
            if p.dealItem then
                if not prepared or phase or not observed or (not live and now-observed>30) then
                    clearDeal()
                elseif p.repeatAt and now>=p.repeatAt then
                    p.repeatAt=now+3
                    playDealSound(p.dealBulk)
                end
            end
        end
    end)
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
        if not shown() and AuctionHouseFrame and AuctionHouseFrame.CommoditiesBuyFrame and AuctionHouseFrame.CommoditiesBuyFrame:IsVisible() then
            local frame=AuctionHouseFrame.CommoditiesBuyFrame
            if frame.itemID==arg or (frame.itemKey and frame.itemKey.itemID==arg) then lastNative=arg end
        end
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
        if shown() and not paused() and D.ready() then
            if refreshAt and GetTime()>=refreshAt then refresh("waiting")
            elseif live and blockedSince and not phase and not liveRequest and not prepared and not refreshAt then refresh("live") end
        end
    elseif e=="AUCTION_HOUSE_BROWSE_FAILURE" and phase=="browse" then finish("Browse failed. Search again.")
    elseif e=="UI_ERROR_MESSAGE" then
        if B.recording and type(arg)=="number" then
            B.stats.error,B.stats.errorTime=arg,D.now()
            B.stats.sample=0
        end
        if db.preview and shown() then B.trace("UI ERROR",amount or arg) end
    elseif e=="ADDON_ACTION_BLOCKED" or e=="ADDON_ACTION_FORBIDDEN" then
        if db.preview and arg==addon then B.trace(e,amount) end
    elseif e=="AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" or e=="AUCTION_HOUSE_BROWSE_RESULTS_ADDED" then matches()
    elseif e=="AUCTION_HOUSE_SHOW" then C_Timer.After(0, function()
        if db.preview then
            local ok,err=pcall(attach)
            if not ok then B.trace("ERROR attach",err) D.say("Tab setup failed. See /bb log.") end
        else attach() end
        C_Timer.After(0,function() if D.open and tab then position(AuctionHouseFrame) end end)
    end)
    elseif e=="AUCTION_HOUSE_CLOSED" then
        lastNative=nil
        if surface then surface:Hide() end
        bind()
    elseif e=="PLAYER_REGEN_ENABLED" then bind() if D.open and tab then position(AuctionHouseFrame) end
    elseif e=="PLAYER_REGEN_DISABLED" and phase=="quote" then finish("Cancelled in combat.")
    elseif e=="PLAYER_LOGIN" then init() end
end
bus:SetScript("OnEvent",function(...)
    if db and db.preview then
        local ok,err=pcall(handleEvent,...)
        if not ok then B.trace("LUA ERROR",err) D.say("Better Buy error. See /bb log.") end
    else handleEvent(...) end
end)


