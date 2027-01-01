BETTER PRICE TRACKER  3.0.0    /    Darnast    /    WoW Forever

NEW IN 3.0.0
The optional Windows recorder 3.x now uses auctionhouse.tk.gg for
prices, listed stock and estimated sales. Update this addon before
using the new recorder. The addon still works on its own and accepts
2.x exports and manual snapshots. Keep your saved settings and scans.

Every available item gets up to 30 days of hourly observations.
Each chart shows the lowest listed unit price in copper at the time
of each snapshot. This is an asking price, not a completed sale.
A thin, unusually cheap listing stays visible in history and summary
statistics. The price heatmap, Momentum and forecasts limit its
effect using the last two hours when available. See below for details.

IN 2.9.0
Choose Shift, Alt or Ctrl for the hover chart. Shift is the default.
Press H over an item. Hover over a tab for help.
- Hourly history shows one price per hour and listed stock. The three
  sales rows have been removed to give the chart more room.
- Daily history shows up to 90 completed days. The Auctionator source
  switch now sits on the right, clear of the price axis.
- Price heatmap lists the lowest and highest price hours. Prices alone
  determine colour and rank. Hover to compare supply.
- Advanced opens Momentum or the Estimated sales heatmap where available.
  Older Momentum readings are flagged. Sales use whole units, with
  indicators for weaker or unknown evidence and no recommended times.
- Dedicated Study shows average stock per essence and individual counts
  for the latest complete price hour. TSM counts auctions instead.
- Find the addon version in /bpt settings. Keep your settings, history
  and existing recorder. No recorder update is needed.

IN 2.8.0
Shift-drag the lower-right corner or set Window scale under
/bpt settings > Charts & controls. The window fits your screen.
Under Price sources choose one setup. All require this addon.
1. Addon only records searches and scans while you play.
2. Windows recorder (recommended) adds automatic imports and sales.
3. TradeSkillMaster uses TSM snapshots instead of local recording.
4. Manual ZIP supplies a snapshot, daily and optional hourly prices.
Auto chooses one series at a time. Explicit recorder and ZIP choices
never switch exports, even if you have both data addons enabled.
With Auctioneer installed you can optionally show its current estimate
on Hourly history. Its age is unknown. It never supplies chart points.

IN 2.7.1
Select Dedicated Study beside Search or enter /bpt study to estimate
the value of a cast when all five professions are at 300. The model
assumes a 25% chance each for Air, Fire, Earth and Water. It assumes
2, 3 or 4 units are equally likely (1/3 each), independent of type.
These are assumptions, not confirmed drop rates. See /bpt settings.

Gross value per cast equals three times the mean of the four unit
prices. Missing prices leave gaps. Daily history can also use
Auctionator daily lows. The price map shows value per cast.
Estimated sales average all four markets. Volume bars average the four
listed quantities only when all are known. Missing counts stay blank.
Click an essence below Hourly history for its own chart.

IN 2.7.0
Manual snapshot without a desktop app
https://darnast.vercel.app/darnast-addons/better-price-tracker/manual/
Choose your market and optionally an item ID for seven days of hourly
history. Extract Darnast_BPTManual into _forever_\Interface\AddOns
beside the main addon with WoW closed. Enable it, start WoW, select
Manual ZIP, then open Daily history for completed days. Refresh by
replacing only Darnast_BPTManual. In Auto mode, Darnast_BPTData
from the recorder takes priority. The manual ZIP includes a snapshot
and daily history for available base items. Estimated sales and the
sales heatmap require the recorder. No personal API key is needed.
Data by Umbral Market  https://umbralmarket.com/forever

Auctionator users can select Auctionator lows on Daily history for
completed daily minimums. No daily price becomes an hourly observation.
For blank charts, use /bpt status to check your source and local scan.
Choose Addon only and leave the AH open through the scan.

Momentum shows a Slow Stochastic (14,3,3) for recent hourly prices.
Near 100 means prices are near their recent high. Near 0 means they
are near the low. This cannot predict a reversal. The first smoothed
line needs 16 consecutive prices and the signal needs 18. Missing
readings or a flat range can cause gaps. See API.md for Lua integration.

