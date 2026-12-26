local _,P=...
local D=DarnastAddons
local events=CreateFrame("Frame")
local list,scroll,db
local icons={}
local ticker,settingsStatus
local size,gap=16,3

-- Use the output of the rank Blizzard displays, even in Favorites.
local function artwork(info)
    local id=info.recipeID
    if not id then return end
    if icons[id] then return icons[id] end
    local api=C_TradeSkillUI
    if api and api.GetRecipeOutputItemData then
        local ok,out=pcall(api.GetRecipeOutputItemData,id)
        if ok and out then
            local icon=out.icon
            if not icon or icon==0 then
                local item=out.itemID or (out.hyperlink and tonumber(out.hyperlink:match("item:(%d+)")))
                if item and C_Item and C_Item.GetItemIconByID then icon=C_Item.GetItemIconByID(item) end
            end
            if icon and icon~=0 then
                icons[id]=icon
                return icon
            end
        end
    end
    -- Enchants and other actions may have no physical item to look up.
    if info.icon and info.icon~=0 then return info.icon end
    if C_Spell and C_Spell.GetSpellTexture then return C_Spell.GetSpellTexture(id) end
end

local function clear(row)
    local s=row.darnastProfession
    if not s then return end
    if s.texture then s.texture:Hide() end
    P.leave(row)
    if s.profit then s.profit:Hide() end
    s.info=nil
    local label=row.Label
    if s.offset then
        local point,anchor,relative,x,y=label:GetPoint(1)
        if point=="LEFT" and anchor==row.SkillUps and relative=="RIGHT" and x==s.offset+size+gap then
            label:SetPoint(point,anchor,relative,s.offset,y)
        end
        s.offset=nil
    end
    if s.width and label:GetWidth()==s.applied then label:SetWidth(s.width) end
    s.width,s.applied=nil,nil
end

local function paint(row,node)
    clear(row)
    if not row.Label then return end
    node=node or (row.GetElementData and row:GetElementData())
    local data=node and (node.GetData and node:GetData() or node.data or node)
    if not data or not data.recipeInfo or data.categoryInfo then return end
    local info=P.highest(data.recipeInfo)
    if not info.recipeID then return end
    local s=row.darnastProfession or {}
    row.darnastProfession=s
    s.info=info
    P.hookRow(row)
    local label,skill=row.Label,row.SkillUps
    local shift=0
    local icon=db.enabled and artwork(info)
    if icon and icon~=0 then
        if not s.texture then
            s.texture=row:CreateTexture(nil,"ARTWORK")
            s.texture:SetSize(size,size)
            s.texture:SetTexCoord(.06,.94,.06,.94)
        end
        local tex=s.texture
        tex:ClearAllPoints()
        if skill and skill:IsShown() then
            local point,anchor,relative,x,y=label:GetPoint(1)
            if point=="LEFT" and anchor==skill and relative=="RIGHT" then
                s.offset,shift=x,size+gap
                label:SetPoint(point,anchor,relative,x+shift,y)
                tex:SetPoint("LEFT",skill,"RIGHT",4,0)
            else icon=nil end
        elseif skill then tex:SetPoint("RIGHT",skill,"RIGHT",1,0)
        else tex:SetPoint("RIGHT",label,"LEFT",-gap,0) end
        if icon then tex:SetTexture(icon) tex:Show() end
    end
    local count=row.Count and row.Count:IsShown() and row.Count:GetStringWidth() or 0
    local lock=row.LockedIcon and row.LockedIcon:IsShown() and row.LockedIcon:GetWidth() or 0
    local reserved=0
    if db.scan then
        local result=P.forRecipe(info.recipeID)
        if result~=nil then
            s.profit=s.profit or D.text(row,0,0,106,"","GameFontHighlightSmall","RIGHT")
            s.profit:SetText(result and P.money(result.profit) or "|cffaaaaaaN/A|r")
            local width=math.ceil(s.profit:GetStringWidth())+3
            s.profit:SetWidth(width)
            s.profit:ClearAllPoints()
            s.profit:SetPoint("RIGHT",row,"RIGHT",-lock-3,0)
            s.profit:Show()
            reserved=width+5
        end
    end
    local room=row:GetWidth()-(skill and skill:GetWidth() or 26)-count-10-shift-lock-reserved
    if reserved>0 then room=math.max(20,room) end
    if (shift>0 or reserved>0) and room>0 and label:GetWidth()>room then
        s.width=label:GetWidth()
        label:SetWidth(room)
        s.applied=label:GetWidth()
    end
end

function P.visible()
    return list and list:IsVisible()
end

local function status()
    P.controls()
    if settingsStatus and settingsStatus:IsVisible() then settingsStatus:SetText(P.state()) end
end

local function repaint()
    scroll:ForEachFrame(function(row) paint(row) end)
    P.dirty=false
end

local function tick()
    if not P.visible() then return end
    if P.running() then P.scan() end
    if P.dirty then repaint() end
    status()
end

local function hide()
    if ticker then ticker:Cancel() ticker=nil end
    P.stop()
    P.controls()
    P.leave()
    scroll:ForEachFrame(clear)
    icons={}
