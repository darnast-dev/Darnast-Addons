local _,P=...
local D=DarnastAddons
local ru=P.ru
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
    local available=row:GetWidth()-(skill and skill:GetWidth() or 26)-count-10-shift-lock
    local reserved=0
    if db.scan then
        local result=P.forRecipe(info.recipeID)
        if result~=nil then
            s.profit=s.profit or D.text(row,0,0,106,"","GameFontHighlightSmall","RIGHT")
            local measure=s.profit.GetUnboundedStringWidth or s.profit.GetStringWidth
            s.profit:SetText(P.rowValue(result))
            local width=math.ceil(measure(s.profit))+3
            -- Prefer coin icons. Switch to compact amounts for narrow rows.
            -- Full values and the recipe name remain available on hover.
            if result and db.display=="both" and available-width<115 then
                s.profit:SetText(P.rowValue(result,true))
                width=math.ceil(measure(s.profit))+3
            end
            width=math.min(width,math.max(1,available-25))
            s.profit:SetWidth(width)
            s.profit:ClearAllPoints()
            s.profit:SetPoint("RIGHT",row,"RIGHT",-lock-count-3,0)
            s.profit:Show()
            reserved=width+5
        end
    end
    local room=available-reserved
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
    option("enabled",48,ru and "Значки рядом с названиями рецептов" or "Show icons beside recipe names")
    D.text(panel,16,120,102,ru and "В списке" or "Recipe list","GameFontNormal")
    local choices={}
    local function choice(key,x,width,title)
        local b=CreateFrame("CheckButton",nil,panel,"UIRadioButtonTemplate")
        b:SetPoint("TOPLEFT",x,-117)
        if b.SetHitRectInsets then b:SetHitRectInsets(0,-width,0,0) end
        b:SetChecked(db.display==key)
        choices[key]=b
        D.text(panel,x+20,120,width,title)
        b:SetScript("OnClick",function()
            db.display=key
            for mode,button in pairs(choices) do button:SetChecked(mode==key) end
            if scroll and P.visible() then repaint() end
        end)
    end
    choice("both",116,130,ru and "Прибыль (ROI)" or "Profit (ROI)")
    choice("profit",272,100,ru and "Прибыль" or "Profit")
    choice("roi",402,70,"ROI")
    option("scan",80,ru and "Ручная проверка прибыли и оценки" or "Show manual profit buttons and estimates")
    D.text(panel,16,153,75,ru and "Статус" or "Status","GameFontNormal")
    settingsStatus=D.text(panel,93,153,399,"","GameFontHighlight")
    panel:HookScript("OnShow",status)
    status()
    local function note(y,text)
        D.text(panel,16,y,500,text,"GameFontHighlightSmall")
    end
    D.text(panel,16,191,470,ru and "Проверка прибыли" or "Manual profit checks","GameFontNormalLarge")
    note(218,ru and "Откройте профессию и аукцион. Favorites — избранное, All — все рецепты."
        or "Open both windows. Favorites checks starred recipes. All checks this profession.")
    note(238,ru and "Бой, закрытие окна или переход в Better Buy прерывают проверку."
        or "Closing either window, combat or switching to Better Buy cancels the check.")
    note(258,ru and "Пусто — нет проверки. Наведите на N/A, чтобы узнать причину."
        or "Blank means unchecked. Hover N/A for the reason and any missing reagent.")
    note(278,ru and "Для цен на нитки, краски и колбы откройте окно торговца и повторите проверку."
        or "Visit a vendor for thread, dye and vial prices, then check again. No need to buy.")
    D.text(panel,16,311,470,ru and "Значения" or "Reading the rows","GameFontNormalLarge")
    note(338,ru and "Прибыль учитывает минимальный выход, комиссию 5% и все реагенты."
        or "Profit uses minimum yield, less 5% and all materials. Green gain, red loss.")
    note(358,ru and "ROI — прибыль в процентах от стоимости реагентов."
        or "ROI is profit as a percentage of the adjusted material cost.")
    note(378,ru and "Наведите на рецепт для просмотра прибыли и оценок продаж за сутки."
        or "Hover a checked recipe for exact values and estimated daily sales when available.")
    note(398,ru and "Для оценок продаж нужны данные Better Price Tracker by Darnast."
        or "Sales estimates require matching data from Better Price Tracker by Darnast.")
    note(418,ru and "Удерживайте Shift для просмотра предмета и графиков."
        or "Shift-hover a recipe for the crafted item and any installed item charts.")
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
        if db.display~="profit" and db.display~="roi" then db.display="both" end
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
        -- Some item IDs and links arrive after MERCHANT_SHOW on a cold client.
        -- Re-read the visible vendor once. Never persist a stale slot index.
        if event=="MERCHANT_SHOW" and C_Timer and C_Timer.After then
            C_Timer.After(.5,function()
                if MerchantFrame and MerchantFrame:IsShown() then P.merchant() end
            end)
        end
    elseif event=="MODIFIER_STATE_CHANGED" then
        if name=="LSHIFT" or name=="RSHIFT" then P.modifier() end
    elseif event=="AUCTION_HOUSE_SHOW" then
        if P.visible() then refresh() end
    elseif event=="AUCTION_HOUSE_CLOSED" or event=="PLAYER_REGEN_DISABLED" then
        P.stop()
        status()
    else P.response(event,name) end
end)
