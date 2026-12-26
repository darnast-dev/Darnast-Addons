-- Install the clock even when an older standalone addon initialized D first.
-- Timestamps stay Unix seconds. Only wall-clock presentation and calendar
-- boundaries use the realm offset. No timer, queries or per-frame work.
local D = DarnastAddons or {AH=C_AuctionHouse}
if not D.realmDate then
    local floor=math.floor
    local checked,offset,eu,season
    local function summer(at)
        -- EU transitions are at 01:00 UTC on the last Sunday of March
        -- and October. Compute the two boundaries once per UTC year.
        if not season or at<season.first or at>=season.after then
            local d=date("!*t",at)
            local first=at-at%86400-(d.yday-1)*86400
            local y=d.year
            local leap=y%4==0 and (y%100~=0 or y%400==0) and 1 or 0
            local function sunday(last)
                local stamp=first+(last+leap-1)*86400+3600
                return stamp-(date("!*t",stamp).wday-1)*86400
            end
            season={first=first,after=first+(365+leap)*86400,start=sunday(90),stop=sunday(304)}
        end
        return at>=season.start and at<season.stop
    end
    function D.now()
        local epoch=GetServerTime and GetServerTime()
        return epoch and epoch>0 and epoch or time()
    end
    local function zone(at)
        local now=D.now()
        if not checked or now<checked or now-checked>=60 then
            local cal=C_DateAndTime and C_DateAndTime.GetCurrentCalendarTime and C_DateAndTime.GetCurrentCalendarTime()
            local h,m
            if cal then h,m=cal.hour,cal.minute end
            if not h and GetGameTime then h,m=GetGameTime() end
            if h and m then
                -- Ignore sub-minute differences. Use the server's epoch,
                -- so a PC clock that runs fast cannot shift a realm day.
                local minutes=(h*60+m-floor(now/60)+720)%1440-720
                offset=floor(minutes/15+.5)*900
                eu=GetCurrentRegion and GetCurrentRegion()==3 and offset==(summer(now) and 7200 or 3600)
                checked=now
            end
        end
        if eu then return summer(at) and 7200 or 3600 end
        return offset
    end
    function D.realmDate(fmt,at)
        if not GetServerTime and not GetGameTime and not C_DateAndTime then return date(fmt,at) end
        at=at or D.now()
        local shift=zone(at)
        if not shift then return date(fmt,at) end
        return date("!"..fmt,at+shift)
    end
    function D.realmMidnight(now,back)
        local shift=zone(now)
        if not shift then
            local d=date("*t",now)
            d.day,d.hour,d.min,d.sec,d.isdst=d.day-(back or 0),0,0,0,nil
            return time(d)
        end
        local wall=(floor((now+shift)/86400)-(back or 0))*86400
        return wall-zone(wall-shift)
    end
end
if DarnastAddons then return end
DarnastAddons = D
local A = D.AH
function D.say(msg) print("|cffffd16aDarnast|r  "..msg) end
function D.text(parent,x,y,w,str,font,align)
    local t=parent:CreateFontString(nil,"OVERLAY",font or "GameFontHighlight")
    t:SetPoint("TOPLEFT",parent,"TOPLEFT",x,-y)
    t:SetWidth(w)
    t:SetJustifyH(align or "LEFT")
    t:SetWordWrap(false)
    t:SetText(str or "")
    return t
end
function D.fill(parent,x,y,w,h,r,g,b,a)
    local t=parent:CreateTexture(nil,"ARTWORK")
    t:SetPoint("TOPLEFT",parent,"TOPLEFT",x,-y)
    t:SetSize(w,h)
    t:SetColorTexture(r,g,b,a or 1)
    return t
end
function D.panel(parent,x,y,w,h)
    local p=CreateFrame("Frame",nil,parent,"BackdropTemplate")
    p:SetPoint("TOPLEFT",parent,"TOPLEFT",x,-y)
    p:SetSize(w,h)
    p:SetBackdrop({bgFile="Interface\\Buttons\\WHITE8X8",edgeFile="Interface\\Tooltips\\UI-Tooltip-Border",edgeSize=14,insets={left=3,right=3,top=3,bottom=3}})
    p:SetBackdropColor(.045,.033,.027,.98)
    p:SetBackdropBorderColor(.89,.69,.39,1)
    return p
