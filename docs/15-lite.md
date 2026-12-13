# Auto-Life Lite

Owner, 2026-12-12: "some games do not need the fully overdone system like a full japan open world does ... some
smaller games should use like a Auto-Life-Lite and it similar but just slimmed down and built for smaller games but
can still use this auto system". About Party Idle: "a very lite version of Auto-Life, don't overdo it".

Lite is a **profile** of the one Auto-Life engine, not a fork. It is the same `addons/auto_life_world` code with:

- small defaults for a small game (`LifeWorld.lite(config)`);
- a few generic, data-driven parts that small games asked for: a reaction table, mood, opinions that refresh instead of
  stacking, bonds, capped memories, a leave rule and a talk-line picker;
- public calls so that a game never has to touch `world.s`.

A full world is unchanged. Every new part is off unless its data key is there, and the fingerprints and the
save/load check are the same as before.

## What runs in a Lite world

Every module is already off without its data section. With no map (one place, or an ordered list of places with no
links), this is what runs:

- **The clock and calendar** (`history`): the date, years and the yearly hook. Lite turns off old age by default
  (`lifespan.old_age` 1000000), so people in a small game do not die of age unless the game gives a `lifespan`.
- **Named people** (`agents`): traits, memory, timed opinions.
- **Reactions, mood and bonds** (`reactions`, new), with data `reactions`.
- **Anything the game adds itself**, each with its own data section: `factions` + `diplomacy` (war and peace by the
  lords' ambition, no armies), `ambition`, `fate`, `lineage`, `personality`, `gossip`...

What does not run: markets, sites, lairs, contracts, dungeons, weather, armies marching (Lite sets `march_every` and
`allegiance_every` to 1000000), and the storyteller (it needs its data).

Measured costs (this machine, Godot 4.7.2 headless):

| Case | Time |
|---|---|
| 12 people, 1800 one-second steps (30 minutes of play), a reaction or two, a bond check and `who_leaves()` every step | about 0.25 s |
| the same 12 people catching up 1800 s in one call | about 15 ms |
| 295 people, 13 factions with diplomacy, ambition and fate: one year (2880 hours), hour by hour | about 0.25 s |
| the same world, 3 more years in one call | about 0.6 s |
| 300 people with no factions: one year | about 40 ms |

An empty module costs next to nothing, so Lite does not skip modules: skipping them would change `advance` for every
world and would save little.

## The clock

**One engine hour is one tick. The game says how many of its seconds a tick is.**

- `hour_seconds` (data `lite.hour_seconds`, default 1.0). `world.advance_seconds(dt)` turns game seconds into whole
  hours and keeps the part left over (`s.lite_carry`, saved). `world.advance(n)` and `world.advance_to(hour)` work in
  hours, as always.
- `days_per_year` (default 360) gives a calendar of one month of that many days. A game can give its own
  `calendar` instead (Goths: 4 months of 30 days). `world.year_hours()` gives the hours in the current year, and
  `world.reactions.new_year(year)` is a signal sent at the start of each new year.
- Modules still decide once a day (every 24 hours) and move every hour, so the cost of catching up is about the
  number of days times the cost of a day.
- Reasons made by Lite (reactions, mood, and `add_opinion(..., hours)`) wear off **by the hour** (`until_h`), not
  by the day. In a world where an hour is a second, a reason of "600 seconds" really lasts 600 seconds. Reaction
  entries give `hours`, `days` or `seconds` (seconds are divided by `hour_seconds`).

| Game | Its time | Lite setting |
|---|---|---|
| Party Idle | game seconds, time away stepped by the second | `hour_seconds: 1`. A day is 24 s, but nothing in it uses days |
| Unite the Goths | 1 year (120 days) = 480 s | its own calendar, `hour_seconds: 480 / 2880` (1/6) |
| Kingdom Builder | a year = 120 s | `days_per_year: 120`, `hour_seconds: 120 / 2880` |
| Dynasty | a year = 8 s | `days_per_year: 12`, `hour_seconds: 8 / 288`. A short year keeps a 30-minute catch-up (225 years) to about 2700 days (open question L68) |

## Making a Lite world

```gdscript
var w := LifeWorld.lite({ "seed": 7, "hour_seconds": 1.0, "reactions": { ... }, "agents": [] })
```

`LifeWorld.lite_data(config)` returns the data: `config` (any world data) laid over these defaults:

| Key | Lite default |
|---|---|
| `profile` | `"lite"` (`world.is_lite()`) |
| `places` | `["here"]`. A list of ids or place dictionaries, kept in order; each one gets `kind: town`, `region: here`, `at: [i, 0]` unless it has its own. No links |
| `calendar` | `{ start: [1, 1, 1], months: 1, days_per_month: days_per_year }` |
| `lite` | `{ hour_seconds }` |
| `lifespan` | `{ old_age: 1000000 }` (no deaths of old age) |
| `memory` | `{ keep: 12, dates: false }` |
| `opinions` | `{ repeat: "refresh", cap: 20 }` |
| `rules` | `march_every` and `allegiance_every` 1000000, `max_events` 400 (the game's own rules are kept) |

## New data keys (any world may use them)

- **`opinions`** `{ repeat: "stack" | "refresh" | "add", cap }`. This sets how a repeated reason with the same
  `why` adds up. `stack` makes a new entry every time (what full worlds have always done). `refresh` replaces the old
  value and starts its time again (Crusader Kings style). `add` adds the new value to the old one and starts the time
  again. `cap` (0 = none) keeps any single reason within ±cap. Without the key, worlds stack as before.
  Pick by how your bonds grow: if friends and rivals come from many small repeated events ("won together" job after
  job), use `add` (Party Idle found that `refresh` formed no bonds at all in a 70-minute run, while `add` with cap 20
  gave 8-16 friend pairs and 0-4 rival pairs); `refresh` suits reasons that should not build up (a wage, a slight).
- **Trait names:** the engine's trait is spelled `honor`. A game that calls it `honour` should list it so in
  `reactions.traits`; `join()` without an `honor` value gives a random one, as for any missing trait.
- **`memory`** `{ keep: 30, dates: true }`: how many memories each person keeps, and whether each one starts with
  the date. Without the key: 30, with dates, as before.
- **`reactions`**: what happened, and how much it moves feelings.

```
"reactions": {
  "traits": ["greed", "bravery", "loyalty", "honor", "ambition"],   the traits "alike" compares (default: these)
  "alike_middle": 0.64,          how alike two random people are
  "kinds": { "<event kind>": [{
      "who": "a" | "both",       a's feelings, or a's and b's about each other
      "about": "mood" | "b",     a's mood, or a's opinion of b
      "value": 10, "why": "...", "why_bad": "..." (the reason used when the value comes out below 0),
      "hours" | "days" | "seconds": how long the reason lasts,
      "minds": { "greed": 0.5, "ambition": 0.6 },   only someone with one of these traits above the number cares
      "alike": true,             value x (how alike a and b are - alike_middle)
      "jitter": 3,               plus a random -3..3 (the world's seeded rng)
      "memory": "... %s ..."     a remembers it; %s = b's name, or the name the game gives
  }] },
  "mood": { "repeat", "cap" },   (default: as "opinions")
  "bonds": [ { "id": "lover", "mark": "lover", "both_at": 10 },
             { "id": "sworn", "both_at": 60 }, { "id": "friend", "both_at": 25 }, { "id": "rival", "either_below": -25 } ],
  "leave": { "mood_below": -15, "seconds": 120, "with": "sworn", "with_mood_below": -5 },
  "prune_days": 7                expired reasons are dropped this often (keeps saves small)
}
```

Bonds are checked in order and the first one that fits wins; if none fits, the bond is `"neutral"`. A rule may ask for
`both_at` (both opinions at least that), `either_below` (either opinion below that) and `mark`. A mark is a kind the
game puts on a pair with `mark(a, b, kind)`. It is the free slot for bonds that the game itself decides, such as lovers.

## API

`world.reactions` (LifeReactions):

| Call | What |
|---|---|
| `join(id, traits, extra = {})` | a new named person (`extra`: name, role, faction, home...) |
| `leave(id)` | gone for good: removed from the world, from everyone's opinions and from marks |
| `react(kind, a, b = "", name_b = "") -> bool` | applies the kind's rows; true when anyone's feelings moved |
| `mood(id)`, `mood_reasons(id)`, `add_mood(id, value, why, hours)` | mood and its timed reasons `[{ value, why, until, until_h }]` |
| `opinion(a, b)`, `reasons(a, b)` | the same as `world.agents.opinion` and `opinion_reasons` |
| `bond(a, b)`, `bonded(id, kind)`, `mark(a, b, kind)`, `marked(a, b)` | bonds |
| `memories(id)`, `traits(id)`, `main_trait(id)`, `alike(a, b)` | |
| `who_leaves() -> [{ id, why: "mood" | "with", with }]` | the leave rule. Asking also updates each person's low-mood clock, so ask every step |
| `talk_ctx(a, b, extra)` | `{ trait, feel }` plus the game's keys, for a line picker |
| signal `new_year(year)` | the yearly hook |

`world.agents.add_opinion(of, about, value, why, days = 365, hours = -1)`: with `hours` at 0 or more, the reason lasts
that many hours.

`LifeLines` (`life_lines.gd`) is a talk-line picker, kept outside the world. The game gives its own lines:
`LifeLines.parse(text)` reads `trigger | who | feel | text` rows, where ` / ` splits a line into turns.
`LifeLines.new(lines, cooldown)`, then `pick(trigger, ctx, clock, rng)` returns the turns. A line for this speaker
(`ctx.cls` or `ctx["trait"]`) beats `any`, and a line for this bond beats `any`. A line is not used again for
`cooldown`. `to_dict` / `from_dict` keep the cooldowns. It works the same way as Party Idle's PartyTalk.

Public calls on `LifeWorld`, so a game does not touch `w.s`:

| Call | Replaces |
|---|---|
| `last_event_id()`, `events_since(id, kinds = [])` | reading `s.next_event` and `s.events` |
| `find_agents(role = "", faction = "", all = false)` | looping over `s.agents.values()` (living people only unless `all`; sorted by id) |
| `pool(f)`, `set_pool(f, men)` | `s.factions[f].pool` |
| `faction_alive(f)`, `set_alive(f, alive)` | `s.factions[f].alive` (quiet: no event) |
| `place_owner(place)`, `set_owner(place, f)` | `s.settlements[p].owner` (quiet; `hand_over` tells the world) |
| `next_count()` | `s.gen_count += 1` |
| `advance_to(hour)`, `advance_seconds(dt)`, `year_hours()`, `hour_seconds()`, `is_lite()` | the clock |

## Saves

`to_dict()` / `from_dict()` survive a JSON round trip in a Lite world: everything is plain numbers, strings, lists and
dictionaries, and the engine reads numbers with `int()` and `float()`. Godot's JSON reader can be off in the last digit
of a decimal, so after a JSON load moods and opinions match to 0.0001 (tested), not bit for bit. `to_bytes()` stays
exact: the same future, bit for bit (tested). A busy 30-person village saves to about 45 KB of JSON. A Goths-size
world (295 people, 13 factions, 4 years) saves to about 185 KB of JSON, mostly the people's own fields.

The world data is not in the save. The game builds it again from its own constants (as Goths keeps `data` beside the
save), then calls `from_dict`.

## Export

`bash tools/export_lite.sh <game>/addons` copies the **whole** `addons/auto_life_world` folder (about 670 KB of
scripts), with the licence files, this doc as `LITE.md`, and a `VERSION` file naming the commit. Godot `*.uid` files
already in the target are kept.

It is whole, not slim, because `LifeWorld._init` makes every module by its class name. A copy without some module
files would not even parse. A slim export would need modules built lazily by name, which changes how every world is
built, for about 600 KB saved. That is not worth the risk now (open question L70).

## Port guide: Party Idle (`people.gd`, PartyPeople)

Keep PartyPeople as the one door. Only its insides change:

- `var life := LifeWorld.lite({ "seed": <the game's seed>, "hour_seconds": 1.0, "agents": [], "reactions": REACTIONS })`.
  REACTIONS is today's `EVENTS` table with `"about": "guild"` → `"mood"`, `"secs"` → `"seconds"`, `ALIKE_MIDDLE` →
  `alike_middle`, and `bonds` (sworn 60, friend 25, rival -25; add `{ id: "lover", mark: "lover", ... }` when N12 is
  answered).
- The engine's trait is spelled `honor`. Map `honour` ↔ `honor` in `join` and `traits`, or set
  `reactions.traits: ["greed", "bravery", "loyalty", "honour", "ambition"]` and pass `honor` too. Without `honor`, the
  engine gives the person a random one.
- The rng is the world's own, seeded (not `randomize()`).

| PartyPeople | Lite |
|---|---|
| `set_time(t)` | `life.advance_to(int(t))` (or `life.advance_seconds(dt)` each tick) |
| `join(id, traits)` | `life.reactions.join(id, traits)`, then `life.reactions.react("joined", id)` |
| `leave(id)` | `life.reactions.leave(id)` |
| `event(kind, a, b, name_b)` | `life.reactions.react(kind, a, b, name_b)` |
| `mood(id)`, `mood_reasons(id)` | `life.reactions.mood(id)`, `mood_reasons(id)` |
| `opinion(a, b)`, `reasons(a, b)` | `life.reactions.opinion(a, b)`, `reasons(a, b)` |
| `bond(a, b)` | `life.reactions.bond(a, b)` |
| `traits(id)`, `main_trait(id)` | `life.reactions.traits(id)`, `main_trait(id)` (map honour) |
| `memories(id)` | `life.reactions.memories(id)` (the last 12, no dates) |
| `to_dict()` | `life.to_dict()` |
| `from_dict(d)` | `life = LifeWorld.lite(<the same data>)`, then `life.from_dict(d)` |
| quitting together (optional) | `reactions.leave` data and `life.reactions.who_leaves()` every step |
| PartyTalk | keep it as it is, or `LifeLines.new(LifeLines.parse(text), PartyData.LINE_COOLDOWN)` with `ctx = life.reactions.talk_ctx(a, b, { "cls": cls })` |

`tests/test_lite.gd` `_small_game_port()` runs Party Idle's `_talk()` people checks on Lite. `set_time(100000)` costs
about 0.8 s (4166 days), and stepping by the second is cheap.

## Port guide: Unite the Goths (`goth_life.gd`)

- In `build_data`, drop `links` (the places stay in order, with their `at` for the Lands view) and make the world with
  `LifeWorld.lite(data)`. Keep the calendar, names, lifespan, diplomacy, factions, agents, ambition and fate as they
  are. `rules` may drop `march_every` and `allegiance_every` (Lite sets them). Set `hour_seconds: D.YEAR / 2880.0`.
- To keep today's behaviour exactly, add `"opinions": { "repeat": "stack" }` and `"memory": { "keep": 30, "dates":
  true }`. Without them, the legate's repeated "paid tribute" refreshes instead of stacking (open question L67).

| goth_life.gd today | Lite |
|---|---|
| `LifeWorld.new(data)` | `LifeWorld.lite(data)` |
| `seen_events = int(world.s.next_event) - 1` | `seen_events = world.last_event_id()` |
| `run_to(clock)`: hours from the clock, then `advance(n)` | `world.advance_to(int(clock / D.YEAR * HOURS_PER_YEAR))` |
| `champion(i)`: loop over `world.s.agents.values()` | `world.find_agents("champion", "tribe_%d" % i)`, the first one or `{}` |
| `new_champion`: `world.s.gen_count += 1` | `world.next_count()` |
| `sync_tribe`: `world.s.factions[f].pool = men` | `world.set_pool(f, men)` |
| `world.s.factions[f].alive` (read / set false) | `world.faction_alive(f)` / `world.set_alive(f, false)` |
| `world.s.settlements[camp].owner = "goths"` | `world.set_owner(camp, "goths")` |
| `new_events()`: loop over `world.s.events` by id | `var out := world.events_since(seen_events)`, then `seen_events = world.last_event_id()` |
| `march()`: `if not world.s.has("fate")` | `if world.fate.hold("march") < 0: world.fate.setup()` |
| `factions.enemies_of` / `make_peace`, `agents.agent` / `lord_of` / `alive` / `kill` / `add_agent` / `remember` / `add_opinion`, `history.year()`, `random_name()`, `rng`, `fate.fates` / `push`, `to_dict` / `from_dict` | unchanged |

The events it reads (war, peace, death, new_lord, defects, leaves_service, omen) come as before.
`tests/test_lite.gd` `_factions_lite()` runs a Goths-shaped world with no map: wars and peace, defections, and a fate
turned by a push.

## Later Tiny Box games

- **Kingdom Builder** (families, opinions, bonds, plots): Lite plus `lineage`, `reactions` and `opinions`.
- **Dynasty** (a court with traits, loyalty, children who inherit a trait from each parent): Lite plus `personality`
  (`inherit`) and `reactions`.

Both only need data, no new engine code.
