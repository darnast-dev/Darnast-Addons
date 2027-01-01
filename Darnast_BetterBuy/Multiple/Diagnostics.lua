-- Test logs are saved. Real purchase timings live in memory only.
local _,bundle=...
local B=bundle.Multiple
local D=DarnastAddons
local db,dialog
local function stamp()
    return D.realmDate("%H:%M:%S")..string.format(" +%.3f",GetTime())
end
function B.trace(kind,detail)
    if not db or not db.preview then return end
    local rows=db.testLog
    local line=B.plainText(detail):gsub("|c%x%x%x%x%x%x%x%x",""):gsub("|r",""):gsub("|","/"):gsub("[\r\n]+"," ")
    rows[#rows+1]=stamp().."  "..kind.."  "..line:sub(1,350)
    if #rows>120 then table.remove(rows,1) end
end
local function buildInfo()
    local version,build,_,toc
    if GetBuildInfo then version,build,_,toc=GetBuildInfo() end
    return ("Better Buy Multiple 2.3.0   WoW %s (%s)   Interface %s"):format(tostring(version),tostring(build),tostring(toc))
end
function B.dump()
    return buildInfo().."\nTest mode "..(db.preview and "ON" or "OFF")..
        "   Buy "..db.buyKey.."   Refresh "..db.refreshKey.."   Auto Refresh "..db.liveInterval.."s"..
        "\nClock +session seconds   Prices in copper   Oldest first\n"..
        (#db.testLog>0 and table.concat(db.testLog,"\n") or "No entries yet. Enable Test mode and reproduce the problem.")
end
function B.clearLog()
    db.testLog={}
    D.say("Better Buy Multiple test log cleared.")
end
function B.diagnostics(saved)
    db=saved
    db.testLog=db.testLog or {}
    B.trace("LOGIN",buildInfo())
end
function B.logWindow()
    if not dialog then
        local f=D.panel(UIParent,0,0,610,410)
        dialog=f
        f:ClearAllPoints()
        f:SetPoint("CENTER",UIParent,"CENTER")
        f:SetFrameStrata("FULLSCREEN_DIALOG")
        f:EnableMouse(true)
        f:SetClampedToScreen(true)
        D.text(f,16,15,470,"Better Buy Multiple   /   Test log","GameFontNormalLarge")
        D.text(f,16,43,580,"Press Ctrl+C to copy the selected text. Escape closes the log.")
        local scroll=CreateFrame("ScrollFrame",nil,f,"UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT",f,"TOPLEFT",18,-74)
        scroll:SetSize(554,275)
        local box=CreateFrame("EditBox","DarnastBBMLogText",scroll)
        box:SetFontObject(GameFontHighlightSmall)
        box:SetMultiLine(true)
        box:SetWidth(548)
        box:SetAutoFocus(false)
        box:SetMaxLetters(0)
        box:SetScript("OnEscapePressed",function() f:Hide() end)
        scroll:SetScrollChild(box)
        f.box=box
        f:SetScript("OnHide",function() box:ClearFocus() end)
        D.button(f,16,368,120,"Select all",function() box:SetFocus() box:HighlightText() end)
        D.button(f,148,368,104,"Refresh",function() B.logWindow() end)
        D.button(f,490,368,100,"Close",function() f:Hide() end)
    end
    dialog:Show()
    dialog.box:SetText(B.dump())
    dialog.box:SetFocus()
    dialog.box:HighlightText()
end

-- Real attempts are observed only with the side panel open. The hot path
-- stores timestamps and counters. All formatting runs on the existing ticker.
B.clock=GetTimePreciseSec or GetTime
local panel,history,head,size,offset,generation
local capacity,visible=100,6
local stats
local function clear()
    generation=(generation or 0)+1
    history,head,size,offset={},0,0,0
    stats={items={},candidates=0,missed=0,wins=0,failed=0,unknown=0,blocked=0,ignored=0,drops=0,timeouts=0,
        inputs=0,early=0,over=0,changed=0,afterConfirm=0,other=0,partial=0,rescued=0,incomplete=0,recovered=0,retries=0,
        watches={},bulkWatches=0,bulkUpgrades=0,bulkSkips=0,
        count=0,dirty=true,nextPaint=0,sample=0}
    B.stats=stats
end
-- Keep the last 12 accepted books, shared only with the live log tooltip.
-- IDs and copper only. No SavedVariables, chat output or per-frame formatting.
function B.bookSample(id,rows,plan,held)
    if not B.recording or db.preview then return end
    local s=stats
    local n=(s.bookHead or 0)%12+1
    s.books=s.books or {}
    local b=s.books[n] or {}
    s.books[n],s.bookHead=b,n
    b.at,b.id,b.low,b.qty,b.held=B.clock(),id,rows[1] and rows[1].p,plan and plan.q or 0,held
    b.ready=C_AuctionHouse.IsThrottledMessageSystemReady and C_AuctionHouse.IsThrottledMessageSystemReady()
    s.dirty=true
    B.bulkSample(id,held,b.qty,b.low)
end
local function showSamples(frame)
    GameTooltip:SetOwner(frame,"ANCHOR_LEFT")
    GameTooltip:AddLine("Last item checks   /   newest first",1,.82,.3)
    GameTooltip:AddLine("Seconds ago    Item    Low    Qty in cap    Bulk skip    AH",.8,.8,.8)
    local now=B.clock()
    local rows=stats.books or {}
    if #rows==0 then GameTooltip:AddLine("Waiting for a live search.",1,1,1) end
    for i=1,math.min(12,#rows) do
        local b=rows[(stats.bookHead-i)%12+1]
        GameTooltip:AddLine(string.format("%.2fs     #%d     %sc     x%d     %s     %s",
            now-b.at,b.id,b.low or "-",b.qty,b.held and "Yes" or "-",b.ready==nil and "?" or b.ready and "Ready" or "Busy"),1,1,1)
    end
    GameTooltip:Show()
end
-- Count continuous watches, not individual scans. A watch ends on the
-- next non-held sample for the same item, including an explicit reset.
function B.bulkSample(id,held,q,low)
    if not B.recording or db.preview or not id then return end
    local s=stats
    local watch=s.watches[id]
    if held then
        if not watch then
            watch={at=B.clock()}
            s.watches[id]=watch
            s.bulkWatches=s.bulkWatches+1
        end
        watch.low=low
    elseif watch then
        s.watches[id]=nil
        if (q or 0)<2 then return end
        s.bulkUpgrades=s.bulkUpgrades+1
        s.bulkDelay=math.floor((B.clock()-watch.at)*1000+.5)
    else return end
    s.bulkID,s.bulkLow=id,watch.low
    s.bulkQty=held and 1 or q
    s.dirty=true
end
function B.bulkSkip()
    if not B.recording or db.preview then return end
    stats.bulkSkips=stats.bulkSkips+1
    stats.dirty=true
end
-- Next = result to first outgoing search / search to first accepted reply.
-- Retried searches do not erase time lost waiting for the first one.
function B.followQuery(at)
    local t=B.recording and stats.follow
    if t and not t.followQuery and at and at>=t.done then
        t.followQuery,stats.dirty=at,true
    end
end
function B.followReply(at)
    local t=B.recording and stats.follow
    if t and t.followQuery and at and at>=t.followQuery then
        t.followReply,stats.follow,stats.dirty=at,nil,true
    end
end
function B.timingInput(plan,at,ready,wait,live,source,previous)
    stats.follow=nil
    local t=plan.trace
    if not t or t.generation~=generation then
        head=head%capacity+1
        size=math.min(size+1,capacity)
        if offset>0 then offset=math.min(offset+1,size-visible) end
        stats.count=stats.count+1
        t={id=plan.id,batch=plan.batch,detail=plan.detail,generation=generation,seq=stats.count,item=plan.name,q=plan.q,total=plan.total,
            cap=plan.cap,average=plan.average,deal=plan.detected,first=at,blocked=0,live=live,ready=ready,epoch=D.now(),
            search=plan.searchMS,wait=wait,extra=0,source=source,previous=previous,armed=plan.armed}
        history[head],plan.trace=t,t
    end
    if wait and ready==false then
        t.blocked=t.blocked+1
        stats.blocked=stats.blocked+1
        t.result="Busy input"
    end
    stats.dirty=true
    return t
end
-- All AH signals are shared. Neither their order nor a UI error determines
-- whether a purchase succeeded. Only the purchase handlers settle an attempt.
function B.signal(key,order)
    local t=order and order.trace
    if t and not t[key] then t[key]=B.clock() stats.dirty=true end
end
function B.timingEnd(t,result,reload)
    if not t or t.done or t.generation~=generation then return end
    t.done,t.result=B.clock(),result
    if B.recording and reload and not db.preview then stats.follow=t end
    if result=="Bought" then stats.wins=stats.wins+1
    elseif result=="Unconfirmed" then stats.unknown=stats.unknown+1
    else
        stats.failed=stats.failed+1
        local group=(result=="Over unit cap" or result=="Over average cap") and "over"
            or (result=="Price rose" or result=="Lower / mixed risk") and "changed"
            or (result=="Failed" and t.confirm) and "afterConfirm" or "other"
        stats[group]=stats[group]+1
    end
    local counts=stats.items[t.id] or {win=0,loss=0}
    stats.items[t.id]=counts
    if result=="Bought" then counts.win=counts.win+1
    elseif result~="Unconfirmed" then counts.loss=counts.loss+1 end
    stats.dirty=true
end
local function ms(a,b)
    if not a or not b then return "-" end
    local d=(a-b)*1000
    return d<10 and string.format("%.1f",d) or tostring(math.floor(d+.5))
end
local function label(o,v)
    if o.lastValue~=v then o.lastValue=v o:SetText(v) end
end
local function drawRow(row,t)
    if not t then row:Hide() row.entry=nil return end
    local records=stats.items[t.id]
    if row.entry==t and row.wasDone and row.followQuery==t.followQuery
        and row.followReply==t.followReply and row.wins==(records and records.win) and row.loss==(records and records.loss) then return end
    row.wins,row.loss=records and records.win,records and records.loss
    row.entry,row.wasDone=t,t.done
    row.followQuery,row.followReply=t.followQuery,t.followReply
    row:Show()
    local result=t.result or (t.confirm and "Purchasing" or "Checking price")
    if result=="Over average cap" or result=="Over unit cap" then result="Cap protected"
    elseif result=="Price rose" then result="Strict - price rose"
    elseif result=="Lower / mixed risk" then result="Strict - mixed quote"
    elseif result=="Failed" and t.confirm then result="Failed after confirm" end
    local color=t.result=="Bought" and "|cffff9ed0" or t.done and "|cffff846a" or "|cffffce68"
    local state=t.ready==false and "Busy" or t.ready and "Ready" or "?"
    label(row.when,D.realmDate("%H:%M:%S",t.epoch).."  #"..t.seq)
    label(row.item,"x"..t.q.."  "..t.item)
    label(row.price,B.coins(math.floor((t.quoted or t.total)/t.q+.5)))
    label(row.outcome,color..result.."|r  "..(row.wins or 0).."W / "..(row.loss or 0).."L")
    label(row.mode,(t.live and "Auto" or "Manual").." / "..(t.wait and "Wait" or "Direct"))
    label(row.ah,state..(t.blocked>0 and " x"..t.blocked or ""))
    label(row.search,t.search and tostring(math.floor(t.search+.5)) or "-")
    label(row.input,ms(t.first,t.armed or t.deal))
    label(row.send,ms(t.start,t.first))
    label(row.quote,ms(t.quote,t.start))
    label(row.confirm,ms(t.confirm,t.quote))
    label(row.result,ms(t.done,t.confirm))
    label(row.events,string.format("Q %s  Sent %s  Ready %s  Drop %s  Total %s  Extra inputs %d  Next %s/%s",
        ms(t.queue,t.start),ms(t.sent,t.start),ms(t.readyAt,t.start),ms(t.drop,t.start),
        ms(t.done,t.deal or t.first),t.extra,ms(t.followQuery,t.done),ms(t.followReply,t.followQuery)))
    local avg,delta="-","-"
    if t.quoted then
        avg=string.format("%.2fc",t.quoted/t.q)
        delta=string.format("%+.2f%%",100*(t.quoted-t.total)/t.total)
    end
    local excess=t.quoted and t.cap and t.quoted-t.q*t.cap
    local diff=excess and excess>0 and ("|cffff9266Over "..excess.."c total|r") or delta
    label(row.cost,string.format("%s   Plan %.2fc   Quote %s   Cap %sc   %s",
        t.average and "Avg" or "Strict",t.total/t.q,avg,t.cap or "-",diff))
    label(row.detail,string.format("%s    Group %s ms    Detail %s ms    To ready %s ms    Total %sc / %sc",
        t.source or "-",t.batch or "-",t.detail or "-",ms(t.armed,t.deal),t.total,t.quoted or "-"))
end
local function makePanel()
    local f=D.panel(UIParent,0,0,564,856)
    f:SetFrameStrata("DIALOG")
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:EnableMouseWheel(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart",function(self) self:StartMoving() end)
    f:SetScript("OnDragStop",function(self) self:StopMovingOrSizing() end)
    f:SetScript("OnHide",function()
        B.recording=false
        stats.watches,stats.follow={},nil
    end)
    f:SetScript("OnMouseWheel",function(_,delta)
        if B.wheel(delta) then return end
        offset=math.max(0,math.min(size-visible,offset-delta))
        stats.dirty=true
    end)
    D.text(f,15,14,282,"Multiple v2.3.0  /  Purchase log","GameFontNormalLarge")
    f.range=D.text(f,298,16,105,"",nil,"RIGHT")
    D.button(f,411,9,65,"Clear",function()
        local t=history[head]
        if not t or not t.start or t.done then clear() end
    end)
    D.button(f,481,9,69,"Close",function() f:Hide() end)
    f.summary=D.text(f,15,42,536,"","GameFontHighlight")
    f.status=D.text(f,15,63,536,"","GameFontHighlight")
    f.activity=D.text(f,15,84,536,"","GameFontHighlight")
    f.recovery=D.text(f,15,105,536,"","GameFontHighlightSmall")
    f.network=D.text(f,15,126,536,"","GameFontHighlight")
    f.reasons=D.text(f,15,146,536,"","GameFontHighlightSmall")
    f.bulk=D.text(f,15,166,536,"","GameFontHighlightSmall")
    local samples=CreateFrame("Frame",nil,f)
    samples:SetPoint("TOPLEFT",f,"TOPLEFT",14,-163)
    samples:SetSize(536,20)
    samples:EnableMouse(true)
    f.samples=samples
    samples:SetScript("OnEnter",showSamples)
    samples:SetScript("OnLeave",function() GameTooltip:Hide() end)
    samples:SetScript("OnHide",function(t) if GameTooltip.IsOwned and GameTooltip:IsOwned(t) then GameTooltip:Hide() end end)
    D.fill(f,14,186,536,1,.5,.37,.19)
    local cols={{"mode",14,114,"Mode"},{"ah",129,70,"AH input"},{"search",202,54,"Search"},
        {"input",260,53,"Input"},{"send",317,53,"Send"},{"quote",374,52,"Quote"},
        {"confirm",431,61,"Confirm"},{"result",496,54,"Result"}}
    for _,c in ipairs(cols) do D.text(f,c[2],195,c[3],c[4],"GameFontNormal",c[1]=="mode" and "LEFT" or "RIGHT") end
    f.rows={}
    for i=1,visible do
        local r=CreateFrame("Frame",nil,f)
        f.rows[i]=r
        r:SetPoint("TOPLEFT",f,"TOPLEFT",0,-214-(i-1)*95)
        r:SetSize(564,94)
        if i%2==1 then D.fill(r,11,0,542,94,.95,.85,.60,.065) end
        r.when=D.text(r,14,4,111,"","GameFontNormal")
        r.item=D.text(r,128,4,155,"")
        r.price=D.text(r,284,4,85,"",nil,"RIGHT")
        r.outcome=D.text(r,373,4,177,"",nil,"RIGHT")
        r.events=D.text(r,14,43,536,"","GameFontHighlightSmall")
        r.cost=D.text(r,14,76,536,"","GameFontHighlightSmall")
        r.detail=D.text(r,14,60,536,"","GameFontHighlightSmall")
        for _,c in ipairs(cols) do r[c[1]]=D.text(r,c[2],24,c[3],"",nil,c[1]=="mode" and "LEFT" or "RIGHT") end
    end
    f.empty=D.text(f,16,215,532,"Waiting for your first purchase attempt.","GameFontHighlight","CENTER")
    D.fill(f,14,785,536,1,.5,.37,.19)
    f.intervals=D.text(f,14,794,536,"","GameFontHighlightSmall")
    f.scanIssue=D.text(f,14,813,536,"","GameFontHighlightSmall")
    f.scanError=D.text(f,14,831,536,"","GameFontHighlightSmall")
    return f
end
local resume
function B.toggleLog(ah)
    if B.recording then panel:Hide() return end
    if not panel then clear() panel=makePanel() end
    local scale=ah:GetEffectiveScale()/UIParent:GetEffectiveScale()
    local room=UIParent:GetWidth()-ah:GetRight()*scale-8
    panel:SetScale(math.min(scale*1.10,math.max(.72,room/564),UIParent:GetHeight()/860))
    if not resume then
        panel:ClearAllPoints()
        panel:SetPoint("TOPLEFT",ah,"TOPRIGHT",6,0)
    end
    panel:Show()
    B.recording=true
    stats.dirty,stats.nextPaint=true,0
    stats.lastQuery,stats.gap,stats.latency=nil,nil,nil
    stats.lastInput=nil
end
function B.closeLog()
    resume=B.recording
    if panel then panel:Hide() end
end
function B.resumeLog(ah)
    if resume and not B.recording then B.toggleLog(ah) end
    resume=nil
end
function B.paintLog(now,state,n,live,phase,eligible)
    local s=stats
    if now<s.nextPaint then return end
    s.nextPaint=now+.2
    if now>=s.sample then
        s.sample=now+1
        local fps=GetFramerate and GetFramerate() or 0
        local home,world
        if GetNetStats then local _,_,h,w=GetNetStats() home,world=h,w end
        label(panel.network,string.format("%.0f FPS    Home %s ms    World %s ms    Last UI error %s",
            fps,home or "-",world or "-",s.error and (s.error.."  "..D.realmDate("%H:%M:%S",s.errorTime)) or "-"))
        s.dirty=true
    end
    local mode=db.preview and "TEST" or phase=="quote" and "Checking price" or phase=="sent" and "Purchasing"
        or eligible and "Deal" or live and "Scanning" or "Manual"
    if not s.dirty and state==s.state and n==s.n and mode==s.mode then return end
    s.dirty,s.state,s.n,s.mode=false,state,n,mode
    local f=panel
    local resolved=s.wins+s.failed
    local rate=resolved>0 and string.format("%.0f%%",100*s.wins/resolved) or "-"
    label(f.summary,string.format("Bought %d   Over cap %d   Other misses %d   Unknown %d   Win %s   Blocked %d",
        s.wins,s.over,s.failed-s.over,s.unknown,rate,s.blocked))
    label(f.status,string.format("%s    AH %s    %d searches/min    Gap %s ms    Reply %s ms",
        mode,state,n,s.gap or "-",s.latency or "-"))
    label(f.activity,string.format("Inputs %d   Skipped %d (%s)   Timeouts %d   Drops %d   Target %.2fs",
        s.inputs,s.ignored,s.skip or "-",s.timeouts,s.drops,db.liveInterval))
    local h=B.scanHealth
    label(f.recovery,string.format("%s   Groups %d/%d   Prices %s/%d   Gap %s ms   Reply %s ms   Detail %s ms",
        B.mode or "Idle",h.ok,h.sent,h.coverage or "-",h.size or 0,h.interval or "-",h.reply or "-",s.detail or "-"))
    label(f.intervals,"Last gaps (s), enabled rows in order     "..B.intervals())
    label(f.scanIssue,string.format("%s   Failed %d   Timeouts %d   Recovered %d   Mixed %d   Empty %d",
        h.waiting and "|cffffba61Scan issue|r" or "Session",h.fail,h.timeouts,h.recovered,h.foreign,h.empty))
    label(f.scanError,h.last and "Last error   "..h.last or "Times in ms. AH events are shared. Scroll for older attempts.")
    label(f.reasons,string.format("Candidates %d    No match %d    Over cap %d    Strict skips %d    After confirm %d",
        s.candidates,s.missed,s.over,s.changed,s.afterConfirm))
    local last=""
    if s.bulkID then
        last=string.format("   #%d x%d   Skipped low %sc",s.bulkID,s.bulkQty,s.bulkLow or "-")
        if s.bulkQty>1 then last=last.." in "..s.bulkDelay.." ms" end
    end
    label(f.bulk,string.format("|cff86caffBulk|r  Watches %d   To 2+ %d   Skips %d%s",
        s.bulkWatches,s.bulkUpgrades,s.bulkSkips,last))
    label(f.range,size==0 and "" or string.format("%d-%d / %d",offset+1,math.min(offset+visible,size),size))
    f.empty:SetShown(size==0)
    for i,r in ipairs(f.rows) do drawRow(r,i+offset<=size and history[(head-i-offset)%capacity+1]) end
end
