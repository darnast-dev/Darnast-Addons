-- Session-local diagnostics only. No SavedVariables, AH calls or purchase actions.
local _,B=...
local D=DarnastAddons
local L={limit=1800,seq=0,rows={},rid=0,run=0,sent=0,replies=0,drops=0,
    timeouts=0,other=0,busy=0,ignored=0,highest=0,gap=0,lag=0,slow=0}
B.log=L
local fmt=string.format
local floor=math.floor
local startTime
local colours={BUY="ff88c9",OK="7eff94",WARN="ffb64c",ERR="ff7373",
    SEND="85c9ff",RECV="a9dafa",SCAN="ffda82",SET="ffda82",USER="ffda82",
    PAGE="91e2d5",CHECK="a4edbe",PRICE="b8c6ff",SKIP="d6b690",WAIT="edc6ff"}
local function clean(v)
    if issecretvalue and issecretvalue(v) then return "restricted" end
    return tostring(v):gsub("|c%x%x%x%x%x%x%x%x",""):gsub("|r",""):gsub("|","/"):gsub("[%c]+"," "):sub(1,230)
end
local function append(kind,pattern,...)
    local now=GetTime()
    startTime=startTime or now
    local msg=clean(select("#",...)>0 and fmt(pattern,...) or pattern)
    local id=L.seq+1
    L.seq=id
    local line=fmt("%06.2f  %-5s  %s",now-startTime,kind,msg)
    L.rows[(id-1)%L.limit+1]={id=id,text=line,colour=colours[kind] or "e7e7e7"}
    if kind=="ERR" or kind=="WARN" then L.warning=line end
end
function B.trace(...)
    -- Diagnostics may never block a valid purchase or trigger an AH retry.
    if not pcall(append,...) then L.ignored=L.ignored+1 end
end
local log=B.trace
function L.line(id)
    local r=L.rows[(id-1)%L.limit+1]
    return r and r.id==id and r
end
-- Report file/line and error class only. Error payloads can contain arbitrary text.
function L.failure(action,err)
    local s=type(err)=="string" and not (issecretvalue and issecretvalue(err)) and err or ""
    local loc=s:match("([%w_%-]+%.lua:%d+)") or "unknown location"
    local kind=s:match("attempt to (%a+)") or s:match("(bad argument #%d+)") or "Lua exception"
    log("ERR","%s   %s   %s",action,loc,kind)