FIRST SEARCH
Extract Darnast_BetterPriceTracker into _forever_\Interface\AddOns.
You can use the addon on its own. Search for an item at the Auction
House. Hold Shift (the default) over it to see prices and units. Press H
for the full history. Check again in another hour to build a series.
Each hour without an observation stays blank. An empty chart on a new
installation is normal. Start with an item you look up regularly.

Using the Windows recorder? Choose your market and AddOns folder,
then leave it running while it downloads the available market history.
Once the first export is ready, restart WoW and enable Better Price
Tracker - Local Data. Use /reload for later updates. An empty chart
can mean an incomplete download or no listings for that item.

The addon listens to the game's completed searches and browse results.
A scan such as Auctionator's Full Scan can add many items when WoW
provides the auction list. Better Price Tracker sends no scan requests.
It stores local observations for up to 30 days, with a shared limit
of 200,000 item-hour records. Larger scans can shorten that window.
Local data stays separate by region, realm and auction house side.
Gear variants sharing an item ID can appear together.

A complete commodity book gives a per-unit average across the cheapest
15% of buyout units, rounded up to a whole number of units. Otherwise
the chart can use the minimum buyout. Check the source label. One price
method is used across the chart. Minimum-only hours keep their measured
volume even if no 15% price can be shown. A later complete commodity
lookup can replace an earlier minimum in the same hour. Listed units
are the available quantity, not the number of sellers or sales.

HOVER CHART KEY AND POSITION
Open /bpt settings. Under Hover chart key, choose Shift (default), Alt
or Ctrl. Hold the selected key over an item to show the compact chart.
Release it to hide the chart. The choice applies immediately and is saved.
H still toggles the full chart. Shift-click still selects an item in it.

Open /bpt settings and choose Dynamic, Left, Right, Top or Bottom
relative to the item tooltip. Dynamic is the default and follows the
available space. If the chart needs to move near an edge, it returns
to your chosen side when there is room.
You can set High Frequency Tracker separately in /hf.

OPTIONAL TRADESKILLMASTER (TSM)
Already using the TSM Desktop App? Enable TradeSkillMaster and
TradeSkillMaster_AppHelper. Sync your WoW Forever market, open
/bpt settings and select TradeSkillMaster. Read the warning,
choose Use TSM to confirm, then type /reload. Cancel or Escape keeps
your current source. The same warning appears for /bpt source tsm.
The option is off by default. You do not need the BPT recorder.
Choose another setup in Price sources to leave TSM. History is kept.

TSM needs its own data for your character's region, realm type and
faction. Check /bpt status after reloading. The Import market selector
applies to the Windows recorder and manual ZIP only. If TSM has no matching feed,
use Addon only or switch back to Auto with a matching recorder export.

While enabled, both charts show AuctionDB minimum buyouts and auction
counts for your character's faction market, even at a neutral AH.
Local collection pauses. Existing local and imported prices stay
separate. Sync and log in or /reload after the app updates. BPT keeps
the latest dated snapshot it sees per hour for up to 30 days, subject
to a shared 16 MiB storage budget. Missed hours stay blank. The TSM
app does not backfill the chart. Check /bpt status for the latest sync.

The chart tracks base items. A quote without a usable snapshot time
appears as a preview only. This can happen on first enable, if the
helper loads before BPT, or if its data format changes. The Price
heatmap and forecasts need enough dated snapshots. The bars count
auctions, which may include stacks. TSM supplies no hourly sales
series for the sales heatmap. Select Windows recorder for those.

RECORDER STATUS IN /BPT SETTINGS
Green pulses when WoW has a full price snapshot from this hour or
the previous two hours for the selected market. Amber can mean older
or partial data, a missing optional import or a pending market change.
Red means a missing selected import or an invalid export. Hover over the panel for details.

WoW cannot tell whether the Windows recorder is installed or running.
This light describes the latest full price hour. Sales can lag. In
Addon only or TSM mode the light still reports the imported data, but
your charts use only your selected source. Use Windows recorder for
recorder data. See /bpt status for details.

