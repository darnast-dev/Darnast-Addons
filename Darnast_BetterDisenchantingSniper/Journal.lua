local _,B=...
local D=DarnastAddons
local O=D.deObserver
function B.init(db)
    B.db=db
    db.settings=db.settings or {}
    B.cfg=db.settings
    B.migrate(B.cfg)
    B.cfg.fee=5
    db.observations=db.observations or {}
    db.recent=db.recent or {}
    db.orders=db.orders or {}
    db.skipped=db.skipped or 0
    db.sessions=db.sessions or {}
end
function B.revision() return B.rules.drops.revision.."/"..B.rules.bonus.revision end
function B.cohort(build)
    return tostring(build or select(2,GetBuildInfo())).." "..B.revision().." #"..(B.db.epoch or 1)
end
function B.epoch()
    B.db.epoch=(B.db.epoch or 1)+1
end
local function observe(kind,event)
    if not B.db then return end
    if kind=="miss" then B.db.skipped=B.db.skipped+1; return end
    if kind~="drop" then return end
    local a=event.gear
    local which=event.buff==nil and "unknown" or event.buff and "boosted" or "normal"
    local cohort=B.cohort(event.build)
    local db=B.db
    local bands=db.observations[cohort] or {}
    db.observations[cohort]=bands
    local key=table.concat({a.q or "?",a.class or "?",B.band(a.level) or 0,which},":")
    local g=bands[key] or {count=0,byItem={},materials={},since=event.at}
    bands[key]=g
    g.count=g.count+1; g.last=event.at
    local function add(t)
        local m=t[event.mat] or {hits=0,units=0,counts={}}
        t[event.mat]=m
        m.hits=m.hits+1; m.units=m.units+event.n; m.counts[event.n]=(m.counts[event.n] or 0)+1
    end
    g.byItem[a.id]=g.byItem[a.id] or {}
    add(g.byItem[a.id]); add(g.materials)
    table.insert(db.recent,1,{at=event.at,id=a.id,level=a.level,quality=a.q,class=a.class,
        mat=event.mat,n=event.n,mode=which,cohort=cohort})
    db.recent[501]=nil
end
table.insert(O.listeners,observe)
function B.stats(q,class,band,mode)
    local t=B.db.observations[B.cohort()] or {}
    return t[table.concat({q,class,band,mode},":")]
end
function B.session()
    local a={at=D.now(),pages=0,checked=0,qualified=0,bought=0,spent=0,expected=0}
    table.insert(B.db.sessions,1,a); B.db.sessions[51]=nil
    return a
end
