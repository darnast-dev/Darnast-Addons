local _,B=...
B.qualities={[2]="Uncommon",[3]="Rare",[4]="Epic"}
local function selectList(set,old,first,last)
    if type(set)~="table" then set={} end
    for i=first,last do if set[i] then return set end end
    if old==0 then for i=first,last,2 do set[i]=true end
    else set[old]=true end
    return set
end
function B.resetFilters(cfg)
    for k,v in pairs(B.defaults) do cfg[k]=v end
    cfg.levels={[9]=true,[10]=true}
    cfg.grades={[2]=true}
    cfg.types={[2]=true,[4]=true}
end
function B.migrate(cfg)
    local first=not next(cfg)
    if first then
        B.resetFilters(cfg)
    else
        cfg.levels=selectList(cfg.levels,cfg.band or 10,1,#B.bands)
        cfg.grades=selectList(cfg.grades,cfg.quality or 2,2,4)
        cfg.types=selectList(cfg.types,cfg.kind or 0,2,4)
        if cfg.filterVersion~=2 then
            -- Keep custom spending limits and selections. Migrate an untouched
            -- 1.2 preset. Free access needs a fresh opt-in after an upgrade.
            local old=cfg.minSilver==30 and cfg.roi==15 and cfg.capSilver==500
                and cfg.buffer==10 and not cfg.boost and cfg.levels[10]
                and #B.list(cfg.levels,1,#B.bands)==1 and cfg.grades[2]
                and not cfg.grades[3] and not cfg.grades[4] and cfg.types[2] and cfg.types[4]
            if old then B.resetFilters(cfg) end
            cfg.boost=false
        end
        for k,v in pairs(B.defaults) do if cfg[k]==nil then cfg[k]=v end end
    end
    cfg.filterVersion=2
    -- Independent of scan presets and the Defaults button.
    cfg.itemTooltips=cfg.itemTooltips~=false
    cfg.buffer=nil;cfg.batch=nil
end
function B.accepts(item,i)
    local cfg=B.cfg
    return item and B.band(item.level)==i and cfg.levels[i] and cfg.grades[item.q] and cfg.types[item.class]
end
function B.level(i)
    return B.bands[i][1].."-"..B.bands[i][2]
end
function B.list(set,first,last,step)
    local values={}
    for i=first,last,step or 1 do if set[i] then values[#values+1]=i end end
    return values
end
function B.selections()
    local cfg=B.cfg
    local a={}
    for _,i in ipairs(B.list(cfg.levels,1,#B.bands)) do
        local row=B.bands[i]
        if cfg.grades[2] or cfg.grades[3] or cfg.grades[4] and row[2]>=40 then a[#a+1]=i end
    end
    return a
end
function B.summary(set,group)
    local levels=group=="levels"
    local grades=group=="grades"
    local list=B.list(set,levels and 1 or 2,levels and #B.bands or 4,(levels or grades) and 1 or 2)
    if #list==1 then
        local n=list[1]
        return levels and ("iLvl "..B.level(n)) or grades and B.qualities[n] or n==2 and "Weapons" or "Armour"
    end
    if levels and #list==2 and list[1]==9 and list[2]==10 then return "iLvl 51-60" end
    if levels then return #list==#B.bands and "All levels" or #list.." bands" end
    if grades then return #list==3 and "All grades" or #list.." grades" end
    return "Both types"
end
