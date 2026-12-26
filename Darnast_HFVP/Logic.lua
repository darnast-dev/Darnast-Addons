local _,H=...
function H.slot(t) return math.floor(t/300) end
-- Use a fixed number of currently listed units, independent of scan
-- frequency. Both bounds are inclusive. Compare integer copper prices.
H.priceDepth=200
function H.reference(prices,levels)
    local cumulative,third=0
    for _,p in ipairs(prices) do
        cumulative=cumulative+levels[p].q
        if cumulative>=3 then third=p break end
    end
    if not third then return end
    local sum,used=0,0
    for _,p in ipairs(prices) do
        if p*100>=third*95 then
            if p*100>third*105 then break end
            local take=math.min(H.priceDepth-used,levels[p].q)
            sum,used=sum+p*take,used+take
            if used==H.priceDepth then break end
        end
    end
    -- Do not promote a lone high ask after discarding an isolated low.
    if used>=3 then return math.floor(sum/used+.5),used end
end

-- Positive depth = filtered commodity, -1 = individual item minimum.
-- Nil covers legacy rows, unconfirmed lows and browse-only observations.
function H.price(r)
    if r and r[8] and r[3] and r[3]>0 then return r[3] end
end
function H.put(store,id,stamp,q,price,depth)
    if not id or id<1 or not q or q<0 then return end
    local k=H.slot(stamp)
    local row=store[id] or {}
    if row[k] and row[k][1]>stamp then return end
    store[id]=row
    local r=row[k] or {}
    r[1],r[2]=stamp,q
    -- A summary can refresh supply but has no evidence about price depth.
    -- An explicit depth of zero means a new detailed result was too thin.
    if q==0 then
        r[3],r[8]=nil,nil
    elseif depth~=nil or not r[8] then
        r[3],r[8]=price,depth~=0 and depth or nil
    end
    row[k]=r
    for slot in pairs(row) do if slot<k-60 then row[slot]=nil end end
    return r
end
local function percent(x,y)
    return 100*(x-y)/y
end
function H.change(now,prev,field)
    if not now or not prev then return "-" end
    field=field or 2
    if field==3 and (not H.price(now) or not H.price(prev) or (now[8]>0)~=(prev[8]>0)) then return "-" end
    local x,y=now[field],prev[field]
    if not x or not y or (field==3 and (x<=0 or y<=0)) then return "-" end
    if x==y then return "(0%)" end
    if y==0 then return "|cff5ee879(new)|r" end
    local delta=percent(x,y)
    local value=math.abs(delta)<.005 and "<0.01%" or string.format(math.abs(delta)<.05 and "%+.2f%%" or "%+.1f%%",delta)
    return (x>y and "|cff5ee879" or "|cffff6961").."("..value..")|r"
end

-- Read only the newest uninterrupted run. The newest step has double
-- weight, so a reversal can cancel two earlier steps. One jump is not a trend.
local function consistent(s,last,steps,field,net,noise)
    local agree,balance=0,0
    for i=0,steps-1 do
        local move=percent(s[last-i][field],s[last-i-1][field])
        if math.abs(move)>=noise then
            local weight=i==0 and 2 or 1
            if move*net>0 then
                agree=agree+1
                balance=balance+weight
            else balance=balance-weight end
        end
    end
    return agree>=2 and balance>0
end
local function validReading(r,current)
    return r and r[2] and r[2]>0 and H.price(r) and (not current or (r[8]>0)==(current[8]>0))
end
function H.outlook(s,k)
    local last=s[k] and k or k-1
    local newest=s[last]
    if not newest then return "Insufficient data",nil,nil,nil,"No recent reading" end
    if not validReading(newest) then return "Insufficient data",nil,nil,nil,"Need a supported price" end
    if not validReading(s[last-1],newest) or not validReading(s[last-2],newest) then
        return "Insufficient data",nil,nil,nil,"Need 3 consecutive readings with prices"
    end
    local steps=validReading(s[last-3],newest) and 3 or 2
    local first=s[last-steps]
    local supply=percent(newest[2],first[2])
    local price=percent(newest[3],first[3])
    -- A supply fall is favourable. A price fall is unfavourable.
    local supplyDir=supply<=-2 and 1 or supply>=2 and -1 or 0
    local priceDir=price>=.75 and 1 or price<=-.75 and -1 or 0
    local rating,reason="Neutral","Stable"
    if supplyDir*priceDir<0 then
        reason="Mixed signals"
    elseif supplyDir~=0 or priceDir~=0 then
        local reliableSupply=supplyDir~=0 and consistent(s,last,steps,2,supply,.3)
        local reliablePrice=priceDir~=0 and consistent(s,last,steps,3,price,.1)
        -- Require stronger evidence for a move in price alone.
        if reliableSupply or (reliablePrice and math.abs(price)>=1.5) then
            local up=supplyDir>0 or priceDir>0
            local strong=steps==3 and reliableSupply and reliablePrice
                and math.abs(supply)>=5 and math.abs(price)>=1
            if strong then
                rating=up and "Excellent" or "Poor"
                reason=up and "Supply down, price up" or "Supply up, price down"
            elseif reliableSupply then
                rating=up and "Good" or "Unfavourable"
                reason=up and "Supply falling" or "Supply rising"
            else
                rating=up and "Good" or "Unfavourable"
                reason=up and "Price rising" or "Price falling"
            end
        else reason="Trend unclear" end
    end
    return rating,newest,first,steps*5,reason
end
function H.merge(all,id,q,p)
    if not (id and id>0 and q and q>0) then return end
    local s=all[id] or {0,nil}
    s[1]=s[1]+q
    if p and p>0 and (not s[2] or p<s[2]) then s[2]=p end
    all[id]=s
    return s
end
function H.clean(all,k)
    for id,series in pairs(all) do
        for t in pairs(series) do if t<k-60 then series[t]=nil end end
        if not next(series) then all[id]=nil end
    end
end
