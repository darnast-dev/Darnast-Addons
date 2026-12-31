High Frequency Tracker 1.11.0   |   Darnast addons   |   WoW Forever

INSTALL
Exit WoW and copy Darnast_HFVP into World of Warcraft\_forever_\Interface\AddOns\
The folder name is unchanged. Replace the old Darnast_HFVP files and keep
your WTF folder. Your watchlist, binding, hours setting and recent history
carry over. This addon works on its own. It needs no hourly recorder.

QUICK START
Hover an herb, potion or flask. Shift+J toggles automatic checks. Open /hf
for a custom shortcut, the watchlist and the number of hours to keep on
screen. Leave the auction house open outside the Better Buy tabs.

WATCH HINT
Unwatched items with no readings in your market show a one-line hint
on the item tooltip. It uses your watch shortcut or /hf if unbound.
To hide it, open /hf and untick Show watch hint on tooltips. The hint
starts enabled. Hiding it leaves the chart and automatic checks alone.

HOVER CHART KEY
Open /hf and choose Shift (default), Alt or Ctrl under Hover chart key.
Hold your chosen key over an item to see its chart. Release it to hide
the chart. The setting applies immediately and is saved between sessions.
The watch shortcut stays independent.

For separate charts, try Alt here and leave Better Price Tracker on Shift
in /bpt settings. Choose the same key in both addons to see both together.

With more than one hour of history, tap Ctrl while holding Shift or Alt
to page back through the chart and table. If you chose Ctrl to show the
chart, hold Ctrl and tap Alt instead. The chart footer shows the paging
key. After the oldest hour, the next tap returns to the latest hour.

HOVER CHART POSITION
Open /hf and choose Dynamic, Left, Right, Top or Bottom relative to
the item tooltip. Dynamic is the default and follows the available space.
If your chosen side is too tight, the chart moves back when room returns.
You can set Better Price Tracker separately in /bpt settings.

Each page covers 12 five-minute slots in realm time. The graph runs left
to right. The table starts with the latest row. The time labels identify
the slot in which each check finished, rounded down to five minutes. A
14:00 result can arrive later in that slot. The selling outlook always
uses the most recent data, even when you page back.

* The yellow line shows the filtered price per unit for commodities.
  The left scale and table use the same gold, silver and copper icons.
  For example, 1.0490 gold appears as 1 gold, 4 silver and 90 copper.
* Bars use the right scale to show Supply, the total units listed at
  all prices. Green means more than the previous slot, red means fewer.
  Blue means unchanged or no previous comparison. A tick at the bottom
  marks zero supply. A gap means there was no observation.
* Each bar uses the same Supply count as its table row. Browse results
  can show supply even when the price or sales estimate is missing.

FILTERED PRICES
The price line, Price / unit, Price % and selling outlook use the same
reference for commodities such as herbs, potions and flasks. The header
shows how many units went into the latest average.

1. Order currently listed units by price. Find the third-cheapest unit.
   One stack of three counts as three units.
2. Keep prices within 5% of that unit, including the boundaries.
3. Average the cheapest 200 qualifying units, or as many as are available.
   Weight by quantity and round to the nearest copper. Require at least
   three qualifying units. Each reading uses a single market snapshot.

Example. One herb at 1 copper followed by 300 at 1 gold gives a filtered
price of 1 gold. If 50 appear at 76 silver and the rest cost 1 gold,
the filtered price moves to 76 silver. A cheap group of three or more
can still set the reference. The average is an estimate for comparison.
Always check the live price and available quantity before trading.

An asterisk marks a raw low in the table. This includes older history,
browse-only results, incomplete detail and markets too thin to filter.
These prices do not set the chart scale, connect the yellow line, enter
Price % or affect the selling outlook. Your existing supply, demand
history, shortcuts and watchlist stay in place. A browse result can
refresh supply without replacing a filtered price in the same interval.
A complete commodity search can update the filtered price again.
For individually selectable items such as gear, detailed results still
use the minimum. The left label identifies this as Min / unit.

Supply is the number of listed units, including those outside the filter.
Each change compares that row with the previous five-minute period.
A dash means a reading or comparison is unavailable. The displayed
period labels are rounded down to five minutes in realm time.

READ THE DEMAND COLUMNS
Sold / 5m estimates units sold between checks in adjacent slots.
Blue counts cover four to six minutes. Amber counts include the actual
elapsed time. For example, 71/3m means 71 estimated sales in three
minutes. 66/3:52 means 66 in three minutes and 52 seconds. 4/40s means
four in 40 seconds. No count is scaled up to a full five minutes.
Zero means no qualifying reduction was detected. A dash means there
was no usable comparison. Neither rules out sales. Rows saved before
1.8.0 have only rolling counts and cannot show an interval estimate.

