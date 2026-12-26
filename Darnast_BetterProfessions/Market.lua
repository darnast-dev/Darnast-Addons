local _,P=...
local D=DarnastAddons
P.depth=200
local staples={}
for _,id in ipairs({3371,3372,8925,18256,2320,2321,4291,8343,14341,2325,2604,2605,
    4340,4341,4342,6260,6261,10290,2880,3466,2678,2692,3713,4289}) do staples[id]=true end

function P.vendor(id)
    return P.prices[id]~=nil or staples[id]
end

-- Gold-only, unlimited stock. The vendor has already applied all discounts.
function P.merchant()
    for i=1,GetMerchantNumItems() do
        local id=GetMerchantItemID and GetMerchantItemID(i)
        if not id then
            local link=GetMerchantItemLink(i)
            id=link and tonumber(link:match("item:(%d+)"))
        end
        local item=C_MerchantFrame and C_MerchantFrame.GetItemInfo and C_MerchantFrame.GetItemInfo(i)
        local price,n,stock,other
        if item then
            price,n,stock,other=item.price,item.stackCount,item.numAvailable,item.hasExtendedCost
        elseif GetMerchantItemInfo then
            local _,_,p,q,s,_,_,e=GetMerchantItemInfo(i)
            price,n,stock,other=p,q,s,e
        end
        if id and stock==-1 and not other and price and price>0 and n and n>0 then
            P.prices[id]=price/n
        end
    end
end

function P.recipe(info)
    local api=C_TradeSkillUI
    local id=info.recipeID
    local ok,s=pcall(api.GetRecipeSchematic,id,false)
    if not ok or not s then return end
    local output=s.outputItemID
    if not output or output==0 then
        local got,out=pcall(api.GetRecipeOutputItemData,id)
        if got and out then
            output=out.itemID or (out.hyperlink and tonumber(out.hyperlink:match("item:(%d+)")))
        end
    end
    if not output or output<=0 then return end
    local r={id=id,name=info.name or s.name,output=output,yield=s.quantityMin or 1,mats={}}
    local seen={}
    for _,slot in ipairs(s.reagentSlotSchematics or {}) do
        if slot.required~=false then
            local options=slot.reagents
            local mat=options and #options==1 and options[1].itemID
            if not mat or mat==0 or (slot.quantityRequired or 0)<=0 then
                r.unsupported=true
            else
                if not seen[mat] then
                    seen[mat]={id=mat,q=0}
                    table.insert(r.mats,seen[mat])
                end
                seen[mat].q=seen[mat].q+slot.quantityRequired
            end
        end
    end
    if #r.mats==0 or r.yield<1 or s.isRecraft then r.unsupported=true end
    return r
end

-- Work on ordered price levels, independent of the unfiltered supply count.
-- Skip a low fringe of one or two units separated by more than 5% from
-- the third unit. Tiny markets have no reliable material reference.
function P.reference(levels,depth,material)
    local units,third=0
    for _,v in ipairs(levels) do
        units=units+v.q
        if units>=3 then third=v.p break end
    end
    if units==0 or (material and not third) then return end
    local n,sum,first=0,0,nil
    for _,v in ipairs(levels) do
        if not third or v.p>=third*.95 then
            first=first or v.p
            -- Never project a sale through a large gap to expensive asks.
            if not material and v.p>first*1.05 then break end
            local take=math.min(v.q,depth-n)
            n,sum=n+take,sum+take*v.p
            if n==depth then break end
        end
    end
    if n>0 then return sum/n,n end
end

function P.quote(r,cycle)
    if r.unsupported then return nil,"No fixed set of required items" end
    local output=cycle.books[r.output]
    if not output then return nil,"Waiting for product listings" end
    if not output.sale then return nil,"No reliable sale price" end
    local oldest,newest=output.at,output.at
    local cost=0
    for _,m in ipairs(r.mats) do
        local unit
        if P.vendor(m.id) then
            unit=P.prices[m.id]
            if not unit then return nil,"Visit a vendor for "..D.name(m.id) end
        else
            local book=cycle.books[m.id]
            if not book then return nil,"Waiting for "..D.name(m.id) end
            if not book.input or book.depth<m.q then return nil,"Insufficient depth for "..D.name(m.id) end
            unit=book.input
            oldest,newest=math.min(oldest,book.at),math.max(newest,book.at)
        end
        cost=cost+m.q*unit
    end
    if newest-oldest>90 then return nil,"Prices too far apart" end
    local gross=output.sale*r.yield
    return {at=newest,profit=math.floor(gross*.95-cost+.5)}
end

-- Use the same coin art as the native money display, with signed digits.
function P.money(value)
    local n=math.floor(math.abs(value)+.5)
    local g,s,c=math.floor(n/10000),math.floor(n/100)%100,n%100
    local colour=value>0 and "66ed80" or value<0 and "ff6969" or "ffffff"
    local text=value>0 and "+" or value<0 and "-" or ""
    local function coin(amount,metal)
        text=text..amount.."|TInterface\\MoneyFrame\\UI-"..metal.."Icon:10:10:0:0|t"
    end
    if g>0 then coin(g,"Gold") end
    if s>0 then coin(s,"Silver") end
    if c>0 or n==0 then coin(c,"Copper") end
    return "|cff"..colour..text.."|r"
end
