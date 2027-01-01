# Better Price Tracker for addon developers

Version 1 of the read-only Lua interface ships in Better Price Tracker 2.7.0. Add `Darnast_BetterPriceTracker` to OptionalDeps in your TOC and query on demand after PLAYER_LOGIN. Handle missing data gracefully.

**Please show “Better Price Tracker by Darnast” next to the numbers or in the same tooltip.** Link to [Better Price Tracker on CurseForge](https://www.curseforge.com/wow/addons/better-price-tracker) in your description. Include [auctionhouse.tk.gg](https://auctionhouse.tk.gg/data/) for estimated sales. This credit request leaves the GPL-3.0-only licence unchanged.

```lua
local api = DarnastBPT
local item = api and api.version == 1 and api.GetItem(12360)
if item and item.price then
    GameTooltip:AddLine(api.FormatLabel(GetMoneyString(item.price)))
    GameTooltip:AddLine(item.source .. "  /  " .. date("%d %b %H:%M", item.timestamp))
end
if item and item.salesMarketMatches then
    GameTooltip:AddLine(api.FormatLabel(("Est. %.1f sold/day"):format(item.estimatedDailySales)))
    GameTooltip:AddLine(item.salesSource)
end
```

Call `DarnastBPT.GetItem(itemID)` with a numeric base item ID. It returns nil when unavailable, or a fresh table. Changes to that table cannot alter saved data. Avoid polling every frame. Use `FormatLabel(text)` to append the visible credit. Both the table and API include `credit` and `url`.

- `price` is the last personally observed Auction House unit price in copper. It may be old. Check `timestamp` in Unix seconds, `source` for price basis, `realm` and `faction`. Local observations stay separate from imported prices, TSM and daily records. An import alone will not populate this field.
- `average24h`, `average7d`, `average30d` are rounded means of observed hourly slots on that same basis. `hours24`, `hours7d`, `hours30d` give the sample counts. A missing mean indicates no coverage.
- `salesMarketMatches` is true only for a verified matching market with enough data. `estimatedDailySales` is 24 times mean hourly inferred sales across the last seven days. Includes measured zeros, skips gaps, requires 24 observed hours and a reading from the current or preceding 24 hourly slots. `salesHours`, `salesTimestamp` (Unix seconds), `salesMarket` and `salesSource` describe coverage. Estimates are uncertain. Missing sales cannot be interpreted as zero.
- Imported prices stay in the addon's charts. The Windows recorder 3.x uses [Auction House](https://auctionhouse.tk.gg/data/) for lowest asks, stock and sales estimates. Manual snapshots and older exports use [Umbral Market](https://umbralmarket.com/forever) for prices.
