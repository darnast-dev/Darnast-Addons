local _,G=...
local width,perPage=410,5
local w,page,rows,hover=nil,1,{},nil
local cream="|cfff4d39b"
local muted="|cffc1b6a2"

local function text(p,x,y,len,font,align)
    local t=p:CreateFontString(nil,"OVERLAY",font or "GameFontHighlight")
    t:SetPoint("TOPLEFT",p,"TOPLEFT",x,-y)
    t:SetWidth(len)
    t:SetJustifyH(align or "LEFT")
    t:SetWordWrap(false)
    return t
end
local function fill(p,x,y,len,height,r,g,b,alpha)
    local f=p:CreateTexture(nil,"ARTWORK")
    f:SetPoint("TOPLEFT",p,"TOPLEFT",x,-y)
    f:SetSize(len,height)
    f:SetColorTexture(r,g,b,alpha)
    return f
end
local function button(x,y,len,height,label,fn)
    local b=CreateFrame("Button",nil,w,"UIPanelButtonTemplate")
    b:SetPoint("TOPLEFT",w,"TOPLEFT",x,-y)
    b:SetSize(len,height)
    b:SetText(label)
    b:SetScript("OnClick",fn)
    return b
end
local function details(self)
    local r=self.entry
    if not r then return end
    hover=self
    GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
    GameTooltip:AddLine("Session "..self.index,1,.82,.44)
    local function pair(a,b)
        GameTooltip:AddDoubleLine(a,b,.85,.8,.7,1,1,1)
    end
    pair("Start  "..r.start.stamp,G.coins(r.start.money))
    pair("End    "..r.finish.stamp,G.coins(r.finish.money))
    pair("Change",G.coins(r.delta,true))
    GameTooltip:Show()
end

function G.refreshBalance(n)
    local start=G.db.active
    if n==nil then n=G.balance() end
    w.state:SetText(start and "|cff71e89aIn progress|r" or "")
    w.caption:SetText(muted..(start and "Session change" or "Wallet").."|r")
    w.amount:SetText(G.coins(n and start and n-start.money or n,start))
    w.action:SetText(start and "End Session" or "Start Session")
    if not n then
        w.hint:SetText("|cffffb472Balance unavailable. Try again.|r")
    elseif start then
        w.hint:SetText(muted.."Started "..G.day(start).." at "..G.clock(start).."    "..G.coins(start.money).."|r")
    else
        w.hint:SetText(muted.."Sessions stay open through logout.|r")
    end
end
local function journal()
    if hover then GameTooltip:Hide(); hover=nil end
    local list=G.db.sessions
    local count=#list
    local pages=math.max(1,math.ceil(count/perPage))
    page=math.max(1,math.min(page,pages))
    w.empty:SetShown(count==0)
    w.count:SetText(count>0 and muted..count..(count==1 and " session" or " sessions").."|r" or "")
    for i,row in ipairs(rows) do
        local index=count-(page-1)*perPage-i+1
        local entry=list[index]
        row.entry,row.index=entry,index
        row:SetShown(entry~=nil)
        if entry then
            row.when:SetText(G.period(entry))
            row.amount:SetText(G.coins(entry.delta,true))
        end
    end
    w.newer:SetShown(pages>1); w.older:SetShown(pages>1)
    w.newer:SetEnabled(page>1); w.older:SetEnabled(page<pages)
    w.page:SetText(pages>1 and muted..page.." / "..pages.."|r" or "")
    -- A fresh install has no blank rows. Grow only as the journal fills.
    w:SetHeight(167+math.max(1,math.min(perPage,count))*28+(pages>1 and 31 or 0))
end
local function turn(n)
    page=page+n
    journal()
end

function G.position()
    w:ClearAllPoints()
    w:SetPoint("CENTER",UIParent,"CENTER",G.db.x or 0,G.db.y or 0)
