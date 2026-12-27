local _,M=...
local db,mail
local frame=CreateFrame("Frame")
local floor=math.floor

local function valid(n)
    return type(n)=="number" and n>0 and n%1==0
end

-- Older Ledger receipts are dated by collection. Use only recoverable
-- gross prices, never guess the cut on a net-only import.
local function seed()
    local ledger=DarnastFlippingLedgerDB
    if db.seeded or type(ledger)~="table" or type(ledger.sales)~="table" then return end
    for _,r in ipairs(ledger.sales) do
        if r.source=="AH" and not r.void and valid(r.at) and valid(r.n) then
            local total=r.gross
            if not total and valid(r.net) and type(r.fee)=="number" and r.fee>=0 then
                total=r.net+r.fee
            end
            local key=valid(r.id) and r.id or r.name
            if key and key~="" and valid(total) and total>=r.n then
                local old=db.sales[key]
                if not old or (old.ledger and old.at<=r.at) then
                    db.sales[key]={unit=floor(total/r.n+.5),at=r.at,ledger=true}
                end
            end
        end
    end
    db.seeded=true
end

-- A seller invoice identifies the product by localized name. Rank payouts
-- by their expiration, so collecting one cannot promote an older message.
-- Read only the headers and invoice fields already available at the mailbox.
local function scan()
    if not mail or not GetInboxInvoiceInfo then return end
    local now=GetServerTime()
    for i=1,(GetInboxNumItems() or 0) do
        local kind,name,_,bid,_,_,_,_,_,_,count,commodity=GetInboxInvoiceInfo(i)
        if kind=="seller" and type(name)=="string" and name~="" and valid(bid) then
            local _,_,_,_,cash,_,days=GetInboxHeaderInfo(i)
            if count==nil and commodity==false then count=1 end
            if valid(count) and bid>=count and valid(cash) and days and days>0 then
                local at=now+floor((days-30)*86400+.5)
                local old=db.sales[name]
                if not old or at>old.at then
                    db.sales[name]={unit=floor(bid/count+.5),at=at}
                end
            end
        end
    end
end

function M.price(id,name)
    if not db then return end
    local a,b=db.sales[id],db.sales[name]
    if b and (not a or b.at>=a.at) then return b.unit end
    return a and a.unit
end

frame:RegisterEvent("PLAYER_LOGIN")
frame:RegisterEvent("MAIL_SHOW")
frame:RegisterEvent("MAIL_INBOX_UPDATE")
frame:RegisterEvent("MAIL_CLOSED")
frame:SetScript("OnEvent",function(_,event)
    if event=="PLAYER_LOGIN" then
        db=type(DarnastMyLastSoldOnAHDB)=="table" and DarnastMyLastSoldOnAHDB or {}
        if type(db.sales)~="table" then db.sales={} end
        DarnastMyLastSoldOnAHDB=db
        seed()
        M.initSettings(db)
    elseif event=="MAIL_CLOSED" then
        mail=false
    elseif db then
        if event=="MAIL_SHOW" then mail=true end
        scan()
    end
end)