Find the optional Windows recorder at
https://darnast.vercel.app/darnast-addons/better-price-tracker/recorder/
The recorder can recover missed hourly data for the entire selected
market as long as those observations remain available. It downloads
market files in bulk. You do not need to configure individual items.

DAILY HISTORY
With Windows recorder selected, press H over an item and choose Daily
history. Hover to see the mean of the recorded hourly lowest asks in
each completed UTC day and the change from the previous day when known.
The chart shows up to 90 days as the local archive grows. A new install
can show fewer days. Missing days stay blank. Daily data never fills
hourly gaps or feeds heatmaps or forecasts. Existing 2.x exports and
manual snapshots use the daily market price from Umbral Market.

OPTIONAL IMPORTS
This addon does not include, fetch or run any Windows software. It works
without a companion. An optional, independently installed Windows
recorder can collect published snapshots while the game is closed. It
uses the public auctionhouse.tk.gg service, stores
history on your PC and writes a separate Darnast_BPTData folder. Use
only a source you trust. Neither Blizzard nor CurseForge supplies or
endorses this independent program. Restart WoW after the first export.
Enable both addons, then use /reload to read later snapshots.

Keep the recorder outside AddOns. Before upgrading, quit the old
recorder and back up its archive. Older Umbral Market observations
stay separate from the new lowest-ask history. The addon will not
read a 1.x Hourly.lua directly.

Use the source and import market buttons in /bpt settings.
  /bpt source auto       Use one complete series at a time. Prefer
                         imports, switching to newer local observations
                         when imported prices are missing or over two
                         hours old. Never splice the two charts.
  /bpt source local      Show only observations from the game.
  /bpt source recorder   Only the Windows recorder export.
  /bpt source manual     Only the manual ZIP.
  /bpt source companion  Show only matching imported data.
  /bpt source tsm        Confirm TSM. Sync the TSM app, then /reload.
  /bpt market auto       Detect the character's market when possible.
  /bpt market eu-113     Choose EU PvP Horde. Use /reload after changing.
  /bpt market us-123     Choose US RP-PvP Alliance.

IMPORT MARKET
In /bpt settings, leave Import market on Automatic to match your
character's region, realm rules and faction. If WoW cannot identify
them, choose the same market as the recorder. Left-click for the next
market or right-click for the previous one, then type /reload.
Automatic skips unsupported or uncertain rulesets, including Hardcore.

Both EU and US use the same house IDs for these faction markets.
  PvP           Alliance 110    Horde 113
  Normal        Alliance 111    Horde 114
  RP            Alliance 119    Horde 120
  RP-PvP        Alliance 123    Horde 124

Use eu- or us- before the number in /bpt market. Check /bpt status after
reloading. The addon ignores a mismatched export. Changing this setting
does not switch the recorder. To change what it downloads, right-click
its tray icon and choose Change market or AddOns folder.
Local observations work independently. Missing estimates stay unknown.

SHORTCUTS
Hover an item and press H to open its full chart. Press H again or Esc
to close. With no item under the pointer, H reopens your last selection.
H takes priority over its usual WoW binding. It leaves the underlying
binding intact. The chart shortcut is ignored while entering text.

Type /bpt settings or use Options > AddOns > Darnast addons >
Better Price Tracker. Under Toggle full chart, click the current key,
then press your preferred key or keyboard combination outside combat.
Escape cancels. Clear releases the key. Reset H restores the default.

While the chart is open, Shift-left-click an item to fill the search
field and switch immediately. The addon listens for normal item links
and the visible item tooltip. Other addons may also see that click.
For custom frames that do not expose the item, drag the item to the
window or use /bpt 13463. Name searches such as /bpt Dreamfoil depend
on cached item names. Recorder 3.x searches the full imported history.
/bpt toggles the chart. Hold your hover key for the compact graph.

PRICE AND ESTIMATED SALES HEATMAPS
Use H and select Price heatmap or Advanced > Estimated sales heatmap.
Each column begins at the displayed hour in realm time. A gold outline
marks the current hour, grey means too little history. Hover for details.
Both maps use all suitable history regardless of the chart range.