end
function L.missing(x,m,t)
    if not m then return "No model for "..x.id end
    local missing={}
    local function check(id)
        local row=B.prices[id]
        if not row then missing[#missing+1]=id.." missing"
        elseif not row.p then missing[#missing+1]=id.." thin"
        elseif t<row.at or t-row.at>B.quoteTTL then missing[#missing+1]=id.." stale" end
    end
    for _,output in ipairs(m) do check(output.id) end
    return x.id.." "..table.concat(missing,"  ")
end
function L.rejections(counts)
    local line=""
    for _,reason in ipairs({"key","auction","purchased","quantity","owned","flags","buyout","link","loading",
        "ineligible","unpriced","preview","limit","funds","higher","excluded","quality","slot","stack","type"}) do
        if counts[reason] then
            if #line>35 then log("SKIP",line);line="" end
            line=line..reason.." "..counts[reason].."  "
        end
    end
    if line~="" then log("SKIP",line) end
end
function L.config(why)
    if not B.cfg then return end
    local c=B.cfg
    local list={}
    for _,i in ipairs(B.list(c.levels,1,#B.bands)) do list[#list+1]=B.level(i) end
    log("SET","%s   min %ds  ROI %d%%  cap %ds  cut %d%%",why,c.minSilver,c.roi,c.capSilver,c.fee)
    log("SET","quality %s   types %s   Shared Salvager %s",
        table.concat(B.list(c.grades,2,4),"/"),table.concat(B.list(c.types,2,4,2),"/"),c.boost and "on" or "off")
    for i=1,#list,6 do log("SET","iLvl %s",table.concat(list,", ",i,math.min(i+5,#list))) end
end
function L.request(job,t,budget)
    L.rid=L.rid+1;job.traceID=L.rid
    L.gap=L.last and floor((t-L.last)*1000+.5) or 0
    L.last=t;L.sent=L.sent+1;L.job=job
    local id=job.id or (job.key and job.key.itemID)
    log("SEND","#%d %s%s  gap %dms   budget %d/90",L.rid,job.type,id and " "..id or "",L.gap,budget)
end
function L.response(job,event)
    local ms=floor((GetTime()-job.at)*1000+.5)
    L.lag=ms;L.highest=math.max(ms,L.highest);L.replies=L.replies+1
    if ms>1000 then L.slow=L.slow+1 end
    L.job=nil
    log("RECV","#%d %s   %dms%s",job.traceID or 0,event:gsub("^AUCTION_HOUSE_",""):gsub("_SEARCH_RESULTS",""),ms,
        ms>1000 and ("   slow "..L.slow) or "")
end
function L.cancel(job,why)
    if job then log("WAIT","#%d %s abandoned after %.2fs   %s",job.traceID or 0,job.type,GetTime()-job.at,why) end
    L.job=nil
end
function L.wait(why,t)
    if L.waiting==why then return end
    if L.waiting and t-L.waitStart>.25 then log("WAIT","%s ended after %.2fs",L.waiting,t-L.waitStart) end
    L.waiting=why;L.waitStart=t
    if why then
        L.busy=L.busy+1;log("WAIT",why)
    end
end
function L.price(id,rows,price,skip)
    local levels={}
    for i=1,math.min(#(rows or {}),3) do
        local r=rows[i]
        levels[#levels+1]=fmt("%dx%d%s",r.q,r.p,r.own and "*" or "")
    end
    log("PRICE","%d = %s   %d tiers   %s",id,price and (price.."c") or "NO DEPTH",#(rows or {}),
        skip and "low skipped" or "material")
    if #levels>0 then log("PRICE","quantity x copper   "..table.concat(levels,"   ")) end
end
-- Totals count one decision per incoming row, including a resolved cache
-- retry. Carried candidates and still-loading entries are not counted again.
local reasons={"over","recent","dup","eligible"}
-- Each over-budget result is already classified by the binding limit.
-- Keep "over" for the log, but only count its individual causes here.
local rejections={
    {"profit","Min profit"},{"roi","Min ROI"},{"hard","Max buy"},{"other","No gain"},
    {"level","Item level"},{"grade","Quality"},{"class","Gear type"},{"invalid","Ineligible"},
    {"unpriced","No quote"},{"blocked","Preview only"},{"late","Stale"},
}
for _,reason in ipairs(rejections) do reasons[#reasons+1]=reason[1] end
local function updateSummary()
    local leads=L.totals.eligible or 0
    local rejected,most,top=0,0
    for _,reason in ipairs(rejections) do
        local n=L.totals[reason[1]] or 0
        rejected=rejected+n
        if n>most then most,top=n,reason[2] end
    end
    L.browseSummary=fmt("Browse   Checked %d   Leads %d   Rejected %d",leads+rejected,leads,rejected)
        ..(top and fmt("    Top rejection   %s (%d)",top,most) or "")
end
function L.resetRun()
    L.lastPage=nil;L.lastReason=nil;L.pending=0;L.totals={}
    updateSummary()
end
L.resetRun()
function L.page(a,candidates,retry,raw,pending,removed)
    local name=retry and "CACHE" or "PAGE"
    local s=fmt("%d raw   %d priced   %d over   %d queued",raw,a.matched,a.over,#candidates)
    if not retry then L.lastPage=s end
    L.pending=pending
    for _,k in ipairs(reasons) do L.totals[k]=(L.totals[k] or 0)+(a.incoming[k] or 0) end
    updateSummary()
    log(name,s)
    if a.excluded+a.loading+a.late+a.unpriced+(a.invalid or 0)+(a.dup or 0)>0 then
        log("SKIP","iLvl %d  grade %d  type %d  invalid %d  dup %d  late %d",
            a.level or 0,a.grade or 0,a.class or 0,a.invalid or 0,a.dup or 0,a.late)
        log("SKIP","loading %d  pending %d  no price %d  gated %d  recent %d",
            a.loading,pending,a.unpriced,a.blocked or 0,a.recent or 0)
    elseif a.blocked or a.recent then
        log("SKIP","preview %d   recent %d",a.blocked or 0,a.recent or 0)
    end
    if removed>0 then log("SKIP","trimmed %d outside top 80",removed) end
    if a.sample then log("SKIP",a.sample) end
    if a.invalidReasons then L.rejections(a.invalidReasons) end
    if a.loading>pending then log("SKIP","Cache full   %d not queued",a.loading-pending) end
    if a.missing then log("SKIP",a.missing) end
    if a.gap then
        log("SKIP","%d ask %d  limit %d   %s   net %d",a.missID,a.ask,a.limit,a.by,a.missNet)
        log("SKIP","cap %d   profit %d   ROI %d   zero %d   floor %d",a.hard or 0,a.profit or 0,a.roi or 0,a.other or 0,a.floor)
    end
    local r=candidates[1]
    if r then
        log("CHECK","%d q%d i%d  ask %d  net %d  gain %d%s",r.info.id,r.info.q,r.info.level,r.price,r.net,r.gain,
            r.blocked and "  PREVIEW" or "")
    end
end
function L.snapshot()
    local out={}
    for id=math.max(1,L.seq-L.limit+1),L.seq do
        local row=L.line(id)
        if row then out[#out+1]=row.text end
    end
    return table.concat(out,"\n")
end
local dialog,owner,held,lastPaint
local function label(x,y,w,gold)
    return D.text(dialog,x,y,w,"",gold and "GameFontNormal" or "GameFontHighlight")
end
local function bottom()
    return math.max(1,L.seq-L.limit+1)
end
local function layout()
    local f=dialog
    local right=owner:GetRight()
    local scale=owner:GetEffectiveScale()/UIParent:GetEffectiveScale()
    local room=UIParent:GetWidth()-(right or 0)*scale-15
    local side=math.min(1,math.max(.75,room/515))
    local height=math.min(670,math.max(370,UIParent:GetHeight()/side-40))
    if owner.example:IsShown() then height=math.max(335,height-260/side) end
    local count=math.max(5,math.floor((height-235)/17))
    f.capacity=count
    f:SetScale(side);f:SetHeight(235+count*17)
    f:ClearAllPoints()
    if owner.example:IsShown() then
        f:SetPoint("TOPLEFT",owner.example,"BOTTOMLEFT",0,-4)
    else f:SetPoint("TOPLEFT",owner,"TOPRIGHT",7,0) end
    for i,line in ipairs(f.lines) do line:SetShown(i<=count) end
    f.small=owner.example:IsShown()
end
local function paint()
    if not dialog or not dialog:IsShown() then return end
    local f,t=dialog,GetTime()
    if f.small~=owner.example:IsShown() then layout() end
    local j=B.current or {}
    local state=B.db.pending and "ORDER LOCK" or B.readOnly() and "COVERED / BUY OFF" or B.running and "SCANNING" or "IDLE"
    local band=B.bandNow and B.level(B.bandNow) or "-"
    local waiting=L.job and fmt("#%d %s %.2fs",L.job.traceID,L.job.type,t-L.job.at)
        or L.waiting and fmt("%s %.1fs",L.waiting,t-L.waitStart) or B.running and L.pending>0 and ("loading "..L.pending) or B.displayed and "verified" or "ready"
    if B.db.pending then
        waiting=fmt("#%d  %s",B.db.pending.auction,L.orderAt and fmt("%.1fs",t-L.orderAt) or "check mail")
    end
    f.head[1]:SetText(fmt("%s   /   Run %d   /   iLvl %s   /   %s",state,L.run,band,waiting))
    f.head[2]:SetText(fmt("Sent %d   Reply %d   Last %dms   Max %dms   Gap %dms",L.sent,L.replies,L.lag,L.highest,L.gap))
    f.head[3]:SetText(fmt("Drops %d   Timeouts %d   Other %d   Waits %d   Log errors %d",L.drops,L.timeouts,L.other,L.busy,L.ignored))
    f.head[4]:SetText(fmt("Run   Pages %d   Rows %d   Exact checks %d   Verified %d   Bought %d",
        j.pages or 0,j.rows or 0,j.checked or 0,j.qualified or 0,j.bought or 0))
    f.head[5]:SetText(L.lastPage or (B.running and "Waiting for a browse reply" or "No recent page"))
    local d=L.totals
    f.head[6]:SetText(fmt("Run skips   iLvl %d   quality %d   type %d   invalid %d   late %d",
        d.level or 0,d.grade or 0,d.class or 0,d.invalid or 0,d.late or 0))
    f.head[7]:SetText(fmt("No price %d   over %d   preview %d   recent %d   passed %d",
        d.unpriced or 0,d.over or 0,d.blocked or 0,d.recent or 0,d.eligible or 0))
    local a={}
    for _,id in ipairs(B.keys or {}) do
        local r=B.prices[id]
        a[#a+1]=fmt("%d %s",id,r and r.p and fmt("%.1fs%s",t-r.at,t-r.at>B.quoteTTL and "!" or "") or "-")
    end
    f.head[8]:SetText("Quote age   "..table.concat(a,"   "))
    f.head[9]:SetText(L.warning and ("|cffffa865"..L.warning.."|r") or "No warnings recorded")
    local newest=held and math.max(bottom(),math.min(held,L.seq)) or L.seq
    if held and held<bottom() then newest=math.min(L.seq,bottom()+f.capacity-1) end
    local first=math.max(bottom(),newest-f.capacity+1)
    f.back:SetEnabled(first>bottom())
    f.next:SetEnabled(newest<L.seq)
    f.live:SetText(held and "Live" or "Hold")
    local mode=held and (held<bottom() and "EXPIRED" or "HELD") or "LIVE"
    f.readout:SetText(fmt("%s   %d-%d / %d",mode,first,newest,L.seq))
    for i=1,f.capacity do
        local id=first+i-1
        local row=id<=newest and L.line(id)
        local cell=f.lines[i]
        if cell.row~=row then
            cell:SetText(row and ("|cff"..row.colour..row.text.."|r") or "")
            cell.row=row
        end
    end
end
local function build()
    dialog=D.panel(UIParent,0,0,515,590)
    local f=dialog
    f:SetClampedToScreen(true);f:SetFrameStrata("DIALOG");f:EnableMouse(true)
    f:SetMovable(true);f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart",f.StartMoving)
    f:SetScript("OnDragStop",f.StopMovingOrSizing)
    label(14,13,445,true):SetText("BDS 1.7.0    /    Scan log    /    seconds, copper")
    f.close=D.button(f,469,7,32,"X",function() f:Hide() end)
    f.head={}
    for i=1,9 do f.head[i]=label(14,19+i*17,487,i==1 or i==5) end
    D.fill(f,14,190,487,1,.6,.45,.25)
    f.lines={}
    for i=1,25 do f.lines[i]=label(14,198+(i-1)*17,487) end
    local function control(x,w,s,fn)
        local b=D.button(f,0,0,w,s,fn)
        b:ClearAllPoints();b:SetPoint("BOTTOMLEFT",f,"BOTTOMLEFT",x,10)
        return b
    end
    f.back=control(13,53,"Prev",function()
        held=math.max(bottom()+f.capacity-1,(held or L.seq)-f.capacity);paint()
    end)
    f.next=control(69,53,"Next",function() held=math.min(L.seq,(held or L.seq)+f.capacity);paint() end)
    f.live=control(125,63,"Hold",function()
        if held then held=nil else held=L.seq end
        paint()
    end)
    f.clear=control(191,63,"Clear",function()
        L.rows={};L.seq=0;L.warning=nil;L.lastPage=nil;held=nil
        log("USER","Cleared lines. Counters retained.")
        L.config("Current");paint()
    end)
    f.readout=label(0,0,236,true)
    f.readout:ClearAllPoints();f.readout:SetPoint("BOTTOMLEFT",f,"BOTTOMLEFT",267,15)
    f:Hide()
    f:SetScript("OnHide",function() held=nil;log("USER","Closed logs") end)
    f:SetScript("OnUpdate",function()
        local t=GetTime()
        if not lastPaint or t-lastPaint>=.2 then
            lastPaint=t
            paint()
        end
    end)
    L.frame=f
end
function L.hide()
    if dialog then dialog:Hide() end
end
function L.toggle(parent)
    if not parent then return end
    owner=parent
    if not dialog then build() end
    if dialog:IsShown() then dialog:Hide();return end
    local _,buildID=GetBuildInfo()
    log("USER","Opened logs   client %s   %s",tostring(buildID),B.revision())
    L.config("Current")
    if B.db.pending then log("WARN","Outstanding auction %d   %d copper",B.db.pending.auction,B.db.pending.price) end
    layout();dialog:Show();paint()
end
