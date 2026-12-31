-- One outstanding request. A browse result is a lead, never authority to buy.
local _,B=...
local D,A=DarnastAddons,C_AuctionHouse
local L,log=B.log,B.trace
local cfg,session,job,plan,inspection,keys
local nextAt,history,ownCall=0,{},false
local recent,seen,catalog={},{},{}
local bought={}
local order,index,pass,more,wide,advance,repeatAt
local pending,recheck,refresh={},0,false
local priority,focusPass,focused,follow
local announced={}
local exactRun,renewedLast=0,false
function B.notify(r,t)
    if not r or not r.auction or announced[r.auction] then return end
    announced[r.auction]=t
    log("OK","BUY ready %d   gain %d   gear %.2fs",r.auction,r.gain,t-r.at)
    local play=PlaySound or (C_Sound and C_Sound.PlaySound)
    if play and cfg.coins~=false then
        pcall(play,SOUNDKIT and SOUNDKIT.LOOT_WINDOW_COIN_SOUND or 120,"Master")
    end
end
B.offers={}
B.prices={};B.rows={}
local function key(k)
    return table.concat({k.itemID,k.itemLevel or 0,k.itemSuffix or 0,k.battlePetSpeciesID or 0},":")
end
local function active()
    return (B.running or inspection) and B.visible() and not B.db.pending and not InCombatLockdown()
end
local function resetRows()
    plan=nil; B.displayed=nil; B.rows={}; pending={}; L.pending=0
    B.offers={};priority=nil;recent={};exactRun=0;renewedLast=false
end
local function clear()
    if job then L.cancel(job,"reset") end
    L.wait(nil,GetTime())
    job,inspection,B.comparison,follow=nil,nil,nil,nil
    resetRows()
    B.prices={};B.reason=nil;B.detail=nil;B.missIcon=nil;refresh=false
