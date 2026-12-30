# Item scoring in Forever QOL 0.1.294

## Shockadin DPS

Choose **Automatic** or **Shockadin** under FQ Upgrades. **Stat weights** includes the target, seal, a two-handed-only filter, editable hit targets and **Restore Defaults** for weights. The default is Dungeon DPS with Righteousness. Shopping filters and custom weights belong to this character's Shockadin profile. Changing profiles uses the same local equipment catalog.

Automatic checks for Holy Shock and an offensive Retribution package after the active tree settles. Vengeance or Champion of the Light qualifies, as does Sacred Arbiter or Two-Handed Weapon Specialization paired with Conviction, Sanctified Judgement or Seal of Command. This requires at least 21 Holy and 16 Retribution points with more Retribution than Protection. With only tab totals the fallback uses 21-30 Holy and at least 21 Retribution. Manual selection wins. Holy raid and dungeon context is reported separately and leaves the chosen healing preset intact. Farming Tank remains a manual profile.

### Editable PvE estimates

| Stat | Points |
| --- | --- |
| Spell damage / Holy damage / healing | 1 / 1 / 0 |
| Strength / AP / Intellect / Agility | 1.50 / 0.65 / 1.20 / 0.60 |
| Crit per % (generic / spell / melee) | 22 / 14 / 12 |
| Hit per % (generic / spell / melee) | 25 / 15 / 15 |
| Haste per % (generic / spell / melee) | 12 / 5 / 8 |
| MP5 / Stamina / Spirit / mana | 1.50 / 0.15 / 0.05 / 0.03 |
| Weapon DPS / direct proc DPS | 7 / 7 |
| Righteousness swings per second / Command mean swing damage | 12 / 0.04 |

Strength already includes its AP contribution. Default Intellect includes three Champion ranks and adjusts by 0.12 per rank above or below three. An explicit weight replaces that estimate. When shopping on Holy, the most recently detected Shockadin ranks supply the talent adjustments. Before that first detection, the base Intellect weight applies without assumed hit or two-handed bonuses.

The weapon DPS weight follows the addon's melee baseline. The seal terms are modest preference weights, not proc coefficients. Righteousness rewards swing frequency. Command rewards average damage. No seal bias disables both. Two-Handed Weapon Specialization scales the weapon DPS and seal terms by 2% per rank. This estimates the weapon contribution without multiplying the whole character's damage. Only explicit chance and direct damage can contribute on-hit DPS. Unsupported effects, conditional creature bonuses and hidden proc rates remain unpriced.

Level 60 hit targets assume 300 weapon skill. World uses 5% melee and 4% Holy, dungeon level 62 uses 6% Holy with melee unset, and raid level 63 uses 8% melee and 17% Holy. Blank restores the default. Enter a custom target before talent bonuses to account for different encounters. Comparisons subtract retained equipment, Precision and Holy-only Divine Precision. Generic hit earns its full weight while both channels need it, then at most the remaining channel's weight. Set bonuses, buffs and weapon skill adjustments are not inferred. Standalone item scores are before caps.

Quick and full character exports report the detected build separately from the scoring choice. The lowest magical school estimates common spell damage. Holy damage is the total for that school. Hit modifiers reflect client APIs. The active talent group may be unavailable even when a config ID is present.

## Holy Paladin beta

Choose a preset under FQ Upgrades > Recommendations or Stat weights. They share the Holy shopping filters and cast interval. Manual weights override individual defaults and are stored per character and preset. Reset affects only the selected preset. An explicit generic crit edit overrides the spell-crit fallback.

* Dungeon Healing keeps previous Holy edits. With five Illumination ranks the default Intellect / spell crit weights are 0.85 / 10 below 50, 1.6 / 11 at 50-59 and 1.9 / 15 at 60. Subtract 0.4 per missing rank. Other dungeon defaults are unchanged.
* Maximum Throughput estimates short casts without mana constraints. Intellect is 0.35, haste 6, crit 60% of the full-rank dungeon target. Mana, Spirit and MP5 are zero. Refund ranks do not change this preset.
* Sustained Healing emphasizes regen with MP5 4, mana 0.10, Spirit 0.25 and 0.4 extra spell crit weight per Illumination rank over Dungeon.

