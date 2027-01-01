local _,P=...
local D=DarnastAddons
local abs,log,exp=math.abs,math.log,math.exp
local function median(t)
    if not t or #t==0 then return end
    table.sort(t)
    return (t[math.floor((#t+1)/2)]+t[math.ceil((#t+1)/2)])/2
end
-- Estimate typical log price relative to each day's median, so a general
-- change in level does not become a spurious hour-of-day effect.
local function fit(v,cut,span)
    local days,slots,week,level={},{},{},{}
    local function add(t,k,x)
        local a=t[k] or {}
        t[k]=a
        a[#a+1]=x
    end
    for h=cut-span+1,cut do
        if v[h] then
            local d=D.realmDate("*t",h*3600)
            local a=days[d.yday] or {p={},items={}}
            days[d.yday]=a
            local x=log(v[h])
            a.p[#a.p+1]=x
            a.items[#a.items+1]={d.hour,(d.wday-1)*24+d.hour,x}
            if h>cut-24 then level[#level+1]=x end
        end
    end
    if #level<12 then return end
    local base=median(level)
    for _,a in pairs(days) do
        if #a.p>=12 then
            local center=median(a.p)
            for _,k in ipairs(a.items) do
                add(slots,k[1],k[3]-center)
                add(week,k[2],k[3]-center)
            end
        end
    end
    local daily,weekly={},{}
    for i,t in pairs(slots) do if #t>=2 then daily[i]=median(t) end end
    for i,t in pairs(week) do if #t>=2 then weekly[i]=median(t) end end
    return function(h,withWeek)
        local d=D.realmDate("*t",h*3600)
        local x=daily[d.hour]
        if not x then return end
        local y=weekly[(d.wday-1)*24+d.hour]
        if withWeek and y then x=x*.35+y*.65 end
        return math.max(1,math.floor(exp(base+x)+.5))
    end
end
-- A chronological holdout. No future values enter training. Suppress the
-- forecast if neither seasonal profile improves on the last known quote.
function P.predict(a,days)
    if days~=1 and days~=7 then return nil,"Choose 1 day or 7 days to forecast." end
    if a.tsm and (a.preview or not a.latest or a.now-a.latest>2) then
        return nil,"Need a dated TSM price within two hours. Use /reload after the TSM app syncs."
    end
    if not a.latest or a.now-a.latest>2 then return nil,"Need a recent quote (within two hours). Check the recorder and /reload." end
    local v,now=a.model or a.values,a.now
    if not (v[now] or v[now-1] or v[now-2]) then return nil,"Need a recent price after filtering isolated listings." end
    local span=days*24
    local cut=now-span
    local last=v[cut] or v[cut-1] or v[cut-2]
    local f=fit(v,cut,720-span)
    local empty=days==1 and "Need about 3-4 well-covered days, including yesterday." or "Need about 2 well-covered weeks, including last week."
    if not f or not last then return nil,empty end
    local n,flat,day,week=0,0,0,0
    for h=cut+1,now do
        local y=v[h]
        local p=y and f(h,false)
        if p then
            n=n+1
            flat=flat+abs(last-y)/y
            day=day+abs(p-y)/y
            week=week+abs(f(h,true)-y)/y
        end
    end
    if n<span*.65 then return nil,empty end
    local loss=math.min(day,week)
    if loss>=.95*flat then return nil,"No reliable pattern. A seasonal forecast did not beat a flat price by 5%." end
    local forecast=fit(v,now,720)
    if not forecast then return nil,empty end
    local result={}
    local count=0
    for h=now+1,now+span do
        result[h]=forecast(h,week<day)
        if result[h] then count=count+1 end
    end
    if count<span*.75 then return nil,empty end
    return result,string.format("%s  |  Last %dh test: %.1f%% mean error vs %.1f%% flat  |  %d hours checked",
        week<day and "Weekday + hour" or "Hour of day",span,100*loss/n,100*flat/n,n)
end