end
function D.button(parent,x,y,w,str,fn,name)
    local btn=CreateFrame("Button",name,parent,"UIPanelButtonTemplate")
    btn:SetPoint("TOPLEFT",parent,"TOPLEFT",x,-y)
    btn:SetSize(w,24)
    btn:SetText(str)
    btn:SetScript("OnClick",fn)
    return btn
end
function D.edit(p,x,y,w,len,numeric)
    local e=CreateFrame("EditBox",nil,p,"InputBoxTemplate")
    e:SetPoint("TOPLEFT",p,"TOPLEFT",x,-y)
    e:SetSize(w,24)
    e:SetAutoFocus(false)
    e:SetMaxLetters(len)
    if numeric then e:SetNumeric(true) end
    e:SetScript("OnEscapePressed",e.ClearFocus)
    e:SetScript("OnEnterPressed",e.ClearFocus)
    return e
end
function D.money(n)
    if not n or n<=0 then return "-" end
    local g,s,c=math.floor(n/10000),math.floor(n/100)%100,n%100
    return (g>0 and "|cffffd052"..g.."g|r " or "")..((s>0 or g>0) and "|cffdae2eb"..s.."s|r " or "").."|cffff995b"..c.."c|r"
end
function D.name(id)
    return (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)) or ("Item "..id)
end
function D.market()
    return GetRealmName().." / "..(D.side or UnitFactionGroup("player") or "Unknown")
end
local bus=CreateFrame("Frame")
bus:RegisterEvent("AUCTION_HOUSE_SHOW")
bus:RegisterEvent("AUCTION_HOUSE_CLOSED")
bus:RegisterEvent("PLAYER_ENTERING_WORLD")
bus:SetScript("OnEvent",function(_,e)
    D.open=e=="AUCTION_HOUSE_SHOW"
    if D.open then
        local fac=UnitExists("npc") and UnitFactionGroup("npc")
        local z=GetSubZoneText() or ""
        if fac=="Alliance" or fac=="Horde" then D.side=fac
        elseif UnitExists("npc") or z=="Booty Bay" or z=="Everlook" or z=="Gadgetzan" then D.side="Neutral"
        else D.side=UnitFactionGroup("player") end
    end
end)
function D.ready()
    return D.open and A and not InCombatLockdown() and
        (not A.IsThrottledMessageSystemReady or A.IsThrottledMessageSystemReady())
end
function D.options(title,make)
    if not (Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterCanvasLayoutSubcategory) then return end
    if not D.root then
        local p=CreateFrame("Frame")
        D.text(p,16,18,480,"Darnast addons","GameFontNormalLarge")
        D.text(p,16,56,520,"Choose an addon on the left to change its settings.")
        D.root=Settings.RegisterCanvasLayoutCategory(p,"Darnast addons")
        Settings.RegisterAddOnCategory(D.root)
    end
    local p=CreateFrame("Frame")
    D.text(p,16,18,500,title,"GameFontNormalLarge")
    make(p)
    local category=Settings.RegisterCanvasLayoutSubcategory(D.root,p,title)
    Settings.RegisterAddOnCategory(category)
    return category
end
function D.register(frame,names)
    for event in names:gmatch("%S+") do pcall(frame.RegisterEvent,frame,event) end
end
function D.query(id)
    local sort=(Enum and Enum.AuctionHouseSortOrder and Enum.AuctionHouseSortOrder.Price) or 0
    return A.SendSearchQuery(A.MakeItemKey(id),{{sortOrder=sort,reverseSort=false}},false)
end
function D.book(id)
    local rows,sorted,previous={},true,0
    local n=A.GetNumCommoditySearchResults(id)
    if not n then return end
    for i=1,n do
        local r=A.GetCommoditySearchResultInfo(id,i)
        if not r or not r.quantity or not r.unitPrice then return end
        if r.unitPrice<previous then sorted=false end
        previous=r.unitPrice
        rows[i]={p=r.unitPrice,q=r.quantity,own=r.containsOwnerItem or r.containsAccountItem}
    end
    if not sorted then table.sort(rows,function(l,r) return l.p<r.p end) end
    return rows
end
