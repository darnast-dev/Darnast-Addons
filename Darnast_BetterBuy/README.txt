Better Buy 2.3.0   |   Darnast addons   |   WoW Forever

ONE BETTER BUY TAB
Open Better Buy at the Auction House. At the top left, choose Single
for one commodity or Multiple for a watchlist of up to ten. The tab
reopens in the last mode you used. Type /bb to open Single directly
or /bbm to open Multiple. Wait for a purchase to finish before switching.

Each mode keeps its own limits, bindings, Auto Refresh, Test mode and
receipts. Only the visible mode scans. Auto Refresh pauses on a deal.
Buying still takes your input. Open Settings in the current mode or
use /bb config for Single and /bbm config for Multiple.
See Multiple/README.txt for the watchlist.

BULK SNIPING (OPTIONAL)
Select any commodity and tick Bulk Sniping next to the price limit.
It is off by default and saved for this item in this mode. No favourite
is needed. For scarce items you want even one of, leave it off.

Bulk Sniping skips every single unit, regardless of price. Auto Refresh
keeps scanning until at least two eligible units fit within your price
cap. Each price level counts, so one at 43s and one at 47s qualify
together with a cap of 47s60c. A unit above the cap cannot make up the
second unit. You can still refresh manually if Auto Refresh is off.

Buy, the wheel and keybindings all skip singles. A skipped input expires
immediately. Set your max quantity to 2 or more. If it is 1, the addon
keeps your limit and prevents a bulk order. Untick Bulk Sniping to buy
singles again. This also applies to items enabled before this update.

At 2+ within your limits, look for the green BULK quantity. The alert
uses Ready check, or Map ping if Ready check is your normal sound.
Alert preferences still apply. Press Alt + Wheel Down again to request
the displayed quantity, limited by your max per buy. Continued scrolling
can buy again after new results. The server quote still has to pass
your chosen price policy.

INSTALL OR UPGRADE
Exit WoW. Back up your WTF folder. Extract the ZIP into
World of Warcraft\_forever_\Interface\AddOns\ and replace Better Buy.
Keep the Multiple subfolder inside Darnast_BetterBuy.

If you already use the separate Darnast_BetterBuyMultiple addon
1. Keep both addons installed and enabled for one login per WoW account.
2. Wait for the message that Better Buy linked the Multiple settings.
   The old copy owns the Multiple tab for this login. Exit WoW normally
   to save. Keep the original folder until this step is complete.
3. Move only Darnast_BetterBuyMultiple out of AddOns with WoW closed.
   Leave WTF intact. Next login, check /bbm, limits and history before
   spending gold. Each mode remembers its own Auto Refresh preference.

Already removed the old folder? Restore it for the import before editing
the new watchlist. A populated bundled watchlist takes priority after
migration. If a conflict is reported, back up both and disable the old
copy. An empty watchlist on a fresh install is normal.

Price trend
Beside the listed count, compare the current unit price with the previous
sample about ten seconds earlier. The weighted average uses up to 100
cheap units, skipping price levels with only one or two units. Pink means
up, red means down and white means unchanged after rounding. A dash means
there is no recent comparison. A long pause or item switch starts over.
This is a guide to asking prices. It never changes limits or fires searches.
Bulk Sniping uses the quantity within your cap, independent of the trend.

Purchase history includes the item icon, quantity, average unit price
and total. Hover for the name and full prices.

QUICK START
Open the auction house and choose Better Buy. Search for a commodity and
select it. Shift-clicking an item link can also fill the search box.
Set the quantity per purchase and the maximum price per unit. Each Buy
gesture can spend gold again using those same limits. To practise first,
enable Test mode in Settings > AddOns > Darnast addons > Better Buy.

Click the star beside the item name to save or remove a favourite. Scroll
the list below Purchases to see more. Orange marks your selected favourite.
Click a saved row to restore that item and both limits. Auto Refresh defaults to
on for new installations and upgrades from 1.1.7. Untick it to stay in
manual mode. Better Buy remembers your choice across tabs and logins.
Only the selected item is monitored. Leaving Better Buy pauses scanning.
Returning requests fresh offers and resumes Auto Refresh if enabled. Without an
item selected the box still shows your preference.

