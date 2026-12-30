# ForeverQOL

Quality-of-life tools for WoW Forever: travel and crafting timers, bags, party buff helpers, cooldowns, tooltips, map overlays, group search, and merchant tools.

This build is a **beta pending live validation**. Target: Forever 1.60.1 (local client inspected: 1.60.1.70959), interface 16001. Compatibility with Retail, Classic Era and other Classic branches is not claimed. You do not install a separate Lua runtime to use the addon.

## Installation

Extract the ZIP so `Interface/AddOns/ForeverQOL/ForeverQOL.toc` exists directly. Avoid an extra nested ForeverQOL folder. Back up your existing addon and SavedVariables before upgrading. Install while the game is closed, then start the game. No external addon is required; the small embedded bag component is included with its licence.

Open settings with `/fqol` or the minimap button. The settings hub has thirteen pages. Cooldown bar selection has its own panel. Existing settings and unknown saved keys are retained. Invalid layout records and malformed travel records are repaired individually. Some settings cannot change during combat.

## Behaviour and compatibility

- Merchant automation can sell grey items. Turn it off before visiting vendors if you want to keep greys. It waits while Polestar, Mastercraft or OneForAll sells greys, because those keep items you still need. The reagent purchase button uses the displayed Crafts count and spends gold only when clicked; inspect quantities and cost first. It follows the profession count until you edit Crafts in the vendor helper; switching recipes resets that choice.
- Buff helpers prepare secure actions outside combat. One hardware action casts one spell; combat can delay updates to the prepared queue.
- Native mouseover casting affects harmful spells as well as healing. Macros with explicit targeting can override it.
- Renew is an expected-duration countdown, not a guaranteed aura measurement; combat dispels can leave it visible until expiry.
- Flight times are estimates and learned samples. Boat dock markers include Powderfuse Port and Steamwheedle Port. The Azeroth chart is schematic, and live boat countdowns come from the optional Polestar addon. See [TravelTimers.md](TravelTimers.md) for route coverage.
- Other bag movers/mergers, click-casting tools, cooldown text addons, unit-frame replacements and LFG replacements may overlap. Test these combinations individually. The embedded bag code derives from AKForeverBags; running both can duplicate bag manipulation.
- The addon no longer turns off Blizzard's `scriptErrors` setting. An existing value of 0 is left unchanged. `/console scriptErrors 1` enables native Lua error windows if you want them.
- `/fqol perf` reports available performance information without enabling profiling. Memory usage alone does not establish CPU cost.

The previously reported map-taint problem remains unresolved. This release does not claim that syntax or mock tests establish secure execution, native rendering or map safety. Report the client build, other enabled addons, exact steps, error stack and taint log when reproducing it.

## Notices

See CHANGELOG.md, LICENSE.txt and THIRD_PARTY_NOTICES.md. Forever QOL's original work is All Rights Reserved. The bundled bag component retains its MIT licence.

## Thanks and credits

- **Purrdee** for [AKForeverBags](https://github.com/ajkatz/AKForeverBags). Forever QOL adapts its MIT-licensed reagent bag code.
- **0xFitz and the Polestar Guides contributors** for travel features that Forever QOL can work alongside. [Polestar Guides](https://www.curseforge.com/wow/addons/polestar)
- **Exehn** for the loot lists in the separately installed Dungeon Journal, which the dungeon upgrades window reads. [Dungeon Journal](https://www.curseforge.com/wow/addons/dungeonjournal)
- **plusmouse and the Auctionator contributors** for the optional price integration used in reagent tooltips. [Auctionator](https://www.curseforge.com/wow/addons/auctionator)
- **Leatrix** for the map quality-of-life ideas that inspired Forever QOL's zone crossing arrows. [Leatrix Maps](https://www.curseforge.com/wow/addons/leatrix-maps)

### Personal favourites

- **MinimapButtonButton** is one of my personal favourites. It may not be the flashiest addon, but it’s one I’d hate to play without. Thanks for keeping my minimap tidy.
- **Titan Panel** has been on my screen for as long as I can remember. WoW wouldn’t feel like home without you. Thanks to everyone who’s kept it going over the years.



## Bug reports

Use the Report a bug button on any settings page or the Lua-error viewer, or `/fqol bug`. Describe the problem in the editable report, click Select report and press Ctrl+C. Error text is optional: tick Include error text and rebuild before writing your description. Rebuild replaces edits. Reports exclude error locals, names as diagnostic fields, chat and full saved settings; error messages or stacks can still contain private data, so review before sharing. Nothing uploads automatically. Edits last only until reload/logout. The GitHub link opens the bug report form at [Alucarddp/ForeverQOL](https://github.com/Alucarddp/ForeverQOL/issues).

See [Item scoring](ItemScoring.md) for specialization detection, default stat weights and equipment comparison limits.
