local _,P=...
local D,A=DarnastAddons,C_AuctionHouse
local pass,pending
local sentAt,quiet=-2,0
local itemLoadTimeout=5
local markets={}
local function buying()
    return D.busy or D.liveBuy or (DarnastBBRefresh and DarnastBBRefresh:IsVisible())
        or (DarnastBBMRefresh and DarnastBBMRefresh:IsVisible())
end

function P.blocked()
    if not P.db or not P.db.scan then return "Market updates disabled" end
    if not P.visible() then return "Open a crafting profession" end
    if not D.open or not (AuctionHouseFrame and AuctionHouseFrame:IsVisible()) then return "Open the auction house" end
    if buying() then return "Better Buy active" end
    if InCombatLockdown() then return "In combat" end
    if not A or not A.SendSearchQuery then return "Auction searches unavailable" end
end

function P.running() return pass~=nil end
function P.activeScope() return pass and pass.scope end
function P.stop()
    if pass then P.message="Cancelled" end
    pass,pending=nil,nil
end

function P.state()
    local pause=P.blocked()
    if pause then return pause end
    if not pass then return P.message or "Check profit" end
    local now=GetTime()
    local wait=not D.ready() or now<quiet or now<(D.blockUntil or 0)
    local label=pass.loading and (P.ru and "Загрузка предмета" or "Loading item") or pass.label
    return (wait and "AH busy" or label).."  "..(pass.index-1).." / "..#pass.list
end

function P.forRecipe(id)
    return P.results and P.results[id],P.notes and P.notes[id]
end

function P.setMarket()
    local key=D.market()
    markets[key]=markets[key] or {results={},notes={}}
    if P.results~=markets[key].results then
        P.results,P.notes=markets[key].results,markets[key].notes
        P.message=nil
        P.dirty=true
    end
end

function P.start(favorites)
    if pass or P.blocked() then return end
    P.setMarket()
    local list=P.targets(favorites)
    if #list==0 then
        P.message=favorites and "No favorites" or "No recipes"
        return
    end
    pass={scope=favorites and "favorites" or "all",list=list,index=1,books={},tries={},staged={},label=favorites and "Favorites" or "All",
        profession=P.profession(),last=GetTime(),priced=0,notes={},vendors={},unloaded={}}
    P.scan()
end

-- Stage estimates privately. A cancelled check never overwrites a prior
-- result. Re-read shared ingredients on long checks so prices stay close.
local function nextItem()
    local now=D.now()
    local function missing(id)
        local b=pass.books[id]
        if b and now-b.at>75 then
            pass.books[id],pass.tries[id]=nil,nil
            b=nil
        end
        return not b and (pass.tries[id] or 0)<2
    end
    while pass.index<=#pass.list do
        local info=pass.list[pass.index]
        local r=pass.recipe or P.recipe(info)
        pass.recipe=r
        local estimate,reason,vendorID
        if r and not r.unsupported then
            for _,m in ipairs(r.mats) do
                if P.vendor(m.id) and not P.prices[m.id] then
                    vendorID=m.id
                    if not pass.vendors[m.id] and C_Item and C_Item.RequestLoadItemDataByID then
                        C_Item.RequestLoadItemDataByID(m.id)
                    end
                    pass.vendors[m.id]=true
                    break
                end
            end
            if not vendorID then
                local unloaded=pass.unloaded[r.output] and r.output
                if not unloaded and missing(r.output) then return r.output end
                local out=pass.books[r.output]
                if out and out.sale then
                    for _,m in ipairs(r.mats) do
                        if not P.vendor(m.id) then
                            if pass.unloaded[m.id] then unloaded=m.id break end
                            if missing(m.id) then return m.id end
                        end
                    end
                end
                if unloaded then
                    reason=P.ru and ("Не удалось загрузить данные предмета «"..D.name(unloaded).."». Повторите проверку прибыли.")
                        or ("Item data did not load for "..D.name(unloaded)..". Run the profit check again.")
                else
                    estimate,reason=P.quote(r,pass)
                end
            end
        else
            reason=P.ru and "Нет товара или фиксированного набора реагентов" or "No fixed product or ingredients"
        end
        if estimate then
            pass.priced=pass.priced+1
        else
            pass.notes[info.recipeID]={reason=reason,vendorID=vendorID}
        end
        pass.staged[info.recipeID]=estimate or false
        pass.recipe=nil
        pass.index=pass.index+1
    end
    for id,value in pairs(pass.staged) do
        P.results[id],P.notes[id]=value,pass.notes[id]
    end
    P.message=pass.label.."  "..pass.priced.."/"..#pass.list.."  "..D.realmDate("%H:%M",now)
    if next(pass.vendors) then
        P.message=P.message..(P.ru and "  Торговец (наведите на N/A)" or "  Visit vendor (hover N/A)")
    end
    P.dirty=true
    pass=nil
end

local function sameKey(a,b)
    return a and a.itemID==b.itemID and (a.itemLevel or 0)==(b.itemLevel or 0)
        and (a.itemSuffix or 0)==(b.itemSuffix or 0)
        and (a.battlePetSpeciesID or 0)==(b.battlePetSpeciesID or 0)
end

