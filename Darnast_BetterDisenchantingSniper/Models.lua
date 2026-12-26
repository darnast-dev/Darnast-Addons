local _,B=...
local D=DarnastAddons
B.rules={drops={revision="D1",review="2026-12-18",stamp=1797552000},
         bonus={revision="S1",review="2026-12-19",stamp=1797638400}}
B.quoteTTL=240
B.offerTTL=18  -- confirmed snapshot, refreshed separately from browse hints
B.leadTTL=30
B.gearTTL=2.5
B.defaults={minSilver=20,roi=15,boost=false,capSilver=500}
-- Item level bounds, dust and quantity range, essence and range, shard.
B.bands={
 {5,15,10940,1,2,10938,1,2,10978},
 {16,20,10940,2,3,10939,1,2,10978},
 {21,25,10940,4,6,10998,1,2,10978},
 {26,30,11083,1,2,11082,1,2,11084},
 {31,35,11083,2,5,11134,1,2,11138},
 {36,40,11137,1,2,11135,1,2,11139},
 {41,45,11137,2,5,11174,1,2,11177},
 {46,50,11176,1,2,11175,1,2,11178},
 {51,55,11176,2,5,16202,1,2,14343},
 {56,60,16204,1,2,16203,1,2,14344},
 {61,65,16204,2,5,16203,2,3,14344}
}
function B.age(model)
    return math.max(0,math.floor((D.now()-model.stamp)/86400))
end
function B.money(v)
    if not v then return "?" end
    if v==0 then return "0c" end
    return (v<0 and "-" or "")..D.money(math.abs(v))
end
function B.band(level)
    if level and level>=5 and level<=65 then return math.max(1,math.ceil((level-10)/5)) end
end
-- PMF per material. Probability of the material is separate from quantity
-- conditional on that roll. No mass is added to the shard outcome.
local function outcome(id,p,lo,hi,extra)
    local chances={}
    local base=1/(hi-lo+1)
    for n=lo,hi do
        chances[n]=(chances[n] or 0)+base*(extra and .5 or 1)
        if extra then chances[n+1]=base*.5 end
    end
    return {id=id,p=p,lo=lo,hi=hi+(extra and 1 or 0),qty=chances,avg=(lo+hi)/2+(extra and .5 or 0)}
end
function B.model(q,class,level,boost)
    local i=B.band(level)
    if not i or (class~=2 and class~=4) then return end
    local r=B.bands[i]
    local t={band=i,q=q,class=class,boost=boost and q==2 or false}
    if q==2 then
        local shard=i==1 and 0 or i==3 and .10 or .05
        local major=i==1 and .8 or .75
        local minor=i==3 and .15 or .2
        t[1]=outcome(r[3],class==2 and minor or major,r[4],r[5],boost)
        t[2]=outcome(r[6],class==2 and major or minor,r[7],r[8],boost)
        if shard>0 then t[3]=outcome(r[9],shard,1,1) end
        if class==2 and (i==3 or i==4) then t.disputed="Disputed weapon essence. Preview only." end
        if i==11 then t.disputed="Disputed essence count. Preview only." end
    elseif q==3 then
        t[1]=outcome(r[9],level>=56 and .995 or 1,1,1)
        if level>=56 then t[2]=outcome(20725,.005,1,1) end
    elseif q==4 and level>=40 then
        t[1]=level>=56 and outcome(20725,1,1,level>=61 and 2 or 1) or outcome(level==40 and 11177 or r[9],1,2,4)
        t.epic=true
    else return end
    return t
end
-- Exceptional crafted wands, fishing poles and cosmetic/non-gear slots.
local excluded={[11287]=true,[11288]=true,[11289]=true,[11290]=true}
function B.describe(link)
    if not link or (issecretvalue and issecretvalue(link)) then return end
    local id=type(link)=="number" and link or tonumber(link:match("item:(%d+)"))
    if not id or excluded[id] then return nil,"excluded" end
    local name,full,q,ilvl,req,_,_,stack,equip,icon,vendor,class,sub,bind=C_Item.GetItemInfo(link)
    if not name or not ilvl or ilvl<=0 then return nil,"loading" end
    if not q or q<2 or q>4 then return nil,"quality" end
    if not equip or equip=="" or equip=="INVTYPE_TABARD" or equip=="INVTYPE_BODY" then return nil,"slot" end
    if stack and stack>1 then return nil,"stack" end
    if (class==2 and sub==20) or (class==4 and sub==5) or (class~=2 and class~=4) then return nil,"type" end
    return {id=id,link=full,name=name,q=q,level=ilvl,req=req,class=class,icon=icon,vendor=vendor,bind=bind}
end
function B.book(rows)
    local first,count,second,depth,near=nil,0,nil,0,0
    for _,r in ipairs(rows or {}) do
        if not r.own and r.p>0 and r.q>0 then
            first=first or r.p
            if r.p<=first*1.03 then near=near+r.q end
            if first==r.p then count=count+r.q
            else
                second=second or r.p
                if r.p>second*1.03 then break end
                depth=depth+r.q
            end
        end
    end
    if not first then return end
    if count==1 and second and first<second*.9 then
        if depth>=10 then return second,true end
        return
    end
    if near>=3 then return first,false end
end
function B.value(t,prices,now,settings)
    if not t then return end
    local expected,age=0,0
    local function price(id)
        local a=prices[id]
        if not a or not a.p or a.p<=0 or now<a.at or now-a.at>B.quoteTTL then return end
        age=math.max(age,now-a.at)
        return a.p
    end
    for _,o in ipairs(t) do
        local p=price(o.id)
        if not p then return end
        expected=expected+p*o.avg*o.p
    end
    return B.proceeds(expected,settings,prices,t,age)
end
-- Salvager forecasts assume a shared station. Only the auction fee
-- reduces the estimate. The profit and ROI thresholds gate the purchase.
function B.proceeds(expected,settings,prices,t,age)
    local factor=(100-settings.fee)/100
    local net=math.floor(expected*factor)
    -- Do not buy rare gear on the speculative crystal premium alone.
    local conservative=t and t.q==3 and math.min(net,math.floor(prices[t[1].id].p*factor)) or net
    if t and t.epic then conservative=math.floor(prices[t[1].id].p*t[1].lo*factor) end
    local hard=settings.capSilver*100
    local profit=conservative-settings.minSilver*100
    local roi=math.floor(conservative*100/(100+settings.roi))
    local cap=math.min(hard,profit,roi,conservative-1)
    local binding=cap==hard and "hard" or cap==profit and "profit" or cap==roi and "roi" or "other"
    return {net=net,age=age,cap=cap,binding=binding,conservative=conservative}
end
function B.chance(t,cost,prices,cfg)
    local p=0
    local factor=(100-cfg.fee)/100
    for _,o in ipairs(t) do
        for n=o.lo,o.hi do
            if math.floor(prices[o.id].p*factor*n)>cost then p=p+o.p*o.qty[n] end
        end
    end
    return p
end
