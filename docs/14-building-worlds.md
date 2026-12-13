# 14. Building a world for a game

Design, 2026-12-10. **Mostly not built** (built so far: 4a Azgaar import, 6a-6c). The owner answered L60–L64 the same day (section 11); the sections above follow them.

Owner, 2026-12-10: "How to build the Auto life system and have it modular for other worlds. how to import towns and world
and lore and population and arcs ... how to import the map with markers and distance and heightmap and weather and temps
and biomes." And: "The main Auto-life is for games and the Auto-Life-Mod is for my TTRPG games ... i want this auto life
system made modular for video games."

So this is the **video-game** path. The tabletop brother (Alexandria, the Super-Addon) is designed in
`Games/Auto-Life-Mod/docs/world-building.md`; ideas may be shared, code is not.

## 1. The idea in one paragraph

Auto-Life only ever reads **numbers**: a world folder (`world.json`, `regions/*.json`, and a `secret/` DM overlay that
is never shipped). A game builds that folder once, from whatever it has (a map with markers, a heightmap, climate
tables, a lore export, population counts), with **one builder script** driven by a **recipe**: a small file that says
where each input is and how to read it. Run it again when the lore or the map changes. The shipped game runs on the
numbers alone: no AI, no internet, the same world every time. Every input is optional; whatever is missing is made up
by rules (as the random continent is today) and the builder says so in its report.

```
inputs (map, heights, climate, biomes, people, lore)  --recipe-->  tools/build_world.py  -->  world folder  -->  game
                                                                          |
                                                                          +--> report.md (what came in, what was guessed, what changed)
```

## 2. What a game gets (unchanged)

The output is the world folder Auto-Life already loads: `LifeWorld.load_world_dir("res://.../world", dm)`. Nothing about
loading changes, so every existing game keeps working. Japan's `alife/` and the continent's `worlds/continent/` are
already this shape; they would simply be made by the builder instead of their own scripts.

## 3. The recipe

One JSON file per world, next to its inputs (`Japan/world.recipe.json`). Example (paths and numbers made up):

```json
{
  "id": "japan",
  "seed": 1866,
  "out": "alife",
  "frame": { "units": "m", "x": "east", "z": "south", "origin_latlon": [36.0, 137.0], "scale": 70 },
  "map": {
    "places": "map/places.json",
    "roads": "map/places.json#roads",
    "routes": "map/routes.json",
    "land": "map/land.png",
    "heights": { "from": "map/heights.r16", "metres_per_px": 8 },
    "regions": "map/regions.json"
  },
  "climate": "reference/geo/climate.json",
  "biomes": "reference/geo/biomes.json",
  "features": "reference/geo/features.json",
  "population": "reference/places/population.json",
  "lore": { "adapter": "legendkeeper", "file": "~/Downloads/BloodEarth.lk", "kinds": "lore_kinds.json" },
  "tables": ["tables/goods.json", "tables/classes.json", "tables/factions.json"],
  "modules": ["gossip", "personality", "lineage", "climate", "hidden"],
  "travel": { "speeds": { "road": 4.0, "sea": 6.0, "pass": 2.5 } }
}
```

- **Every key is optional.** No `map`: places and roads are generated (the continent). No `climate`: seasons stay the
  plain ones from the calendar. No `lore`: names are random and there is no past.
- **`modules`** turns Auto-Life features on for this world (each writes its data section with sensible numbers, which
  the tables can override). A module left out stays off, exactly as today.
- **`tables`** are hand-made JSON the game owns (goods, classes, factions, laws...). They win over anything imported
  or generated, so a designer can always fix a number by hand.

## 4. Inputs and what they become