Alt + Wheel Up refreshes manually. Alt + Wheel Down requests one purchase.
Green marks eligible levels. The bright stripe marks the levels included
in the order. Auto Refresh pauses when a deal is ready. You can still refresh by
hand. A buy goes straight to the server quote, with no preliminary search.
MAXIMUM AVERAGE PRICE (new default, including upgrades)
Your saved cap is now the maximum average per unit for each Buy.
The initial quantity still uses only visible eligible rows. When competing
buyers change the price, Better Buy accepts the new quote if the exact
total is at or below quantity times your cap and you have enough gold.
Individual units can cost more. For example, 27 at a cap of 93s01c
allow a total of 25g11s27c. A quote of 23g51s94c qualifies.
The average shown in the log is for display. Rounding cannot increase
your budget. Each new gesture authorizes another order at the same caps.

For the old behaviour, untick Maximum average price in /bb config.
Strict mode checks the original price tiers and rejects changed totals
on multi-unit orders. The aggregate quote cannot prove every final tier.
A single item may be cheaper. This setting applies across your items.
Confirmed history records actual spend. No automatic purchase retries.
Each confirmed purchase flashes pink for one second in Purchases.

DIRECT PURCHASE REQUESTS
The binding works independently of the visual Buy button. Each input
checks for an eligible order once. Early wheel ticks are discarded.
One manual input requests a quote even if the general AH search signal
is busy. WoW may delay or reject it. Auto Refresh never buys. Additional Buy
inputs during a quote or purchase cannot create a second order. A new
gesture can buy again once fresh offers arrive. Keep both limits set.

To compare with v1.1.6, open /bb config and tick "Wait for AH readiness
before Buy". In that mode a busy input requires another manual gesture.
Test mode disables purchasing in both modes.

RECORDING A RUN
Click Logs beside Settings before starting. Leave the right panel open
while recording your screen. Recording starts immediately without changing
Auto Refresh or Test mode. Keep both panels visible. Drag the log to reposition it.
Clear starts fresh between orders. Scroll to review earlier attempts.
Leave Logs open to resume in this mode after switching tabs or checking
mail. Recording pauses while away. Closing Logs yourself stops recording
until you open it again. An order in progress can still finish. Rows stay
in memory until cleared or reloaded. Each buyer remembers its own panel.

The panel displays six attempts and holds the latest 100 in memory.
Counts cover the entire run since Clear. Success uses resolved attempts,
excluding unconfirmed orders and inputs that never launched a request.
Each row shows realm time, attempt number, quantity, item and outcome.
The main price is the server average when available, otherwise the plan.
Check Bought to confirm a purchase. Over cap counts price protection
separately from other misses. Unknown means check your wallet and mail.

Each column measures one step in milliseconds on your client.
  AH input     General AH readiness on the first eligible Buy gesture
  Search       Item query to matching results
  Input        Deal detection to first eligible Buy gesture
  Send         First gesture to quote request, including fallback waits
  Quote        Quote request to price update
  Confirm      Price update to confirmation call
  Result       Confirmation call to final outcome
  Total        Deal to outcome, or first input to outcome if opened late
  Extra inputs Additional Buy inputs received while an order is pending
  Next         Outcome to first new query / that query to a usable reply
               Includes delays for retries. A dash means no measurement.

Hover over the blue Bulk line for the last 12 live item checks. Watches
counts separate waits, To 2+ counts observed changes to a larger offer,
and Skips counts discarded shortcuts while waiting. Skipped low shows
the last skipped price in copper. A larger offer may disappear
before purchase. Check Bought and your receipts for actual purchases.

Inputs counts Buy gestures received while recording outside Test mode.
Skipped counts gestures discarded while idle or locked. The last skip
reason appears in brackets. Bind marks the shortcut, Wheel marks wheel
input over scrollable panels, and Click marks the visible Buy button.
Gap in each attempt is the time since the previous received Buy input.
Prep is the time from the result event to order preparation. The Input
column includes Prep. Timings describe what the addon received and cannot
measure physical mouse movement. Planned, Quote and Unit in the bottom
line are the original total, quoted total and quoted unit price in copper.
The price line shows mode, planned and quoted averages in copper and cap.
Over shows the excess for the whole order in copper, even if the rounded
unit price looks safe. Otherwise the change is a percentage of the plan.
A failed confirmation is separate from a cap stop. Retries are searches.
A disabled Buy while refreshing means the old offer cannot be reused.

