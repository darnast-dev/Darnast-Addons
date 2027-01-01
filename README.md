# Darnast’s Addons

[Darnast](https://darnast.vercel.app/) builds auction house, crafting and gold tracking tools for **WoW Forever**. Choose an add-on below to install it from CurseForge or explore the Lua source here.

| Download on CurseForge | What it does | Source |
| --- | --- | --- |
| [Better Price Tracker](https://www.curseforge.com/wow/addons/better-price-tracker) | Compare hourly and daily prices, spot cheaper hours and explore estimated sales. | [3.0.0](Darnast_BetterPriceTracker/) |
| [High Frequency Tracker](https://www.curseforge.com/wow/addons/high-frequency-tracker) | Follow five-minute price and supply changes. | [1.11.0](Darnast_HFVP/) |
| [AH Bottom Tabs Wrapper](https://www.curseforge.com/wow/addons/ah-bottom-tabs-wrapper) | Wrap extra Auction House tabs under Buy so they stay clear of nearby windows. | [1.1.0](Darnast_AHBottomTabsWrapper/) |
| [Better Buy](https://www.curseforge.com/wow/addons/better-buy-auction-house-watchlist) | Switch between Single and Multiple under one tab. | [2.3.0](Darnast_BetterBuy/) |
| [Better Disenchanting Sniper](https://www.curseforge.com/wow/addons/better-disenchanting-sniper) | Estimate the value of disenchanting auction gear. | [1.7.0](Darnast_BetterDisenchantingSniper/) |
| [Better Professions](https://www.curseforge.com/wow/addons/better-professions) | Check recipe costs and potential profit. | [1.3.1](Darnast_BetterProfessions/) |
| [Simple ROI](https://www.curseforge.com/wow/addons/simple-roi-for-auctionator) | Show return on crafting cost in Auctionator. | [1.0.1](Darnast_SimpleROI/) |
| [My Last Sold on AH](https://www.curseforge.com/wow/addons/my-last-sold-on-ah) | Hold Shift, Alt or Ctrl to see your last sale per unit with coin icons. Choose the key in `/mlsah`. | [1.0.2](Darnast_MyLastSoldOnAH/) |
| [Gold Session Tracker](https://www.curseforge.com/wow/addons/gold-session-tracker) | Track the change in your gold during a session. | [1.0.1](Darnast_GoldSessionTracker/) |

Try the [Better Price Tracker Web App](https://darnast.vercel.app/web-apps/better-price-tracker/) to explore prices and share charts without opening WoW.

**Better Price Tracker** offers a [manual market history ZIP](https://darnast.vercel.app/darnast-addons/better-price-tracker/manual/) and a [Lua API for other addons](Darnast_BetterPriceTracker/API.md). It can use a separate [Windows recorder](https://github.com/darnast-dev/Better-Price-Tracker-Recorder) to collect [Auction House](https://auctionhouse.tk.gg/data/) history for every available item in the selected market while the game is closed. Pair recorder 3.x with addon 3.x or later. The recorder is optional and has its own MIT licence. [Setup and download verification](https://darnast.vercel.app/darnast-addons/better-price-tracker/recorder/).

**Simple ROI** requires [Auctionator](https://www.curseforge.com/wow/addons/auctionator). Install it separately.

## Community contributors

Thanks to [@0xVANISHED](https://github.com/0xVANISHED), **Better Price Tracker’s first community contributor**, for reporting the bug that prevented players from enabling TradeSkillMaster and suggesting the fix for the confirmation dialog. It shipped in [Better Price Tracker 2.4.1](https://www.curseforge.com/wow/addons/better-price-tracker/files/10599826).

## Contribute

[Open an issue](https://github.com/darnast-dev/Darnast-Addons/issues) with the add-on name, version, steps to reproduce and what happened. Remove account names, character names, local paths and private chat from screenshots and logs. Please keep each pull request focused on one change and describe how you tested it.

Each folder contains an add-on. Start with its `README.txt` and read its `.toc` file for load order and dependencies. For local testing, back up your settings, close WoW, copy the chosen folder into `Interface/AddOns` and restart the game. Avoid running a second copy or updating that folder through CurseForge during testing.

The initial source snapshot preserves the Lua and manifests from the versions above. The manifests refer to icons supplied with the CurseForge downloads. Source-only installs may show a default icon. You can test against a copy of the matching CurseForge folder to keep the original icon locally.

## Licence

Copyright © 2026 Darnast. The add-on source and documentation in this repository are free software under the [GNU General Public License, version 3 only](LICENSE) (`GPL-3.0-only`), without warranty. Contributions are accepted under the same licence.

This repository excludes the Darnast artwork and logos. The licence does not cover external add-ons, game assets, third-party services or their data. See the [disenchanting estimates and references](Darnast_BetterDisenchantingSniper/MODELS.md) and [price data credits](Darnast_BetterPriceTracker/README.txt).
