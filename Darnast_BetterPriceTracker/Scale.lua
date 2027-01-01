local _,P=...
local D=DarnastAddons
-- Main chart only. The small hover chart has independent collision handling.
local width,height=890,626
local min,max,floor=math.min,math.max,math.floor
local window,slider,readout,syncing,watch,grip,drag

local function screenLimit()
    local w,h=UIParent:GetWidth(),UIParent:GetHeight()
    if w<=16 or h<=16 then return 1 end
    return min(2,(w-16)/width,(h-16)/height)
end

-- Retain the preferred size if the current display only fits a smaller one.
function P.applyScale(f)
    local wanted=P.db.windowScale or 1
    local actual=min(wanted,screenLimit())
    if f then f:SetScale(actual) end
    if slider then
        local percent=floor(wanted*100+.5)
        local fit=floor(actual*100+.5)
        syncing=true
        slider:SetValue(percent)
        syncing=false
        readout:SetText(percent.."%"..(fit<percent and ("  (fit "..fit.."%)") or ""))
    end
    return actual
end

local function choose(percent)
    P.db.windowScale=max(65,min(200,floor(percent+.5)))/100
    return P.applyScale(window)
end

local function stop()
    if not drag then return end
    if drag.moving then window:StopMovingOrSizing() end
    grip:SetScript("OnUpdate",nil)
    drag=nil
end

local function watchScreen()
    if watch then return end
    watch=CreateFrame("Frame")
    watch:RegisterEvent("UI_SCALE_CHANGED")
    watch:RegisterEvent("DISPLAY_SIZE_CHANGED")
    watch:SetScript("OnEvent",function()
        stop()
        -- Wait for UIParent to adopt the new logical dimensions.
        C_Timer.After(0,function() P.applyScale(window) end)
    end)
end

local function resize()
    if not IsShiftKeyDown() then stop() return end
    local x,y=GetCursorPosition()
    -- Project pointer travel onto the bottom-right diagonal in UIParent units.
    local delta=((x-drag.x)*width-(y-drag.y)*height)/drag.ui/(width*width+height*height)
    local percent=floor((drag.scale+delta)*100+.5)
    if percent==drag.last then return end
    drag.last=percent
    local s=choose(min(percent,floor(screenLimit()*100+.5)))
    -- SetPoint offsets are in the resized frame's units. Slide only as far
    -- as necessary when the original top-left corner no longer fits.
    local left=max(0,min(drag.left,UIParent:GetWidth()-width*s))
    local top=min(UIParent:GetHeight(),max(drag.top,height*s))
    window.moved=true
    window:ClearAllPoints()
    window:SetPoint("TOPLEFT",UIParent,"BOTTOMLEFT",left/s,top/s)
end

function P.initScale(f)
    window=f
    watchScreen()
    P.applyScale(f)
    grip=CreateFrame("Button",nil,f)
    grip:SetSize(22,22)
    grip:SetPoint("BOTTOMRIGHT",f,"BOTTOMRIGHT",-5,4)
    local art="Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-"
    grip:SetNormalTexture(art.."Up")
    grip:SetHighlightTexture(art.."Highlight")
    grip:SetPushedTexture(art.."Down")
    grip:RegisterForDrag("LeftButton")
    grip:SetScript("OnEnter",function(self)
        if drag then return end
        GameTooltip:SetOwner(self,"ANCHOR_TOPLEFT")
        GameTooltip:AddLine("Shift-drag to resize the window and charts.")
        GameTooltip:Show()
    end)
    grip:SetScript("OnLeave",function(self)
        if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end)
    grip:SetScript("OnDragStart",function(self)
        if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
        if not IsShiftKeyDown() then
            drag={moving=true}
            f.moved=true
            f:StartMoving()
            return
        end
        local x,y=GetCursorPosition()
        local ui=UIParent:GetEffectiveScale()
        local scale=f:GetScale()
        drag={x=x,y=y,ui=ui,scale=scale,last=floor(scale*100+.5),
            left=f:GetLeft()*scale,top=f:GetTop()*scale}
        self:SetScript("OnUpdate",resize)
    end)
    grip:SetScript("OnDragStop",stop)
    grip:SetScript("OnMouseUp",stop)
    grip:SetScript("OnHide",stop)
end

function P.scaleOptions(parent,x,y)
    watchScreen()
    D.text(parent,x,y+5,98,"Window scale","GameFontNormal")
    slider=CreateFrame("Slider",nil,parent)
    slider:SetPoint("TOPLEFT",parent,"TOPLEFT",x+100,-y-2)
    slider:SetSize(215,20)
    slider:SetOrientation("HORIZONTAL")
    slider:EnableMouse(true)
    D.fill(slider,0,8,215,4,.38,.30,.20)
    slider:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
    slider:SetMinMaxValues(65,200)
    slider:SetValueStep(1)
    if slider.SetObeyStepOnDrag then slider:SetObeyStepOnDrag(true) end
    readout=D.text(parent,x+322,y+6,122,"","GameFontHighlightSmall","CENTER")
    D.button(parent,x+450,y,70,"Reset",function() choose(100) end)
    D.text(parent,x,y+26,520,"Shift-drag the lower-right corner to resize text and charts to fit your screen.","GameFontHighlightSmall")
    slider:SetScript("OnValueChanged",function(_,value)
        if not syncing then choose(value) end
    end)
    P.applyScale(window)
end