end
function G.build()
    local name="DarnastGoldSessionTrackerWindow"
    w=CreateFrame("Frame",name,UIParent,"BackdropTemplate")
    G.window=w
    w:Hide()
    w:SetSize(width,195)
    w:SetFrameStrata("DIALOG")
    w:SetClampedToScreen(true)
    w:SetMovable(true)
    w:EnableMouse(true)
    w:EnableMouseWheel(true)
    w:RegisterForDrag("LeftButton")
    w:SetScript("OnDragStart",function(self) self:StartMoving() end)
    w:SetScript("OnDragStop",function(self)
        self:StopMovingOrSizing()
        local x,y=self:GetCenter()
        local cx,cy=UIParent:GetCenter()
        if x and cx then G.db.x,G.db.y=x-cx,y-cy end
        G.position()
    end)
    G.position()
    table.insert(UISpecialFrames,name)
    w:SetBackdrop({bgFile="Interface\\Buttons\\WHITE8X8",edgeFile="Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize=14,insets={left=3,right=3,top=3,bottom=3}})
    w:SetBackdropColor(.046,.035,.026,.98)
    w:SetBackdropBorderColor(.89,.69,.39,1)
    fill(w,6,6,width-12,33,.38,.22,.07,.31)
    local emblem=w:CreateTexture(nil,"ARTWORK")
    emblem:SetTexture("Interface\\Icons\\INV_Misc_Coin_01")
    emblem:SetSize(21,21);emblem:SetPoint("TOPLEFT",15,-12)
    text(w,45,15,219,"GameFontNormalLarge"):SetText(cream.."Gold Session Tracker|r")
    w.state=text(w,263,17,103,"GameFontHighlightSmall","RIGHT")
    local close=CreateFrame("Button",nil,w,"UIPanelCloseButton")
    close:SetPoint("TOPRIGHT",0,0)
    close:SetScript("OnClick",function() w:Hide() end)
    w.caption=text(w,19,50,232,"GameFontHighlightSmall")
    w.amount=text(w,18,68,239,"GameFontHighlightLarge")
    w.hint=text(w,19,97,width-38,"GameFontHighlightSmall")
    w.action=button(258,56,134,31,"Start Session",function()
        local value=G.record()
        if value then page=1; journal() end
        G.refreshBalance(value)
    end)
    fill(w,17,121,width-34,1,.76,.56,.28,.5)
    text(w,19,132,160,"GameFontNormal"):SetText("Journal")
    w.count=text(w,210,133,180,"GameFontHighlightSmall","RIGHT")
    w.empty=text(w,19,161,width-38,"GameFontHighlightSmall","CENTER")
    w.empty:SetText(muted.."Your first entry appears when you end a session.|r")
    for i=1,perPage do
        local row=CreateFrame("Frame",nil,w)
        row:SetPoint("TOPLEFT",w,"TOPLEFT",13,-152-(i-1)*28)
        row:SetSize(width-26,28)
        if i%2==1 then fill(row,0,0,width-26,28,.87,.69,.4,.065) end
        row.when=text(row,7,8,180,"GameFontHighlightSmall")
        row.amount=text(row,188,7,188,"GameFontHighlight","RIGHT")
        row:EnableMouse(true)
        row:SetScript("OnEnter",details)
        row:SetScript("OnLeave",function() if hover==row then GameTooltip:Hide(); hover=nil end end)
        rows[i]=row
    end
    w.rows=rows
    w.newer=button(15,302,77,23,"Newer",function() turn(-1) end)
    w.older=button(318,302,77,23,"Older",function() turn(1) end)
    w.page=text(w,105,308,200,"GameFontHighlightSmall","CENTER")
    w:SetScript("OnMouseWheel",function(_,delta)
        if #G.db.sessions>perPage then turn(delta>0 and -1 or 1) end
    end)
    w:SetScript("OnHide",function()
        if hover then GameTooltip:Hide(); hover=nil end
    end)
    w:SetScript("OnShow",function() page=1; G.refreshBalance(); journal() end)
end
