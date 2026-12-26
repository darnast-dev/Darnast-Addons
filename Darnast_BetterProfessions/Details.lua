local _,P=...
local D=DarnastAddons
local page,favorites,all,status,hovered,shown
local previous,enabled,controlsVisible,registered,spinner,scope

function P.highest(info)
    local resolve=Professions and Professions.GetHighestLearnedRecipe
    return resolve and resolve(info) or info
end

function P.profession()
    local info=page and page.professionInfo
    if not info and Professions and Professions.GetProfessionInfo then info=Professions.GetProfessionInfo() end
    return info and info.professionID
end

-- Resolve favorites on the base rank, just as Blizzard does when building
-- the list. Enumerate the entire profession, independent of scroll/filter.
function P.targets(onlyFavorites)
    local api=C_TradeSkillUI
    local profession=P.profession()
    local result,seen={},{}
    for _,id in ipairs(api.GetAllRecipeIDs() or {}) do
        if not profession or not api.IsRecipeInSkillLine or api.IsRecipeInSkillLine(id,profession) then
            local info=api.GetRecipeInfo(id)
            if info and Professions and Professions.GetFirstRecipe then info=Professions.GetFirstRecipe(info) end
            if info and not seen[info.recipeID] then
                seen[info.recipeID]=true
                local fav=info.favorite or (api.IsRecipeFavorite and api.IsRecipeFavorite(info.recipeID))
                if not onlyFavorites or fav then
                    local current=P.highest(info)
                    if current.learned~=false then result[#result+1]=current end
                end
            end
        end
    end
    return result
end

local function hideItem()
    if shown and GameTooltip:IsOwned(shown) then GameTooltip:Hide() end
    shown=nil
end

function P.leave(row)
    if row and hovered~=row then return end
    hideItem()
    hovered=nil
end

function P.modifier()
    if not hovered then return end
    if not IsShiftKeyDown() then hideItem() return end
    local s=hovered.darnastProfession
    if not s or not s.info or not P.visible() or shown==hovered then return end
    local api=C_TradeSkillUI
    local ok,out=pcall(api.GetRecipeOutputItemData,s.info.recipeID)
    if not ok then out=nil end
    local link=out and out.hyperlink
    if link=="" then link=nil end
    local id=out and out.itemID
    if not link and (not id or id<=0) then
        local r=P.recipe(s.info)
        id=r and r.output
    end
    if not link and not id then return end
    GameTooltip:SetOwner(hovered,"ANCHOR_RIGHT")
    if link then GameTooltip:SetHyperlink(link) else GameTooltip:SetItemByID(id) end
    GameTooltip:Show()
    shown=hovered
end

local function enter(row)
    if not row.darnastProfession then return end
    P.leave()
    hovered=row
    P.modifier()
end

function P.hookRow(row)
    local s=row.darnastProfession
    if s.hooked then return end
    s.hooked=true
    -- Blizzard replaces the row's OnEnter script when a button is recycled.
    if EventRegistry and EventRegistry.RegisterCallback then
        if not registered then
            EventRegistry:RegisterCallback("Professions.RecipeListOnEnter",function(_,button) enter(button) end,P)
            registered=true
        end
    else
        row:HookScript("OnEnter",enter)
    end
    row:HookScript("OnLeave",P.leave)
    row:HookScript("OnHide",P.leave)
end

-- One amber wheel shared by the two mutually exclusive checks. Its frame
-- belongs to the form so hiding the clicked button won't hide the wheel.
local function makeSpinner(form)
    local f=CreateFrame("Frame",nil,form)
    f:SetSize(22,22)
    f:SetFrameLevel(form:GetFrameLevel()+5)
    f:EnableMouse(false)
    for i=0,9 do
        local angle=i*math.pi/5
        D.fill(f,9.5+8*math.sin(angle),9.5-8*math.cos(angle),3,3,1,.79,.28,.15+.085*i)
    end
    local group=f:CreateAnimationGroup()
    local spin=group:CreateAnimation("Rotation")
    spin:SetDegrees(-360)
    spin:SetDuration(.9)
    group:SetLooping("REPEAT")
    f.animation=group
    f:Hide()
    return f
end

function P.controls()
    if not favorites then return end
    local visible=P.db.scan
    local current=visible and P.activeScope() or nil
    if controlsVisible~=visible or scope~=current then
        favorites:SetShown(visible and current~="favorites")
        all:SetShown(visible and current~="all")
        status:SetShown(visible)
        if current then
            spinner:ClearAllPoints()
            spinner:SetPoint("CENTER",current=="favorites" and favorites or all,"CENTER")
            spinner:Show()
            spinner.animation:Play()
        elseif scope then
            spinner.animation:Stop()
            spinner:Hide()
        end
        scope,controlsVisible=current,visible
    end
    if not visible then return end
    local can=not P.running() and not P.blocked()
    if enabled~=can then
        favorites:SetEnabled(can)
        all:SetEnabled(can)
        enabled=can
    end
    local text=P.state()
    if previous~=text then status:SetText(text) previous=text end
end

function P.attachButton(craftingPage)
    page=craftingPage
    local form=page.SchematicForm
    if not form then return end
    local function action(left,width,label,onlyFavorites)
        local b=D.button(form,0,0,width,label,function()
            P.start(onlyFavorites)
            P.controls()
        end)
        b:ClearAllPoints()
        b:SetPoint("BOTTOMLEFT",form,"BOTTOMLEFT",left,10)
        b:SetFrameLevel(form:GetFrameLevel()+4)
        return b
    end
    spinner=makeSpinner(form)
    favorites=action(10,119,"Profit: Favorites",true)
    all=action(132,84,"Profit: All",false)
    status=D.text(form,0,0,304,"","GameFontHighlightSmall")
    status:ClearAllPoints()
    status:SetPoint("BOTTOMLEFT",form,"BOTTOMLEFT",14,38)
    P.controls()
end