All three are trial heuristics. They do not predict HPS or automatically learn from pulls. Shift lists armor, block, health and Stamina differences separately. Any nonzero weights still count once.

## Reading your runs

Generate Character Export > Healing Performance Summary. Review each dungeon session separately. A low means a sampled percentage at or below 20. After-combat samples are delayed by about half a second, may include regeneration and never count as in-combat readings. Drinking windows close at the next pull. Missing data stays unavailable. Matched meter healing remains distinct from effective healing. Full File Export includes loadouts, weights and pull details. Compare similar pulls and check for changes in gear, role and buffs before attributing performance to a preset.

Open **Settings → Tooltips → Item Scoring**. Automatic follows your active talent configuration. To shop for a different role, pick a specialization, then hover the item again. Select a stat, enter a number and click **Save weight**. **Reset profile weights** restores the selected specialization. Overrides are stored by character and profile. An existing explicit Paladin profile is imported on first use.

## Detection

The scorer reads allocated ranks from the active Forever trait configuration. It maps talent spell IDs to class trees and falls back to the client talent name when necessary. Duplicate reference talents count once at their highest observed rank. It sums actual allocations without imposing a level-based point budget, so additional class talent points earned through Legacy are included. Unrelated Legacy perks have no class-tree weight. If no mapped ranks are available, it tries both legacy talent-tab return layouts. A positive tie favors a matching assigned role, then tree order. Without readable spending the tooltip labels the fallback. Feral uses the bear profile when the assigned role is tank. For an unassigned bear or a hybrid healer/DPS build, select the playstyle manually.

Talent events recompute the profile. Hovering items reuses parsed full links for up to two seconds, with a 64-entry limit; equipment, level and item-data changes invalidate the cache.

## Reading a comparison

For each compatible equipped slot, the tooltip shows both weighted totals and the change relative to that slot. A zero baseline uses points. Positive and negative complete estimates are green and red; equivalent scores are grey. Amber means one or more effects are unpriced. Percentages describe this scoring model, not expected healing or DPS gains.

Shared spell power is credited once for the overlapping portion, using the more valuable channel; explicit excess healing or damage is scored separately. The client or tooltip supplies the figures. Generic hit and crit use the higher relevant channel weight. Percent weights apply per percentage point, with raw ratings converted by the client when available. Feral values equipped weapon DPS; Survival values both melee and ranged weapons. For Holy Paladins, Spirit and Stamina have small weights, spell haste values cast speed, and Illumination adds 0.4 heuristic spell-crit weight per detected rank. Manually overriding spell crit takes precedence.

## Farming Tank reactive effects

The Paladin Farming Tank profile assigns 3 score points per point of expected life drain per qualifying incoming hit, and 1 per point of explicitly stated retaliation damage per hit. Both weights are editable in Stat weights. For a 3% chance to drain 240 over 4 seconds, the tooltip expectation is 7.2 per hit and the default credit is 21.6 points. This counts the drain once. Early kills, refreshes, resists and overhealing can reduce its value. Recognized English equip lines feed both tooltip and auction comparisons. Unrecognized effects remain partial.

## Limits

These are editable leveling/PvE estimates. Proc uptime, set thresholds, on-use effects, special weapon interactions, damage-school rotations, hit caps and encounter-specific resistances need player judgment. Upgrade scores use the item variant without its applied enchant, including shield spikes. Random suffixes and intrinsic effects keep their value. Red equipment requirements suppress an automatic verdict. Two-hand versus off-hand setups require comparing the full loadout manually. Conditional unique-equipped categories are partial. English Forever tooltip text supplements structured item stats; other locales use structured values with a partial warning. Unmapped talents and unsupported API fields may require manual selection. Talent interactions beyond the explicit adjustments below are not simulated.

