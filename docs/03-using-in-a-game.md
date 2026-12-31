# Using Auto-Life in a game

## Showing a person near the player (LimboAI) and a debug console

- Far from players, people live as A-Life records. Near one, show them and give them a `LifeBrain` (in `addons/auto_life_world_limbo/`, needs LimboAI): `brain.setup(world, agent_id, LifeTrees.townsperson(), player_agent_id)`, then `brain.think(delta)` every so often. Build your own trees in LimboAI's editor from the `BTLife*` tasks.
- Talking to someone (Dialogue Manager): `var talk := LifeTalk.new(world, agent_id_or_empty, player_id, place, face_key)`, then `DialogueManager.show_dialogue_balloon(res, "start", talk.states())`. Keep the talk while the conversation lasts: it remembers which news it has told. Set `talk.since_day` to the day the player was last here for `changed()`. If `talk.meet()` names a face, store `talk.agent_id` for next time (`named` signal).
- `LifeConsole.new().attach(world)` adds `al_*` commands to Limbo Console. Without it, call its `text_*` methods from your own debug screen.

## Add it

1. Copy `addons/auto_life_world/` into the game's `addons/`, then run `<engine> --headless --path <game> --import` once.
2. Write the world's data file (see `02-data-format.md`), using `data/japan_1866.json` or `tests/data/fantasy_vale.json` as a start.
3. Make one LifeWorld on the machine that owns the world (single player: the game; online: the host or the world server). Call `advance(1)` on the game's clock, one in-game hour per call.
4. Credits: it's our own code, so no credit is owed. List it in the game's credits page only if the owner wants to.

## Show what's near the player (the online layer)

- `watch("player_1", place, radius_days)` says where a player, party or loaded region is. Call it again when they move, and `unwatch` when they leave.
- `groups_seen_by("player_1")` lists the travelling groups in range: caravans, raiders, armies, heroes. The `group_seen` signal fires when one comes into view.
- `show_group(id, "player_1")` hands a group to the game: spawn its people for real. The sim stops moving it.
- `hand_back(id, strength_left, beaten_by)` gives the group back when the player leaves or the fight ends. 0 means wiped out; a merchant's caravan is then robbed, and a hero is dead or injured.
- `hand_back(id, strength_left, beaten_by, { from, to, t })` also says where the game left it on the road, so the sim goes on from there. `group_point(g)` is where a group is on the map, part way along its road. `groups_to_hide(watcher)` lists shown groups past the watcher's radius x 1.25.
- Or let `LifeOnline` (addons/auto_life_world_online) decide: add one per watcher and spawn and free your scenes on its `group_shown(id, position, group)` and `group_hidden(id)` signals. It spreads spawning over frames, keeps a gap between the show and give-back radii, and snaps positions to your navmesh (docs/22-paths-at-scale.md).
- Lairs, towns and sites are not groups, so read them directly:
  - Lairs: `s.lairs[place]`, with members, gear and hunger.
  - Towns: `s.settlements[place]`, with owner, guards, unrest and a siege flag.
  - Sites: `sites.state(id)`.
- When the player wipes out a lair on screen, call `report_lair_cleared(place, "player_1")`. It pays any contract on that lair (the `contract_paid` signal) and frees its sites.
- Prices for shop screens: `economy.price(place, good)` and `economy.stock(place, good)`. Price history: `s.markets[place].history[good]`.
- Rumours for innkeepers and newspapers: `news_at(place, days)` returns only what has had time to arrive. The `text` in events is test text; build the real lines from `kind` plus the fields in each event.
- The job board: `contracts.contracts_at(town)`, `contracts.accept(id, actor)`, `contracts.abandon(id)`.
- People: `agents.agent(id)` (traits, memory, money, fame), `agents.motives(id)`, `agents.opinion_reasons(of, about)`.
- History: `history.town_history(place)`, `history.chronicle_lines()`, `history.legends(10)`.
- Running the world's own actions from game code (a quest outcome starting a war, a player closing a pass): `history.do_action({ "do": "war", "a": ..., "b": ... })`.

## NPC brains near the player

The add-on decides *what* people want and do. The game decides *how* that looks up close.

- **LimboAI** is already chosen for BloodJapan and is in `BloodJapan/game/addons` (MIT; GDExtension, with tasks written in GDScript).
- When a shown group spawns, give each NPC a behaviour tree that reads from the group record: `job` (trade, raid, siege, clear), `target`, `home`, and the agent's traits and motives.
  - A merchant with high safety walks with guards and flees early.
  - A rōnin with a grudge charges.
- **Beehave** (MIT, pure GDScript, works with Godot 4.7) is the alternative for games without LimboAI.
- **GOAP or utility AI** is not needed inside the add-on. The daily choices are already utility scores (merchants score trades, hunters score contracts, lairs score raid targets).
  - A GOAP planner could later drive lords' long plans (the owner's BloodJapan idea).
  - Candidates are the GOAP add-on on the Godot Asset Library (asset 4888, MIT, GDScript, claimed to work with 4.6) and GdPlanningAI (asset 4156, GDScript on a Rust core).

## Online games (BloodJapan's shape)

- The add-on runs only on the world server: one copy, one authority. Region servers never run it.
- Each region server is a watcher. The world server sends it the groups and events in its region:
  - Every place has a `region`, and every event carries a `region` field.
  - Watchers know a group by its place.
- To save, store `to_bytes()` (exact) or `to_dict()` (as JSON, either as one blob or split by key (`markets`, `settlements`, `agents`, ...) into SQLite rows). Godot's JSON reader gets about a third of decimal numbers 1 digit wrong, so a JSON save doesn't give exactly the same future. For split rows, `var_to_bytes` each part.
  - **Use full precision** when turning it into JSON (`JSON.stringify(d, "", false, true)`), or the world's future changes after a load.
  - The tests check that a world loaded from JSON plays out exactly like the original.
- Speed: in the Japan demo the daily step is about 45 ms in one go. On a server that's fine. In a single-player game, run `advance` on a worker thread, or split the day across frames (on the list in `plans.md`).

## Copying into a game

Keep this folder as the master copy and copy it into each game, the same way OpenBlood does with the older library. Change the master first, then copy it out again.

## How this relates to the older library

`AssetLibrary/Auto-Life` (2026-11-27) is the first shared library, which OpenBlood runs on. It has roles (holder, warband, trader, raider, planner, nest, dungeon_maker), dungeons that break and regrow, and a planner faction. This add-on is a new, bigger design (economy, sites, needs, contracts, people, history), with different class names (`Life*`), so both can sit in one game. Folding the older library's dungeons and planner role into this one is in `plans.md`; it's the owner's call.
