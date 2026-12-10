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

## Signals and events

`dungeon_changed(id, what, detail)` with `what` from: born, humming, leak, broken, claimed, claim_moved, boss_beaten, spoil, cleared_floor, crumbling, gone, reborn, moved_in. Each one is also a world event, so word of mouth carries it.

## Tests to write

- A mana dungeon left alone leaks, hums, breaks, becomes ancient, gets a boss, and later breaks again.
- A mana dungeon whose boss is beaten before the break crumbles and leaves one spoil.
- An ancient dungeon whose boss is beaten never goes; a boss is reborn, or a nearby monster group moves in.
- A transferred claim moves the dungeon's holder, and beating the new holder counts.
- `identify` reveals a spoil's effects; an unknown spoil hides them.
- v1 data (`artificial` / `real`) loads and acts as before, where v2 rules don't change it.
