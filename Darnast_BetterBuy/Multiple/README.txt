Better Buy Multiple v2.2.3  |  Darnast addons  |  WoW Forever

Purchase history and log timestamps use realm time.

Price trend
The last watchlist column compares prices about ten seconds apart. Pink
is rising, red is falling and white is unchanged to one decimal place.
A dash means there is no fresh comparison yet. Scanning must be active.

With multiple items, the trend estimates the change in the median of the last
three to five scan lows. A single brief dip has less effect. A persistent
small listing can still move the estimate. Total supply does not tell us
how many units are listed at the lowest price.
With one enabled item, use the average of up to 100 cheapest units,
skipping price tiers with fewer than three units, just like Better Buy.
The optional Bulk Sniping check is separate from the trend.
The trend adds no searches, changes no limits and never buys anything.

Installation
The Multiple tab ships inside Darnast_BetterBuy. Use the main README.txt
for the one-login upgrade from the old standalone package. Keep the
Multiple directory inside Better Buy. This tab retains its own watchlist,
settings, purchase history, test log and pending-order checks.

First run
1. Open Better Buy Multiple beside Better Buy at the auction house, or
   type /bbm there. Settings > Test mode lets you practise without orders.
2. Click + Add, type a commodity name or Shift-click an item, then press
   Enter. Select a result on the right. Set your quantity per order and
   maximum average price per unit, then click Save and enable.
3. Repeat for up to ten commodities. Click a row to edit or remove it.
   Untick a row to pause it and keep its limits. The watchlist is saved
   across logins. Editing pauses scanning until you save or cancel.
4. Auto Refresh starts enabled. Alt + Wheel Up refreshes. When a deal is green,
   Alt + Wheel Down or Buy requests one purchase of the displayed item.
   Test mode logs what would have been requested. Disable it to buy.

Each new gesture can spend gold again. Quantity is a maximum per order.
By default, one qualifying unit is enough even at a limit of 600.
There is no session limit. Wheel inputs during an amber check, quote or confirmation
are discarded. Nothing places an order on a timer. A fresh server quote
must pass the quantity, money and total price checks. The average setting
can accept higher individual prices if total cost stays at or below the
cap times the requested quantity. Untick Maximum average price for the
original strict checks. Changed totals for multi-unit orders are then
rejected. A combined quote cannot verify every individual price level.

Bulk Sniping
Click an item row, tick Bulk Sniping, then Save and enable. A blue B
marks that item. The checkbox on the row itself still controls monitoring.
The option defaults off for every item and is separate from /bb.

Every single is skipped. Auto Refresh keeps checking until at least two
eligible units fit within the cap for that item. In manual mode press
Refresh to look again. With a 47s60c cap and max quantity 200
  1 at 1s                      Skip, regardless of other listings.
  1 at 47s60c                  Skip, even at the exact cap.
  1 at 43s plus 1 at 47s60c    Show BULK x2.
  1 at 43s plus 5 at 47s61c    Skip. Only one unit qualifies.
  500 at 43s                   Show BULK x200.

Set max quantity to at least 2. An amber 1 ! means the limit is too low.
Untick Bulk Sniping for an item if you want to buy singles. Skipped
inputs expire immediately. When a deal appears, press Alt + Wheel Down
or Buy to request the displayed quantity. The server quote must still
pass your price policy.

The 2+ sound is Ready check or, if already used, Map ping. Your sound,
visual and repeat settings still apply.

How the watchlist works
Single checks one commodity directly. Grouped requests the enabled list
together, with a target interval of 0.65 seconds. Low is the last observed
minimum, which can change before purchase. Summary quantities are never
used for purchases. New leads take priority over recently missed or
skipped prices. Normally the largest percentage discount from your cap
goes first. Ties follow watchlist order. After two groups end before
checking another eligible item, Auto Refresh gives it priority among
fresh leads. A check, a missing price, an ineligible price or rebuilding
the list resets its count. Hover a row to see what is waiting.
If the first offer is gone the next candidate is checked. Auto Refresh
holds the first verified deal until you buy, refresh or change your setup.
Only one order can be active.

