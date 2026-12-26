-- Shared observer. Shipped in both addons so either can run on its own.
local D=DarnastAddons
if D.deObserver then return end
local O={listeners={},materials={}}
D.deObserver=O
for _,id in ipairs({10940,11083,11137,11176,16204,10938,10939,10998,11082,11134,11135,
    11174,11175,16202,16203,10978,11084,11138,11139,11177,11178,14343,14344,20725}) do
    O.materials[id]=true
end
local function aura()
    local c=C_UnitAuras
    if c and c.GetPlayerAuraBySpellID then
        local ok,a=pcall(c.GetPlayerAuraBySpellID,1283701)
        if ok and not (issecretvalue and issecretvalue(a)) then return a~=nil end
    end
    if AuraUtil and AuraUtil.FindAuraBySpellID then
        return AuraUtil.FindAuraBySpellID(1283701,"player","HELPFUL")~=nil
    end
end
O.boosted=aura
function O.snapshot()
    local gear,mats={},{}
    local last=NUM_BAG_SLOTS or 4
    if (NUM_REAGENTBAG_SLOTS or 0)>0 and Enum.BagIndex then last=Enum.BagIndex.ReagentBag or last end
    for bag=0,last do
        for slot=1,C_Container.GetContainerNumSlots(bag) do
            local a=C_Container.GetContainerItemInfo(bag,slot)
            if a and a.itemID then
                local id=a.itemID
                if O.materials[id] then
                    mats[id]=(mats[id] or 0)+a.stackCount
                elseif a.stackCount==1 then
                    local _,_,_,equip,_,class,sub=C_Item.GetItemInfoInstant(a.hyperlink or id)
                    if class==2 or class==4 then
                        local loc=ItemLocation:CreateFromBagAndSlot(bag,slot)
                        local guid=C_Item.GetItemGUID(loc)
                        if guid then
                            local _,_,q,level,req=C_Item.GetItemInfo(a.hyperlink or id)
                            gear[guid]={id=id,link=a.hyperlink,q=q or a.quality,level=level,req=req,class=class,sub=sub,slot=equip}
                        end
                    end
                end
            end
        end
    end
    return gear,mats
end
local function notify(kind,a)
    for _,listener in ipairs(O.listeners) do
        local ok,e=pcall(listener,kind,a)
        if not ok then D.say("Disenchant log: "..tostring(e)) end
    end
end
local cast
local function finish(final)
    if not cast or not cast.ok then return end
    local now,after=O.snapshot()
    local src,id,n
    local ambiguous=false
    for guid,item in pairs(cast.gear) do
        if not now[guid] then
            if src then ambiguous=true end
            src=item
            src.guid=guid
        end
    end
    for k in pairs(O.materials) do
        local delta=(after[k] or 0)-(cast.before[k] or 0)
        if delta~=0 then
            if id or delta<0 or delta>20 then ambiguous=true end
            id,n=k,delta
        end
    end
    if not ambiguous and src and id then
        local a={at=cast.at,gear=src,mat=id,n=n,buff=cast.buff,build=select(2,GetBuildInfo())}
        cast=nil
        notify("drop",a)
    elseif final or ambiguous then
        cast=nil
        notify("miss")
    end
end
local f=CreateFrame("Frame")
D.register(f,"UNIT_SPELLCAST_START UNIT_SPELLCAST_INTERRUPTED UNIT_SPELLCAST_FAILED UNIT_SPELLCAST_SUCCEEDED BAG_UPDATE_DELAYED PLAYER_LOGOUT")
f:SetScript("OnEvent",function(_,ev,unit,guid,spell)
    if ev=="BAG_UPDATE_DELAYED" or ev=="PLAYER_LOGOUT" then
        if cast and cast.ok then finish(ev=="PLAYER_LOGOUT") end
        return
    end
    if unit~="player" or (issecretvalue and (issecretvalue(spell) or issecretvalue(guid))) then return end
    if spell==1307223 and ev=="UNIT_SPELLCAST_SUCCEEDED" then notify("salvager"); return end
    if spell~=13262 then return end
    if ev=="UNIT_SPELLCAST_START" then
        finish(true)
        local items,mats=O.snapshot()
        cast={gear=items,before=mats,token=guid,at=D.now(),buff=aura()}
    elseif cast and guid==cast.token then
        if ev=="UNIT_SPELLCAST_SUCCEEDED" then
            cast.ok=true
            if aura()~=cast.buff then cast.buff=nil end
            local this=cast
            C_Timer.After(.18,function() if cast==this then finish(false) end end)
            C_Timer.After(6,function() if cast==this then finish(true) end end)
        else cast=nil end
    end
end)
