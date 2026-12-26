-- One complete commodity book per five-minute slot. Only combined totals
-- go to SavedVariables. Never store owners or use the hourly recorder.
local _,H=...
H.watchLimit=200
local MAX_ROWS,MAX_ITEMS=3000,H.watchLimit+80
local cache,count={},0
local function positive(n)
    return type(n)=="number" and n>0 and n<9007199254740992 and n%1==0
end

-- Preserve distinct, single-owner auction IDs for the next comparison.
-- An ID repeated anywhere in the book cannot identify an individual row.
-- Discard all account and owner names. Price-only repeats need no IDs.
function H.snapshot(api,id,total,t,priceOnly)
    if not api.HasFullCommoditySearchResults or not api.HasFullCommoditySearchResults(id)
        or not api.GetNumCommoditySearchResults then return end
    local n=api.GetNumCommoditySearchResults(id)
    if not n or n<0 or n>MAX_ROWS or not total or total<0 then return end
    local book={at=t,levels={},prices={}}
    local loaded,ids,sorted,previous=0,{},true,0
    for i=1,n do
        local r=api.GetCommoditySearchResultInfo(id,i)
        if not r or (r.itemID and r.itemID~=id) or not positive(r.quantity) or not positive(r.unitPrice) then return end
        local price,q=r.unitPrice,r.quantity
        loaded=loaded+q
        local a=book.levels[price]
        if a then
            a.q=a.q+q
        else
            a={q=q}
            book.levels[price]=a
            book.prices[#book.prices+1]=price
            if price<previous then sorted=false end
            previous=price
        end
        if not priceOnly then
            local mine=r.containsOwnerItem or r.containsAccountItem or (r.numOwnerItems or 0)>0
            local key=r.auctionID
            if positive(key) then
                if ids[key] then
                    local other=ids[key]
                    if other.rows then other.rows[key]=nil end
                elseif not mine and r.totalNumberOfOwners==1 then
                    a.rows=a.rows or {}
                    a.rows[key]=q
                end
                ids[key]=a
            end
            if mine then a.own=true end
            if r.timeLeftSeconds then a.life=math.min(a.life or r.timeLeftSeconds,r.timeLeftSeconds) end
        end
    end
    if loaded~=total then return end
    if not sorted then table.sort(book.prices) end
    return book
end

-- Same price and a unique surviving single-owner row. A partial fill
-- can be obscured by restocking here or by new, cheaper auctions.
local function partialLoss(a,b)
    local loss=0
    if a.rows and b and b.rows then
        for key,q in pairs(a.rows) do
            local remaining=b.rows[key]
            if remaining and remaining<q then loss=loss+q-remaining end
        end
    end
    return loss
end

function H.flow(old,new)
    local sold,strong,added,j=0,0,0,1
    local limit=old.prices[1] and old.prices[1]*3
    for _,price in ipairs(old.prices) do
        if price>limit then break end
        while new.prices[j] and new.prices[j]<price do
            local lower=new.prices[j]
            added=added+math.max(0,new.levels[lower].q-(old.levels[lower] and old.levels[lower].q or 0))
            j=j+1
        end
        local a,b=old.levels[price],new.levels[price]
        if not a.life or a.life>new.at-old.at then
            -- A separate seller's partial loss remains identifiable even
            -- if our own auctions share the price. Never attribute the
            -- combined drop to buyers when our own listings are involved.
            local matched=partialLoss(a,b)
            sold,strong=sold+matched,strong+matched
            if not a.own and not (b and b.own) then
                local weak=math.max(0,a.q-(b and b.q or 0)-matched)
                local offset=math.min(added,weak)
                added=added-offset
                sold=sold+weak-offset
            end
        end
        if b then break end
    end
    return sold,strong
end

-- At most one previous detailed book per item. An account can visit
-- different markets in one session, so never match across market keys.
local function entry(market,id)
    local e=cache[id]
    if e and e.market==market then return e end
end
function H.sampled(market,id,k)
    local e=entry(market,id)
    return e and e.k==k
end
function H.trimBooks(k)
    for id,e in pairs(cache) do
        if e.k<k-1 or e.k>k then cache[id]=nil count=count-1 end
    end
end
local function room(watch)
    if count<MAX_ITEMS then return true end
    local oldest
    for id,e in pairs(cache) do
        if not watch[id] and (not oldest or e.book.at<cache[oldest].book.at) then oldest=id end
    end
    if not oldest then return false end
    cache[oldest]=nil
    count=count-1
    return true
end
function H.observe(market,id,book,row,watch)
    local k=H.slot(book.at)
    local e=entry(market,id)
    if e and e.k>=k then return end
    if not cache[id] then
        if not room(watch) then return end
        count=count+1
    end
    if not e or e.k~=k-1 then
        e={market=market,steps={},sold=0,strong=0}
        cache[id]=e
    else
        local sold,strong=H.flow(e.book,book)
        -- Keep the interval itself as well as the rolling totals. A label
        -- marks the ending slot. A login near a boundary can yield only seconds.
        row[9],row[10],row[11]=sold,strong,book.at-e.book.at
        local steps=e.steps
        steps[#steps+1]={sold,strong,e.book.at}
        e.sold,e.strong=e.sold+sold,e.strong+strong
        if #steps>12 then
            local first=table.remove(steps,1)
            e.sold,e.strong=e.sold-first[1],e.strong-first[2]
        end
    end
    e.k,e.book=k,book
    -- Values on disk are only compact totals. Keep an existing estimate
    -- when a UI reload gathers a new baseline within the same slot.
    if #e.steps>0 then
        row[4],row[5],row[6],row[7]=e.sold,e.strong,#e.steps,book.at-e.steps[1][3]
    elseif not row[4] then row[6]=0 end
end

-- Sales and evidence belong to one adjacent pair. Never turn an old
-- rolling count into an interval, even when the rolling windows overlap.
function H.demandValue(r)
    if not r or not r[9] or not r[11] or r[11]<=0 then return end
    return r[9],r[11]<240 or r[11]>360
end

function H.duration(seconds)
    if seconds<60 then return seconds.."s" end
    if seconds%60>0 then return ("%dm%02ds"):format(math.floor(seconds/60),seconds%60) end
    return math.floor(seconds/60).."m"
end

local function confidence(strong,sold)
    if not strong or not sold or sold==0 then return "-" end
    local pct=100*strong/sold
    return pct>0 and pct<.5 and "<1%" or pct<100 and pct>=99.5 and ">99%" or ("%.0f%%"):format(pct)
end

-- Average rate and hours of supply use the same unrounded elapsed time.
-- A single sample or a short pair near a boundary is too noisy for rates.
function H.pace(r)
    if not r or not r[4] or not r[7] or r[7]<480 or (r[6] or 0)<2 then return end
    local rate=r[4]*3600/r[7]
    if rate==0 then return 0 end
    return rate,r[2]/rate
end

local function compact(n)
    if n>=1000000 then return ("%.1fM"):format(n/1000000) end
    if n>=100000 then return ("%.0fk"):format(n/1000) end
    return tostring(n)
end
function H.demandText(r)
    -- Irregular intervals show their actual duration in the sales cell.
    -- Keep the count over that interval. Never extrapolate it to five minutes.
    local sold,irregular=H.demandValue(r)
    local label=sold and compact(sold) or "-"
    if irregular then
        local t=r[11]
        local span=(t<60 or t%60==0) and H.duration(t) or ("%d:%02d"):format(math.floor(t/60),t%60)
        label=label.."/"..span
    end
    local rate,hours=H.pace(r)
    local pace=not rate and "-" or (rate>0 and rate<.1 and "<0.1" or
        (rate>0 and rate<10 and ("%.1f"):format(rate) or compact(math.floor(rate+.5))))
    local span=not hours and "-" or hours>0 and hours<.005 and "<0.01" or
        hours>=100000 and compact(hours) or
        (hours<10 and "%.2f" or hours<100 and "%.1f" or "%.0f"):format(hours)
    return label,confidence(r and r[10],sold),span,pace
end
