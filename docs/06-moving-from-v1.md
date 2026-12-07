# Moving a game from the first library (AssetLibrary/Auto-Life) to Auto-Life World

The first library (`AutoLife`, `AutoLifeMap`, 2026-11-27) is retired. OpenBlood runs on a copy of it. The move belongs to that game's own session and isn't done yet. This is the map from the old shape to the new one.

## Code

| Old | New |
|---|---|
| `AutoLife.new(world, map)` | `LifeWorld.new(data)`: one file, with places and links inside it |
| `advance(hours)`, `advance_days(d)` | the same |
| `owner_of`, `hold_of` | `factions.owner_of(place)`, `s.settlements[place].guards` |
| `hand_over(place, f, hold, by)` | `hand_over(place, f, guards, by)` |
| `set_hostile`, `is_hostile` | `set_hostile(a, b, on)`, `factions.hostile(a, b)` |
| `add_reputation`, `reputation_of` | the same, on LifeWorld |
| `watch`, `unwatch`, `groups_seen_by`, `days_from`, `group_position` | the same, on LifeWorld |
| `show_group(id, watcher)` | the same |
| `hand_back(id, left_fraction, beaten_by)` | `hand_back(id, strength_left, beaten_by)`: strength left, not a fraction |
| `ambush_on_road(stops, to, victim)` | `plans.ambush_on_road(...)` |
| `plan`, `plan_current`, `plan_step`, `plan_drop`, `plan_delay`, `plan_moving` | `plans.plan_of`, `plans.current`, `plans.step`, `plans.drop`, `plans.delay`, `plans.moving` |
| signal `plan_got` | `plans.plan_got` |
| `make_dungeon`, `dungeons_at`, `beat_boss`, signal `dungeon_changed` | `dungeons.make`, `dungeons.at`, `dungeons.beat_boss`, `dungeons.dungeon_changed` |
| `heard_at`, `rumours_at`, `rumour_line` | `news_at`, `rumours_at`, `rumour_line` |
| `changes_since`, `warm_routes` | the same |
| `default_settings`, `apply_settings`, `knob` | the same |
| `calendar_day()` | `history.date_of(day())`, or `date_string()` |
| `to_dict`, `from_dict` | the same (JSON at full precision) |

## Data

| Old | New |
|---|---|
| map file: `places`, `links` with `by`, `pixels_per_day` | in the world file: `places`, `links` with `by`, and `speeds` |
| `holders: { place: [faction, hold] }` | `settlements: { place: { owner, guards, ... } }` |
| faction `home`, `pool`, `money`, `might`, `hostile` | the same |
| faction `recruit`, `recruit_knob` | the same (`plans` adds `recruit` per day for any faction) |
| role `holder` (garrison, retake, patrols) | settlements grow guards by themselves; `patrols: {}`; retaking is the kingdom war plus allegiance and revolts |
| role `warband` (attack targets) | `kind: kingdom` and `wars` (or `rivals` with `diplomacy`) |
| role `trader` (abstract caravans with a value) | the economy: markets, plus merchant agents (real goods and prices) |
| role `raider` (lie in wait at spots) | `ambush: { spots, count, size, wait_hours }` |
| role `nest` | `nest: { per_dungeon, wait_hours, kind }` |
| role `dungeon_maker` | `makes_dungeons: { ... }` (the same fields) |
| role `planner` | `plan: { steps, aggression_knob, margin, recruit_cost, event_prefix, team_kind }`. A step's `not_before` is a world day or a date |
| `dungeons`, `dungeon_rules` | the same |
| `settings` (sliders) | the same. A slider whose id is a rule (for example `fight_luck`) replaces that rule |
| `rumours: { max_age_days, headline_kinds }` | the same |
| `calendar_start` | `calendar: { start, days_per_month, months, season_of_month }` |

## Event kinds that changed name

| Old | New |
|---|---|
| `taken` | `town_taken`, with `how` |
| `beaten_off` | `beaten_off` (plans) or `siege_failed` |
| `robbed` | `clash` |
| `trade` | none: caravans just arrive |

New kinds:
- raids and sites: `raid`, `site_overrun`
- contracts: `contract_posted`, `contract_done`, `lord_refused`
- war: `siege`, `riot`, `storm`
- lairs: `lair_founded`, `lair_cleared`, `lair_armed`, `fenced`
- people: `death`, `new_lord`

Rumour headline lists need updating to match.

## Order for the game's session

1. Copy `Games/Auto-Life/addons/auto_life_world/` into the game's `addons/`. It sits next to the old one (the class names differ).
2. Rewrite the game's data file in the new shape (the table above).
3. Swap the calls in the game's thin layer (for OpenBlood, `scripts/world_sim.gd`).
4. Run the game's tests. Then remove the old `addons/auto_life` from the game.
