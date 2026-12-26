local _,G=...
local title="Gold Session Tracker"
local texture="Interface\\Icons\\INV_Misc_Coin_01"
local defaultAngle=304
local db,button,icons

local function place()
    local a=math.rad(db.minimapPos)
    local x,y=math.cos(a),math.sin(a)
    if GetMinimapShape and GetMinimapShape()=="SQUARE" then
        local extent=math.max(math.abs(x),math.abs(y))
        x,y=x/extent,y/extent
    end
    button:ClearAllPoints()
    button:SetPoint("CENTER",Minimap,"CENTER",x*(Minimap:GetWidth()/2+4),y*(Minimap:GetHeight()/2+4))
end

local function drag()
    local cx,cy=Minimap:GetCenter()
    if not cx or not cy then return end
    local x,y=GetCursorPosition()
    local scale=Minimap:GetEffectiveScale()
    db.minimapPos=math.deg(math.atan2(y/scale-cy,x/scale-cx))%360
    place()
end

local function endDrag(self)
    self:SetScript("OnUpdate",nil)
end

local function tooltip(tip)
    tip:AddLine(title,1,.82,.3)
    local active=G.db.active
    local cash=G.balance()
    if cash then
        tip:AddLine((active and "Session change    " or "Wallet    ")..
            G.coins(active and cash-active.money or cash,active),1,1,1)
    end
    tip:AddLine("Click to open the journal. Drag to move.",.78,.74,.68)
end

function G.minimap(show,reset)
    if not db then return end
    db.hide=not show
    if reset then db.minimapPos=defaultAngle end
    if icons then
        if reset then icons:Refresh(title,db) end
        if show then icons:Show(title) else icons:Hide(title) end
    elseif button then
        if show then place() end
        button:SetShown(show)
    end
end

function G.installMinimap(command)
    if db then return end
    db=G.db.minimap or {}
    G.db.minimap=db
    if type(db.minimapPos)~="number" then db.minimapPos=defaultAngle end
    local function click() command("") end
    -- Reuse a minimap manager when installed. Register exactly one launcher.
    local lib=LibStub and LibStub("LibDBIcon-1.0",true)
    local ldb=LibStub and LibStub("LibDataBroker-1.1",true)
    if lib and ldb and not lib:IsRegistered(title) then
        local data=ldb:NewDataObject(title,{type="launcher",label=title,icon=texture,
            OnClick=click,OnTooltipShow=tooltip})
        if data then
            lib:Register(title,data,db)
            icons=lib
            return
        end
    end
    if not Minimap then return end
    button=CreateFrame("Button","DarnastGoldSessionTrackerMinimap",Minimap)
    button:SetSize(32,32)
    button:SetFrameStrata("MEDIUM")
    button:SetFrameLevel(Minimap:GetFrameLevel()+8)
    local icon=button:CreateTexture(nil,"ARTWORK")
    icon:SetTexture(texture);icon:SetSize(21,21);icon:SetPoint("CENTER",-1,1)
    local rim=button:CreateTexture(nil,"OVERLAY")
    rim:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    rim:SetSize(54,54);rim:SetPoint("TOPLEFT")
    button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    button:RegisterForClicks("LeftButtonUp","RightButtonUp")
    button:SetScript("OnClick",click)
    button:SetScript("OnEnter",function(self)
        GameTooltip:SetOwner(self,"ANCHOR_LEFT")
        tooltip(GameTooltip)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave",function() GameTooltip:Hide() end)
    button:RegisterForDrag("LeftButton")
    button:SetScript("OnDragStart",function(self)
        GameTooltip:Hide()
        self:SetScript("OnUpdate",drag)
    end)
    button:SetScript("OnDragStop",endDrag)
    button:SetScript("OnHide",endDrag)
    button:SetScript("OnShow",place)
    if Minimap.HookScript then Minimap:HookScript("OnSizeChanged",place) end
    G.minimap(not db.hide)
end