end

local function refresh()
    if not P.visible() then return end
    if db.scan and D.open then P.setMarket() end
    repaint()
    if not db.scan and ticker then ticker:Cancel() ticker=nil end
    if db.scan and not ticker then ticker=C_Timer.NewTicker(.25,tick) end
    status()
end

local function attach()
    if scroll then return end
    local page=ProfessionsFrame and ProfessionsFrame.CraftingPage
    list=page and page.RecipeList
    local box=list and list.ScrollBox
    if not (box and box.ForEachFrame and ScrollUtil and ScrollUtil.AddInitializedFrameCallback
        and ScrollUtil.AddReleasedFrameCallback) then return end
    scroll=box
    events:UnregisterEvent("ADDON_LOADED")
    events:UnregisterEvent("TRADE_SKILL_SHOW")
    ScrollUtil.AddInitializedFrameCallback(scroll,function(_,row,node) paint(row,node) end,events)
    ScrollUtil.AddReleasedFrameCallback(scroll,function(_,row) clear(row) end,events)
    P.attachButton(page)
    list:HookScript("OnShow",refresh)
    list:HookScript("OnHide",hide)
    refresh()
end

local function options(panel)
    local function option(field,y,text)
        local toggle=CreateFrame("CheckButton",nil,panel,"UICheckButtonTemplate")
        toggle:SetPoint("TOPLEFT",12,-y)
        toggle:SetChecked(db[field])
        D.text(panel,46,y+9,450,text)
        toggle:SetScript("OnClick",function(self)
            db[field]=self:GetChecked() and true or false
            if field=="scan" then P.stop() end
            refresh()
            status()
        end)
    end
    option("enabled",48,"Show icons beside recipe names")
    option("scan",80,"Show manual profit buttons and estimates")
    D.text(panel,16,126,75,"Status","GameFontNormal")
    settingsStatus=D.text(panel,93,126,399,"","GameFontHighlight")
    panel:HookScript("OnShow",status)
    status()
    local function note(y,text)
        D.text(panel,16,y,500,text,"GameFontHighlightSmall")
    end
    D.text(panel,16,167,470,"Manual profit checks","GameFontNormalLarge")
    note(194,"Open both windows. Favorites checks starred recipes. All checks this profession.")
    note(214,"Checks include learned recipes off screen. Closing either window cancels.")
    note(234,"Both Better Buy tabs and combat cancel a check. Click again to restart.")
    note(254,"The wheel replaces the active button. Results stay until rechecked or reloaded.")
    note(274,"Blank means unchecked. N/A means a reliable estimate was unavailable.")
    D.text(panel,16,310,470,"Reading the rows","GameFontNormalLarge")
    note(337,"Profit uses minimum yield, less 5% and all materials. Green gain, red loss.")
    note(357,"We average up to 200 cheap units by quantity and skip isolated low prices.")
    note(377,"Visit your vendor for discounted vial prices. Revisit when discounts change.")
    note(397,"Auctionator is separate. Its prices never fill missing values here.")
    note(417,"Shift-hover a recipe for the crafted item and any installed item charts.")
end

events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent",function(self,event,name)
    if event=="PLAYER_LOGIN" then
        self:UnregisterEvent(event)
        Darnast_BetterProfessionsDB=Darnast_BetterProfessionsDB or {}
        db=Darnast_BetterProfessionsDB
        P.db=db
        if db.enabled==nil then db.enabled=true end
        if db.scan==nil then db.scan=true end
        db.vendors=db.vendors or {}
        local key=UnitGUID("player") or (GetRealmName().."/"..UnitName("player"))
        db.vendors[key]=db.vendors[key] or {}
        P.prices=db.vendors[key]
        D.options("Better Professions",options)
        P.watchSearches()
        D.register(self,[[ADDON_LOADED TRADE_SKILL_SHOW MERCHANT_SHOW MERCHANT_UPDATE
            MODIFIER_STATE_CHANGED AUCTION_HOUSE_SHOW PLAYER_REGEN_DISABLED AUCTION_HOUSE_CLOSED COMMODITY_SEARCH_RESULTS_UPDATED COMMODITY_SEARCH_RESULTS_ADDED
            ITEM_SEARCH_RESULTS_UPDATED ITEM_SEARCH_RESULTS_ADDED AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED]])
        attach()
    elseif event=="ADDON_LOADED" or event=="TRADE_SKILL_SHOW" then
        if name=="Blizzard_Professions" or event=="TRADE_SKILL_SHOW" then attach() end
    elseif event=="MERCHANT_SHOW" or event=="MERCHANT_UPDATE" then
        P.merchant()
    elseif event=="MODIFIER_STATE_CHANGED" then
        if name=="LSHIFT" or name=="RSHIFT" then P.modifier() end
    elseif event=="AUCTION_HOUSE_SHOW" then
        if P.visible() then refresh() end
    elseif event=="AUCTION_HOUSE_CLOSED" or event=="PLAYER_REGEN_DISABLED" then
        P.stop()
        status()
    else P.response(event,name) end
end)