With two or more items, each watchlist scan uses one grouped request.
After checking other candidates, Auto Refresh can spend one scheduled
slot rechecking a newly skipped low. A continuing single cannot repeat
this directly. The next scan returns to the group. Repeated checks of
unchanged singles or unbuyable prices use scheduled slots to avoid long
pauses when several items stay in range. More units at the same price
can still qualify. A manual refresh can bring forward a pending check
when the auction house and budget allow it. Group and detail calls both
use the search budget. Busy shows even short waits and Shared means
the other buyer tab has an operation in progress.
Missing or delayed replies never switch to a sequential sweep. Auto Refresh retries
with a short backoff. If group requests are unavailable, the status and
Logs show the failure. A single enabled commodity still uses direct searches.
On a partial Auto Refresh reply containing only watched items, the addon can
use the next available search to verify an advertised deal immediately.
It chooses from the prices received so far. The next group scan requests
the whole list again. Manual scans still wait for the remaining pages.

Low pulses faint blue on a fresh result, even if the price is unchanged.
Amber marks possible deals awaiting a quantity check. The right panel
names the item currently being checked. Green means you can press Buy.
After an order ends, its Low clears until a fresh result arrives.
An older price dims after three
target intervals (at least two seconds). Hover the row for its age and
refresh intervals. Missing prices show a dash. A verified opportunity
lights up the item, eligible price rows and the right panel. Dim green
during Checking price or Purchasing means your input has been received.

Grouped scanning and price checks share
a local allowance. Auto Refresh waits at 94 searches in 60 seconds, and manual
refresh and verification wait at 99. This only counts this tab's calls.
Other addons and server delays can affect timing. Brief waits are normal.
Blue indicates a busy auction house and red indicates a dropped request.

With Auto Refresh on, a Failed after confirm result clears the old offer.
The next scan starts on a later frame as soon as the AH is ready and
the local budget permits. With one enabled item, a silent first scan
can be replaced once at 0.65 seconds by default. The ordinary 1.5-second
timeout still applies. Grouped scans keep their existing verification
and timeout rules. Every new purchase needs another gesture.

Wait for the outcome before switching tabs. Closing the tab cancels a
pending quote. A purchase already submitted cannot be recalled. If you
leave before the result or confirmation times out, check purchases and
mail before pressing Refresh to resume. Unknown sales are not recorded.
History shows up to 100 confirmed purchases per character and market.
Hover an icon for the name, timestamp and costs. A new receipt flashes
pink for one second. A missing icon falls back to the item name.

Diagnostics
Hover over the blue Bulk line in Logs for the last 12 live item checks.
Watches counts waits for larger offers, To 2+ counts upgrades and Skips
counts shortcuts ignored during idle waits. Skipped low is in copper.
Next shows outcome to first query / first query to first usable reply
in ms. A group reply can arrive before an actual quantity is verified.
Click Logs to record timings while visible. It shows the group interval,
group and detail response times, candidates with no qualifying detail,
manual inputs, server quote and confirm times, and wins and losses by item.
The log is in memory and keeps the latest 100 attempts. W and L counts
are per item since Clear. The movable panel stops recording when closed.
Leave it open to resume when you return to this tab after a mailbox trip
or tab switch. Recording pauses while away. Each tab remembers its own
panel. Closing it yourself stops recording until you open it again.
The main price shows the server average if quoted, otherwise the plan.
Over shows the excess for the entire order in copper. The summary
separates over-cap quotes from other misses and unknown outcomes.
Use /bbm config for bindings, alerts, price mode, Auto Refresh interval and Test
mode. Use /bbm log for the last 120 saved test events.

Groups shows successful replies / requests since UI load, even if Logs
was opened later. Prices counts returned lows for the last group. The
footer shows the actual seconds between the last two results per enabled
item in watchlist order, including pauses. Hover for the average since
the last watchlist rebuild. The next line shows session scan failures,
recoveries, replies containing unrelated rows, empty replies and the
last error. Attempt and timeout counts above cover recording time only.
Input starts when Buy becomes available. To ready measures time from
the first price hint to a verified offer. AH events can be shared.
