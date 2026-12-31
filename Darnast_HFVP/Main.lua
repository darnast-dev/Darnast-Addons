local addon,H=...
local D,A=DarnastAddons,C_AuctionHouse
local db,view,settings,watchText,refreshList,watchButton,bindPending
local dirty,page=true,0
local prevID,prevK,pageHeld
local inspect
-- Choose a separate modifier for paging so opening the chart always
-- starts at the latest hour, even when Ctrl is the hover key.
local hoverNames={SHIFT="Shift",ALT="Alt",CTRL="Ctrl"}
local function hovering()
    if db.hoverModifier=="ALT" then return IsAltKeyDown() end
    if db.hoverModifier=="CTRL" then return IsControlKeyDown() end
    return IsShiftKeyDown()
end
local function pageKey()
    return db.hoverModifier=="CTRL" and "Alt" or "Ctrl"
end
local function paging()
    if db.hoverModifier=="CTRL" then return IsAltKeyDown() end
    return IsControlKeyDown()
end
local f=CreateFrame("Frame")
local function store()
    local key=D.market()
    db.data[key]=db.data[key] or {}
    return db.data[key]
end
-- One short line on the main item tooltip. Never edit another addon's lines
-- or issue AH queries while drawing a tooltip.
local hinted
local function refreshHint()
    local tip=GameTooltip
    if tip and tip:IsShown() and not (tip.IsForbidden and tip:IsForbidden())
        and tip.RefreshDataNextUpdate then tip:RefreshDataNextUpdate() end
end
local function addHint(tip,data)
    if tip~=GameTooltip or hinted or not db.watchHint or tip:IsForbidden() then return end
    local id=data and data.id
    if issecretvalue and issecretvalue(id) then return end
    if not id then
        local _,link=tip:GetItem()
        if type(link)~="string" or (issecretvalue and issecretvalue(link)) then return end
        id=tonumber(link:match("item:(%d+)"))
    end
    if type(id)~="number" or id<1 or db.watch[id] then return end
    local market=db.data[D.market()]
    local series=market and market[id]
    if series and next(series) then return end
    local key=db.watchKey
    if key=="" or bindPending then key="/hf"
    else key=key:gsub("ALT%-","Alt+"):gsub("CTRL%-","Ctrl+"):gsub("SHIFT%-","Shift+") end
    hinted=id
    tip:AddLine(key.." to track  /  "..(db.auto and "5m with AH open" or "Checks off in /hf"),1,.82,.35)
end
local function record(id,t,q,p,depth)
    local row=H.put(store(),id,t,q,p,depth)
    if row and hinted==id then refreshHint() end
    -- Searches for other items do not change the visible hover chart.
    dirty=dirty or id==prevID
    return row
end
local function saveBatch(set,dest,t)
    for id,v in pairs(set) do H.put(dest,id,t,v[1],v[2]) end
    if hinted and set[hinted] then refreshHint() end
    dirty=dirty or set[prevID]~=nil
end
local function browse(results)
    local set={}
    for _,r in ipairs(results or {}) do
        if r.itemKey then H.merge(set,r.itemKey.itemID,r.totalQuantity,r.minPrice) end
    end
    saveBatch(set,store(),D.now())
end
local function commodity(id)
    if not id then return end
    local qty=A.GetCommoditySearchResultsQuantity(id)
    if not qty or qty<0 then return end
    local full=A.HasFullCommoditySearchResults and A.HasFullCommoditySearchResults(id)
    if qty==0 and not full then return false end
    local r=qty>0 and A.GetCommoditySearchResultInfo(id,1) or nil
    if qty>0 and (not r or (r.itemID and r.itemID~=id)) then return false end
    local now,market=D.now(),D.market()
    local k=H.slot(now)
    local sampled=H.sampled(market,id,k)
    if not full then
        if not sampled then record(id,now,qty,r and r.unitPrice) end
        return false
    end
    -- Demand compares the first complete book in a slot. Price can
    -- refresh independently. Reuse the book and leave its raw levels intact.
    local book=H.snapshot(A,id,qty,now,sampled or not D.open)
    if not book then
        record(id,now,qty,r and r.unitPrice)
        return true
    end
    local price,depth=H.reference(book.prices,book.levels)
    local row=record(id,now,qty,price or book.prices[1],depth or 0)
    if D.open and not sampled and row then H.observe(market,id,book,row,db.watch) end
    return true
end
local function item(key)
    if not key or not key.itemID or not A.GetNumItemSearchResults then return end
    if A.HasFullItemSearchResults and not A.HasFullItemSearchResults(key) then return end
    local n=A.GetNumItemSearchResults(key)
    if not n then return end
    local set={}
    for i=1,n do
        local r=A.GetItemSearchResultInfo(key,i)
        if not r then return end
        local q=r.quantity or 1
        H.merge(set,key.itemID,q,r.buyoutAmount and math.ceil(r.buyoutAmount/math.max(1,q)))
    end
    local v=set[key.itemID] or {0}
    record(key.itemID,D.now(),v[1],v[2],-1)