-- Listings are ordered cheapest first. Only fetch deeper pages when
-- the sample is too shallow to remove isolated low asks.
local function snapshot(job)
    local id,key,commodity=job.id,job.key,job.commodity
    if A.HasSearchResults and not A.HasSearchResults(key) then return end
    local n,supply,full
    if commodity then
        n=A.GetNumCommoditySearchResults(id)
        full=A.HasFullCommoditySearchResults(id)
        supply=A.GetCommoditySearchResultsQuantity(id)
    else
        n=A.GetNumItemSearchResults(key)
        full=A.HasFullItemSearchResults(key)
        supply=A.GetItemSearchResultsQuantity(key)
    end
    if not n or not supply or (n==0 and (not full or supply>0)) then return end
    local quantities,prices,loaded={},{},0
    for i=1,n do
        local row,price
        if commodity then
            row=A.GetCommoditySearchResultInfo(id,i)
            if not row or (row.itemID and row.itemID~=id) then return end
            price=row.unitPrice
        else
            row=A.GetItemSearchResultInfo(key,i)
            if not row or not sameKey(row.itemKey,key) then return end
            if row.buyoutAmount and row.buyoutAmount>0 then
                price=row.buyoutAmount/math.max(1,row.quantity or 1)
            end
        end
        local q=row.quantity or 1
        if price and price>0 and q>0 then
            if not quantities[price] then prices[#prices+1]=price end
            quantities[price]=(quantities[price] or 0)+q
            loaded=loaded+q
        end
    end
    if not full and loaded<P.depth+2 and job.pages<4 then return nil,true end
    if not full and loaded<P.depth+2 then return end
    table.sort(prices)
    local levels={}
    for i,p in ipairs(prices) do levels[i]={p=p,q=quantities[p]} end
    local input,depth=P.reference(levels,P.depth,true)
    return {at=D.now(),input=input,depth=depth,
        sale=P.reference(levels,P.depth,false)}
end

function P.response(event,arg)
    if not pending then return end
    if P.blocked() then P.stop() return end
    if event=="AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED" then
        quiet=GetTime()+3
        pending=nil
        return
    end
    if pending.commodity then
        if arg~=pending.id then return end
    elseif type(arg)~="table" or not sameKey(arg,pending.key) then return end
    pending.read=true
end

-- Another search can replace an in-flight book, even for the same item.
-- Never publish that reply or compete with the user's manual search.
local sending=false
local function otherSearch()
    if sending or not pass then return end
    quiet=GetTime()+2
    pending=nil
end

function P.watchSearches()
    if not hooksecurefunc or not A then return end
    for _,name in ipairs({"SendSearchQuery","SendSellSearchQuery","SearchForItemKeys","SendBrowseQuery"}) do
        if A[name] then hooksecurefunc(A,name,otherSearch) end
    end
end

local function search(key)
    local sort=(Enum and Enum.AuctionHouseSortOrder and Enum.AuctionHouseSortOrder.Price) or 0
    return A.SendSearchQuery(key,{{sortOrder=sort,reverseSort=false}},false)
end

local function send(now,fn,arg)
    sentAt=now
    sending=true
    local ok,ret=pcall(fn,arg)
    sending=false
    if not ok or (fn==search and ret==false) then
        pending=nil
        quiet=now+2
    elseif fn~=search and ret and pending then
        pending.read=true
    end
end

function P.scan()
    if not pass then return end
    local now=GetTime()
    if P.blocked() or pass.profession~=P.profession() or now-pass.last>30 then P.stop() return end
    if pending and pending.read then
        pending.read=nil
        local book,more=snapshot(pending)
        if book then
            pass.books[pending.id]=book
            pass.last=now
            pending=nil
        elseif more then
            pending.more=true
        end
    end
    if pending and now>=pending.untilTime then pending=nil end
    if pending and not pending.more then return end
    local id
    if not pending then
        id=nextItem()
        if not id then return end
    end
    if now-sentAt<.75 or now<quiet or now<(D.blockUntil or 0) or not D.ready() then return end
    if pending then
        pending.pages=pending.pages+1
        pending.more=nil
        pending.untilTime=now+5
        if pending.commodity then send(now,A.RequestMoreCommoditySearchResults,pending.id)
        else send(now,A.RequestMoreItemSearchResults,pending.key) end
        return
    end
    local key=A.MakeItemKey(id)
    local info=A.GetItemKeyInfo(key)
    if not info then
        -- A cold item cache is not an auction search. Ask once and poll on
        -- the existing ticker. Shared items only wait once per profit check.
        if not pass.loading or pass.loading.id~=id then
            pass.loading={id=id,untilTime=now+itemLoadTimeout}
            if C_Item and C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
        elseif now>=pass.loading.untilTime then
            pass.unloaded[id]=true
            pass.loading=nil
            pass.last=now
        end
        return
    end
    pass.loading=nil
    pass.tries[id]=(pass.tries[id] or 0)+1
    if info.isEquipment and C_Item and C_Item.GetDetailedItemLevelInfo then
        local level=C_Item.GetDetailedItemLevelInfo(id)
        if level then key=A.MakeItemKey(id,level) end
    end
    pending={id=id,key=key,commodity=info.isCommodity,untilTime=now+5,pages=0}
    send(now,search,key)
end