| Input | Read from | Becomes in the world |
|---|---|---|
| **Markers** (towns, villages, forts, ruins, lairs, dungeons) | a places JSON, map pins from a lore export, or a CSV | `places` with `kind`, `region`, position in the frame |
| **Scale** | the recipe's `frame` (one number), or two markers and the days between them | travel days on every road |
| **Roads** | drawn roads in the input, or routes; else proposed: each place to its nearest neighbours without crossings | `links` with `by` (road, path, pass, river, sea...) and days = length / speed |
| **Heightmap** | a 16-bit image or raw file, the same one the game's terrain is built from | per place: height. Per road: how much it climbs and its highest point (sampled along the route): steep roads are slower, high roads can be snowed in |
| **Land / water** | a mask image | which links are by sea, coast towns, lakes |
| **Climate** | per place or per region, 12 months of temperature, rain, snow | the `climate` module (section 6): when passes close, slower winter roads, harvest months, weather news |
| **Biomes / forests** | per place or per map cell | what a place can produce (timber, game, fish, rice...), which monster kinds and lair kinds fit there, ground for the game |
| **Features** (mountains, volcanoes, lakes, marshes, famous forests) | a list with positions | wild places and sites, lair spots, landmarks for rumours |
| **Population** | a table per town (real counts, or a size class) | town `size`, which sets market size, garrison, how many named people, recruits |
| **Lore** (towns, sides, people, families, history, dungeons, calendar) | an adapter per source; first LegendKeeper (`.lk` export, `tools/lk_reader.py`) | settlements and their owners, factions, named people and families (lineage), the past and grudges, dungeons, calendar. Hidden pages and Secret blocks go ONLY to `secret/` |
| **Lore kinds** | a small map of tags/folders to kinds (`lore_kinds.json`: "town" → settlement, "npc" → person, "clan" → house...) | how the adapter sorts pages; each world's tags differ, so this is data, never code |
| **Arcs** (history, plans, fated events) | timeline events and story pages | `past`, house renown, grudges, `fate` entries, `plan` steps (all PROPOSED until the owner makes them canon) |
| **Reference docs** (Wikipedia, period books, facts sheets) | build time only | not read by the sim. People (or an AI helper, section 8) use them to fill table fields: "this town was a post station" → a rest-stop tag |

### 4a. Azgaar import (built 2026-12-12: `tools/import_azgaar.py`)

The first map-maker adapter (research report item 17). It reads an Azgaar Fantasy Map Generator "full JSON" export
(File > Export > JSON, full) and writes a world folder like `worlds/continent` (`world.json` + `regions/*.json`), which
`LifeWorld.load_world_dir` loads.

```
python3 tools/import_azgaar.py --in map.json --out worlds/mymap [--speed 30] [--sea-speed 90] [--scale 1000] [--min-pop 0] [--seed 1]
```

- `--speed`: km a day on roads (default 30, walking pace; trails 3/4 of it). The demos use a game pace of about 190.
- `--sea-speed`: km a day by sea (default 3 x speed).
- `--scale`: people per unit of burg population. Azgaar keeps it in thousands: the default is the map's own
  `populationRate` x `urbanization` (1000 x 1 in a default map).
- `--min-pop`: burgs with fewer people are left out (never a capital). `--seed`: the world's seed (default the map's).

| Azgaar | Becomes |
|---|---|
| burgs | places: `city` (10,000+), `town` (2,000+), `village`; `capital`, `port`, `population`, `culture`, `religion`, `biome` (from the cell); region = province, else state, else `wilds`. Each also gets a market and a settlement (size = people / 3000; citadel and walls make the fort) |
| states | `kingdom` factions with `culture`, `form`, a lord at the capital. Diplomacy: Enemy -> `wars`, Rival -> `rivals`, Ally/Friendly -> `likes`, Suspicion -> `hates`. Burgs of no state -> `free_towns` |
| cultures, nameBases | `culture` on places, settlements and factions; `names.cultures` from each culture's name base (the `b` samples, `min`, `max`); `default_culture` = the most populous |
| routes | links between the burgs and marked places a route passes: days = length x distanceScale (km, mi, nmi, league...) / speed. roads `road`, trails `trail`, sea routes `sea`. No routes (older maps): nearest towns joined by road |
| markers | volcanoes, sacred places, springs... `wild`; ruins, necropolises, battlefields `ruin`; dungeons, portals, rifts `dungeon` (with a `dungeons` entry); caves `cave`; brigands, pirates (outlaws) and monsters (beasts) `lair`; mines `site` making iron. Inns, bridges, fairs and the like are `marks` on the nearest town. Unknown types: `wild`. Names from the map's notes |

Everything the map lacks (goods, workshops, guards, ranges) is made by rules; ranges are the continent's, scaled by how
far apart this map's towns are. A place cut off from the rest is joined to the nearest town. All of it is listed in
`world.json` `_import.guessed`. **Checked only on a hand-written fixture** (`tests/data/azgaar_small.json`, with
`tests/test_import_azgaar.py` and `tests/test_azgaar.gd`, which loads the output and runs 30 days); it should be checked
again on a real FMG export (the owner can export one), since the real file may differ in details from memory.

## 5. One frame for the sim and the game

The sim's positions and the game's 3D world must agree, or a caravan walks through a mountain the player sees.
- The recipe's `frame` says the units and axes (Japan: metres, x east, z south, origin at 36°N 137°E, 1:70).
- Markers in pixels or latitude/longitude are turned into the frame once, by the builder. The places file the builder
  writes is the same one the game's terrain and town tools read (Japan already does this with `map/places.json`).
