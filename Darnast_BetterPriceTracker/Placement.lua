-- Shipped with each tracker. Either can load first or run alone.
local D=DarnastAddons
if D.trackerPlacement then return end
local R={}
D.trackerPlacement=R
local labels={"Dynamic","Left","Right","Top","Bottom"}
local gap=5
local min,max=math.min,math.max
local fast,price,cache

function R.register(kind,db,width,height)
    local side=db.tooltipSide
    if side~="left" and side~="right" and side~="top" and side~="bottom" then
        db.tooltipSide="dynamic"
    end
    local spec={db=db,w=width,h=height}
    if kind=="fast" then fast=spec else price=spec end
    cache=nil
end

function R.options(panel,y,db)
    D.text(panel,16,y+6,146,"Shift-hover position","GameFontNormal")
    local buttons={}
    local function selectSide(side)
        db.tooltipSide=side
        for key,button in pairs(buttons) do button:SetEnabled(key~=side) end
    end
    for i,label in ipairs(labels) do
        local key=label:lower()
        buttons[key]=D.button(panel,164+78*(i-1),y,74,label,function() selectSide(key) end)
    end
    selectSide(db.tooltipSide)
end

-- Work in UIParent units. Each side gives a rectangle that excludes the
-- item. A legacy HFVP window, if present, is a fixed obstacle.
local function solve(l,r,t,b,w,h,obstacle)
    local function regions(spec,default)
        local out={}
        local function add(side,x1,x2,y1,y2)
            local s=min(1,(x2-x1)/spec.w,(y2-y1)/spec.h)
            if s<=0 then return end
            out[#out+1]={side=side,l=x1,r=x2,b=y1,t=y2,s=s,w=spec.w,h=spec.h,
                pin=spec.db.tooltipSide==side and 1 or 0,
                usual=default==side and 1 or 0}
        end
        local function space(side,x1,x2,y1,y2)
            if not obstacle then add(side,x1,x2,y1,y2) return end
            add(side,x1,min(x2,obstacle.x-gap),y1,y2)
            add(side,max(x1,obstacle.right+gap),x2,y1,y2)
            add(side,x1,x2,y1,min(y2,obstacle.bottom-gap))
            add(side,x1,x2,max(y1,obstacle.y+gap),y2)
        end
        space("left",gap,l-gap,gap,h-gap)
        space("right",r+gap,w-gap,gap,h-gap)
        space("top",gap,w-gap,t+gap,h-gap)
        space("bottom",gap,w-gap,gap,b-gap)
        return out
    end
    local function box(a,s)
        local width,height=a.w*s,a.h*s
        local x=a.side=="left" and l-gap-width or a.side=="right" and r+gap or l
        local y=a.side=="top" and t+gap+height or a.side=="bottom" and b-gap or t
        x=max(a.l,min(x,a.r-width))
        y=max(a.b+height,min(y,a.t))
        return {x=x,y=y,s=s,right=x+width,bottom=y-height}
    end
    local best=-1
    local first,second,axis,reversed,scaleA,scaleB
    local function consider(a,c,dir,reverse)
        local sa,sb=a.s,c and c.s or 1
        if c then
            -- a is left of c, or below it. Share the limiting dimension
            -- and give spare space back when one chart is already smaller.
            local horizontal=dir=="x"
            local space=(horizontal and c.r-a.l or c.t-a.b)-gap
            if space<=0 then return end
            local u,v=horizontal and a.w or a.h,horizontal and c.w or c.h
            local common=space/(u+v)
            if sa<=common then sb=min(sb,(space-sa*u)/v)
            elseif sb<=common then sa=min(sa,(space-sb*v)/u)
            else sa,sb=common,common end
        end
        -- Prefer both requested sides, then legibility, then familiar sides.
        -- In tight corners use the largest readable alternative temporarily.
        local size=min(sa,sb)
        local score=size*10+sa+sb
        if size>=.6 then score=score+20*(a.pin+(c and c.pin or 0)) end
        score=score+.01*(a.usual+(c and c.usual or 0))
        if score>best then
            best,first,second,axis,reversed,scaleA,scaleB=score,a,c,dir,reverse,sa,sb
        end
    end
    local a=regions(fast or price,fast and "left" or "right")
    local c=fast and price and regions(price,"right")
    for _,v in ipairs(a) do
        if c then
            for _,u in ipairs(c) do
                consider(v,u,"y",false)
                consider(u,v,"y",true)
                consider(v,u,"x",false)
                consider(u,v,"x",true)
            end
        else consider(v) end
    end
    if not first then return end
    local one=box(first,scaleA)
    if not second then
        if fast then return one end
        return nil,one
    end
    local two=box(second,scaleB)
    -- Slide only along the separating axis, staying in each chosen region.
    if axis=="x" then
        local shift=max(0,one.right+gap-two.x)
        local left=min(shift,one.x-first.l)
        one.x,one.right=one.x-left,one.right-left
        two.x,two.right=two.x+shift-left,two.right+shift-left
    else
        local shift=max(0,one.y+gap-two.bottom)
        local down=min(shift,one.bottom-first.b)
        one.y,one.bottom=one.y-down,one.bottom-down
        two.y,two.bottom=two.y+shift-down,two.bottom+shift-down
    end
    if reversed then return two,one end
    return one,two
end

function R.layout(l,r,t,b,w,h)
    local a=fast and fast.db.tooltipSide or "dynamic"
    local c=price and price.db.tooltipSide or "dynamic"
    -- Retain both original placement algorithms for the default settings.
    if a=="dynamic" and c=="dynamic" then return end
    local obstacle=not fast and D.hfvBounds or nil
    local k=cache
    if not k or k.l~=l or k.r~=r or k.t~=t or k.b~=b or k.w~=w or k.h~=h
        or k.a~=a or k.c~=c or k.obstacle~=obstacle then
        k={l=l,r=r,t=t,b=b,w=w,h=h,a=a,c=c,obstacle=obstacle}
        k.fast,k.price=solve(l,r,t,b,w,h,obstacle)
        cache=k
    end
    return k
end