Forever mechanics references: [Paladin class deep dive](https://worldofwarcraft.blizzard.com/en-us/news/24302099), [Hunter and Druid class deep dive](https://worldofwarcraft.blizzard.com/en-us/news/24301515/), [Forever itemization overview](https://worldofwarcraft.blizzard.com/en-us/news/24303313).

## Default stat weights

The table lists nonzero weights for a character without Illumination. All other weights are zero. Each number is score per point of the named stat, per DPS for weapons, or per percentage point for chances and haste.

| Specialization | Role | Nonzero weights |
|---|---|---|
| Balance Druid | Caster | Intellect 0.65, Mana 0.04, Mana per 5 sec 1.6, Spell Damage 1, Spirit 0.18, Stamina 0.15, critical strike % 9, haste % 6, hit % 10, spell critical strike % 9, spell haste % 6, spell hit % 10 |
| Feral Combat Druid | Melee | Agility 1.4, Attack Power 0.5, Damage per second 6, Stamina 0.2, Strength 1, attack haste % 5, crit % 7, critical strike % 7, dodge/parry reduction % 6, haste % 5, hit % 8, hit % 8 |
| Restoration Druid | Healer | Healing 1, Intellect 0.85, Mana 0.05, Mana per 5 sec 3, Spirit 0.65, Stamina 0.12, critical strike % 6, haste % 3, spell critical strike % 6, spell haste % 3 |
| Feral Bear Druid | Tank | Agility 1, Armor 0.07, Damage per second 2, Defense 1.5, Health 0.12, Stamina 1.2, Strength 0.45, crit % 2, critical strike % 2, dodge % 12, hit % 4, hit % 4 |
| Beast Mastery Hunter | Ranged | Agility 1.3, Attack Power 0.5, Intellect 0.3, Mana per 5 sec 0.8, Stamina 0.18, attack haste % 5, crit % 8, critical strike % 8, haste % 5, hit % 8, hit % 8, ranged attack power 0.45, ranged crit % 8, ranged hit % 8, ranged weapon DPS 7 |
| Marksmanship Hunter | Ranged | Agility 1.3, Attack Power 0.45, Intellect 0.3, Mana per 5 sec 0.8, Stamina 0.18, attack haste % 5, crit % 8, critical strike % 8, haste % 5, hit % 8, hit % 8, ranged attack power 0.45, ranged crit % 8, ranged hit % 8, ranged weapon DPS 8 |
| Survival Hunter | Ranged | Agility 1.5, Attack Power 0.45, Damage per second 2, Intellect 0.3, Mana per 5 sec 0.8, Stamina 0.18, attack haste % 5, crit % 8, critical strike % 8, haste % 5, hit % 8, hit % 8, ranged attack power 0.45, ranged crit % 8, ranged hit % 8, ranged weapon DPS 7 |
| Arcane Mage | Caster | Intellect 0.95, Mana 0.04, Mana per 5 sec 1.6, Spell Damage 1, Spirit 0.18, Stamina 0.15, critical strike % 8, haste % 6, hit % 10, spell critical strike % 8, spell haste % 6, spell hit % 10 |
| Fire Mage | Caster | Intellect 0.65, Mana 0.04, Mana per 5 sec 1.6, Spell Damage 1, Spirit 0.18, Stamina 0.15, critical strike % 10, haste % 6, hit % 10, spell critical strike % 10, spell haste % 6, spell hit % 10 |
| Frost Mage | Caster | Intellect 0.65, Mana 0.04, Mana per 5 sec 1.6, Spell Damage 1, Spirit 0.18, Stamina 0.15, critical strike % 7, haste % 6, hit % 10, spell critical strike % 7, spell haste % 6, spell hit % 10 |
| Holy Paladin | Healer | Healing 1, Intellect 0.85, Mana 0.05, Mana per 5 sec 3, Spirit 0.1, Stamina 0.12, critical strike % 8, haste % 3, spell critical strike % 8, spell haste % 3 |
| Protection Paladin | Tank | Agility 0.45, Armor 0.045, Damage per second 2, Defense 1.5, Health 0.12, Holy spell damage 0.6, Intellect 0.4, Mana per 5 sec 1.5, Spell Damage 0.6, Stamina 1.2, Strength 0.45, block % 8, block value 0.7, crit % 2, critical strike % 2, dodge % 12, hit % 4, hit % 4, parry % 12 |
| Retribution Paladin | Melee | Agility 0.6, Attack Power 0.5, Damage per second 7, Holy spell damage 0.35, Intellect 0.25, Mana per 5 sec 1, Spell Damage 0.35, Stamina 0.2, Strength 1, attack haste % 5, crit % 7, critical strike % 7, dodge/parry reduction % 6, haste % 5, hit % 8, hit % 8 |
| Discipline Priest | Healer | Healing 1, Intellect 1, Mana 0.05, Mana per 5 sec 3.5, Spirit 0.22, Stamina 0.12, critical strike % 6, haste % 3, spell critical strike % 6, spell haste % 3 |
| Holy Priest | Healer | Healing 1, Intellect 0.85, Mana 0.05, Mana per 5 sec 3, Spirit 0.6, Stamina 0.12, critical strike % 6, haste % 3, spell critical strike % 6, spell haste % 3 |
| Shadow Priest | Caster | Intellect 0.65, Mana 0.04, Mana per 5 sec 2, Spell Damage 1, Spirit 0.18, Stamina 0.15, critical strike % 8, haste % 6, hit % 10, spell critical strike % 8, spell haste % 6, spell hit % 10 |
| Assassination Rogue | Melee | Agility 1.2, Attack Power 0.5, Damage per second 7, Stamina 0.2, Strength 1, attack haste % 5, crit % 9, critical strike % 9, dodge/parry reduction % 6, haste % 5, hit % 8, hit % 8 |
| Combat Rogue | Melee | Agility 1.1, Attack Power 0.5, Damage per second 8, Stamina 0.2, Strength 1, attack haste % 5, crit % 7, critical strike % 7, dodge/parry reduction % 6, haste % 5, hit % 8, hit % 8 |
| Subtlety Rogue | Melee | Agility 1.35, Attack Power 0.5, Damage per second 7, Stamina 0.2, Strength 1, attack haste % 5, crit % 7, critical strike % 7, dodge/parry reduction % 6, haste % 5, hit % 8, hit % 8 |
| Elemental Shaman | Caster | Intellect 0.65, Mana 0.04, Mana per 5 sec 1.6, Spell Damage 1, Spirit 0.18, Stamina 0.15, critical strike % 10, haste % 6, hit % 10, spell critical strike % 10, spell haste % 6, spell hit % 10 |
| Enhancement Shaman | Melee | Agility 0.6, Attack Power 0.5, Damage per second 7, Intellect 0.4, Spell Damage 0.25, Stamina 0.2, Strength 1, attack haste % 5, crit % 7, critical strike % 7, dodge/parry reduction % 6, haste % 5, hit % 8, hit % 8 |
| Restoration Shaman | Healer | Healing 1, Intellect 0.85, Mana 0.05, Mana per 5 sec 3.5, Spirit 0.22, Stamina 0.12, critical strike % 6, haste % 3, spell critical strike % 6, spell haste % 3 |
| Affliction Warlock | Caster | Intellect 0.65, Mana 0.04, Mana per 5 sec 1.6, Spell Damage 1, Spirit 0.18, Stamina 0.15, critical strike % 8, haste % 6, hit % 12, spell critical strike % 8, spell haste % 6, spell hit % 12 |
| Demonology Warlock | Caster | Intellect 0.65, Mana 0.04, Mana per 5 sec 1.6, Spell Damage 1, Spirit 0.18, Stamina 0.4, critical strike % 8, haste % 6, hit % 10, spell critical strike % 8, spell haste % 6, spell hit % 10 |
| Destruction Warlock | Caster | Intellect 0.65, Mana 0.04, Mana per 5 sec 1.6, Spell Damage 1, Spirit 0.18, Stamina 0.15, critical strike % 10, haste % 6, hit % 10, spell critical strike % 10, spell haste % 6, spell hit % 10 |
| Arms Warrior | Melee | Agility 0.6, Attack Power 0.5, Damage per second 8, Stamina 0.2, Strength 1, attack haste % 5, crit % 7, critical strike % 7, dodge/parry reduction % 6, haste % 5, hit % 8, hit % 8 |
| Fury Warrior | Melee | Agility 0.6, Attack Power 0.6, Damage per second 7, Stamina 0.2, Strength 1, attack haste % 5, crit % 7, critical strike % 7, dodge/parry reduction % 6, haste % 5, hit % 8, hit % 8 |
| Protection Warrior | Tank | Agility 0.45, Armor 0.045, Damage per second 2.5, Defense 1.5, Health 0.12, Stamina 1.2, Strength 0.45, block % 8, block value 0.7, crit % 2, critical strike % 2, dodge % 12, hit % 4, hit % 4, parry % 12 |