end
function B.stop(msg)
    if B.running or inspection or job or plan then
        log("SCAN","Stop   %s   queued %d",msg or "manual",#B.rows)
    end
    clear()
    B.running=false;B.resume=false
    B.status=msg or "Stopped"
end
function B.setSession()
    B.stop("Choose filters, then Scan. All buys are real.")
    cfg=B.cfg
    cfg.fee=D.side=="Neutral" and 15 or 5
    session=B.session(); B.current=session
    L.resetRun()
    log("SCAN","Tab opened   AH %d%%   pending %s",cfg.fee,B.db.pending and "YES" or "no")
    seen={};recent={};catalog={}
end
local function selectBand()
    -- Rows retain their own bracket and timestamps across rotation.
    pending={}; L.pending=0
    pass,more,wide,advance=0,false,false,false
    B.bandNow=order[index]
    B.position=index; B.total=#order
    keys={}; B.keys=keys
    local done={}
    local function include(id)
        if not done[id] then done[id]=true; keys[#keys+1]=id end
    end
    if not B.bandNow then return end
    local r=B.bands[B.bandNow]
    for _,q in ipairs(B.list(cfg.grades,2,4)) do
        local m=B.model(q,2,r[2],cfg.boost)
        if m then
            for _,o in ipairs(m) do include(o.id) end
        end
    end
    log("SCAN","iLvl %s (%d/%d)   materials %s",B.level(B.bandNow),index,#order,table.concat(keys,","))
end
function B.configure()
    if not cfg then return end
    order=B.selections();index=#order
    focusPass=0
    focused=#order==1 and order[1]==9 and cfg.grades[2] and not cfg.grades[3] and not cfg.grades[4]
        and cfg.types[4] and not cfg.types[2]
    -- Lead with 56-60 if selected, then visit every enabled bracket.
    for j,i in ipairs(order) do if i==10 then index=j end end
    selectBand()
end
function B.start()
    if not B.visible() or InCombatLockdown() or B.db.pending then
        log("SKIP","Cannot start   "..(B.db.pending and "order lock" or InCombatLockdown() and "combat" or "inactive"))
        return
    end
    if B.running then
        -- Repeated wheel ticks cannot cancel the reply we are waiting for.
        if not refresh and (not repeatAt or GetTime()-repeatAt>=.6) then
            refresh=true;repeatAt=GetTime();plan=nil; B.displayed=nil
            B.status="Refreshing after current request..."
            log("SCAN","Refresh queued   current reply preserved")
        else log("SCAN","Refresh combined with previous input")
        end
        return
    end
    if L.run>0 and session and (session.pages>0 or session.checked>0 or session.bought>0) then
        session=B.session();B.current=session
    end
    seen={};announced={}
    L.run=L.run+1; L.resetRun()
    log("SCAN","Start run %d   offers %.1fs   materials %.1fs",L.run,B.offerTTL,B.quoteTTL)
    L.config("Start")
    clear(); B.configure()
    if not B.bandNow then
        log("WARN","No compatible band")
        B.stop("Epic estimates start at iLvl 40. Pick a higher band.")
        return
    end
    B.beginSnapshot()
    B.running=true; B.status="Checking live materials..."
end
local function removeCode(rows,code)
    for i=#rows,1,-1 do if rows[i].code==code then table.remove(rows,i) end end
end
local function backoff(reason,remove)
    log("WARN",reason)
    if job then L.cancel(job,"backoff") end
    L.wait(nil,GetTime())
    -- Drop the gesture. Retain unrelated exact results at their original age.
    if remove and plan then removeCode(B.offers,plan.code);removeCode(B.rows,plan.code) end
    if job and job.type=="gear" then
        local code=key(job.key)
        for _,r in ipairs(B.offers) do if r.code==code then r.invalid=true end end
    end
    job=nil;plan=nil;B.displayed=nil;priority=nil;more=false
    pending={};L.pending=0
    nextAt=math.max(nextAt,GetTime()+.85)
    B.status=reason
end
local function budget(t)
    while history[1] and t-history[1]>=60 do table.remove(history,1) end
    return #history<90
end
local function send(now,k,f,...)
    k.at=now; job=k
    if k.type=="gear" then
        exactRun=exactRun+1;renewedLast=k.renewal or false
    else exactRun=0 end
    nextAt=now+.68
    history[#history+1]=now
    L.request(k,now,#history)
    ownCall=true
    local ok,result=pcall(f,...)
    ownCall=false
    if not ok or result==false then
        if not ok then L.failure("Send",result) else log("ERR","Request returned false") end
        backoff("Search unavailable. Waiting...")
    end
end
function B.watchQueries()
    if not hooksecurefunc or not A then return end
    for _,name in ipairs({"SendSearchQuery","SendSellSearchQuery","SearchForItemKeys","SendBrowseQuery",
        "RefreshCommoditySearchResults","RefreshItemSearchResults","RequestMoreBrowseResults"}) do
        if A[name] then
            hooksecurefunc(A,name,function(arg)
                if ownCall then return end
                if not B.running and not inspection then return end
                local t=GetTime()
                L.other=L.other+1
                log("WAIT","Other AH query   "..name)
                budget(t); history[#history+1]=t
                -- Other addons often check unrelated materials during a scan.
                -- Only abandon requests whose replies can actually collide.
                local item=type(arg)=="table" and arg.itemID or type(arg)=="number" and arg
                local browse=name=="SendBrowseQuery" or name=="RequestMoreBrowseResults" or name=="SearchForItemKeys"
                local collision=job and (browse and (job.type=="browse" or job.type=="page")
                    or not browse and (not item or item==(job.id or (job.key and job.key.itemID))))
                if collision or (not item and not browse) then
                    backoff("Other AH search detected. Rechecking...")
                elseif browse or (plan and plan.info.id==item) then
                    -- Discard the displayed input target until the next paint.
                    B.displayed=nil
                    if browse then more=false end
                end
            end)
        end
    end
end
local function sorted(mode)
    local sorts=Enum.AuctionHouseSortOrder
    return {{sortOrder=sorts[mode] or sorts.Price,reverseSort=false}}
end
-- Idle tab only. A held Shift can value a different bracket without arming
-- a buy or disturbing either herb buyer. Nothing is fetched outside this tab.
function B.inspect(m,x)
    if not B.cfg.itemTooltips or B.running or not B.visible() or B.db.pending or InCombatLockdown() then return end
    if inspection and inspection.link==x.link then return end
    clear()
    local list={}
    for _,o in ipairs(m) do list[#list+1]=o.id end
    local suffix=x.link and tonumber(x.link:match("item:%d+:[^:]*:[^:]*:[^:]*:[^:]*:[^:]*:([%-0-9]+)")) or 0
    inspection={list=list,link=x.link,model=m,key=A.MakeItemKey(x.id,x.level,suffix or 0)}
    log("USER","Shift inspect   item %d   iLvl %d",x.id,x.level)
    B.status="Shift inspection: "..x.name
end
function B.endInspection()
    if not inspection or B.running then return end
    log("USER","Shift inspection ended")
    clear();B.status="Inspection ended."
end
local function observeTip(t)
    if not B.cfg.itemTooltips or not IsShiftKeyDown() or not GameTooltip:IsShown() or B.tipLink~=inspection.link then
        B.endInspection();return
    end
    for _,id in ipairs(inspection.list) do
        local a=B.prices[id]
        if not a or t-a.at>B.quoteTTL-1.5 then
            send(t,{type="price",id=id},D.query,id)
            return
        end
    end
    if not inspection.checked or t-inspection.checked>2 then
        inspection.checked=t
        send(t,{type="compare",key=inspection.key},A.SendSearchQuery,inspection.key,sorted("Buyout"),true)
    end
end
local function browse(now)
    local b=B.bands[B.bandNow]
    local f=Enum.AuctionHouseFilter or {}
    local names={[2]="UncommonQuality",[3]="RareQuality",[4]="EpicQuality"}
    local filters,classes={},{}
    for _,q in ipairs(B.list(cfg.grades,2,4)) do
        if f[names[q]] and (q~=4 or b[2]>=40) then filters[#filters+1]=f[names[q]] end
    end
    -- The Forever AH filters required level. The actual link controls eligibility.
    -- Retry empty class-filtered replies without class restrictions.
    if not wide then
        for _,class in ipairs(B.list(cfg.types,2,4,2)) do classes[#classes+1]={classID=class} end
    end
    local query={searchString="",sorts=sorted("Price"),filters=filters,
        minLevel=math.max(0,b[1]-(wide and 12 or 7)),maxLevel=math.min(60,b[2]),itemClassFilters=classes}
    if focused and not wide then
        focusPass=focusPass%3+1
        if focusPass<3 then query.minLevel=46;query.maxLevel=50 end
    end
    log("SCAN","Required %d-%d   AH filters %s   %d classes   %s",
        query.minLevel,query.maxLevel,table.concat(filters,","),#classes,wide and "wide" or "normal")
    send(now,{type="browse"},A.SendBrowseQuery,query)
end
local function compare(a,b)
    if a.gain~=b.gain then return a.gain>b.gain end
    if a.price~=b.price then return a.price<b.price end
    return a.code<b.code
end
local models={}
local function valuation(x,t)
    if not B.accepts(x,B.band(x.level)) then return end
    local n=x.level*100+x.q*10+x.class+(cfg.boost and 1 or 0)
    local m=models[n]
    if not m then m=B.model(x.q,x.class,x.level,cfg.boost);models[n]=m end
    if m then return B.value(m,B.prices,t,cfg),m end
end
local function forget(code)
    removeCode(B.offers,code)
    if plan and plan.code==code then plan=nil;B.displayed=nil end
    if priority and priority.code==code then priority=nil end
end
local function qualifies(r,t)
    if t<r.at or t-r.at>B.leadTTL then return end
    local v=valuation(r.info,t)
    if v and v.cap>=r.price and v.conservative>r.price then return v end
end
B.leadValue=qualifies
-- A green row describes a recent exact auction. Only the displayed
-- first row can buy, and it must pass the live client checks again.
local function verified(r,v,t)
    if not r.auction or r.invalid or bought[r.auction] or t<r.at or t-r.at>B.offerTTL
        or not v or r.net~=v.net then return false end
    for id,price in pairs(r.inputs) do
        if not B.prices[id] or B.prices[id].p~=price then return false end
    end
    return true
end
function B.verified(r,t)
    return verified(r,qualifies(r,t),t)
end
function B.ranked(t)
    local rows,used,values={},{},{}
    local wallet=GetMoney()
    local function collect(list)
        for _,r in ipairs(list) do
            if not r.probe and not used[r.code] and t>=r.at and t-r.at<=B.leadTTL then
                used[r.code]=true
                local x=r.info
                local id=x.level*100+x.q*10+x.class
                if values[id]==nil then values[id]=valuation(x,t) or false end
                local v=values[id]
                if v and r.price<=v.cap and r.price<v.conservative then
                    rows[#rows+1]={row=r,val=v,price=r.price,code=r.code,gain=v.net-r.price,
                        verified=verified(r,v,t) and r.price<=wallet,
                        skip=r.blocked or r.price>wallet or false}
                end
            end
        end
    end
    collect(B.offers);collect(B.rows)
    table.sort(rows,function(a,b)
        if a.skip~=b.skip then return not a.skip end
        if a.verified~=b.verified then return a.verified end
        return compare(a,b)
    end)
    return rows
end
local function first(t,rows)
    if not rows and #B.offers==0 and #B.rows==0 then return end
    local top=(rows or B.ranked(t))[1]
    if top and not top.skip then return top.row,top.val,top.verified end
end
function B.checking(r)
    return (priority and priority.code==r.code) or (job and job.type=="gear" and key(job.key)==r.code)
end
function B.recheck(r)
    if not r or r.blocked or not active() or not B.running or not qualifies(r,GetTime()) then return end
    if priority and priority.code==r.code then return end
    if job and job.type=="gear" and key(job.key)==r.code then
        priority=nil
        log("USER","Recheck already in flight %s",r.code)
        return
    end
    -- A row click requests another quote only. Never remember a buy input.
    log("USER","Recheck %s   last ask %d",r.code,r.price)
    if plan==r then plan=nil;B.displayed=nil end
    priority=r
    B.status="Rechecking "..r.info.name..". No order sent."
end
local function evaluate(rows,at,retry)
    local t=GetTime()
    local result,added,values={},{},{}
    -- All rows on this page share a quote snapshot. Even the same item
    -- level may use different tables for armour, weapons and quality.
    local function pageValue(x)
        local n=x.level*100+x.q*10+x.class
        if not values[n] then
            local v,m=valuation(x,t)
            values[n]={v,m}
        end
        return values[n][1],values[n][2]
    end
    local a={total=0,loading=0,excluded=0,over=0,matched=0,unpriced=0,late=0}
    -- Keep diagnostics separate from the existing per-tab SavedVariables.
    local diag=setmetatable({incoming={}},{__index=a})
    local incoming=diag.incoming
    local function count(reason)
        local bucket=a[reason]~=nil and a or diag
        bucket[reason]=(bucket[reason] or 0)+1
        if incoming then incoming[reason]=(incoming[reason] or 0)+1 end
    end
    local checked={}
    for _,r in ipairs(B.offers) do checked[r.code]=r end
    local function insert(k,p,stamp,x)
        if not k or not k.itemID or not p or p<1 then count("invalid");return end
        local code=key(k)
        if added[code] then count("dup");return end
        added[code]=true
        a.total=a.total+1
        if t-stamp>B.leadTTL then count("late");return end
        x=x or catalog[k.itemID]
        if not x then
            local why
            x,why=B.describe(k.itemID)
            if x then catalog[k.itemID]=x
            elseif why=="loading" then
                a.loading=a.loading+1
                if #pending<240 then
                    pending[#pending+1]={itemKey=k,minPrice=p,at=stamp}
                    if not retry and C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(k.itemID) end
                end
                return
            elseif why then
                diag.invalidReasons=diag.invalidReasons or {}
                diag.invalidReasons[why]=(diag.invalidReasons[why] or 0)+1
            end
        end
        -- Required-level searches overlap. Use a neighbouring selected
        -- band immediately only when its own material book is fresh.
        if not x or not B.band(x.level) or not B.accepts(x,B.band(x.level)) then
            a.excluded=a.excluded+1
            local why=not x and "invalid" or not cfg.levels[B.band(x.level)] and "level"
                or not cfg.grades[x.q] and "grade" or "class"
            count(why)
            if not diag.sample then
                diag.sample=string.format("%s %d  key %d  iLvl %d  req %d  q%d  type %d",why,k.itemID,
                    k.itemLevel or 0,x and x.level or 0,x and x.req or 0,x and x.q or 0,x and x.class or 0)
            end
            return
        end
        local v,m=pageValue(x)
        if not v then
            count("unpriced")
            if not diag.missing then diag.missing=L.missing(x,m,t) end
            return
        end
        a.matched=a.matched+1
        if p>v.cap or p>=v.conservative then
            count("over")
            local why=v.binding
            count(why)
            if not a.gap or p-v.cap<a.gap then
                diag.missID=x.id;diag.missNet=v.net;diag.floor=v.conservative;diag.icon=x.icon
                a.gap=p-v.cap; a.name=x.name; a.ask=p; a.limit=math.max(0,v.cap)
                a.by=why=="hard" and "Max buy" or why=="profit" and "Min profit" or why=="roi" and "ROI" or "No gain"
            end
            return
        end
        if (recent[code] or 0)>t then count("recent");return end
        local offer=checked[code]
        if offer and p<offer.price and not offer.invalid then
            -- A newly undercut key deserves an early lookup, but a
            -- recurring own/invalid low hint must not consume every slot.
            if offer.lastHint~=p or t-(offer.hintAt or 0)>=7 then
                offer.lastHint=p;offer.hintAt=t;offer.undercut=true
            end
        end
        count(m.disputed and "blocked" or "eligible")
        result[#result+1]={key=k,at=stamp,info=x,code=code,price=p,net=v.net,
            gain=v.net-p,blocked=m.disputed}
    end
    for _,r in ipairs(rows or {}) do insert(r.itemKey,r.minPrice,r.at or at) end
    incoming=nil
    -- Carried rows never count as new observations or refresh their own ages.
    for _,r in ipairs(B.rows) do
        if not added[r.code] then
            local v=qualifies(r,t)
            if v then
                r.net=v.net;r.gain=v.net-r.price
                result[#result+1]=r
            end
        end
    end
    table.sort(result,compare)
    local removed=math.max(0,#result-80)
    while #result>80 do table.remove(result) end
    B.rows=result
    if #rows>0 or not retry then
        L.page(diag,result,retry,#rows,#pending,removed)
        if not retry then
            session.rows=(session.rows or 0)+a.total
            session.matched=(session.matched or 0)+a.matched
        end
        if retry and a.matched>0 then session.matched=(session.matched or 0)+a.matched end
        if not retry or a.matched>0 or a.loading>0 then
            B.reason=string.format("Last page   %d entries    %d in filters    %d over limit    %d loading",
                a.total,a.matched,a.over,a.loading)
            B.missIcon=diag.icon
            if a.gap then
                local gain=diag.floor-a.ask
                B.detail=a.name.."   Ask "..B.money(a.ask).."   Profit "..B.money(gain)..
                    string.format("   ROI %.2f%%",100*gain/a.ask).."   Max pay "..B.money(a.limit).." ("..a.by..")"
            elseif a.total==0 then B.detail="Empty AH reply. Retrying with broader filters."
            elseif a.late>0 then B.detail="Late AH response. Waiting for fresh listings."
            elseif a.loading>0 then B.detail="Waiting for equipment details from the game."
            elseif a.unpriced>0 then B.detail="Some gear needs fresh material prices."
            elseif a.matched==0 then B.detail="No eligible gear in this page's item levels and classes."
            else B.detail="Checking live buyouts against the selected limits." end
            session.lastPage=a
        end
    end
    return a
end
local function valid(r,k)
    if not r or not r.itemKey or key(r.itemKey)~=key(k) then return false,"key" end
    if not r.auctionID or r.auctionID<=0 then return false,"auction" end
    if bought[r.auctionID] then return false,"purchased" end
    if r.quantity~=1 then return false,"quantity" end
    if r.containsOwnerItem~=false or r.containsAccountItem~=false then
        return false,(r.containsOwnerItem or r.containsAccountItem) and "owned" or "flags"
    end
    if not r.buyoutAmount or r.buyoutAmount<=0 then return false,"buyout" end
    if not r.itemLink then return false,"link" end
    return true
end
local function detail(k,at,renewal)
    local now=GetTime()
    if now<at or now-at>B.gearTTL then
        log("SKIP","Exact reply %d expired   %.2fs",k.itemID,now-at)
        return
    end
    local code=key(k)
    local best,details
    local counts={}
    local n=A.GetNumItemSearchResults(k) or 0
    for i=1,n do
        local r=A.GetItemSearchResultInfo(k,i)
        local ok,why=valid(r,k)
        if ok and (not best or r.buyoutAmount<best.price) then
            local x,err=B.describe(r.itemLink)
            if x and x.id==k.itemID and B.accepts(x,B.band(x.level)) then
                local v,m=valuation(x,now)
                local p=r.buyoutAmount
                if not v then why="unpriced"
                elseif m.disputed then why="preview"
                elseif p>v.cap or v.conservative<=p then why="limit"
                elseif p>GetMoney() then why="funds"
                else
                    best={at=at,key=k,info=x,code=code,price=p,auction=r.auctionID,link=r.itemLink,
                        gain=v.net-p,net=v.net,chance=B.chance(m,p,B.prices,cfg)}
                    details=v
                end
                if why and not counts[why] then
                    log("SKIP","%s %d   price %d   limit %s   net %s",why,k.itemID,p,
                        v and v.cap or "-",v and v.net or "-")
                end
            else why=err or "ineligible" end
        elseif ok then why="higher" end
        if why then counts[why]=(counts[why] or 0)+1 end
    end
    log("CHECK","Exact %s  %d listings  %.2fs",code,n,now-at)
    L.rejections(counts)
    session.checked=session.checked+1
    recent[code]=now+1.4
    removeCode(B.rows,code)
    local previous
    for _,r in ipairs(B.offers) do if r.code==code then previous=r;break end end
    if previous then forget(code) end
    if best then
        log("OK","Verified %d   auction %d   cost %d   net %d",best.info.id,best.auction,best.price,best.net)
        log("OK","Floor %d   limit %d   age %.2fs",details.conservative,details.cap,details.age)
        log("OK","Gain %d   ROI %.1f%%   profit chance %.1f%%",best.gain,best.gain*100/best.price,best.chance*100)
        if best.info.q==2 and cfg.boost then
            local normal=B.value(B.model(2,best.info.class,best.info.level,false),B.prices,now,cfg)
            if normal then
                best.baseGain=normal.net-best.price
                best.basePass=normal.cap>=best.price
                log("CHECK","Normal gain %d   %s   shared Salvager",best.baseGain,
                    best.basePass and "passes" or "below limit")
            end
        end
        best.inputs={}
        for _,o in ipairs(B.model(best.info.q,best.info.class,best.info.level,cfg.boost)) do
            best.inputs[o.id]=B.prices[o.id].p
        end
        best.renewed=renewal
        -- Preserve row identity and hover only for the same verified deal.
        if previous and previous.auction==best.auction and previous.link==best.link
            and previous.price==best.price and verified(previous,details,now) then
            previous.undercut=nil
            for field,value in pairs(best) do previous[field]=value end
            best=previous
        end
        table.insert(B.offers,1,best)
        B.status="Exact check complete."
        if not seen[best.auction] then
            session.qualified=session.qualified+1
            seen[best.auction]=true
        end
    else
        log("SKIP","No valid exact listing   "..code)
        B.missIcon=nil; B.detail="No eligible buyout on recheck. See Logs for the reason."
        B.status=B.detail
    end
end
local function stillValid(now)
    return plan and plan.price<=GetMoney() and B.verified(plan,now)
end
function B.ready(rows)
    if refresh or not active() or not B.running then return end
    local r,_,confirmed=first(GetTime(),rows)
    if confirmed and not B.checking(r) then
        plan=r
        return r
    end
end
-- A wheel gesture never persists. Only an already painted BUY can spend.
function B.wheel()
    if not B.running or not B.canBuy() or not active() then return end
    if B.displayed then B.buy();return end
    if priority or (job and job.type=="gear") then return end
    local r=first(GetTime())
    if r and not B.verified(r,GetTime()) then B.recheck(r) end
end
local function nextBand()
    if #order>1 then index=(index-2)%#order+1 end
    selectBand()
    B.expireTip(true)
end
function B.tick()
    if not active() then return end
    local t=GetTime()
    if B.running then B.indexSnapshot(t,catalog) end
    for i=#B.offers,1,-1 do
        local r=B.offers[i]
        if t-r.at>B.leadTTL then forget(r.code) end
    end
    if plan and (not stillValid(t) or refresh) then
        log("SKIP","Disarmed %d   age %.2fs   %s",plan.auction,t-plan.at,
            t-plan.at>B.offerTTL and "expired" or refresh and "refresh" or "price or funds")
        plan=nil;B.displayed=nil
        B.status="Rechecking offers. Wait for BUY."
    end
    if job then
        if t-job.at>2.75 then
            L.timeouts=L.timeouts+1
            backoff("No timely response. Retrying scan.")
        end
        return
    end
    if #pending>0 and t>=recheck then
        local a=pending;pending={};recheck=t+.18
        evaluate(a,t,true)
    end
    if not D.ready() then
        if plan and B.canBuy() then nextAt=math.max(nextAt,t+.30) end
        L.wait("AH throttle",t);return
    end
    if t<nextAt then return end
    if not budget(t) then L.wait("90 per minute",t);B.status="Search budget reached. Waiting...";return end
    L.wait(nil,t)
    if inspection then observeTip(t);return end
    if refresh then
        -- Keep fresh material quotes and any first candidate. Force a new
        -- browse once the current page has had a chance to verify.
        log("SCAN","Refresh active")
        refresh=false;more=false
    end
    local function refreshInput(r,v)
        -- Refresh the oldest material just before its four-minute limit.
        if v.age<B.quoteTTL-6 then return false end
        local _,model=valuation(r.info,t)
        local id
        for _,o in ipairs(model) do
            if not id or B.prices[o.id].at<B.prices[id].at then id=o.id end
        end
        log("PRICE","Lead %s   renew %d",r.code,id)
        B.status="Refreshing "..D.name(id)
        send(t,{type="price",id=id},D.query,id)
        return true
    end
    if priority then
        local r=priority
        local v=qualifies(r,t)
        if v and refreshInput(r,v) then return end
        priority=nil
        if v then
            log("CHECK","Manual %s   age %.2fs",r.code,t-r.at)
            B.status="Rechecking "..r.info.name
            send(t,{type="gear",key=r.key},A.SendSearchQuery,r.key,sorted("Buyout"),true)
            return
        end
        log("SKIP","Recheck expired   "..r.code)
    end
    -- A changed quote can belong to an offer from another band. Repair
    -- that book before continuing the current band, without resetting it.
    for _,offer in ipairs(B.offers) do
        for id in pairs(offer.inputs) do
            local quote=B.prices[id]
            if not quote or t-quote.at>B.quoteTTL then
                B.status="Checking "..D.name(id)
                send(t,{type="price",id=id},D.query,id)
                return
            end
        end
    end
    local missing,oldest,thin
    for _,id in ipairs(keys) do
        local a=B.prices[id]
        if not a then missing=id;break end
        if not a.p then thin=thin or id end
        if not oldest or a.at<B.prices[oldest].at then oldest=id end
    end
    if not missing and oldest and t-B.prices[oldest].at<B.quoteTTL-6 then
        B.seedBand(B.bandNow,t,B.rows,recent)
    end
    -- Use at most two automatic exact checks before another discovery
    -- slot. Alternate new leads with due renewals under sustained load.
    local candidate,val,renewal
    if exactRun<2 then
        local due,lead
        for i,e in ipairs(B.ranked(t)) do
            local r=e.row
            if e.verified then
                if refreshInput(r,e.val) then return end
                if i<=(B.visibleRows or 8) and (r.undercut or t-r.at>=(i==1 and 7 or 11)) then
                    if not due or r.at<due.row.at then due=e end
                end
            elseif not e.skip and not lead and (recent[r.code] or 0)<=t then lead=e end
        end
        -- Hidden Full Scan hints and repeat copies can only prompt a lookup.
        for _,r in ipairs(B.rows) do
            if r.probe and r.price<=GetMoney() then
                local v=qualifies(r,t)
                if v and (not lead or v.net-r.price>lead.gain) then
                    lead={row=r,val=v,gain=v.net-r.price}
                end
            end
        end
        -- Give a potentially stronger lead (including another copy)
        -- the next slot unless the current top is about to expire.
        local urgent=due and t-due.row.at>=B.offerTTL-4
        if due and (urgent or not lead or (not renewedLast and lead.gain<=due.val.net-due.row.price)) then
            candidate,val,renewal=due.row,due.val,true
        elseif lead then candidate,val=lead.row,lead.val end
    end
    if candidate then
        if refreshInput(candidate,val) then return end
        if candidate.probe then removeCode(B.rows,candidate.code) end
        log("CHECK","%s %s   ask %d   age %.2fs",renewal and "Renew" or "Pick",candidate.code,candidate.price,t-candidate.at)
        B.status="Verifying "..candidate.info.name
        if plan==candidate then B.displayed=nil end
        send(t,{type="gear",key=candidate.key,renewal=renewal},A.SendSearchQuery,candidate.key,sorted("Buyout"),true)
        return
    end
    if #pending>0 then B.status="Loading equipment details...";return end
    if advance and #pending==0 then
        if #order>1 then nextBand();return end
        advance=false;pass=0
    end
    if thin and not missing and (#order>1 or t-B.prices[thin].at>=2.2) then
        if #order>1 and not more and pass==0 then
            -- A missing crystal need not suppress a different grade.
            local useful=false
            for _,q in ipairs(B.list(cfg.grades,2,4)) do
                local m=B.model(q,2,B.bands[B.bandNow][2],cfg.boost)
                if m and B.value(m,B.prices,t,cfg) then useful=true;break end
            end
            if not useful then
                log("SKIP","Thin %d   skipping band",thin)
                B.missIcon=nil; B.detail="Thin market for "..D.name(thin)..". Checking the next bracket."
                B.prices[thin]=nil;nextBand();return
            end
        elseif #order==1 and t-B.prices[thin].at>=2.2 then missing=thin end
    end
    local id=missing or (oldest and t-B.prices[oldest].at>=B.quoteTTL-1.25 and oldest)
    if id then
        local prev=B.prices[id]
        log("PRICE","%d   %s   age %.2fs",id,not prev and "missing" or not prev.p and "thin" or "renew",prev and t-prev.at or 0)
        B.status="Checking "..D.name(id)
        send(t,{type="price",id=id},D.query,id)
        return
    end
    if thin then B.status="Insufficient depth for "..D.name(thin)
    else B.status="Scanning equipment..." end
    if not more then browse(t)
    else send(t,{type="page"},A.RequestMoreBrowseResults) end
end
function B.result(ev,arg)
    -- A receipt can take several seconds. Invalidate changed quotes and
    -- auctions even while a pending order pauses discovery and buying.
    if not active() and not (B.db.pending and B.resume and B.visible()) then return end
    local original=ev
    if ev=="ITEM_SEARCH_RESULTS_ADDED" then ev="ITEM_SEARCH_RESULTS_UPDATED" end
    local commodity=ev=="COMMODITY_SEARCH_RESULTS_UPDATED" or ev=="COMMODITY_SEARCH_RESULTS_ADDED"
    -- Even a recent quote is too old if the client already reports a
    -- change. Requery instead of treating another request as our snapshot.
    if commodity and B.prices[arg] and not (job and job.type=="price" and arg==job.id) then
        local price=B.book(D.book(arg))
        if price and price==B.prices[arg].p then
            log("PRICE","%d unchanged   original age kept",arg)
            return
        end
        log("WARN","%d changed %s -> %s   invalidating quote",arg,B.prices[arg].p or "-",price or "-")
        B.prices[arg]=nil
        for _,r in ipairs(B.offers) do if r.inputs[arg] then r.invalid=true end end
        if plan and not stillValid(GetTime()) then plan=nil; B.displayed=nil end
        B.status="Material changed. Rechecking..."
        B.expireTip(true)
        return
    end
    if ev=="AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED" or ev=="AUCTION_HOUSE_BROWSE_FAILURE"
        or ev=="AUCTION_HOUSE_SHOW_ERROR" then
        if ev=="AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED" then L.drops=L.drops+1 end
        log("ERR","%s  %s",ev,type(arg)=="number" and arg or "")
        backoff("AH busy. Rechecking..."); return
    end
    if ev=="ITEM_SEARCH_RESULTS_UPDATED" and arg then
        local code=key(arg)
        for _,offer in ipairs(B.offers) do
            if offer.code==code then
                local same=false
                for i=1,(A.GetNumItemSearchResults(arg) or 0) do
                    local r=A.GetItemSearchResultInfo(arg,i)
                    if valid(r,arg) and r.auctionID==offer.auction and r.buyoutAmount==offer.price
                        and r.itemLink==offer.link then same=true; break end
                end
                if not same then
                    forget(code);removeCode(B.rows,code)
                    log("WARN","Changed or absent   removed %d",offer.auction)
                else log("CHECK","Unchanged %d   original age kept",offer.auction) end
                break
            end
        end
    end
    if not job then
        if not inspection then log("WAIT","No request   "..ev) end
        return
    end
    local j=job
    if j.type=="price" and commodity and arg==j.id then
        L.response(j,original);job=nil
        local rows=D.book(arg)
        local p,ignored=B.book(rows)
        L.price(arg,rows,p,ignored)
        local old=B.prices[arg]
        B.prices[arg]={at=j.at,p=p,ignored=ignored}
        if old and p~=old.p then
            for _,r in ipairs(B.offers) do if r.inputs[arg] then r.invalid=true end end
        end
        if old and p~=old.p and plan and not stillValid(GetTime()) then
            log("WARN","Repriced %d   disarmed %d",arg,plan.auction)
            plan=nil;B.displayed=nil
        end
        if not inspection then evaluate({},j.at,true) end
        B.expireTip(true)
    elseif j.type=="compare" and ev=="ITEM_SEARCH_RESULTS_UPDATED" and arg and key(arg)==key(j.key) then
        L.response(j,original);job=nil
        local best
        for i=1,(A.GetNumItemSearchResults(arg) or 0) do
            local listing=A.GetItemSearchResultInfo(arg,i)
            if valid(listing,arg) and (not best or listing.buyoutAmount<best) then best=listing.buyoutAmount end
        end
        log("CHECK","Shift inspect %d   lowest %s",arg.itemID,best or "-")
        B.comparison=best and {link=inspection.link,at=j.at,price=best} or nil
        B.expireTip(true)
    elseif j.type=="gear" and ev=="ITEM_SEARCH_RESULTS_UPDATED" and arg and key(arg)==key(j.key) then
        L.response(j,original);job=nil; detail(j.key,j.at,j.renewal)
    elseif (j.type=="browse" or j.type=="page") and (ev=="AUCTION_HOUSE_BROWSE_RESULTS_UPDATED"
        or ev=="AUCTION_HOUSE_BROWSE_RESULTS_ADDED") then
        L.response(j,original);job=nil;pass=pass+1;session.pages=session.pages+1
        local rows=ev=="AUCTION_HOUSE_BROWSE_RESULTS_ADDED" and arg or A.GetBrowseResults()
        -- Merge leads across pages, retaining each original request time.
        local stats=evaluate(rows or {},j.at)
        more=A.HasFullBrowseResults and not A.HasFullBrowseResults() and A.RequestMoreBrowseResults~=nil
        local partial=more
        if not more and not wide and stats.matched==0 and stats.loading==0 then
            wide=true
        elseif not more or (#order>1 and pass>=3) or (focused and pass>=(focusPass==3 and 3 or 2)) then
            advance=true;more=false;wide=false
        end
        log("PAGE","Pass %d   %s   next %s",pass,partial and "partial" or "end",
            more and "page" or advance and "cycle" or wide and "wider" or "browse")
        B.status=#B.rows>0 and "Checking candidates..." or "Reviewing equipment..."
    else
        log("WAIT","#%d unrelated %s  %s",j.traceID,ev,commodity and arg or type(arg)=="table" and arg.itemID or "")
    end
end
function B.buy()
    local p=B.ready()
    log("USER","Buy input")
    if not B.canBuy() or not p or p~=B.displayed or not D.ready() then
        log("SKIP","Buy blocked   "..(B.db.pending and "order lock" or not B.canBuy() and "buy controls paused" or not p and "no fresh offer"
            or p~=B.displayed and "not displayed" or "AH throttle"))
        return
    end
    log("BUY","Recheck %d   ask %d   gear %.2fs",p.auction,p.price,GetTime()-p.at)
    for i=1,(A.GetNumItemSearchResults(p.key) or 0) do
        local r=A.GetItemSearchResultInfo(p.key,i)
        if valid(r,p.key) and r.auctionID==p.auction and r.buyoutAmount==p.price and r.itemLink==p.link then
            if A.GetAuctionInfoByID then
                local a=A.GetAuctionInfoByID(p.auction)
                if not a or not a.itemKey or key(a.itemKey)~=p.code or a.buyoutAmount~=p.price then
                    backoff("Auction changed. Refreshing.",true);return
                end
            end
            if B.ready()~=p or B.displayed~=p or not B.canBuy() or not D.ready() then
                log("SKIP","Expired or busy during final check");return
            end
            local x=p.info
            local v,m=valuation(x,GetTime())
            if not v or v.net~=p.net then return end
            local normal=B.value(B.model(x.q,x.class,x.level,false),B.prices,GetTime(),cfg)
            B.db.pending={id=x.id,auction=p.auction,price=p.price,net=p.net,at=D.now(),
                link=p.link,boost=m.boost,version=B.revision(),fee=cfg.fee,shared=m.boost,
                chance=B.chance(m,p.price,B.prices,cfg),level=x.level,q=x.q,class=x.class,
                normalNet=normal and normal.net,quoteAge=v.age}
            if job then L.cancel(job,"purchase");job=nil end
            forget(p.code);removeCode(B.rows,p.code)
            recent[p.code]=GetTime()+1.4
            -- Keep other leads and prices across a confirmed order.
            -- Their original request times continue to age.
            -- Keep only the item as a short-lived search lead. A receipt
            -- is required before we look for another copy at any price.
            follow={key=p.key,code=p.code,info=p.info,at=p.at,price=p.price,probe=true}
            B.resume=true;B.running=false; plan=nil; B.displayed=nil
            B.status="Waiting for purchase confirmation..."
            -- This is the only purchase call. Never reached from a timer, scan or retry.
            L.orderAt=GetTime()
            log("BUY","Sent %d   price %d   lock on",p.auction,p.price)
            local ok,answer=pcall(A.PlaceBid,p.auction,p.price)
            if not ok then L.failure("PlaceBid",answer) end
            if not ok or answer==false then
                log("ERR","Order uncertain   lock retained")
                B.status="Order uncertain. Check mail before clearing."
            end
            return
        elseif r and r.auctionID==p.auction then
            local _,why=valid(r,p.key)
            log("SKIP","Changed %d   %s   ask %s",p.auction,why or (r.buyoutAmount~=p.price and "price" or "link"),r.buyoutAmount or "-")
        end
    end
    backoff("Offer no longer available.",true)
end
function B.confirm(id)
    local p=B.db.pending
    if not p then return end
    if p.auction~=id then
        log("WARN","Receipt %s   waiting for %d",id or "-",p.auction)
        return
    end
    log("OK","Confirmed %d   paid %d   expected gain %d",id,p.price,p.net-p.price)
    if L.orderAt then log("BUY","Confirmation after %.2fs",GetTime()-L.orderAt) end
    L.orderAt=nil
    bought[id]=true
    local orders=B.db.orders
    table.insert(orders,1,p); orders[501]=nil
    B.db.pending=nil
    if session then
        session.bought=session.bought+1; session.spent=session.spent+p.price
        session.expected=session.expected+p.net-p.price
    end
    if B.visible() and B.resume and not InCombatLockdown() then
        B.running=true;more=false;exactRun=0
        local t=GetTime()
        for _,r in ipairs(B.offers) do recent[r.code]=nil end
        if follow and qualifies(follow,t) then
            recent[follow.code]=nil
            B.rows[#B.rows+1]=follow
            log("CHECK","Another copy?   "..follow.code)
        end
        evaluate({},t,true)
    end
    follow=nil
    log("SCAN",B.running and "Resuming after receipt" or "Receipt while stopped")
    B.receipt=GetTime()+5
    if B.refreshHistory then B.refreshHistory() end
    B.status="Purchase confirmed."
end
