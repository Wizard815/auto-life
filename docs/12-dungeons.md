# Dungeons v2: mana and ancient dungeons, claims, breaks and spoils

Design, 2026-12-09. **Built 2026-12-09** (data format: `02-data-format.md`, "Dungeons"). It replaces the dungeon rules in `life_dungeons.gd` (v1: artificial/real, break_days, beat_boss). The owner's answers are L35–L41 in `plans.md`. No game words: names, item text and effects come from a game's data, never from this add-on.

## Two kinds

| | mana dungeon | ancient dungeon |
|---|---|---|
| Was (v1) | `artificial` | `real` |
| Made by | mana pooling at a place (a faction's `makes_dungeons`, or a game call) | old places: start data, or a mana dungeon that broke |
| Boss killed | it collapses (crumbles, then gone) and leaves spoils | it never collapses; it stands empty until something claims it |
| Can break | yes, after neglect | yes, after neglect |
| After a break | it becomes an **ancient** dungeon; the boss, or a new one, holds it | it stays ancient |

Old data keeps working: `artificial` reads as `mana`, `real` as `ancient`.

## Rank and floors

- Every dungeon has a **rank** (data list, e.g. `F E D C B A S`) and a number of **floors**, picked from the rank's range (`dungeon_rules.floors`, L41).
- Rank sets the boss's strength, how fast neglect builds, and what the spoils can be.
- Layouts: the Japan generator makes **one grid per floor**, with stairs between floors and the boss room on the deepest floor. There's no core room, because the boss is the core.

## The claim: the boss is the core

- A dungeon has a `claim`: `{ holder, kind, since }`. The holder is its boss (a monster agent or group, with a game-given name slot), and the dungeon is that boss's while the claim holds.
- `transfer_claim(id, to)` hands it on: to another monster, a faction, or (L40) a player or hero. Every change is an event.
- **Empty claim (ancient only):** after `rebirth_days` a new boss spawns, **or** a group from a nearby monster faction moves in and claims it (`dungeon_rules.move_in_chance`, and the faction's `nest`). Whichever comes first wins.

## Neglect, leaks and the break

- **Neglect** builds hour by hour, faster at higher rank. It drops when players or heroes clear floors (`clear_floor(id, by, floors)`) or beat the boss.
- **Leaks (overflow):** above `dungeon_rules.leak_at` (a share of the break line), now and then one monster or a few get out early and roam the nearby places, as a small group with `roam` orders. The dungeon also **hums** (v1's warning).
- **Break:** at the break line it breaks loose. What kind of break comes from a weighted data list (`dungeon_rules.breaks`), for example:
  - `flood`: monsters pour out and raid nearby towns until a group is beaten;
  - `spread`: the dungeon's ground grows over a nearby place;
  - `boss_walks`: the boss leaves to claim new ground;
  - a game's own kinds: the add-on emits `dungeon_changed(id, "broken", kind)`, and the game does the rest.
- After a break: a mana dungeon becomes ancient. Neglect resets to a lower start, so it can break again.

## Spoils: every boss leaves something

- `beat_boss(id, by)` makes a **spoil** and gives it to `by`: `{ id, from_boss, dungeon, rank, kind, effects, known: false }`.
- `kind` and `effects` are rolled from data tables (`spoils`) by rank and by the dungeon's tags. The kind can be an item, a curse, a buff or a debuff, and one spoil can be good and bad at once (a strong item with a drawback). A tag like `vex` weights the roll toward curses.
- `known` stays false until the holder uses a reveal (`identify(spoil, by)`, a game's detect-magic spell). Equipping it unknown is allowed, and the risk is the player's.
- The add-on holds only ids and numbers. Names, descriptions and real effects are the game's data, written by the owner.
- Loot pools (DG-3, 2026-12-12): with data `loot`, spoils come from an item pool, a rarity list, a special-effect list and gen tables that nest (`02-data-format.md`, "Loot pools"); a game rolls its own chests and hunts with `roll_loot`. A harvest can need a tool (DG-24/25), and with `species_lore` players see monster kinds as "???" until they research them in a town, ask a local or are told (DG-19).

## Signals and events

`dungeon_changed(id, what, detail)` with `what` from: born, humming, leak, broken, claimed, claim_moved, boss_beaten, spoil, cleared_floor, crumbling, gone, reborn, moved_in. Each one is also a world event, so word of mouth carries it.

## Tests to write

- A mana dungeon left alone leaks, hums, breaks, becomes ancient, gets a boss, and later breaks again.
- A mana dungeon whose boss is beaten before the break crumbles and leaves one spoil.
- An ancient dungeon whose boss is beaten never goes; a boss is reborn, or a nearby monster group moves in.
- A transferred claim moves the dungeon's holder, and beating the new holder counts.
- `identify` reveals a spoil's effects; an unknown spoil hides them.
- v1 data (`artificial` / `real`) loads and acts as before, where v2 rules don't change it.

## Start dungeons, the first-tame gate, region pools and partial taming (owner DG-5, DG-6, DG-13, built 2026-12-12)

Data and calls: `02-data-format.md`, "Dungeons". Each part is off without its data key, and then the world is the same as before, bit for bit.

- **Start dungeons** (`dungeon_rules.start`). The owner wants about 100 dungeons in the world from day 0, random, at random places. They open at world setup on free places (never a town, a relic's place or a site's place, one per place), with ranks picked from a list or by weight. Some start partly neglected, so they already hum. A share of them start empty: those are ancient dungeons waiting for a boss.
- **The first-tame gate** (`makes_dungeons.start_after: "first_tame"`). No new dungeon forms anywhere until the first region is tamed, and before then no Heart speeds a maker up or slows it down. Once a region is tamed the gate stays open for good (kept in the save). The first new dungeon comes one `every_days` later.
- **Region pools** (`dungeon_rules.region_pool`). Each region has a number of points, and each rank costs some. Every dungeon that isn't gone holds its rank's cost from its region, whoever made it. A maker takes the highest of its ranks that still fits, or skips the region. When a dungeon is gone (crumbled, sealed or healed) its points come back. Nothing extra is saved, because the pool is counted from the dungeons themselves. `region_max` still works, alone or together with a pool.
- **Partial taming** (`block_by: "share"`). Some regions have two Hearts. The tame share is the part of a region's relics in the tame states (one of two = 0.5). A maker using "share" opens a dungeon in a half-tamed region at half the chance, none in a fully tamed one, and never one within `block_range` days of a tamed Heart. Rebirth blocking and quiet dungeons (`quiet_when_tamed`) still need the whole region tamed, as the owner said ("half taming is fine as is").

Choices made where the design was open: start dungeons are mana by default and the empty ones are ancient (an empty mana dungeon would crumble); start ids are `start_N`; a rank with no cost in the pool costs its place in the rank list (from 1); placed data is never refused, even over the pool; a walking boss doesn't make new ground in a region that can't pay; partial taming is a new `block_by` value ("share"), so worlds with `block_by: "region"` keep their results; the gate's tame states default to the maker's `block_relic_states`.

## Ecosystems (owner L71–L74, built 2026-12-12)

The owner's idea, "match the idea of Delicious in Dungeon": a dungeon is a food chain. Data and calls: `02-data-format.md`, "Dungeon ecosystems"; code: `life_ecology.gd`. Without `species` data nothing changes.

- **Species** are data: a tier (0 prey, 1 hunter, 2 big hunter, 3 top = the boss's kind), what they eat, a home region (L72: they also spill into regions next to it, never farther), the mana they live in, a harvest (L73).
- **Floors**: mana is denser deeper down, so the strong live deep. Each floor has a terrain (picked from data), a room, and a share of that room for each kind on it.
- **Small dungeons** (rank below `full_chain_from`) are one small kind plus a boss; bigger ranks get the full chain (L74).
- **Every day**: prey breed, hunters eat, the boss holds the top. No boss: the kind below it booms (unless the region is tamed and `quiet_when_tamed` is on: then it stays quiet). A floor over its room pushes the surplus up a floor; off floor 1 it leaks out as that species, in its faction. Hunters with nothing to eat starve and climb (so overhunting pushes them up too).
- **Crowding is part of the break timer** (L71): it adds to neglect, so an unbalanced dungeon breaks sooner; its flood is made of whatever is crowded.
- **Players** `hunt` heads for harvests and `clear_floor` thins the floors they clear; `ecology(id)` gives the game the per-floor picture.

Fix (DG-30, 2026-12-12): prey overshoot only where hunted; with a living boss, crowding counts only past room × `prey_over`; a blocked leak no longer piles up on floor 1 (it used to break small dungeons every few days).

Choices made where the design was open (2026-12-12): floor 1 is the top floor; the boss is one head on the deepest floor and never starves; a kind settles at its tier share of the room (`shares`), and only the boomer (no boss) and prey with `prey_over` > 1 grow past it; starving hunters lose a share and half of those climb; leaks gather `leak_heads` (3) before a group leaves, and wait on floor 1 while `leak_max` groups are out; crowd neglect builds even while the dungeon has no boss (it can then break soon after a new boss comes), capped at 1; events on a floor are told once per `news_days`; a species with no home lives anywhere.

## Crowding (owner DG-27, built 2026-12-12)

The owner: "if too many are in the area they feed on too much mana so they all break slower; it clutters the area/region". Data and calls: `02-data-format.md`, "Dungeons" (`dungeon_rules.crowding`). Off without the key, and then the world is the same, bit for bit.

- Every day each region's open dungeons are counted. Over `free`, each extra one is one point of crowd, and every bit of neglect a dungeon there gains (the timer, a crowded food chain) is multiplied by `max(min, 1 / (1 + per * crowd))`. So a crowded region's dungeons hum and break later; `min` keeps them from stopping.
- Closing dungeons (beaten, sealed, healed) speeds the rest back up from the next day's count.
- The first time a region goes over `free` the world is told (`dungeons_cluttered`); it is told again only after the region dropped back to `free` or below.

Choices made where the design was open: the count is recounted once a day and kept in the save, so a mid-day save loads to the same future; crowding slows only neglect gains, never clearing, healing, `after_break`, leaks or floods; `count: "pool"` turns the pool's use share over `free` (a share) into dungeons of the region's average cost, so with equal costs it counts the same as `"open"` and `per` means the same; the event's place is the region's first dungeon place (so its `region` field is the region); defaults `free` 1 (0.5 for "pool"), `per` 0.25, `min` 0.25.

