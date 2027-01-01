-- Profiles of asking prices and listed units. The desktop companion
-- provides only older, completed realm weeks and boundary hours.
local _,P=...
local D=DarnastAddons
local min,max,floor,abs=math.min,math.max,math.floor,math.abs
local baselineHours,matchingWeeks,hourSamples=24,2,4
local function median(a)
    table.sort(a)
    return (a[floor((#a+1)/2)]+a[floor((#a+2)/2)])/2
end
local function clamp(x,k) return max(-k,min(k,x)) end
local function slot(h)
    local t=D.realmDate("*t",h*3600)
    return ((t.wday+5)%7)*24+t.hour+1
end
local function bucket()
    return {n=0,p=0,q=0,m=0}
end
local function combine(a,n,p,m,q)
    a.n=a.n+n
    a.p=a.p+p
    a.m=a.m+m
    a.q=a.q+q
end
local function addWeek(cells,w,recent)
    w.p,w.q={},{}
    for _,row in pairs(w.bySlot) do
        w.p[#w.p+1]=row.p
        if row.q and row.q>0 then w.q[#w.q+1]=row.q end
    end
    -- Give Monday's first readings a baseline before the new week fills.
    local base=#w.p<baselineHours and recent or w
    if not base or #base.p<baselineHours then return end
    local price=median(base.p)
    local units=#base.q>=12 and median(base.q) or 0
    for i,row in pairs(w.bySlot) do
        local p=clamp(row.p/price-1,.35)
        local have=units>0 and row.q and row.q>0
        combine(cells[i],1,p,have and 1 or 0,have and clamp(row.q/units-1,1) or 0)
    end
end
local function history(a,cells)
    local weeks={}
    local values=a.model or a.values
    -- A cast value depends on four quotes, not on how many essences are listed.
    local units=not a.study and a.units or nil
    local function record(h,p,q)
        if p and p>0 and q~=0 then
            local i=slot(h)
            -- Round the start of the local week to the nearest UTC Monday.
            local key=floor((h+72-(i-1)+84)/168)
            local w=weeks[key] or {bySlot={}}
            weeks[key]=w
            -- One vote per week, even on the autumn clock change.
            w.bySlot[i]={p=p,q=q}
        end
    end
    local t=not a.localData and P.seasons
    local edge=t and t.edge and t.edge[a.id]
    if edge and t.last<a.now-719 and t.asof<=a.now and a.now-t.asof<=168 then
        for h,p,q in edge:gmatch("(%d+):(%d+):(%d*)") do
            h=tonumber(h)
            local oldest=t.first and t.begin and h>=t.first and h<t.begin
            if h<a.now-719 and (oldest or h>t.last) then record(h,tonumber(p),tonumber(q)) end
        end
    end
    for h=a.now-719,a.now do record(h,values[h],units and units[h]) end
    local recent={p={},q={}}
    for h=a.now-167,a.now do
        local p,q=values[h],units and units[h]
        if p and p>0 and q~=0 then
            recent.p[#recent.p+1]=p
            if q and q>0 then recent.q[#recent.q+1]=q end
        end
    end
    local current=floor((a.now+72-(slot(a.now)-1)+84)/168)
    for key,w in pairs(weeks) do addWeek(cells,w,key==current and recent or nil) end
    -- Count usable hourly prices even before any week qualifies for the
    -- model. The current week can borrow the trailing seven-day baseline.
    return #recent.p,weeks[current] and #weeks[current].p or 0
end
local function older(a,cells)
    local t=not a.localData and P.seasons
    if not t or t.last>=a.now-719 or t.last<a.now-24*370 or t.asof>a.now or a.now-t.asof>168 then return end
    local row=t.items[a.id]
    if not row then return end
    for i,n,p,pp,m,q in row:gmatch("(%d+):(%d+):(%-?%d+):(%d+):(%d+):(%-?%d+)") do
        i,n,p,pp,m,q=tonumber(i),tonumber(n),tonumber(p),tonumber(pp),tonumber(m),tonumber(q)
        if cells[i] and n>0 and n<=54 and m<=n and abs(p)<=n*3501 and pp<=n*122501 and abs(q)<=m*10000 then
            -- Keep validating the recorder's sum of squares for format compatibility.
            combine(cells[i],n,p/10000,m,q/10000)
        end
    end
end
-- Partial pooling. A single Tuesday does not establish a Tuesday effect.
-- As repeats accumulate, the exact weekday/hour progressively takes over.
local function estimate(c,h)
    c.sameHour=h.n
    if c.n==0 or (c.n<matchingWeeks and h.n<hourSamples) then return end
    local prior=h.n>=hourSamples and h.p/h.n or 0
    local mix=(c.n-1)/(c.n+2)
    local p=mix*c.p/c.n+(1-mix)*prior
    local q=0
    if c.m>0 then
        local supply=h.m>=hourSamples and h.q/h.m or 0
        local weight=(c.m-1)/(c.m+2)
        q=weight*c.q/c.m+(1-weight)*supply
    end
    -- The same price difference drives the hover, colour and both lists.
    -- Supply is separate context for the hover only.
    c.price=p
    c.supply=(c.m>=matchingWeeks or (c.m>0 and h.m>=hourSamples)) and q or nil
    c.pooled=c.n==1
end
function P.timing(a)
    local r={id=a.id,now=a.now,current=slot(a.now),cells={},n=0,m=0,covered=0,repeated=0,
        baselineHours=baselineHours,matchingWeeks=matchingWeeks,hourSamples=hourSamples}
    local hours={}
    for i=1,168 do r.cells[i]=bucket() end
    for i=0,23 do hours[i]=bucket() end
    older(a,r.cells)
    r.recentHours,r.weekHours=history(a,r.cells)
    for i,c in ipairs(r.cells) do
        combine(hours[(i-1)%24],c.n,c.p,c.m,c.q)
        r.n,r.m=r.n+c.n,r.m+c.m
    end
    local strength={}
    for i,c in ipairs(r.cells) do
        estimate(c,hours[(i-1)%24])
        if c.price then
            r.covered=r.covered+1
            if c.n>=matchingWeeks then r.repeated=r.repeated+1 end
            strength[#strength+1]=abs(c.price)
        end
    end
    table.sort(strength)
    r.scale=max(.035,strength[math.ceil(#strength*.9)] or 0)
    return r
end
-- Keep adjacent hours when they really are the extremes. Omit differences
-- that round to zero on screen and list an across-days estimate only once.
function P.priceHours(r,lowest)
    local list={}
    local direction=lowest and -1 or 1
    for i,c in ipairs(r.cells) do
        if c.price and direction*c.price>=.0005 then
            list[#list+1]=i
        end
    end
    table.sort(list,function(i,j)
        local x,y=r.cells[i].price,r.cells[j].price
        if x==y then return (i-r.current)%168<(j-r.current)%168 end
        return direction*x>direction*y
    end)
    local best,pooled={},{}
    for _,i in ipairs(list) do
        local hour=(i-1)%24
        if not r.cells[i].pooled or not pooled[hour] then
            best[#best+1]=i
            if r.cells[i].pooled then pooled[hour]=true end
        end
        if #best==3 then break end
    end
    return best
end