Conf. is the percentage of this interval's estimate supported by a
quantity drop on the same single-owner auction ID at the same price.
0% means only price-level evidence. Even 100% cannot tell you how many
sales went unseen. There is no special threshold at 50%. Zero estimated
units have no confidence percentage.

Pace / h estimates units per hour from the most recent run of up to
12 adjacent intervals ending on that row. The header shows the window
behind the latest check on this page. Each pace uses the total estimated
units times 3,600 divided by actual elapsed seconds. Overlapping windows
share some intervals. Only add individual counts in the Sold column.

Stock (h) estimates how many hours all the listed units would last at
that pace without restocking. Divide supply by the unrounded hourly
pace. This cannot predict your own wait for a buyer. A rate requires
two intervals and at least eight minutes. Until then the header reads
Window. Zero pace has no stock time. Short visits can give noisy rates.

For example, 71, 129 and 112 make 312 estimated units in 13m27s.
Pace uses 312 in 13m27s means about 1,392 units per hour. With 6,056
listed, Stock (h) is 4.35. The last check alone accounts for 112 units.

WHY SALES MAY BE MISSING OR LOW
The first complete commodity search in each slot supplies the comparison
with the previous slot in the same market. Manual detail searches count
even for unwatched items. One search, two searches in one slot, a browse
result or a full market scan alone cannot establish sales. A missed slot
or UI reload starts a fresh comparison. Old rows remain readable. Gear
and other individual auctions only have price and supply.

The client shows listings. We infer activity from losses at cheap prices,
through the first old price still present, up to three times the old low.
Possible expiry excludes the price. When your listings share a price,
we only consider partial decreases on distinct other auctions. These
can count even if new stock appears. Your own auctions never count. New
cheaper units offset other losses. Cancellations and hidden expiries can
look like sales. Grouping and relisting can hide purchases. Even a busy
flask can have a low estimate. Never treat this as a market sales report.

SELLING OUTLOOK
Compare the changes in Supply and Price under the rating. The outlook
uses only these two trends. Estimated sales, confidence, pace and stock
hours are extra context in the table. Check your crafting costs and
auction fees separately. Cancellations and expiries can shrink supply
even on a slow day. A good outlook cannot guarantee a sale.

* Three consecutive readings give a 10-minute trend. Four give 15
  minutes. The last reading must be in the current or preceding slot.
  Each needs positive supply and a supported price of the same type.
  Gaps, raw lows or stale readings can lead to Insufficient data.
* Falling supply or rising price favours sellers. Good or Unfavourable
  needs a sustained supply move of 2% or a sustained price move of
  1.5%. A single jump is insufficient.
* Excellent or Poor requires four readings with both trends sustained
  and in agreement. Supply must move at least 5% and price at least 1%.
* Neutral covers unclear or conflicting signals. If supply moves at
  least 2% and price moves at least 0.75% in the same direction, the
  two signals conflict.
* A sustained move requires two steps in its direction. The latest
  step counts twice when checking for reversals. Steps under 0.3% for
  supply and 0.1% for price do not count toward this check.

WATCHLIST AND CHECKS
Open /hf to see up to 200 watched items with icons, 20 per page. Use
the arrows to change pages. All pages participate. Use x to remove one,
or add a cached name, link or numeric ID. /hf watch 13465 still works.

In /hf, click the shortcut beside Toggle watch, then press a new key
with any modifiers. You can also use the mouse wheel, middle or side
buttons over the shortcut. Escape cancels. Clear releases the binding.
Reset Shift+J restores the default. An override takes priority over the
usual action, so choose an unused shortcut. Previously disabled bindings
stay disabled. Plain J is free unless you explicitly choose it.
The separate Better Price Tracker chart still uses its own shortcut.

Automatic checks require the auction house to be open and the option
enabled. The tracker aims for one check per item per five-minute slot.
It checks one item at a time and gives unfinished items the next turn.
200 is a watchlist limit. Actual coverage depends on the AH. Checks
wait while either Better Buy tab is visible, while buying, or when the
AH is busy. Results already received can still supply observations.
A full slot spent away from the AH or on buying tabs can leave a gap.
The addon keeps up to five hours plus the previous comparison period.
Watched checks can request up to five extra pages to finish commodity
results. A partial book cannot provide a sales estimate. Repeated search
updates in the same slot never add extra sales. Later prices and supply
can still change, including the supply used in Stock (h).
