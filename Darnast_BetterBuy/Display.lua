-- Only presentation is shared. Each set of Logic, Diagnostics and Main
-- files gets its own methods, event handlers, settings and order state.
local _,single=...
local multiple={}
single.Multiple=multiple

local function icon(metal,size)
    return "|TInterface\\MoneyFrame\\UI-"..metal.."Icon:"..size..":"..size..":0:0|t"
end
local gold,silver,copper=icon("Gold",9),icon("Silver",9),icon("Copper",9)
local fields={icon("Gold",13),icon("Silver",13),icon("Copper",13)}

-- Local to these two modes. Another addon may have initialized D.money first.
local function coins(n)
    local g,s,c=math.floor(n/10000),math.floor(n/100)%100,n%100
    return (g>0 and g..gold or "")..
           (s>0 and s..silver or "")..
           ((c>0 or n==0) and c..copper or "")
end
local function money(n)
    if not n or n<=0 then return "-" end
    local g,s,c=math.floor(n/10000),math.floor(n/100)%100,n%100
    return (g>0 and g..gold.." " or "")..((s>0 or g>0) and s..silver.." " or "")..c..copper
end
-- Keep the copyable test log free of inline texture paths.
local function plainText(value)
    return (tostring(value or ""):gsub("|TInterface\\MoneyFrame\\UI%-(%a+)Icon:[^|]+|t",
        {Gold="g",Silver="s",Copper="c"}))
end
-- Prices in the compact message are per unit. Never round a fractional
-- overage down to a misleading "43s > 43s" or round up the actual charge.
local function capNotice(order,unit,total)
    local over=total-order.cap*order.q
    if over>0 and total%order.q~=0 then
        return "Total "..coins(over).." over cap"
    end
    local price=over>0 and total/order.q or unit
    return "Quote "..coins(price).." > "..coins(order.cap)
end
for _,tab in ipairs({single,multiple}) do
    tab.capNotice=capNotice
    tab.coins,tab.money,tab.metal,tab.plainText=coins,money,fields,plainText
end

function single.favoriteIcon(texture,saved)
    local atlas=saved and "auctionhouse-icon-favorite" or "auctionhouse-icon-favorite-off"
    if texture.SetAtlas and (not C_Texture or not C_Texture.GetAtlasInfo or C_Texture.GetAtlasInfo(atlas)) then
        if pcall(texture.SetAtlas,texture,atlas,false) then
            texture:SetAlpha(1)
            return
        end
    end
    -- Some client builds lack the AH star pair.
    texture:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcon_1")
    texture:SetAlpha(saved and 1 or .35)
end

-- Each page owns its header. Only the visible page receives input.
function single.modeBar(page,width,current)
    local D=DarnastAddons
    local start=20
    if multiple.buildPage then
        local function choice(label,x,w)
            local b=D.button(page,x,11,w,label,function() single.openMode(label) end)
            if label==current then
                b:Disable()
                D.fill(b,5,21,w-10,2,1,.8,.22)
            end
            return b
        end
        page.singleMode=choice("Single",10,62)
        page.multipleMode=choice("Multiple",74,73)
        start=158
    end
    page.search=D.edit(page,start,11,width-471-start,96,false)
end
