-- SPDX-License-Identifier: GPL-3.0-only
-- Run lua5.1 tests/sold_hover.lua from the repository root.
local mode=os.getenv("MODE") or "standalone"
local events,held,buttons={},{},{}
local function noop() end
local frame={
    RegisterEvent=function(self,event) events[event]=self end,
    SetScript=function(self,key,fn) self[key]=fn end,
    CreateFontString=function(self) return CreateFrame() end,
    SetText=function(self,text) self.label=text end,
    SetEnabled=function(self,enabled) self.enabled=enabled end,
    SetPoint=noop,SetSize=noop,SetJustifyH=noop,SetWidth=noop,
}
function CreateFrame(kind,parentName,parent,template)
    local f=setmetatable({},{__index=frame})
    if kind=="Button" then
        assert(template=="UIPanelButtonTemplate")
        buttons[#buttons+1]=f
    end
    return f
end
local function fire(event,arg)
    local f=assert(events[event])
    f:OnEvent(event,arg)
end
local category={GetID=function() return 452 end}
local opened,registered
local function register(panel,title)
    assert(panel and title=="My Last Sold on AH")
    return category
end
if mode~="commands" then
    Settings={
        RegisterCanvasLayoutCategory=register,
        RegisterAddOnCategory=function(c) assert(c==category);registered="standalone" end,
        OpenToCategory=function(id) opened=id end,
        RegisterCanvasLayoutSubcategory=noop
    }
    if mode=="grouped" then
        DarnastAddons={options=function(title,build)
            local panel=CreateFrame()
            build(panel)
            registered="grouped"
            return register(panel,title)
        end}
    end
end
function IsShiftKeyDown() return held.LSHIFT or held.RSHIFT end
function IsAltKeyDown() return held.LALT or held.RALT end
function IsControlKeyDown() return held.LCTRL or held.RCTRL end
Enum={TooltipDataType={Item=0}}
local post,tip=nil,{shown=true}
GameTooltip=tip
TooltipDataProcessor={AddTooltipPostCall=function(_,fn) post=fn end}
function tip:HookScript(k,fn) assert(k=="OnTooltipCleared");self.clear=fn end
function tip:GetPrimaryTooltipData() return {type=0,id=13454} end
function tip:IsShown() return self.shown end
function tip:IsForbidden() return self.forbidden end
function tip:GetItem() return "Elixir","item:13454" end
function tip:AddDoubleLine(left,right)
    assert(left=="My Last Sold on AH:" and not self.line)
    self.line=right
end
function tip:RefreshDataNextUpdate() self.pending=true end
local function hover()
    tip:clear()
    tip.pending,tip.line=nil,nil
    post(tip)
    post(tip)
end
local function tick()
    if tip.pending then hover() end
end
local function press(key,value)
    held[key]=value
    fire("MODIFIER_STATE_CHANGED",key)
    tick()
end

local sale={unit=10424,at=100}
local old={sales={[13454]=sale}}
DarnastMyLastSoldOnAHDB=old
local function login()
    buttons={}
    SlashCmdList={}
    local ns={}
    for _,file in ipairs({"Sales","Tooltip","Settings"}) do
        assert(loadfile("Darnast_MyLastSoldOnAH/"..file..".lua"))("Darnast_MyLastSoldOnAH",ns)
    end
    fire("PLAYER_LOGIN")
    assert(DarnastMyLastSoldOnAHDB==old and old.sales[13454]==sale)
    assert(SLASH_DARNASTLASTSOLD1=="/mlsah")
    return SlashCmdList.DARNASTLASTSOLD
end
local command=login()
assert(old.hoverModifier=="SHIFT")
hover()
assert(not tip.line)
local g=" |TInterface\\MoneyFrame\\UI-GoldIcon:12:12:0:0|t "
local s=" |TInterface\\MoneyFrame\\UI-SilverIcon:12:12:0:0|t "
local c=" |TInterface\\MoneyFrame\\UI-CopperIcon:12:12:0:0|t"
local amount="1"..g.."04"..s.."24"..c
press("LSHIFT",true)
assert(tip.line==amount)
for unit,result in pairs({[5]="5"..c,[100]="1"..s.."00"..c,[701]="7"..s.."01"..c,
    [10002]="1"..g.."00"..s.."02"..c,[10484]="1"..g.."04"..s.."84"..c}) do
    sale.unit=unit
    hover()
    assert(tip.line==result)
end
sale.unit=10424
if mode~="commands" then
    command("")
    assert(registered==mode and opened==452 and #buttons==3 and not buttons[1].enabled)
    for i,label in ipairs({"Shift","Alt","Ctrl"}) do
        local b=buttons[i]
        assert(b.label==label)
        if b.enabled then b:OnClick() end
        assert(old.hoverModifier==label:upper() and not b.enabled)
    end
else
    command("ctrl")
end
tick()
assert(not tip.line)
press("LSHIFT",false)
for _,key in ipairs({"CTRL","ALT","SHIFT"}) do
    command(" "..key:lower().." ")
    command("invalid")
    assert(old.hoverModifier==key)
    press("L"..key,true)
    assert(tip.line==amount)
    press("R"..key,true)
    press("L"..key,false)
    assert(tip.line==amount)
    press("R"..key,false)
    assert(not tip.line)
end
command("alt")
command=login()
assert(old.hoverModifier=="ALT")
hover()
press("RSHIFT",true)
assert(not tip.line)
press("LALT",true)
assert(tip.line==amount)
command("ctrl")
tick()
assert(not tip.line)
old.hoverModifier="unexpected"
login()
assert(old.hoverModifier=="SHIFT")
print("PASS: per-character modifier, settings, stationary tooltip and coin textures")