end
-- Replicate rows may arrive in any order. Group equal unit prices.
-- Allocate a price map only when more than one different buyout exists.
local function scanRow(all,id,q,buyout)
    local price=buyout and buyout>0 and math.ceil(buyout/q) or nil
    local v=H.merge(all,id,q,price)
    if not v or not price then return end
    if q>1 then v.stack=true end
    if not v.first then v.first,v.qty=price,q
    elseif price==v.first then v.qty=v.qty+q
    else
        v.other=v.other or {}
        v.other[price]=(v.other[price] or 0)+q
    end
end
local function scanPrice(id,v)
    if not v.first then return end
    local commodity=v.stack
    if not commodity and A.GetItemKeyInfo and A.MakeItemKey then
        local info=A.GetItemKeyInfo(A.MakeItemKey(id))
        if info then commodity=info.isCommodity end
    end
    if commodity==false then return v[2],-1 end
    if not commodity then return v[2] end
    if not v.other then
        if v.qty>=3 then return v.first,math.min(H.priceDepth,v.qty) end
        return v.first,0
    end
    local prices,levels={v.first},{[v.first]={q=v.qty}}
    for p,n in pairs(v.other) do
        prices[#prices+1]=p
        levels[p]={q=n}
    end
    table.sort(prices)
    local price,depth=H.reference(prices,levels)
    return price or v[2],depth or 0
end
-- Only consume an existing full scan. Yield between batches on busy realms.
local token=0
local function replicate()
    if not (A.GetNumReplicateItems and A.GetReplicateItemInfo) then return end
    token=token+1
    local mine,n,i,all,dest,t=token,A.GetNumReplicateItems(),0,{},store(),D.now()
    if not n or n<1 then return end
    local cursor
    local function finish()
        if mine~=token then return end
        for _=1,150 do
            local id,v=next(all,cursor)
            if not id then return end
            cursor=id
            -- A full scan may finish after a live query for the same slot.
            local prior=dest[id] and dest[id][H.slot(t)]
            if not prior or prior[1]<t or (prior[1]==t and not prior[8]) then
                local price,depth=scanPrice(id,v)
                H.put(dest,id,t,v[1],price,depth)
                dirty=dirty or id==prevID
            end
        end
        C_Timer.After(.01,finish)
    end
    local function part()
        if mine~=token then return end
        local last=math.min(n,i+600)
        while i<last do
            local _,_,q,_,_,_,_,_,_,buyout,_,_,_,_,_,_,id=A.GetReplicateItemInfo(i)
            if q and q>0 and id then scanRow(all,id,q,buyout) end
            i=i+1
        end
        if i<n then C_Timer.After(.01,part) else finish() end
    end
    part()
end
local queue,expected,deadline,cycle={},nil,0,nil
local cursor=1
local PERIOD=1.25 -- 240 opportunities per slot, including any extra pages.
-- The two buy addons already expose these child controls. Check visibility
-- without hooking their scripts or touching their bindings or refresh loop.
local function buying()
    return D.busy or D.liveBuy or (DarnastBBRefresh and DarnastBBRefresh:IsVisible())
        or (DarnastBBMRefresh and DarnastBBMRefresh:IsVisible())
end
-- A passive scan can supply price levels. Only a complete commodity
-- detail search can supply the demand sample for a watched item.
local more,pages
local function tick()
    if not D.open or not db.auto or not next(db.watch) or not A or not A.SendSearchQuery then return end
    local k=H.slot(D.now())
    if k~=cycle then
        -- If trading or slow results interrupted a pass, start with the
        -- first item that did not get a turn. Keep a stable order otherwise.
        local resume=queue[cursor]
        queue={}
        for id in pairs(db.watch) do queue[#queue+1]=id end
        table.sort(queue)
        if resume and db.watch[resume] then
            local ordered={}
            for _,id in ipairs(queue) do if id>=resume then ordered[#ordered+1]=id end end
            for _,id in ipairs(queue) do if id<resume then ordered[#ordered+1]=id end end
            queue=ordered
        end
        cycle,cursor=k,1
    end
    local now=GetTime()
    if expected and (now>=deadline or not db.watch[expected]) then expected=nil end
    if (expected and not more) or (not expected and cursor>#queue) then return end
    if buying() or (D.blockUntil or 0)>now or not D.ready() then return end
    if expected then
        -- Only page a pending watch request. Yield between pages and put
        -- a hard bound on the work even if the AH never finishes the book.
        local id=expected
        more,pages,deadline=false,pages+1,now+8
        local ok,full=pcall(A.RequestMoreCommoditySearchResults,id)
        if not ok then expected=nil
        elseif full and expected==id then commodity(id) expected=nil end
        return
    end
    while cursor<=#queue do
        local id=queue[cursor]
        cursor=cursor+1
        if db.watch[id] and not H.sampled(D.market(),id,k) then
            expected,deadline,more,pages=id,now+8,false,0
            local ok,sent=pcall(D.query,id)
            if not ok or sent==false then expected=nil end
            return
        end
    end
end
local function hoveredItem()
    local t=GameTooltip
    if not t or (t.IsForbidden and t:IsForbidden()) or not t:IsShown() then return end
    if t.GetItem then
        local ok,_,link=pcall(t.GetItem,t)
        if ok and type(link)=="string" and not (issecretvalue and issecretvalue(link)) then
            local id=tonumber(link:match("item:(%d+)"))
            if id then return id end
        end
    end
    if t.GetTooltipData and Enum and Enum.TooltipDataType then
        local ok,data=pcall(t.GetTooltipData,t)
        if ok and data and data.type==Enum.TooltipDataType.Item and not (issecretvalue and issecretvalue(data.id)) then return data.id end
    end
end
local function notify(msg)
    if watchText then watchText:SetText(msg) end
    D.say(msg)
end
function D.watch(id)
    if not db or type(id)~="number" or id<1 or id>10000000 or id%1~=0 then return end
    if db.watch[id] then db.watch[id]=nil
    else
        local n=0
        for _ in pairs(db.watch) do n=n+1 end
        if n>=H.watchLimit then notify("Watchlist full. Remove an item first.") return end
        db.watch[id]=true
    end
    cycle,dirty=nil,true
    if db.watchHint and hoveredItem()==id then refreshHint() end
    if refreshList then refreshList(db.watch[id] and id) end
    notify(D.name(id)..(db.watch[id] and (db.auto and " added to five-minute checks." or " added. Enable checks in /hf.") or " removed."))
end
function D.watched(id) return db and db.watch[id] end
local DEFAULT_KEY="SHIFT-J"
local capturing,keyButton
local function showKey()
    if not keyButton then return end
    local label=db.watchKey
    if label=="" then label="Unbound" end
    keyButton:SetText(capturing and "Press a key..." or label)
end
local function bind()
    if InCombatLockdown() then bindPending=true return end
    bindPending=false
    ClearOverrideBindings(watchButton)
    if db.watchKey~="" then
        local ok,result=pcall(SetOverrideBindingClick,watchButton,true,db.watchKey,"DarnastHFWatch","LeftButton")
        if not ok or result==false then
            db.watchKey=""
            notify("Shortcut unavailable. Choose a different key in /hf.")
        end
    end
    showKey()
    if hinted then refreshHint() end
end
local function keySettings(p)
    local function finish(key)
        capturing=false
        keyButton:EnableKeyboard(false)
        keyButton:EnableMouseWheel(false)
        if key~=nil then
            db.watchKey=key
            bind()
            if bindPending then notify("Shortcut will change after combat.") end
        end
        showKey()
    end
    D.text(p,16,180,136,"Toggle watch","GameFontNormal")
    keyButton=D.button(p,154,174,202,"",function()
        if capturing then finish() return end
        if InCombatLockdown() then notify("Choose a shortcut after combat.") return end
        local focus=GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus()
        if focus then focus:ClearFocus() end
        capturing=true
        keyButton:EnableKeyboard(true)
        keyButton:EnableMouseWheel(true)
        keyButton:SetPropagateKeyboardInput(false)
        showKey()
    end)
    local function assign(_,key)
        if not capturing then return end
        if key=="ESCAPE" then finish() return end
        if not key or key=="UNKNOWN" or key:match("^[LR]SHIFT$") or key:match("^[LR]CTRL$")
            or key:match("^[LR]ALT$") or key:match("^[LR]META$") then return end
        finish((IsAltKeyDown() and "ALT-" or "")..(IsControlKeyDown() and "CTRL-" or "")
            ..(IsShiftKeyDown() and "SHIFT-" or "")..key)
    end
    keyButton:SetScript("OnKeyDown",assign)
    keyButton:SetScript("OnMouseWheel",function(self,delta)
        assign(self,delta>0 and "MOUSEWHEELUP" or "MOUSEWHEELDOWN")
    end)
    keyButton:SetScript("OnMouseDown",function(self,button)
        if button=="MiddleButton" then assign(self,"BUTTON3")
        elseif button:match("^Button%d+$") then assign(self,button:upper()) end
    end)
    keyButton:SetScript("OnHide",function() if capturing then finish() end end)
    keyButton:EnableKeyboard(false)
    keyButton:EnableMouseWheel(false)
    D.button(p,362,174,66,"Clear",function() finish("") end)
    D.button(p,434,174,120,"Reset Shift+J",function() finish(DEFAULT_KEY) end)
    D.text(p,16,201,540,"Click the shortcut, then press a key or scroll over it. Escape cancels.","GameFontHighlightSmall")
    D.text(p,16,215,540,"The shortcut overrides its usual action. Clear restores that action.","GameFontDisableSmall")
    showKey()
end
-- The shared placement helper can come from either tracker. Keep the
-- settings labels local so older copies cannot force a Shift-only label.
local function choiceRow(p,y,title,field,choices,onChange)
    D.text(p,16,y+6,146,title,"GameFontNormal")
    local buttons={}
    local step=390/#choices
    local function sync()
        for key,b in pairs(buttons) do b:SetEnabled(key~=db[field]) end
    end
    for i,option in ipairs(choices) do
        local key=option[1]
        buttons[key]=D.button(p,164+step*(i-1),y,step-4,option[2],function()
            db[field]=key
            sync()
            if onChange then onChange() end
        end)
    end
    sync()
end
local function options(p)
    local hint=D.text(p,306,108,248,"","GameFontHighlightSmall")
    local function updateHint()
        hint:SetText("Hold "..hoverNames[db.hoverModifier]..", tap "..pageKey().." to page.")
    end
    choiceRow(p,42,"Hover chart key","hoverModifier",{
        {"SHIFT",hoverNames.SHIFT},{"ALT",hoverNames.ALT},{"CTRL",hoverNames.CTRL}},function()
        updateHint()
        page,dirty,pageHeld=0,true,paging()
        inspect()
    end)
    choiceRow(p,72,"Hover chart position","tooltipSide",{
        {"dynamic","Dynamic"},{"left","Left"},{"right","Right"},{"top","Top"},{"bottom","Bottom"}})
    updateHint()
    D.text(p,16,108,160,"Hours of history","GameFontNormal")
    local value=D.text(p,218,108,40,"",nil,"CENTER")
    local function adjust(n)
        db.hours=math.max(1,math.min(5,db.hours+n))
        page,dirty=0,true
        value:SetText(db.hours)
    end
    D.button(p,183,102,30,"-",function() adjust(-1) end)
    D.button(p,262,102,30,"+",function() adjust(1) end)
    adjust(0)
    local function check(x,width,checked,text,fn)
        local c=CreateFrame("CheckButton",nil,p,"UICheckButtonTemplate")
        c:SetPoint("TOPLEFT",x,-127)
        c:SetChecked(checked)
        c:SetScript("OnClick",function(self) fn(self:GetChecked() and true or false) end)
        D.text(p,x+36,136,width,text)
    end
    check(12,245,db.auto,"Check watched items every 5 min at AH",function(on)
        db.auto=on
        cycle,expected=nil,nil
        if hinted then refreshHint() end
    end)
    check(302,216,db.watchHint,"Show watch hint on tooltips",function(on)
        db.watchHint=on
        if hinted or (on and hoveredItem()) then refreshHint() end
    end)
    D.text(p,48,156,520,"Checks pause in Better Buy. Busy markets can leave gaps.","GameFontDisableSmall")
    keySettings(p)
    local title=D.text(p,16,237,280,"","GameFontNormal")
    local entry=D.edit(p,21,260,330,255)
    watchText=D.text(p,16,289,540,"Enter a cached item name, link or ID.","GameFontHighlightSmall")
    local function add()
        local text=entry:GetText():match("^%s*(.-)%s*$")
        local id=tonumber(text:match("item:(%d+)") or text:match("^%d+$"))
        if not id and text~="" then
            local lookup=(C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
            if lookup then local ok,num=pcall(lookup,text) if ok then id=num end end
            if not id then
                for k in pairs(store()) do
                    if D.name(k):lower()==text:lower() then id=k break end
                end
            end
        end
        if not id or id<1 or id>10000000 then watchText:SetText("Unknown item. Try its item ID or the watch shortcut.") return end
        if db.watch[id] then watchText:SetText("Already watching "..D.name(id)..".") return end
        D.watch(id)
        if db.watch[id] then entry:SetText("") entry:ClearFocus() end
    end
    entry:SetScript("OnEnterPressed",add)
    D.button(p,362,260,106,"Add item",add)
    local rows,offset={},0
    local prev,position,nextPage
    local pageSize=20
    local function icon(id)
        local fetch=(C_Item and C_Item.GetItemIconByID) or GetItemIcon
        return fetch and fetch(id) or 134400
    end
    local function turn(by)
        offset=math.max(0,offset+by*pageSize)
        refreshList()
    end
    prev=D.button(p,304,231,42,"<",function() turn(-1) end)
    position=D.text(p,350,237,96,"","GameFontHighlight","CENTER")
    nextPage=D.button(p,450,231,42,">",function() turn(1) end)
    for i=1,pageSize do
        local x,y=16+math.floor((i-1)/10)*270,310+((i-1)%10)*25
        local r={}
        r.icon=p:CreateTexture(nil,"ARTWORK")
        r.icon:SetPoint("TOPLEFT",p,"TOPLEFT",x,-y-2)
        r.icon:SetSize(20,20)
        r.label=D.text(p,x+25,y+5,206,"","GameFontHighlightSmall")
        r.remove=D.button(p,x+233,y,25,"x",function()
            if r.id and db.watch[r.id] then D.watch(r.id) end
        end)
        rows[i]=r
    end
    refreshList=function(focus)
        local names={}
        for id in pairs(db.watch) do names[#names+1]={id=id,name=D.name(id)} end
        table.sort(names,function(a,b)
            if a.name==b.name then return a.id<b.id end
            return a.name<b.name
        end)
        if type(focus)=="number" then
            for i,v in ipairs(names) do
                if v.id==focus then offset=math.floor((i-1)/pageSize)*pageSize break end
            end
        end
        local pages=math.max(1,math.ceil(#names/pageSize))
        offset=math.min(offset,(pages-1)*pageSize)
        title:SetText("Watched items   "..#names.." / "..H.watchLimit)
        position:SetText(("Page %d / %d"):format(offset/pageSize+1,pages))
        prev:SetEnabled(offset>0)
        nextPage:SetEnabled(offset+pageSize<#names)
        for i,r in ipairs(rows) do
            local item=names[offset+i]
            r.id=item and item.id
            r.label:SetText(item and (item.name.."  |cff999999"..item.id.."|r") or "")
            r.icon:SetTexture(item and icon(item.id) or nil)
            if item then r.remove:Show() r.icon:Show() else r.remove:Hide() r.icon:Hide() end
        end
    end
    p:SetScript("OnShow",function() refreshList() end)
    refreshList()
end
local WIDTH,HEIGHT,GAP=564,535,4
local INNER=WIDTH-28
local colors={
    Excellent="|cff54ee76", Good="|cffa7df78", Neutral="|cffffd05c",
    Unfavourable="|cffff9b49", Poor="|cffff6961", ["Insufficient data"]="|cffb6b6b6",
}
-- A full hour fits at native font size. Keep unit icons local to HFVP,
-- since the shared money formatter is also used by other addons.
local cells={{12,38},{52,48},{104,62},{169,94},{266,56},{330,68},{401,35},{439,51},{493,59}}
local function coin(metal,size)
    return "|TInterface\\MoneyFrame\\UI-"..metal.."Icon:"..size..":"..size..":0:0|t"
end
local gold,silver,copper=coin("Gold",10),coin("Silver",10),coin("Copper",10)
local function coins(n)
    if not n then return "-" end
    local g,s,c=math.floor(n/10000),math.floor(n/100)%100,n%100
    return (g>0 and g..gold or "")..(s>0 and s..silver or "")..((c>0 or n==0) and c..copper or "")
end
local function columns(p,y,font)
    local row={}
    for i,v in ipairs(cells) do
        row[i]=D.text(p,v[1],y,v[2],nil,font,i==1 and "LEFT" or "RIGHT")
    end
    return row
end
-- Chart coordinates are relative to the bottom left. A bar and its
-- price point always share one five-minute slot, even across gaps.
-- Reserve the full price-column width for coin labels. Each of the
-- twelve timestamps still has 34 UI units at native scale.
local LEFT,RIGHT=108,48
local CW,CH=WIDTH-LEFT-RIGHT,108
local function makeChart(p)
    local c=CreateFrame("Frame",nil,p)
    c:SetSize(CW,CH)
    c:SetPoint("TOPLEFT",p,"TOPLEFT",LEFT,-108)
    D.fill(c,0,0,CW,CH,.065,.066,.078)
    c.priceTitle=D.text(p,14,85,126,"","GameFontHighlightSmall")
    c.legend=D.text(p,140,85,WIDTH-278,"","GameFontHighlightSmall","CENTER")
    c.axis=D.text(p,WIDTH-138,85,124,"|cff8dddedSupply|r","GameFontHighlightSmall","RIGHT")
    c.price,c.units,c.clock,c.bars,c.dots,c.lines={},{},{},{},{},{}
    for i=0,4 do
        local y=CH*(1-i/4)
        D.fill(c,0,y,CW,1,.29,.24,.19)
        c.price[i]=D.text(c,-LEFT+8,y-6,LEFT-13,nil,"GameFontHighlightSmall","RIGHT")
        c.units[i]=D.text(c,CW+5,y-6,RIGHT-11,nil,"GameFontHighlightSmall")
    end
    for i=0,11 do
        c.clock[i]=D.text(c,0,0,CW/12,nil,"GameFontHighlightSmall","CENTER")
        c.clock[i]:ClearAllPoints()
        c.clock[i]:SetPoint("TOP",c,"BOTTOMLEFT",(i+.5)*CW/12,-4)
    end
    c.empty=D.text(c,0,CH/2-6,CW,"","GameFontDisableSmall","CENTER")
    return c
end
local function drawChart(c,s,k,slots)
    local first=k-slots+1
    local lo,hi,peak,last,individual
    for slot=first,k do
        local r=s[slot]
        if r then
            last=r[1]
            if r[2] then peak=math.max(peak or 0,r[2]) end
            local price=H.price(r)
            if price then
                individual=r[8]==-1
                lo,hi=math.min(lo or price,price),math.max(hi or price,price)
            end
        end
    end
    c.priceTitle:SetText(individual and "|cffffd454Min / unit|r" or "|cffffd454Filtered / unit|r")
    -- Rounded limits keep the scale readable for flat and very small prices.
    local step
    if lo then
        local pad=math.max(1,math.ceil((hi-lo)*.1),math.ceil(hi*.001))
        lo=math.max(0,lo-pad)
        step=math.ceil((hi+pad-lo)/4)
        lo=math.max(0,math.floor((hi+lo+pad)/2)-2*step)
    end
    local unit=1
    while peak and peak>40*unit do unit=unit*10 end
    local top=4*unit*math.max(1,math.ceil((peak or 0)/(4*unit)))
    for i=0,4 do
        c.price[i]:SetText(lo and ("|cffffd454"..coins(lo+step*i).."|r") or "")
        local q=top*i/4
        local label=q>=1000000 and ("%gM"):format(q/1000000) or q>=10000 and ("%gk"):format(q/1000) or tostring(q)
        c.units[i]:SetText(peak and label or "")
    end
    c.empty:SetText(last and "" or "No readings in this window")
    c.legend:SetText(peak and "|cff5ee879More listed|r   /   |cffff6961Fewer listed|r" or "")
    local dx=CW/slots
    for i=0,slots-1 do
        c.clock[i]:SetText(D.realmDate("%H:%M",(first+i)*300))
    end
    -- Allocate on demand and reuse on subsequent hovers.
    local px,py,nb,nd,nl=nil,nil,0,0,0
    for slot=first,k do
        local r=s[slot]
        local supply=r and r[2]
        local x=(slot-first+.5)*dx
        if supply then
            nb=nb+1
            local bar=c.bars[nb] or c:CreateTexture(nil,"ARTWORK",nil,1)
            c.bars[nb]=bar
            bar:ClearAllPoints()
            bar:SetPoint("BOTTOMLEFT",c,"BOTTOMLEFT",x-dx/2+.5,0)
            -- A known zero gets a tick. Missing slots leave a gap.
            bar:SetSize(dx-1,supply==0 and 1 or math.max(2,CH*supply/top))
            local previous=s[slot-1]
            local prior=previous and previous[2]
            if prior and supply>prior then bar:SetColorTexture(.30,.82,.40,.62)
            elseif prior and supply<prior then bar:SetColorTexture(.96,.32,.26,.62)
            else bar:SetColorTexture(.28,.74,.95,.55) end
            bar:Show()
        end
        local price=H.price(r)
        if price then
            local y=CH*(price-lo)/(4*step)
            if px then
                nl=nl+1
                local line=c.lines[nl]
                if not line then
                    line=c:CreateLine(nil,"OVERLAY")
                    line:SetColorTexture(1,.83,.24,1)
                    line:SetThickness(1.8)
                    c.lines[nl]=line
                end
                line:SetStartPoint("BOTTOMLEFT",c,px,py)
                line:SetEndPoint("BOTTOMLEFT",c,x,y)
                line:Show()
            end
            nd=nd+1
            local dot=c.dots[nd]
            if not dot then
                dot=c:CreateTexture(nil,"OVERLAY")
                dot:SetColorTexture(1,.88,.35)
                c.dots[nd]=dot
            end
            local size=dx>=8 and 4 or 2.5
            dot:ClearAllPoints()
            dot:SetSize(size,size)
            dot:SetPoint("CENTER",c,"BOTTOMLEFT",x,y)
            dot:Show()
            px,py=x,y
        else
            px,py=nil,nil
        end
    end
    for i=nb+1,#c.bars do c.bars[i]:Hide() end
    for i=nd+1,#c.dots do c.dots[i]:Hide() end
    for i=nl+1,#c.lines do c.lines[i]:Hide() end
    return last
end
local function makeView()
    local p=D.panel(UIParent,0,0,WIDTH,HEIGHT)
    p:SetFrameStrata("TOOLTIP")
    p:SetClampedToScreen(true)
    p:EnableMouse(false)
    D.text(p,14,12,170,"High Frequency Tracker","GameFontNormal")
    p.source=D.text(p,186,13,178,"","GameFontHighlightSmall","CENTER")
    p.caption=D.text(p,366,13,WIDTH-380,nil,"GameFontHighlightSmall","RIGHT")
    D.fill(p,14,33,INNER,1,.51,.38,.21)
    p.outlook=D.text(p,14,42,WIDTH-272,nil,"GameFontNormal")
    p.reason=D.text(p,WIDTH-254,43,240,nil,"GameFontHighlightSmall","RIGHT")
    p.movement=D.text(p,14,64,WIDTH-234,nil,"GameFontHighlightSmall")
    p.progress=D.text(p,WIDTH-218,64,204,nil,"GameFontHighlightSmall","RIGHT")
    p.chart=makeChart(p)
    D.text(p,14,233,INNER,"Sold is estimated.   |cffffc269Amber shows count / time between checks (m:ss)|r","GameFontDisableSmall","RIGHT")
    D.fill(p,14,247,INNER,1,.51,.38,.21)
    D.fill(p,326,252,1,248,.38,.32,.22)
    local headers=columns(p,256,"GameFontNormalSmall")
    for i,name in ipairs({"Time","Supply","Supply %","Price / unit","Price %","Sold / 5m","Conf.","Pace / h","Stock (h)"}) do headers[i]:SetText(name) end
    p.rows={}
    for i=1,12 do
        local y=277+19*(i-1)
        if i%2==1 then D.fill(p,10,y-3,WIDTH-20,18,1,.83,.58,.055) end
        p.rows[i]=columns(p,y,"GameFontHighlightSmall")
    end
    p.footer=D.text(p,14,508,192,"","GameFontNormalSmall")
    D.text(p,208,508,WIDTH-222,"* Raw low   /   Conf. = stronger evidence   /   - missing","GameFontDisableSmall","RIGHT")
    p:Hide()
    return p
end
local function paint(id,k)
    local p=view
    local s=store()[id] or {}
    local last=drawChart(p.chart,s,k-page*12,12)
    p.caption:SetText(last and ("Last check  "..D.realmDate("%H:%M:%S",last)) or "No readings")
    local latest=last and s[H.slot(last)]
    local depth=latest and latest[8]
    if depth and depth>0 then
        p.source:SetText("|cffffd454Avg of "..depth.." units|r")
    elseif depth==-1 then
        p.source:SetText("Individual item minimum")
    elseif latest and latest[3] then
        p.source:SetText("|cffb6b6b6* Raw low only|r")
    else p.source:SetText("") end
    -- The outlook always covers the latest readings, even on a history page.
    local rating,current,first,minutes,reason=H.outlook(s,k)
    p.outlook:SetText((page>0 and "Outlook now   " or "Selling outlook   ")..colors[rating]..rating.."|r")
    p.reason:SetText(current and reason or "")
    p.movement:SetText(current and (minutes.."m   /   Supply "..H.change(current,first)..
        "   /   Price "..H.change(current,first,3)) or ("|cffb6b6b6"..reason.."|r"))
    if latest and latest[7] then
        local prefix=H.pace(latest) and "Pace uses " or "Window  "
        p.progress:SetText(prefix..("%d in %s"):format(latest[4],H.duration(latest[7])))
    elseif depth==-1 then p.progress:SetText("Price and supply only")
    elseif latest and latest[6]==0 then p.progress:SetText("Waiting for next check")
    else p.progress:SetText("Need consecutive full checks") end
    for i,c in ipairs(p.rows) do
        local key=k-page*12-i+1
        local r=s[key]
        c[1]:SetText(D.realmDate("%H:%M",key*300))
        c[2]:SetText(r and tostring(r[2]) or "-")
        c[3]:SetText(H.change(r,s[key-1]))
        local raw=r and r[3] and r[3]>0 and not r[8]
        c[4]:SetText((raw and "|cffb6b6b6*|r " or "")..coins(r and r[3]))
        c[5]:SetText(H.change(r,s[key-1],3))
        local sold,confidence,hours,pace=H.demandText(r)
        local _,partial=H.demandValue(r)
        local color=partial and "|cffffc269" or "|cff8ddded"
        c[6]:SetText(sold=="-" and "-" or color..sold.."|r")
        c[7]:SetText(confidence)
        c[8]:SetText(pace)
        c[9]:SetText(hours)
    end
    p.footer:SetText(db.hours>1 and ("Hour "..(page+1).."/"..db.hours.."  /  "..pageKey().." to page")
        or "5 min slots  /  Latest first")
    dirty=false
end
inspect=function()
    local tip=GameTooltip
    local id=hovering() and hoveredItem()
    if not id then
        if prevID and view then view:Hide() D.hfvBounds=nil end
        prevID,pageHeld=nil,nil
        return
    end
    if not view then view=makeView() end
    local k=H.slot(D.now())
    local pressed=paging()
    if prevID~=id then
        page,dirty=0,true
    elseif pressed and not pageHeld and db.hours>1 then
        page,dirty=(page+1)%db.hours,true
    end
    pageHeld=pressed
    if dirty or prevK~=k then paint(id,k) end
    prevID,prevK=id,k
    local ratio=tip:GetEffectiveScale()/UIParent:GetEffectiveScale()
    local l,r,t,b=tip:GetLeft(),tip:GetRight(),tip:GetTop(),tip:GetBottom()
    if not (l and r and t and b) then view:Hide() D.hfvBounds=nil return end
    l,r,t,b=l*ratio,r*ratio,t*ratio,b*ratio
    local w,h=UIParent:GetWidth(),UIParent:GetHeight()
    local scale=math.min(1,(h-2*GAP)/HEIGHT,(w-2*GAP)/WIDTH)
    local x,y
    local layout=D.trackerPlacement.layout(l,r,t,b,w,h)
    if layout then
        local box=layout.fast
        if not box then view:Hide() D.hfvBounds=nil return end
        x,y,scale=box.x,box.y,box.s
    elseif l-2*GAP>=WIDTH*scale*.8 then
        scale=math.min(scale,(l-2*GAP)/WIDTH)
        x,y=l-GAP-WIDTH*scale,t
    elseif math.max(h-t,b)-2*GAP>=HEIGHT*scale*.8 then
        scale=math.min(scale,(math.max(h-t,b)-2*GAP)/HEIGHT)
        x,y=l,b>=h-t and b-GAP or t+GAP+HEIGHT*scale
    elseif l>w-r then
        scale=math.min(scale,(l-2*GAP)/WIDTH)
        x,y=l-GAP-WIDTH*scale,t
    else
        scale=math.min(scale,(w-r-2*GAP)/WIDTH)
        x,y=r+GAP,t
    end
    if scale<=0 then view:Hide() D.hfvBounds=nil return end
    x=math.max(GAP,math.min(x,w-GAP-WIDTH*scale))
    y=math.min(h-GAP,math.max(y,GAP+HEIGHT*scale))
    local old=D.hfvBounds
    if not old or old.x~=x or old.y~=y or old.s~=scale then
        view:ClearAllPoints()
        view:SetScale(scale)
        view:SetPoint("TOPLEFT",UIParent,"BOTTOMLEFT",x/scale,y/scale)
        D.hfvBounds={x=x,y=y,s=scale,right=x+WIDTH*scale,bottom=y-HEIGHT*scale}
        if D.placePriceTip then D.placePriceTip() end
    end
    view:Show()
end
local function init()
    Darnast_HFVPDB=Darnast_HFVPDB or {data={},hours=1,auto=true,watch={}}
    db=Darnast_HFVPDB
    db.watchHint=db.watchHint~=false
    if db.hoverModifier~="ALT" and db.hoverModifier~="CTRL" then db.hoverModifier="SHIFT" end
    D.trackerPlacement.register("fast",db,WIDTH,HEIGHT)
    db.hours=math.max(1,math.min(5,math.floor(tonumber(db.hours) or 1)))
    if type(db.watchKey)~="string" then
        db.watchKey=db.useJ==false and "" or DEFAULT_KEY
    end
    local function clean()
        H.trimBooks(H.slot(D.now()))
        for _,s in pairs(db.data) do H.clean(s,H.slot(D.now())) end
    end
    clean()
    watchButton=CreateFrame("Button","DarnastHFWatch",UIParent)
    watchButton:SetSize(1,1)
    watchButton:SetPoint("TOPLEFT",UIParent,"TOPLEFT",-8,8)
    watchButton:EnableMouse(false)
    watchButton:RegisterForClicks("LeftButtonUp")
    watchButton:SetScript("OnClick",function()
        if capturing or db.watchKey=="" or (GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus()) then return end
        local id=hoveredItem()
        if id then D.watch(id) else notify("Hover an item to toggle five-minute checks.") end
    end)
    bind()
    if GameTooltip and TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall
        and Enum and Enum.TooltipDataType then
        GameTooltip:HookScript("OnTooltipCleared",function() hinted=nil end)
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item,addHint)
    end
    f:RegisterEvent("PLAYER_REGEN_ENABLED")
    settings=D.options("High Frequency Tracker",options)
    SLASH_DARNASTHF1="/hf"
    SlashCmdList.DARNASTHF=function(s)
        if s:match("^watch ") then
            local id=tonumber(s:match("item:(%d+)") or s:match("^watch%s+(%d+)%s*$"))
            if id then D.watch(id) else D.say("/hf watch 13454") end
        elseif settings then Settings.OpenToCategory(settings:GetID())
        else D.say("/hf watch 13454") end
    end
    C_Timer.NewTicker(.09,inspect)
    C_Timer.NewTicker(PERIOD,tick)
    C_Timer.NewTicker(600,clean)
    D.register(f,[[AUCTION_HOUSE_SHOW AUCTION_HOUSE_CLOSED AUCTION_HOUSE_BROWSE_RESULTS_UPDATED
        AUCTION_HOUSE_BROWSE_RESULTS_ADDED COMMODITY_SEARCH_RESULTS_UPDATED COMMODITY_SEARCH_RESULTS_ADDED
        ITEM_SEARCH_RESULTS_UPDATED ITEM_SEARCH_RESULTS_ADDED REPLICATE_ITEM_LIST_UPDATE]])
end
f:RegisterEvent("PLAYER_LOGIN")
f:SetScript("OnEvent",function(_,e,arg)
    if e=="PLAYER_LOGIN" then init()
    elseif e=="PLAYER_REGEN_ENABLED" and bindPending then bind()
    elseif e=="AUCTION_HOUSE_SHOW" or e=="AUCTION_HOUSE_CLOSED" then
        expected,cycle,dirty=nil,nil,true
        D.blockUntil=GetTime()+6
    elseif e=="REPLICATE_ITEM_LIST_UPDATE" then replicate()
    elseif e:find("BROWSE_RESULTS") then browse(A.GetBrowseResults())
    elseif e:find("COMMODITY_SEARCH") then
        local complete=commodity(arg)
        if expected and expected==arg then
            if complete==false and A.RequestMoreCommoditySearchResults and pages<5
                and not H.sampled(D.market(),arg,H.slot(D.now())) then more=true
            else expected=nil end
        end
    elseif e:find("ITEM_SEARCH") then
        if arg and expected==arg.itemID then expected=nil end
        item(arg)
    end
end)
