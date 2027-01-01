-- Lua 5.1, run from the folder containing Darnast_BetterProfessions.
-- Simulate the client ticker, cold item keys and delayed AH replies independently.
local function run(locale)
    local clock,ready=100,true
    local delays,loads,sent,replies,drop={},{},{},{},{}
    local targets
    function GetTime() return clock end
    function GetLocale() return locale end
    function InCombatLockdown() return false end
    AuctionHouseFrame={IsVisible=function() return true end}
    DarnastAddons={open=true,ready=function() return ready end,market=function() return "Test" end,
        now=GetTime,realmDate=function() return "00:00" end,name=function(id) return "Item "..id end}
    C_Item={RequestLoadItemDataByID=function(id) loads[id]=(loads[id] or 0)+1 end}
    C_AuctionHouse={
        MakeItemKey=function(id) return {itemID=id} end,
        GetItemKeyInfo=function(key)
            if clock>=(delays[key.itemID] or 0) then return {isCommodity=true} end
        end,
        SendSearchQuery=function(key)
            local id=key.itemID
            assert(clock>=(delays[id] or 0) and ready)
            sent[id]=(sent[id] or 0)+1
            if (drop[id] or 0)<sent[id] then replies[#replies+1]=id end
        end,
        GetNumCommoditySearchResults=function() return 1 end,
        HasFullCommoditySearchResults=function() return true end,
        GetCommoditySearchResultsQuantity=function() return 300 end,
        GetCommoditySearchResultInfo=function(id)
            return {itemID=id,quantity=300,unitPrice=id<200 and 100 or 25}
        end
    }
    local P={db={scan=true},prices={},visible=function() return true end,
        profession=function() return 197 end,targets=function() return targets end}
    for _,mod in ipairs({"Market","Scan"}) do
        assert(loadfile("Darnast_BetterProfessions/"..mod..".lua"))("Test",P)
    end
    local function recipe(id,mat)
        return {recipeID=id,output=id,yield=1,mats={{id=mat,q=2}}}
    end
    P.recipe=function(info) return info end
    local function tick()
        clock=clock+.25
        local id=table.remove(replies,1)
        if id then P.response("COMMODITY_SEARCH_RESULTS_UPDATED",id) end
        P.scan()
    end
    local function finish()
        for i=1,100 do
            if not P.running() then return end
            tick()
        end
        error("Profit check stalled")
    end
    local function reset(...)
        assert(not P.running())
        delays,loads,sent,replies,drop={},{},{},{},{}
        clock=clock+1
        targets={...}
    end
    local function note(r,id)
        local q,n=P.forRecipe(r)
        assert(q==false and n.reason:find("Item "..id,1,true))
        assert(n.reason:find(locale=="ruRU" and "Повторите" or "again",1,true))
    end
    local a,b,c=recipe(143,200),recipe(144,200),recipe(145,201)
    for _,wait in ipairs({0,.25,.5,.75,1,4.75,5}) do
        reset(a)
        delays[143]=clock+wait
        P.start(false)
        if wait>0 then
            assert(P.state():find(locale=="ruRU" and "Загрузка" or "Loading item",1,true))
        end
        finish()
        assert(P.forRecipe(143).profit==45)
        assert((loads[143] or 0)==(wait==0 and 0 or 1))
        assert(sent[143]==1 and sent[200]==1)
    end
    -- A slow material still has both real AH attempts after its info arrives.
    reset(a,b)
    delays[200]=clock+2.5
    drop[200]=1
    P.start(false)
    finish()
    assert(loads[200]==1 and sent[200]==2)
    assert(P.forRecipe(143).profit==45 and P.forRecipe(144).profit==45)
    -- A timed-out output cannot be mistaken for a failed auction query.
    reset(a,c)
    delays[143]=math.huge
    local start=clock
    P.start(false)
    finish()
    assert(clock-start<=7 and loads[143]==1 and not sent[143] and not sent[200])
    note(143,143)
    assert(P.forRecipe(145).profit==45)
    -- A bad shared material waits once. Other recipes continue.
    reset(a,b,c)
    delays[200]=math.huge
    start=clock
    P.start(false)
    finish()
    assert(clock-start<=9 and loads[200]==1 and not sent[200])
    note(143,200)
    note(144,200)
    assert(P.forRecipe(145).profit==45)
    -- The next check starts fresh, even on clients without an explicit load API.
    reset(a)
    C_Item=nil
    delays[200]=clock+2
    P.start(false)
    finish()
    local q,n=P.forRecipe(143)
    assert(q.profit==45 and not n)
    -- Cancellation retains the previous price and drops the pending load.
    reset(a)
    delays[143]=math.huge
    P.start(false)
    tick()
    P.stop()
    assert(P.forRecipe(143)==q and not sent[143])
    -- Even with metadata ready, respect AH throttling and the two-search cap.
    reset(a)
    delays[143]=clock+.5
    drop[143]=2
    P.start(false)
    ready=false
    for _=1,5 do tick() end
    assert(not sent[143])
    ready=true
    finish()
    local failed,why=P.forRecipe(143)
    assert(sent[143]==2 and failed==false and why.reason and not why.reason:find("Item 143",1,true))
    -- Missing vendor items keep the separate, actionable vendor hint.
    reset(recipe(146,2320))
    P.start(false)
    finish()
    local _,vendor=P.forRecipe(146)
    assert(vendor.vendorID==2320 and not next(sent))
    P.prices[2320]=10
    P.start(false)
    finish()
    assert(P.forRecipe(146).profit==75 and sent[146]==1 and not sent[2320])
end
run("enUS")
run("ruRU")
