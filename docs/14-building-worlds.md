# 14. Building a world for a game

Design, 2026-12-10. **Not built.** Questions for the owner: L60–L64 at the end (and in `plans.md`).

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

### 6a. Hidden places

Owner, 2026-12-10, about the Ainu kotans: "some settlements of them are hidden and not really known unless by a local
... hide some of it till players go looking ... they still can find enough info on them to know where to look."
- A place can be `hidden`: it is in the world and lives (trade, people, rumours inside it), but it is not on public maps,
  the game's map screen, or `rumours_at` for outsiders.
- `known_by`: who knows it: `locals` (people of places within N days), a people or faction, named people, or nobody.
- **Hints:** what outsiders can learn without finding it: "there are hunters' villages north of here", at region level.
  A hint is a rumour like any other, so it travels by word of mouth.
- **Finding it:** a player asks someone who knows (LifeTalk: `talk.knows_hidden()`, `talk.show_way(place)`), follows a
  hint and searches the right area (the game calls `world.hidden.search(player, area)`), or stumbles on it. Found is per
  player (or party), saved, and can be told to others.
- Lore stays layered: the place's public face is in the world, its secrets in `secret/`.

### 6b. Climate and weather

- Data `climate`: per place or region, 12 months of mean temperature, rain and snow (Japan: `reference/geo/climate.json`).
- Each day the module works out the conditions per region (from the month, with a little seeded weather on top) and
  turns them into effects the rest of Auto-Life already understands:
  - **Roads:** a link whose highest point is above the snow line, or whose region has deep snow, closes for the snow
    months (`set_link_open`) or slows by a factor; mountain passes close first. News "the pass is snowed in" travels
    by word of mouth.
  - **Harvests and seasons:** the economy's season multipliers per good come from the climate (a cold north harvests
    later and less) instead of one table for the whole world.
  - **Weather happenings:** storms, floods, heavy snow as happenings with the existing machinery.
- Owner's data decides the numbers; the module only reads them.

### 6c. Terrain on roads, biomes on places

- Links get `climb` and `top` (from the heightmap along the route) and `terrain` (the biome they cross). Days are
  multiplied by data factors (`terrain: { mountain: 1.6, marsh: 1.4 }`), so a route over the mountains is slower than
  the same distance on the plain, and armies feel it.
- Places get `biome`. Data maps biomes to what they can make (`produce`) and which lair and monster kinds fit
  (`lairs.by_biome`), so a world's regional monsters (Japan: its folklore per region) come from data, not code.

## 7. The builder

`tools/build_world.py <recipe>` (Python, like the existing generators):
1. Reads every input through an adapter (`json`, `csv`, `png`/`r16`, `legendkeeper`; more can be added as small files).
2. Builds places, roads, regions, then the economy, sides, people, families and the past, then each module's section.
3. Fills every gap by rules from the seed (as `make_continent.py` does), so the same recipe always gives the same world.
4. Writes the world folder, `secret/` for hidden lore, and `report.md`: what came from where, what was guessed, and
   checks (every place reachable, no secret word in a public file using `secret/leak_words.json`, every town fed).
5. **Rebuild:** keeps the last build and lists the differences ("new town Vale", "Bram is dead in the lore"), so a
   change in the lore or map is easy to review before a game ships it.

`make_continent.py` becomes the "no inputs" recipe; Japan's `make_world.py` becomes Japan's recipe plus its tables
(towns, goods, owners, dungeons), moved step by step, with the Japan fingerprint checked at each step.

## 8. AI only at build time (optional)

The builder never needs an AI. Where the input is words (a culture page, a facts sheet), a person fills the table, or
an AI helper reads the page and writes **proposals**: a value plus the line that justifies it ("loyalty +0.2: 'they
never break an oath'"). Proposals go to a review file; only the ones the owner accepts go into the tables. Nothing an
AI wrote ships without that step, and the game never calls an AI. (The tag-library idea from the Mod's design, words
that stand for bundles of numbers, fits here too: `tags/*.json`.)

## 9. Build order

1. **Hidden places** (6a): small, Japan needs it for the kotans.
2. **Climate and weather** (6b), with Japan's `climate.json` as its first data.
3. **Terrain and biomes** (6c).
4. **The recipe and builder** (7): first the continent as a recipe (no inputs), then Japan moved over in steps.
5. **Adapters**: LegendKeeper first (from `lk_reader.py`), then CSV tables; others when a world needs them.
6. The optional AI proposal step (8).

Each step: tests, the continent batch, and the Japan fingerprint unchanged unless the step is meant to change Japan.

## 10. Questions for the owner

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
