# Uncharted Forever

Guides you through every part of the world map your character has not discovered yet, one zone after another. For WoW: Forever.

Start an expedition, and Uncharted Forever plans the shortest tour on foot through the undiscovered areas of your zone. Shortest Path Forever then draws the route and points the way. When the tour is done, the expedition continues in the next zone, chosen by travel time on the same continent first, until you stop it or no zone it may go to is left.

![A numbered tour of eight stops through the undiscovered areas of Silverpine Forest on the world map](docs/screenshots/tour.jpg)

![A character on the road to the first stop, with the route on the minimap and the expedition's progress in the tracker](docs/screenshots/guidance.jpg)

- **Only a discovery counts.** If you reach a spot and nothing is discovered, you are led to another spot in the same area. When every spot fails, the area is set aside and a chat line names it.
- **Areas you discover on the way** are dropped from the tour.
- **It stays out of your way.** An expedition starts only when you ask, waits during combat and in instances, and pauses when another journey takes over.
- **It survives a reload**, and each character has its own expedition, areas set aside and settings.

## Requirement

[Shortest Path Forever](https://www.curseforge.com/wow/addons/shortest-path-forever), turned on, with *Enable journeys* on in its settings. If it is missing or too old, a chat line says so when you log in.

## Install

1. Install Shortest Path Forever.
2. Install Uncharted Forever from [CurseForge](https://www.curseforge.com/wow/addons/uncharted-forever), or download the zip from the [latest release](https://github.com/Otisz/uncharted-forever/releases/latest) and unpack it into `_forever_/Interface/AddOns/` in your World of Warcraft folder. You should end up with `AddOns/UnchartedForever/UnchartedForever.toc`.
3. Restart the game if it was running.

## Use

| To | Do this |
|---|---|
| Start or stop an expedition | Type `/uncharted`, or click Uncharted Forever in the addon menu by the minimap |
| Pause, resume, skip the current area, chart the zone you are in instead, bring back an area, open the settings or stop | Right-click the zone's name in the tracker's Expedition section |
| Bring back an area without an expedition | Right-click Uncharted Forever in the addon menu |

An area is set aside when you skip it, when there is no way there, when none of its spots discovered it, or when it is a capital of the enemy faction. The expedition does not lead you there until you bring it back. The list covers one zone: the expedition's, or without an expedition the one you are in.

## Settings

In the game's settings, under AddOns. They apply when the next zone is chosen. The zone you stand in when you start comes first while it has areas to discover, whatever its level or faction.

| Setting | Default | What it does |
|---|---|---|
| Allow zones above my level | Off | The expedition may also go to zones above your level or with no known level |
| Allow enemy territory | Off | The expedition may also go to the enemy faction's zones; its capitals stay set aside |
| Finish this continent first | On | The expedition only goes to another continent when no zone it may go to is left on this one. Turn it off to always go to the quickest zone to reach |

Whether a trip may use your Hearthstone or a teleport is up to Shortest Path Forever: see *Use Hearthstone*, *Use class teleports* and *Use engineering teleports* in its settings. They apply to all your journeys, not only expeditions.

## Wrong locations

If a chat line says no spot in an area discovered it, please [report the area and its zone](https://github.com/Otisz/uncharted-forever/issues). Fixes go in `Data/Corrections.lua`, which regenerating the area data never touches.

One area in Azshara and one on Zephras Isle have no usable spot. The expedition does not lead you to them, but the tracker still counts them.

## Translations

The addon follows your game's language: German, French, Spanish (Spain and Latin America), Brazilian Portuguese, Russian, Korean, and Simplified and Traditional Chinese, besides English. The translations are machine made, so if a line reads wrong, please [send a correction](https://github.com/Otisz/uncharted-forever/issues/new?template=translation.yml).

## Development

`tools/gate` runs formatting, lint and every test. It needs LuaJIT, StyLua, Luacheck, Python 3, and checkouts of ForeverCore (`forever-core`) and Shortest Path Forever (`shortest-path-forever`) beside this one. After a map change or a corrected spot, generate the area data again with `WOW="/path/to/World of Warcraft" python3 tools/gen_areas.py`. `GLOSSARY.md` has the terms and `docs/adr` the decisions.

To release, set the version in `UnchartedForever.toc`, add it to `CHANGELOG.md`, run `tools/gate`, then push a tag such as `v1.0.1`.

## How it was made

I designed this addon and developed it with the help of AI, which also drew the logo. Simulator tests cover its behaviour, and I charted several zones with it in the game before the first release. If something is wrong, please [open an issue](https://github.com/Otisz/uncharted-forever/issues).

## Credits

- [Shortest Path Forever](https://github.com/cjber/shortest-path-forever) and ForeverCore by Cillian Berragan (GPL-3.0-or-later) guide the journeys, draw the tracker section, and provide the walking maps and zone levels used to generate the area data.
- [wago.tools](https://wago.tools) provides the client tables and terrain the areas come from.

World of Warcraft and its data belong to Blizzard Entertainment.

## Licence

GPL-3.0-or-later. See [LICENSE](LICENSE).