- Roads use the game's routed paths when they exist (`map/routes.json`), so travel days match what a player walks.
- The sim never needs the picture, the heights or the trees at run time: only the graph and its numbers. The heavy
  files stay in the game.

## 6. Engine features the recipe needs (generic, off without data)

These are Auto-Life modules like the others. Each is off unless the world's data has its section; a world without them
runs bit for bit the same (checked with `tests/fingerprint.gd`).

### 6a. Hidden places (built 2026-12-10: `life_hidden.gd`, data `hidden`; docs/02)

Owner, 2026-12-10, about the Ainu kotans: "some settlements of them are hidden and not really known unless by a local
... hide some of it till players go looking ... they still can find enough info on them to know where to look."
- A place can be `hidden`: it is in the world and lives (trade, people, rumours inside it), but it is not on public maps,
  the game's map screen, or `rumours_at` for outsiders.
- `known_by` (L60): towns close by know **that** they are near ("there are hunters' villages north of here"), and a few
  named people know **the way**: a merchant who has traded there, a hunter, a local guide. People who know the way are
  marked on them, so the sim's own merchants can trade there and their knowledge spreads slowly.
- **Hints:** what outsiders can learn without finding it: "there are hunters' villages north of here", at region level.
  A hint is a rumour like any other, so it travels by word of mouth.
- **Finding it (L60):** a player asks someone who knows the way (LifeTalk: `talk.knows_hidden()`, `talk.show_way(place)`),
  **hires a guide** who takes them there (a guide is a person who knows the way and sells it, like a mountain porter;
  the game walks the party with them), follows a hint and searches the right area (`world.hidden.search(player, area)`),
  or just happens on it. Found is per
  player (or party), saved, and can be told to others.
- Lore stays layered: the place's public face is in the world, its secrets in `secret/`.

### 6b. Climate and weather (built 2026-12-10: `life_weather.gd`, data `weather`; docs/02)

- Data `climate`: per place or region, 12 months of mean temperature, rain and snow (Japan: `reference/geo/climate.json`).
- **Two weather models, picked per world in data (L61: "can be options"):**
  - `simple`: the month's averages plus seeded random days and random bad years (a hard winter, a wet summer).
  - `air`: a small weather sim: warm and cold air masses and fronts drift across the regions, meet, and make storms,
    snow and thaws, so weather is hard to predict, as real weather is. It runs on the region graph, a handful of
    numbers per region per day, so it stays cheap; the climate tables keep it near the real averages over a year.
- Each day the module works out the conditions per region and turns them into effects the rest of Auto-Life already
  understands:
  - **Roads (L61: "you can get snowed in and weather can be terrible to travel in"):** deep snow closes high roads and
    passes (`set_link_open`) for as long as it lies, and groups on them can be **snowed in** where they are (they wait,
    eat their stores, may lose people). Bad weather slows every road it covers and makes travel dangerous (storms at
    sea, floods on river roads). Mountain passes close first. News "the pass is snowed in" travels
    by word of mouth.
  - **Harvests and seasons:** the economy's season multipliers per good come from the climate (a cold north harvests
    later and less) instead of one table for the whole world.
  - **Weather happenings:** storms, floods, heavy snow as happenings with the existing machinery.
- Owner's data decides the numbers; the module only reads them.

### 6c. Terrain on roads, biomes on places (built 2026-12-10: LifeMap terrain, biomes; docs/02)

- Links get `climb` and `top` (from the heightmap along the route) and `terrain` (the biome they cross). Days are
  multiplied by data factors (`terrain: { mountain: 1.6, marsh: 1.4 }`), so a route over the mountains is slower than
  the same distance on the plain, and armies feel it.
- Places get `biome`. Data maps biomes to what they can make (`produce`) and which lair and monster kinds fit
  (`lairs.by_biome`), so a world's regional monsters (Japan: its folklore per region) come from data, not code.

## 7. The builder

**A full builder UI (L62):** a Godot editor plugin (`addons/auto_life_world_builder/`) with the recipe as a form, a map
view (places, roads, regions, hidden places, snow lines), buttons to import, build and rebuild, and the report and
differences shown in the editor. Under the UI the work is done by the same steps, which also run without the editor for
servers and tests (headless, from the command line):
1. Reads every input through an adapter (`json`, `csv`, `png`/`r16`, `legendkeeper`; more can be added as small files).
2. Builds places, roads, regions, then the economy, sides, people, families and the past, then each module's section.
3. Fills every gap by rules from the seed (as `make_continent.py` does), so the same recipe always gives the same world.
4. Writes the world folder, `secret/` for hidden lore, and `report.md`: what came from where, what was guessed, and
   checks (every place reachable, no secret word in a public file using `secret/leak_words.json`, every town fed).
