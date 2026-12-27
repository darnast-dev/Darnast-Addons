local _,M=...
local title="My Last Sold on AH"
local labels={SHIFT="Shift",ALT="Alt",CTRL="Ctrl"}
local db,category
local buttons={}

function M.modifier()
    return db and db.hoverModifier or "SHIFT"
end

function M.held()
    local key=M.modifier()
    if key=="ALT" then return IsAltKeyDown() end
    if key=="CTRL" then return IsControlKeyDown() end
    return IsShiftKeyDown()
end

local function sync()
    for key,button in pairs(buttons) do button:SetEnabled(key~=M.modifier()) end
end

local function choose(key)
    db.hoverModifier=key
    sync()
    M.refresh()
end

local function label(panel,y,text,font)
    local line=panel:CreateFontString(nil,"OVERLAY",font or "GameFontHighlight")
    line:SetPoint("TOPLEFT",16,-y)
    line:SetJustifyH("LEFT")
    line:SetWidth(510)
    line:SetText(text)
end

local function controls(panel)
    label(panel,54,"Hover key","GameFontNormal")
    for i,key in ipairs({"SHIFT","ALT","CTRL"}) do
        local button=CreateFrame("Button",nil,panel,"UIPanelButtonTemplate")
        button:SetPoint("TOPLEFT",16+(i-1)*108,-78)
        button:SetSize(102,26)
        button:SetText(labels[key])
        button:SetScript("OnClick",function() choose(key) end)
        buttons[key]=button
    end
    sync()
    label(panel,124,"Hold the selected key over an item to see your last sale price per unit.")
    label(panel,148,"Shift is the default. Each character can use a different key.","GameFontHighlightSmall")
    label(panel,184,"Using the price trackers?","GameFontNormal")
    label(panel,208,"Try Ctrl here, Alt in /hf and Shift in /bpt settings to show each one separately.")
    label(panel,258,"No sale price yet?","GameFontNormal")
    label(panel,282,"Open your mailbox after an auction payout arrives. Only items with a recorded sale on this character show a price.")
end

local function command(message)
    local key=message:match("^%s*(.-)%s*$"):upper()
    if labels[key] then
        choose(key)
    elseif category and (key=="" or key=="SETTINGS") then
        Settings.OpenToCategory(category:GetID())
        return
    end
    print("|cffffd16a"..title.."|r  Hold "..labels[M.modifier()].." over an item. Use /mlsah shift, /mlsah alt or /mlsah ctrl.")
end

function M.initSettings(saved)
    db=saved
    if not labels[db.hoverModifier] then db.hoverModifier="SHIFT" end
    SLASH_DARNASTLASTSOLD1="/mlsah"
    SlashCmdList.DARNASTLASTSOLD=command
    if not (Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory) then return end
    -- Share the existing Darnast group when present. Never initialize
    -- another addon's shared namespace just to create a settings page.
    if DarnastAddons and DarnastAddons.options and Settings.RegisterCanvasLayoutSubcategory then
        category=DarnastAddons.options(title,controls)
    else
        local panel=CreateFrame("Frame")
        label(panel,18,title,"GameFontNormalLarge")
        controls(panel)
        category=Settings.RegisterCanvasLayoutCategory(panel,title)
        Settings.RegisterAddOnCategory(category)
    end
end
