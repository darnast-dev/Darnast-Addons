local _,bundle=...
local B=bundle.Multiple
function B.keys(db,reset)
    if reset then
        db.buyKey="ALT-MOUSEWHEELDOWN"
        db.refreshKey="ALT-MOUSEWHEELUP"
    elseif not db.wheelDefaults and (db.refreshKey=="F5" or not db.refreshKey)
        and db.buyKey~="ALT-MOUSEWHEELUP" then
        -- Migrate the old default once, so a later custom F5 survives reloads.
        db.refreshKey="ALT-MOUSEWHEELUP"
    end
    db.wheelDefaults=true
end
function B.keyName(key)
    if key=="ALT-MOUSEWHEELDOWN" then return "Alt + Wheel Down" end
    if key=="ALT-MOUSEWHEELUP" then return "Alt + Wheel Up" end
    return key
end
local function valid(n) return type(n)=="number" and n>=0 and n<math.huge and n==math.floor(n) end
function B.limits(q,g,s,c)
    q,g,s,c=tonumber(q),tonumber(g=="" and 0 or g),tonumber(s=="" and 0 or s),tonumber(c=="" and 0 or c)
    if not valid(q) or q<1 or q>999999 then return nil,"Enter a positive max quantity." end
    if not valid(g) or not valid(s) or not valid(c) or s>99 or c>99 or g>9999999 then
        return nil,"Silver and copper must be 0 to 99."
    end
    local price=g*10000+s*100+c
    if price==0 then return nil,"Enter a maximum unit price." end
    return q,price
end
-- Input sorted by unit price. Do not skip over ambiguous self-owned rows.
function B.plan(rows,limit,cap)
    local n,total,high,lastRow=0,0,0,0
    for i,r in ipairs(rows) do
        if not valid(r.p) or not valid(r.q) or r.p<1 or r.p>cap or n==limit or r.own then break end
        local take=math.min(limit-n,r.q)
        if take>0 then lastRow=i end
        n,total,high=n+take,total+take*r.p,r.p
    end
    if n==0 or total>99999999999 then return end
    return {q=n,total=total,high=high,cap=cap,limit=limit,lastRow=lastRow}
end
-- Use the complete capped quantity across eligible tiers, even on a thin book.
function B.bulkHold(plan)
    return plan~=nil and plan.q==1
end
function B.accept(order,unit,total)
    if not valid(unit) or not valid(total) or unit<1 or total<1 then return false,"Invalid quote" end
    if order.q<1 or order.q>order.limit then return false,"Quantity limit" end
    if total>99999999999 or total<order.q then return false,"Invalid quote" end
    if order.high>order.cap or total>order.cap*order.q then
        return false,order.average and "Over average cap" or "Over unit cap"
    end
    -- A rounded unit field cannot enforce a fractional-copper average.
    -- Validate its consistency, then enforce the exact total above.
    if order.average then
        local difference=unit*order.q-total
        if math.abs(difference)>=order.q then return false,"Unit mismatch" end
        return true
    end
    if unit>order.cap then return false,"Over unit cap" end
    if total>order.total then return false,"Price rose" end
    -- Only a single item has an unambiguous per-unit price on a changed quote.
    if order.q==1 then
        if total~=unit then return false,"Unit mismatch" end
    elseif total~=order.total then return false,"Lower / mixed risk" end
    return true
end

-- Trend samples are display-only. Never change the tiers used for an order.
function B.depthPrice(rows)
    local units,cost,i=0,0,1
    while i<=#rows and units<100 do
        local price,quantity=rows[i].p,0
        repeat
            quantity=quantity+rows[i].q
            i=i+1
        until not rows[i] or rows[i].p~=price
        if price>0 and quantity>=3 then
            local take=math.min(quantity,100-units)
            cost,units=cost+price*take,units+take
        end
    end
    if units>0 then return cost/units end
end

function B.trendText(previous,current)
    if not previous or not current then return "-" end
    local delta=current-previous
    local tenths=math.floor(math.abs(delta)*1000/previous+.5)
    if tenths==0 then return "|cffffffff0.0%|r" end
    local prefix=delta<0 and "|cffff6060-" or "|cffff83cd+"
    return prefix..string.format("%.1f%%|r",tenths/10)
end

-- Keep only the most recent five grouped observations. No extra detail scans.
function B.recordLow(check,price,now)
    if not check.lows or now-check.last>5 then
        check.lows,check.cursor={},1
    end
    check.lows[check.cursor]=price
    check.cursor=check.cursor%5+1
end

local function median(lows)
    if #lows<3 then return end
    local sorted={unpack(lows)}
    table.sort(sorted)
    if #sorted==4 then return (sorted[2]+sorted[3])/2 end
    return sorted[(#sorted+1)/2]
end

-- Never reuse an old observation as proof of a flat market.
function B.sampleTrend(check,now)
    if check.at then
        if now-check.at<10 then return end
        if now-check.at>15 then
            check.at,check.previous,check.label=nil,nil,nil
        end
    end
    if check.missing or now-check.last>2 or check.sampled==check.last then return end
    check.sampled=check.last
    local current
    if check.lows then current=median(check.lows)
    elseif check.rows then current=B.depthPrice(check.rows) end
    if not current then return end
    check.label=B.trendText(check.previous,current)
    check.previous,check.at=current,now
end