5. **Rebuild:** keeps the last build and lists the differences ("new town Vale", "Bram is dead in the lore"), so a
   change in the lore or map is easy to review before a game ships it.

**Changes after the world has started (L64).** The lore may change from the base world as the simulation runs, and a
plan does not have to be in motion to be accepted. When the lore source changes, or the DM writes a plan that would
change the story, the builder shows the change as a proposal. **Only when the DM approves it** does it apply, and then it
applies to the running world too, not only to the next fresh build: the world adapts (a town changes hands, a person
appears or dies, a plan is added to the fate and plan lists), as a patch on the saved world that is recorded and can be
undone. Unapproved changes wait.

`make_continent.py` becomes the "no inputs" recipe; Japan's `make_world.py` becomes Japan's recipe plus its tables
(towns, goods, owners, dungeons), moved step by step, with the Japan fingerprint checked at each step.

## 8. AI at build time (L63: by hand is possible, but an LLM to build and set up a world is needed in practice)

The builder's LLM step is a normal part of building: the owner expects to use it. Rules stay the same: it runs **only
while building**, in the builder UI, never in the shipped game. The builder can still run without it (by hand), so a
world can be rebuilt offline. Where the input is words (a culture page, a facts sheet), a person fills the table, or
an AI helper reads the page and writes **proposals**: a value plus the line that justifies it ("loyalty +0.2: 'they
never break an oath'"). Proposals go to a review file; only the ones the owner accepts go into the tables. Nothing an
AI wrote ships without that step, and the game never calls an AI. (The tag-library idea from the Mod's design, words
that stand for bundles of numbers, fits here too: `tags/*.json`.)

## 9. Build order

1. **Hidden places** (6a): small, Japan needs it for the kotans.
2. **Climate and weather** (6b), with Japan's `climate.json` as its first data.
3. **Terrain and biomes** (6c).
4. **The recipe and builder** (7): first the continent as a recipe (no inputs), then Japan moved over in steps.
5. **Adapters**: LegendKeeper first (from `lk_reader.py`), then CSV tables; others when a world needs them. Azgaar
   maps: built (4a).
6. The LLM proposal step (8), inside the builder UI.
7. The builder UI (7) as a Godot editor plugin, then live changes with DM approval (L64).

Each step: tests, the continent batch, and the Japan fingerprint unchanged unless the step is meant to change Japan.

## 10. Questions (asked 2026-12-10; answers in section 11)

- **L60.** Hidden places: who knows one: the people of towns within a day or two, only its own people, or a list per
  place? And can a found place be shared (a player tells another, or it spreads as a rumour), or does each player find
  it themselves?
- **L61.** Snow: should snowed-in passes **close** for the winter months, or only be **slow and dangerous** (some still
  cross)? And should weather be the plain monthly averages, or have random bad years (a hard winter, a flood year)?
- **L62.** The builder: a Python script you run (like now), or a **Godot editor plugin** with buttons and a preview
  inside Godot (more work, nicer for making new worlds)?
- **L63.** The AI helper at build time: wanted (it proposes numbers from lore and reference pages, you accept each), or
  tables filled only by hand?
- **L64.** Rebuilding: when the lore changes, should a rebuild just replace the world (simple), or show the differences
  for you to accept one by one first?


## 11. Owner's answers (2026-12-10)

- **L60:** "close towns can know ainu are nearby and maybe a merchant has been there, can find sherpas and get taken
  there or just happen to find em." → nearby towns know that it is near; some named people (a merchant who has been
  there) know the way; guides can be hired to take players there; or players stumble on it (6a).
- **L61:** "you can get snowed in and weather can be terrible to travel in ... not even i can predict the weather
  sometimes. the system runs like a weather hot and cold air sim to get a real feel of the weather. or get a simple
  logic for it. can be options." → snowed-in groups and closed passes, dangerous weather; two weather models, `simple`
  and `air`, per world (6b).
- **L62:** "yes a full builder ui for the world thing" → a Godot editor plugin (7).
- **L63:** "can be done by hand but i think an llm to build and setup A life would be necessary" → the LLM step is a
  normal part of the builder UI, build time only (8).
- **L64:** "lore can change from the basic dnd world to the sim. but when it changes and dm approves the change or plan.
  The plans doesnt have to be active or in motion. But if a plan would change the story then the world has to adapt to
  it. as long as the DM approves the changes" → changes and plans become proposals; once the DM approves, they apply to
  the running world as recorded, undoable patches (7).