ADVANCED > ESTIMATED SALES HEATMAP
The Windows recorder supplies this view. Green means more estimated
sales, red means fewer. Colours compare median estimated sales with the
typical hour for the same item. Each weekday and hour needs at least
two observations from different weeks. A single observation is visible
on hover. A measured zero counts. Unobserved hours are skipped.
Rates are rounded to whole units for display. The map also shows the
mean, weeks observed, average listed units and hours of supply.
For individual items the amber bar marks the share with weaker
evidence. Violet means that the evidence breakdown is missing.
Hover over Strong evidence share to see how to interpret the figures.
Strong evidence share divides units with stronger evidence by all
estimated units sold. An incomplete
breakdown stays unknown. For turnover, only observations with stock
and sales are paired. Divide their total listed units by their total
estimated sales. Your own sale time depends on competing listings.

The source compares auction snapshots. A partially purchased stack
and cheaper commodity listings bought on the way provide stronger
evidence. Other sales are inferred. Cheap cancellations can resemble
purchases. Items posted and sold between snapshots may be invisible.
A 0% share means all sales were inferred with weaker evidence. 100%
means every counted unit had stronger evidence. Neither tells you
how much activity was missed. There is no 50% reliability threshold.
All sales of individually selectable gear rely on estimates.

PRICE HEATMAP
Green means lower asking prices, often useful for buying. Red means
higher asking prices, a possible time to list. A higher asking price
does not guarantee a sale. Colour and rank reflect price differences
from weekly medians. Stock is shown separately on hover. A time with
no weekday is an early estimate pooled across days.

The Price heatmap uses all suitable hours regardless of the selected chart
range. Every week is compared with its own median to limit distortion
from price trends. A usable week needs 24 prices. The current week can
use the last seven days for its baseline until it has 24 readings.
Supply requires 12 known quantities in the baseline. Price deviations
are capped at 35% and supply deviations at 100%. Empty markets are
excluded. A missing quantity leaves a valid price usable.

The first estimate for a slot borrows from the same hour across days
and needs four readings at that hour. Repeated weeks give the exact
weekday more influence. The lists show up to three low and three high
hours, which may be adjacent. Colour strength is relative to the item.
A flat market may have no clear highs or lows. Patterns can change after a patch.

The new recorder supplies up to 30 days of hourly history to these
views. Older EU exports may also include weekly summaries. The addon
does not mix the old market values with the new lowest asks.

A thin quote is flagged when less than 5% of listed stock is within
5% of the lowest ask and the next ask is over 10% higher. For the
price heatmap, Momentum and forecasts, the addon uses the median of
the quote and the two previous hourly quotes. If either hour is
missing it omits the flagged point from these calculations.
Raw prices, daily means, listed stock and sales estimates are unchanged.

READING THE CHART
The 1, 7 and 30 day views show 24, 168 and 720 hourly slots in realm
time. Zoom to 24 hours, then scroll over the plot or use the arrows.
Overview returns to the full range. Hover to inspect one hour.
Both charts show Current price, Average, Min and Max in that order.
Current price is the latest saved price. Check its date and age as it
can be older than the period shown. Average, Min and Max use observed
prices in the selected range, with equal weight per hour. A price gap
never counts as zero or a repeated previous price.

Forecast is available for 1 or 7 days when the latest price is recent
and enough history exists. It checks seasonal predictions against a
flat-price baseline on held-out data. A weak fit, sparse data or a
stale quote can suppress the forecast. The dashed blue values are
estimates. The 30-day view is history only.


The right axis measures listed units, or auctions in TSM mode.
A blank is a missing reading.
See Advanced > Estimated sales heatmap for sales and hours of supply.
A dash means unavailable. The sales view needs the Windows recorder.
Outside TSM mode, click an item name to copy its market link.

COMMUNITY CONTRIBUTORS
@0xVANISHED  https://github.com/0xVANISHED
Better Price Tracker's first community contributor reported the error
when enabling TradeSkillMaster and suggested the confirmation dialog
fix that shipped in version 2.4.1.

OPTIONAL DATA CREDITS
Windows recorder 3.x prices, stock and estimated sales
https://auctionhouse.tk.gg/data/
Manual and 2.x prices by Umbral Market  https://umbralmarket.com/forever