The header shows the latest gap between queries, reply time, shared UI
error number and time, FPS and home/world latency. AH queue, sent, ready
and drop signals show the first matching event after the request, timed
from the request. Other addons can generate these signals too. They do
not identify the winner or prove which request failed. Dashes indicate
missing measurements. The live panel redraws at most five times a second.

Silent timeouts had no usable matching event. Partial timeouts had a
matching event with incomplete data. Re-reads shows successful local
recoveries out of incomplete first reads. Retries counts replacement
searches. Recovered counts usable results after a timeout. A late result
and a retry for the same item can be indistinguishable.

DEAL ALERTS
When an offer meets your limits, a coin sound plays once on the Master
channel. DEAL AVAILABLE appears above Buy and the centre panel border
pulses green. Both manual and Auto Refresh searches trigger alerts. A repeated
result for the same active deal does not restart the alert.

Open /bb config to choose Coins, Ready check or Map ping, switch between
Master and SFX, or use Test sound. Sound and visuals can be switched off
independently. Repeat every 3s is optional and off by default.

The alert clears when a purchase starts, the item changes, the tab closes,
or updated results or limits no longer qualify. Manual offers expire for
alert purposes after 30 seconds. Auto Refresh pauses on a deal, so a competing
purchase may go unseen until you buy or refresh. Alerts place no orders
and send no extra searches.

AUTO REFRESH AND AUCTION HOUSE STATUS
Auto Refresh targets 0.65 seconds between search starts. In /bb config, enter 0.60
to 5 seconds and press Enter or Apply. Server response times, game frame
rate and throttling can make the actual interval longer.

Hover over the status next to Auto Refresh. Ready reflects the last AH
check. Busy is steady blue even during a short throttle without a deal.
Waiting means a search is pending. Searches still require AH readiness.
Yellow indicates caution, local pacing, combat or
unavailable readiness data. AH busy flashes blue. Dropped flashes red.

AH busy     WoW has been unable to take a new request for at least 1.5s.
Dropped     WoW reported a dropped AH request within the last 1.5s.

These signals cover the whole auction house UI, including other addons.
Neither warning proves you hit a search limit.
Neither changes buying or refresh timing.

The 60-second count covers Better Buy item searches since loading the UI,
including manual searches and retries. Other addons can also use capacity.
Better Buy budgets 100 searches per minute. Auto Refresh waits at 94.
At 99 even manual item searches wait for a slot. These
local safeguards apply to searches only. WoW still controls AH readiness.

AFTER A PURCHASE OR FAILURE
Old prices stay dimmed until an updated result arrives. If a result event
arrives before the data is readable, Better Buy checks the local data once
more on the next frame, without another search. A pending refresh can run
on the first ready frame after a rejection. A stalled search
can be replaced manually after 0.65 seconds.

With Auto Refresh on, a Failed after confirm result clears the old offer.
The next search waits for the first ready frame after the failure frame.
If this search gets no matching event, it can be replaced once after
0.65 seconds at the default setting. Other early replacements start at
0.90 seconds. Both thresholds respect a longer Auto Refresh interval,
AH readiness and the 94-search budget. The regular 1.5-second timeout
still applies. Only the search can repeat. Buying requires fresh input.

After two misses, manual mode waits for input. Auto Refresh uses at least
one second between searches. A good result restores normal pacing.
Ordinary busy periods no longer add a three-second slowdown.
If a quote times out before confirmation, Auto Refresh requests fresh listings.
A generic error alone cannot confirm failure. An unresolved purchase
can still take up to 9 seconds. If marked unconfirmed, check your purchases
and mail, then press Refresh to resume. This pause survives tab changes
and reloads. The Auto Refresh checkbox still shows your saved preference.
Test mode logs are available via /bb log.
