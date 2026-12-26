local _,G=...
local floor=math.floor

function G.balance()
    local ok,n=pcall(GetMoney)
    if not ok or (issecretvalue and issecretvalue(n)) or type(n)~="number"
        or n<0 or n>=math.huge or n~=floor(n) then return end
    return n
end

-- Save the realm wall clock at each endpoint. A later DST change must
-- not shift old session labels. Use the local display clock as a fallback.
local function snapshot(n)
    local at=GetServerTime and GetServerTime()
    if not at or at<=0 then at=time() end
    local cal=C_DateAndTime and C_DateAndTime.GetCurrentCalendarTime and C_DateAndTime.GetCurrentCalendarTime()
    local h,m
    if cal then h,m=cal.hour,cal.minute end
    if not h and GetGameTime then h,m=GetGameTime() end
    local d
    if h and m then
        local offset=(h*60+m-floor(at/60)+720)%1440-720
        d=date("!*t",at+floor(offset/15+.5)*900)
    else d=date("*t",at) end
    local stamp=string.format("%04d-%02d-%02d %02d:%02d:%02d",d.year,d.month,d.day,d.hour,d.min,d.sec)
    return {money=n,at=at,stamp=stamp}
end

-- Only the session button calls this. Never infer a boundary from events.
function G.record()
    local n=G.balance()
    if not n then return end
    local db,point=G.db,snapshot(n)
    if db.active then
        db.sessions[#db.sessions+1]={start=db.active,finish=point,delta=n-db.active.money}
        db.active=nil
    else
        db.active=point
    end
    return n
end

local function icon(metal)
    return "|TInterface\\MoneyFrame\\UI-"..metal.."Icon:12:12:1:0|t"
end
local gold,silver,copper=icon("Gold"),icon("Silver"),icon("Copper")
function G.coins(n,signed)
    if not n then return "Unavailable" end
    local prefix=""
    if signed then
        prefix=n>0 and "|cff71e89a+" or n<0 and "|cffff776d-" or "|cffbfb7a6"
    end
    local v=math.abs(n)
    return prefix..floor(v/10000)..gold.."  "..(floor(v/100)%100)..silver.."  "..(v%100)..copper..(signed and "|r" or "")
end

local months={"Jan","Feb","Mar","Apr","May","Jun","Jul","Aug","Sep","Oct","Nov","Dec"}
function G.day(point)
    return point.stamp:sub(9,10).." "..months[tonumber(point.stamp:sub(6,7))]
end
function G.clock(point) return point.stamp:sub(12,16) end
function G.period(row)
    local a,b=row.start,row.finish
    if a.stamp:sub(1,10)==b.stamp:sub(1,10) then
        return G.day(a).."    "..G.clock(a).." - "..G.clock(b)
    end
    return G.day(a).." "..G.clock(a).." - "..G.day(b).." "..G.clock(b)
end
