# Offline characters and orders cards

Added 2026-12-06 for OpenBlood (its owner's answers S8-S25 are in `OpenBlood/docs/14-offline-characters.md`). The owner
asked for it to be in Auto-Life so any game can use it. It's two files, and neither depends on `LifeWorld`, so a game
can use them with or without the rest of the add-on:

- `addons/auto_life_world/life_orders.gd` (`LifeOrders`): orders cards and the hour-by-hour numbers for a character
  nobody is watching.
- `addons/auto_life_world/life_offline.gd` (`LifeOffline`): who is away, their cards, the places they know, their sleep
  point and tools, and the save.

Test: `bash test_local.sh tests/test_life_orders.gd`.

## The idea

- A player logs off, and their character stays in the world, like Rust.
- **No orders:** the character sleeps where the player left it. In the wild it can be attacked.
- **With an orders card:** the character works, travels, guards or follows until the player is back.
- **Never attacks first:** the menus hold only safe things. A character always defends itself.
- **Dying offline is soft:** the character loses only what it gathered since logging off, and its tool wears. It
  then sleeps.
- **Travelling is almost safe:** on the move a character can't drop below `travel_floor` health.
- **It only knows its player's map:** endpoints and travel targets are limited to the places it knows. It learns the
  places it passes.

## An orders card

```
{ "preset": "miner", "job": "mine",
  "lines": [ { "if": "health_below", "then": "run_back" }, { "if": "attacked", "then": "defend" },
             { "if": "tool_below", "then": "repair" }, { "if": "weight_above", "then": "carry_back" },
             { "if": "shift_over", "then": "sleep" }, { "if": "always", "then": "work" } ],
  "limits": { "health": 0.4, "weight": 0.9, "tool": 0.1 },
  "endpoint": { "kind": "nearest_safe" },
  "target": "", "shift_hours": 12 }
```

- **Lines:** the first line whose condition holds decides what the character does. These are like Final Fantasy
  XII's gambits.
- **Conditions:** `health_below`, `weight_above`, `tool_below` (a limit of 0 means work until the tool breaks),
  `attacked`, `shift_over`, `always`.
- **Actions:**
  - `run_back` (rest), `carry_back` (sell the haul), `repair` (fix the tool), `sell` and `sleep` all go to the
    endpoint.
  - `work`, `guard` and `follow` stay.
  - `travel` goes to `target`.
- **Endpoints:**
  - `nearest_safe`: the nearest safe place it knows;
  - `home`: its sleep point;
  - `place`: a place it knows;
  - `spot`: a point in a place. The game keeps `at`; this file only uses `place`.
- **At a safe endpoint:** the haul is sold at the job's `unit_value`, and the tool is repaired if the card has a
  repair line (`repair_cost`). Then the character goes back to work, or to sleep if it was resting, its tool is
  broken, or its shift is over.

## Using it in a game

```gdscript
var offline := LifeOffline.new(config)   # jobs, rules, presets, default_limits, shift_hours, limit_steps
offline.hours = func(a, b): return travel_hours(a, b)   # INF: no way
offline.links = func(place): return neighbours(place)
offline.safe = ["town_a", "town_b"]
offline.danger = func(place): return 1.0   # optional: the living world's danger there
offline.ensure_known(key, start_place, class_places)   # a new character
offline.set_card(key, offline.make_card("miner"))
offline.go_offline(key, place, health_0_to_1, follow_only)   # the player logged off
offline.advance_days(days)   # on the game's clock
var back := offline.come_back(key)   # { hours, place, health, money, follow, events }
```

- **Money and moving the character are the game's job.** `events` hold `attacked`, `died`, `limit`, `arrived`,
  `sold`, `repaired`, `broke`, `asleep`, `back_to_work` and `supplies`, for a "while you were away" note.
- **Bodies in the world:** when a player is near, the game can show the character as a body. Call
  `set_shown(key, true)`, and the dice stop attacking it. Report real hits with `hurt(key, share)`, which returns
  true when it's killed: it then takes the soft death and wakes at its sleep point. This is the S.T.A.L.K.E.R.
  online/offline split. OpenBlood's `sleeper.gd` is an example.
- **Saves:** `to_dict()` / `from_dict()`. The RNG is part of the save, so a loaded world plays out the same.
- **Companions:** the same cards can drive an NPC next to a leader. Pass `true` as `validate`'s third argument to
  also allow `COMPANION_CONDITIONS` (`leader_fighting`, `enemy_near`, `far_from_leader`) and `COMPANION_ACTIONS`
  (`assist`, `fight_near`). The game fills those into `decide`'s state. A sleeper's card can never hold them.
  OpenBlood's `companion.gd` is an example.
- **Behaviour trees:** `LifeOrders.holds(condition, card, state)` checks one line's condition, so a game can run a
  card as a tree (one condition task and one action task per line). OpenBlood's `scripts/ai/orders_tree.gd` does
  this with LimboAI.
- **Not yet:**
  - the LimboAI tree for a character near a player;
  - goods as real items.
