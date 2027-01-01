# Auto-Life World

A living-world (A-Life) add-on for Godot 4.7 in plain GDScript. It is not tied to any one game: every faction, good, place, person and rule comes from a data file.

- **Demo worlds:** the random continent (below), and the fantasy vale the tests use. A game's own world (the owner's Japan setting is one) lives in that game's project and loads the same way.
- **Second demo world: a random continent** (owner, 2026-12-06), in `worlds/continent/`, made by `tools/make_continent.py` from a seed. It has no real history or story behind it: a Europe-style continent about two Skyrims big at 1:100, starting 1300-04-01 after a random 500-year past (wars, usurpers, divided realms, rebels, a holy order, a league of free cities). It uses every part of the add-on. See `worlds/continent/README.md`.
- **Azgaar import:** `tools/import_azgaar.py --in map.json --out worlds/mymap` turns an Azgaar Fantasy Map Generator full JSON export into a world folder: burgs become towns, states kingdoms (wars and allies from their diplomacy), routes roads and sea lanes with travel days, markers wild places, ruins, dungeons, lairs and mines, and each culture names its people from the map's name bases (`names.cultures`). See docs/14-building-worlds.md.
- **Test world:** a small fantasy valley (the goblin story).
- **Bit-identical worlds and exact money:** the dice are the engine's own PCG32 (`LifeRng`, not Godot's generator), so the same world data and seed give the same world on any machine and in a port (the formulas and test vectors are in docs/19-dice-and-money.md; `tools/life_dice.mjs` is the JavaScript twin, checked with `node tools/life_dice.mjs --check`). Every stored amount of money is a whole number of units (data `money.scale`, 100 per coin), so balances never drift from float rounding.
- **Historical example:** Japan 1866.

All three run on the same code. This is the **one A-Life library** (owner, 2026-12-04). The first one in `AssetLibrary/Auto-Life` is retired, and everything it did is in here.

Started 2026-12-04. No assets are made here and no shipped words are written: names and event text are PLACEHOLDER, for the game to replace.

## What it does

The whole world runs as numbers, whether or not a player is nearby. When a player comes close, the game shows the real NPCs. When the player leaves, the survivors go back to being numbers.

- **Economy.** Towns and villages produce goods, run workshops (inputs become outputs), eat and use goods, and set prices from stock against what they want to keep.
  - Seasons change what is made and wanted. Wars raise demand for war goods.
  - Ordinary trade flows from cheap towns to dear ones at travel speed. Named merchants carry real cargo that can be robbed.
  - A cut supply makes the region dear, then dearer imports from further away fill the gap. Prices take time to rise and time to settle.
- **Sites** (mines, iron works, fisheries) make goods for their town. They can be raided, overrun by a lair, hit by disasters, and they recover slowly.
- **Lairs** (monsters and bandits) have to eat. Fed lairs grow, hungry ones raid, and starving ones scatter. They take over sites they keep raiding.
  - What they do with loot depends on the faction. Raider goblins forge stolen ore into crude gear, so a lair left alone gets more dangerous.
  - Smart goblins also sell loot at a black-market town and buy magic or guns.
- **Towns answer threats with a ladder:**
  1. They send their own guards.
  2. They post a contract on the job board. NPC mercenaries and adventurers weigh the reward, the danger, fame and grudges, and a player can take it too. The reward climbs each day, and robbed merchants add bounties.
  3. They ask their lord, who may send an army or refuse ("the war comes first").
- **Kingdoms** recruit from their towns, march armies and lay sieges that take weeks. A besieged town gets no trade.
  - A town falls by being stormed or by surrendering. It can also change sides without a battle: it defects when everyone around it has switched, its leader betrays it, or it revolts back to its true lord after raids and hunger.
  - Stubborn towns hold out alone. Every town keeps its own history.
- **Diplomacy** is optional. Wars wear factions down until they make peace, and rivals start new wars. Without it, wars come only from the data and the script.
- **Named NPCs** have traits (greed, bravery, loyalty, honour, ambition), motives (wealth, glory, safety, duty, revenge), memories and grudges.
  - Opinions are timed reasons ("+15: avenged me at old_fort"), so the game can say *why* someone feels a certain way.
  - People age and die. Lords pass titles to heirs, and new people turn up so that no role dies out.
- **History** runs on a calendar.
  - Scripted events happen on their date (historical deaths, wars, decrees).
  - A storyteller paces random trouble (typhoons, riots, bandit risings, earthquakes).
  - A chronicle and legends list record the long run, Dwarf Fortress style.
- **News** spreads at travel speed. A town only knows what has had time to reach it. Rumour picking for innkeepers and newspapers: `rumours_at`.
- **Personality** (optional, `personality`): a few named traits per person (cheerful, hot-headed, talkative, liar, pious...), never opposites, passed on to children; they nudge the core traits, decide what stories people love, how they tell them, who they get on with, and who is tempted to claim a deed that is not theirs.
- **Lineage** (optional, `lineage`): a lineage book of who descends from whom. The long dead leave the agent list for compact records, the continent's past rulers are real ancestors of its people, and blood gives a claim to the extent the line was great (L45): a fief line helps toward low posts, a castle line toward keeping the town it held, a royal line toward the realm (a lord's nearest blood is the heir, a usurper's royal blood weighs with renown, a fallen realm's blood may raise its banner in a restless town still loyal to it).
- **Terrain and biomes** (optional, `terrain`, `biomes`): roads over mountains, through forest or marsh are slower and climbing costs days; high roads snow shut sooner; biomes add what the land gives and say where a people's monsters wake.
- **Weather** (optional, `weather`): climate per region, a simple model or an air-mass sim; snow closes high roads and snows travellers in, storms and floods, harvests follow the warmth.
- **Timed states** (optional, `states`): famine, boom, unrest, war weariness... on towns and sides, each pending, active, then recovering, started by events, weekly checks or the game, changing output, unrest and the wish for war.
- **Lair home and range** (optional, a lair faction's `roam`): lairs raid and prowl only their home range (targets and stops weighed by the places they like), prowling bands pick up finds and meet travellers on the roads, bands too long away turn home, then stray and settle, and bands whose lair was destroyed join kin or make a new lair.
- **Sightings and heralds** (optional, `roam.sight`, `heralds`): towns near a band see it, naming the area and the kind but never the lair, so players triangulate; heralds cry big events in the towns around, and a rising days before it starts.
- **Draws** (optional, `draws`): shrines, fairs, ruins and famous items that pull visitors from towns in reach (by fame, season, state, a relic's state); visitors spend, eat, stir unrest and some stay; named people go and come home; an item's crowd follows its bearer.
- **Hidden places** (optional, `hidden`): places that live but aren't on public maps; nearby towns know something is near, a few people know the way, players learn it, hire a guide, search or stumble on it.
- **Word of mouth** (optional, `gossip`): news goes only where people carry it: armies, caravans, couriers, trade, people moving house, players. Each town has its own talk that cools and is forgotten, great events stay as legends, and every rumour remembers who told whom. A town nobody visits hears nothing. Renown travels with the word, and something huge is known everywhere at once. Retellings drift a little (a name lost, the place moved, the deed grown), some facts stay fixed, and what people cared about becomes a song (a tale) months or years later. Stories have lore tiers (rumour, story, legend, myth): they earn higher tiers by growing, being sung and being liked by those who hear them (their traits, their side), travel further and are never forgotten. A name lost on the way leaves the renown unclaimed until the doer is recognised; impostors may claim it and be found out.
- **Ruin:** a faction marked `ruins` (a giant beast, a great fire) wrecks the towns it beats.
  - A ruined town makes and uses a fraction of normal, its guards are gone, refugees crowd the towns next to it, and it rebuilds over months.
  - A beaten giant leaves remains that flood the nearest market.
- **Dungeons (v2):** mana dungeons hum, leak monsters and break when neglected, and become ancient; beaten, they crumble. Ancient ones never go: they send monsters roaming, and after a boss is beaten a new one is born or a nearby group moves in. Ranks, floors, a transferable claim (the boss is the core), and a spoil from every boss, unknown until identified. A faction can keep opening new ones.
- **Dungeon ecosystems:** with `species` data, every dungeon is a food chain per floor (mana denser deeper down): prey breed, hunters eat, the boss is the top kind. Overhunting, a dead boss or crowding pushes monsters up a floor and out as leaks of that species; crowding adds to the break timer, players `hunt` for harvests, and `ecology(id)` shows each floor.
- **Relics:** special places factions race to hold. Light sides activate them and shield the towns near them; dark sides corrupt them. They can be captured back and forth. A world can tie held relics to its knobs (each one held makes some monster come more often). Goals fire when all are gathered, or when the dark side has enough.
- **Ordinary people** (Songs of Syx style, at the scale of a whole country): every town's population is split into classes from the data (in the Japan demo: peasants, townsfolk, samurai, rōnin, mystics).
  - Each class is happy or not from food (the staple's price), safety, work (a serving class needs a living lord) and the laws. Happiness drives growth, people moving to better towns, crime and unrest.
  - When a town is conquered, part of its serving class is left masterless (samurai become rōnin). In a lawless town a big masterless class marches out as a band and makes a lair.
- **Renown and rising** (optional, `renown` data): every army has a commander and carries named soldiers.
  - After each battle a few men stand out. Someone from the crowd gets a name, or a named man earns more renown.
  - Factions have seats (squad leader, captain, general) that grow with their towns. People rise only into an empty seat, picked by renown; low-born people need more.
  - So a peasant soldier who keeps standing out and surviving can end up leading armies. A renowned commander makes the army fight better, and cutting one down is a great deed.
- **Ambition** (optional, `ambition` data): people who matter wake every few weeks and weigh how content they are with their lord.
  - The unhappy defect to the enemy with their followers and some men. A town keeper may betray their town, or, if famous enough while the caste system is open, keep it and found a faction of their own.
  - A renowned commander may claim a realm whose lord died with a weak heir. A risen commoner can be adopted into a noble house. Free fighters with renown take service.
  - **Mobility** sets how open the caste system is: war opens it, peace and laws (a sword hunt) shut it. Deeds feed a house's renown, and children start with some of it.
- **Who has heard of whom:** renown is known by region. A deed is known in full where it happened and spreads along the roads week by week, less the farther it goes. `renown_at(person, place)` answers "have the people here heard of them?", players included.
- **Seals and passes** (optional, `seals` data): rights a faction grants one person: pass its checkpoints, trade at better prices, travel where their class is kept from (foreigners near the ports), or use its shut waystones. Earned by renown, money or service, lost by changing sides, sometimes forged and caught.
- **Stories:** the world picks its own best stories (a nobody who became a lord, a turncoat, a warlord, the last of a house, fate turned by players), ranked by rarity, for the chronicle and for what people in a town can tell.
- **Risings** (optional, `risings` data): a monster people (trolls in the continent demo) wakes in caves all over. Every band killed makes the rest angrier; after the first few die they unite under a warlord, and hosts march on the towns, sacking one after another until the warlord falls.
- **Feelings between nations:** each realm can hate one nation and like one (random each world if you like), which changes war, peace and targets.
- **Happenings** (optional): festivals and fairs on their dates; fires, floods, droughts, plague, quakes, accidents, murders, baby booms and harvests at random, some spreading. Each changes food, prices, mood, people, guards or treasuries.
- **Meetings:** people get a name when players (or anyone special) deal with them: small meetings add up, a big one names them at once. A named officer who fights beside a famous hero earns renown and can be promoted for it.
- **Feats and epithets:** renown is the number; feats are the list of what someone did; epithets ("slayer of ...", "frontiersman") are earned by feats.
- **Fate** (optional, `fate` data): events the world is heading for, each with a date and a rarity tier. If what they rest on breaks, or players push against them, they waver (an omen) and can be turned aside. A golden fate takes a great deal to turn.
- **What changed while you were away:** `history.story_at(place, since_day)` and `history.people_story(place, since_day)` give a player arriving somewhere the events and people's stories since a day. Major events are kept for the whole game.
- **Named people from the crowd** (the Dwarf Fortress rule: most people are numbers, only notable ones get a record). A few people per town are promoted, more when an event needs an actor (a band's leader).
  - They marry, have children who carry the father's house (lineages), age, fall ill, die and leave money and things to their heirs.
  - They act on their class and traits: the masterless take service or sell their swords as mercenaries, the desperate turn outlaw or leave, people of a banned class flee.
  - At the cap, the least remembered fade back into the crowd.
- **Laws** per kingdom (tax, recruiting, crime, class flows, bans): lords pass and repeal them as things change (at war: conscription; crime: curfew; masterless men: hire them or hunt their swords; mystics: ban magic, unless the faction refuses).
- **Notable items** (famous blades, charms): made where blades are forged or by mystics, carried by named people (they fight better), inherited, looted, lost. Each keeps its history.
- **Anti-snowball** (optional rules): a kingdom holding many towns finds its conquests restless, and they can revolt back, even to a faction that had fallen.
- **Auto-Life Lite** (a profile for small games, docs/15-lite.md): `LifeWorld.lite(config)` is the same engine with small defaults (no map, only the parts a game gives data for). It adds a reaction table (event kind → mood and opinion changes, with trait conditions and how alike two people are), mood with timed reasons, opinions that refresh instead of stacking and are capped, bonds by thresholds, capped memories, an optional leave rule, a talk-line picker, and public calls so a game never touches `world.s`. Its clock is one engine hour per tick, at the game's own `hour_seconds`. `tools/export_lite.sh` copies it into a game.
- **Plans:** a faction works through dated steps (take this place, then that one), waits and recruits when too weak, and races others for each step.
- **Ambushers and patrols:** bandits lie in wait on roads; kingdoms walk men between their towns.
- **Sliders** for world settings (more raids, faster dungeons, deadlier fights); **reputation** per player with each faction; a **change list** per region for multiplayer servers.

### The example that drove the design

Goblins take an empty fort. They need food and ore, so they raid the iron mine until it falls. Iron and everything made from iron gets dear in the region, and the price spreads at travel speed. The town can't spare enough guards, so it posts a contract, and the king refuses to help because the war comes first. A sell-sword captain takes the job once the reward is high enough and clears the fort. The mine recovers over 12 days, and prices settle over the next months.

This happens without any script in `tests/data/fantasy_vale.json`, and the tests check every step. In the Japan demo the same thing happens with rōnin at the ruined Gassan-Toda castle and the Izumo tatara iron works.

## Folder

```
addons/auto_life_world/   the add-on (copy this folder into a game's addons/)
  life_world.gd           LifeWorld: the hub. Clock, events and news, watchers (online hand-off), save/load
  life_map.gd             LifeMap: places, links in travel days, routes, closable links
  life_economy.gd         goods, markets, workshops, seasons, prices, background trade
  life_sites.gd           mines and works: produce, raided, overrun, collapse, recover
  life_factions.gd        kingdoms, lairs (eat, raid, craft, fence, buy), groups, battles, sieges, allegiance, diplomacy
  life_contracts.gd       threats and the response ladder; the job board (NPCs and players)
  life_agents.gd          named NPCs: traits, motives, opinions, memory; merchants, hunters, lords
  life_history.gd         calendar, script, storyteller, aging, heirs, chronicle, legends, town histories
addons/auto_life_world/life_dungeons.gd   dungeons, nests, dungeon makers
addons/auto_life_world/life_ecology.gd    dungeon food chains (species, floors, crowding, hunting)
addons/auto_life_world/life_plans.gd      planner factions, ambushers, patrols
addons/auto_life_world/life_people.gd     population classes, happiness, crime, bands; named people, families, heirs
addons/auto_life_world/life_laws.gd       laws per kingdom, passed and repealed by lords
addons/auto_life_world/life_items.gd      notable items with owners and histories
addons/auto_life_world/life_renown.gd     renown, seats, commanders, soldiers who stand out
addons/auto_life_world/life_ambition.gd   ambition, defection, betrayal, founding, claims, adoption, mobility
addons/auto_life_world/life_seals.gd      seals and passes held by one person, checkpoints, kept classes
addons/auto_life_world/life_stories.gd    story sifting: the rarest stories, ranked
addons/auto_life_world/life_risings.gd    monster risings: bands wake, fury builds, they unite under a warlord and march
addons/auto_life_world/life_happenings.gd festivals, fires, plague, harvests... on dates and at random
addons/auto_life_world/life_meetings.gd   faces named by meetings; renown for helping heroes
addons/auto_life_world/life_fate.gd       fated events with rarity tiers that the world and players can turn
tests/run_health.gd       runs a world for years on several seeds and fails on collapse
addons/auto_life_world/life_relics.gd     relics: hidden, found, attuned, poisoned, destroyed; seekers; effects
addons/auto_life_world/life_draws.gd      draws: places and items that pull visitors (pilgrims, traders, seekers)
data/japan_1866.json      historical example (real 1866 domains and people)
tests/data/fantasy_vale.json  the test world (goblins, iron mine, civil war)
tests/test_auto_life_world.gd 95 checks (see below)
tests/run_demo.gd         prints the Japan demo: price table, events, chronicle, legends
tests/run_vale.gd         prints the fantasy world day by day
tests/bench.gd            time per part
tests/fingerprint.gd      a hash of a whole run's save: speed work must keep it the same (same world, bit for bit)
addons/auto_life_world/life_paths.gd      big-map routes: A* with landmarks, repair instead of clearing (docs/22)
addons/auto_life_world/life_detail.gd     distance detail: far regions run every few days (docs/22)
addons/auto_life_world_online/life_online.gd  optional node: which travellers a game shows near a player, and where
tests/test_paths.gd, test_detail.gd       big-map routes, distance detail, online hand-off, danger
tests/test_review_fixes.gd               regressions from the PR #7 review (detail catch-up, hand-back, danger cache, LifeOnline)
tests/bench_paths.gd      route speed on a made-up map of N places
tools/make_japan.py, make_vale.py   build the world files (edit these, then re-run)
tools/make_continent.py   the random continent: land, towns, realms and 500 years of history from a seed -> worlds/continent/
docs/                     how it works, data format, using it in a game, references, NPC assets, town prompt, 08 renown and scale (design), 22 paths and detail at scale
```

## Using it

```gdscript
var world := LifeWorld.new(LifeWorld.load_json("res://data/my_world.json"))
world.advance(1)                 # one in-game hour; call once per frame or on your game clock
world.economy.price("osaka", "iron")
world.contracts.contracts_at("matsue")            # job board for the UI
world.contracts.accept(contract_id, "player_1")
world.report_lair_cleared("gassan_toda", "player_1")   # the player won on screen; pays them (contract_paid signal)
world.history.town_history("aizu")
var save := world.to_bytes()    # exact: the same future after world.from_bytes(save)
# JSON.stringify(world.to_dict(), "", false, true) is readable, but Godot reads back about a third of decimals 1 digit off, so a long game drifts
```

See `docs/03-using-in-a-game.md` for showing NPCs near players (watchers, `show_group`, `hand_back`), LimboAI brains, and multiplayer servers.

## Tests

The tests run on a local copy, not on the share (RULES.md 8):

```
bash test_local.sh                      # all checks
bash test_local.sh tests/run_demo.gd world=japan_1866 days=900                        # the historical example
bash test_local.sh tests/run_health.gd world=continent days=1095 seeds=1300,1,2       # the random continent, 3 years
bash tools/run_batch.sh && python3 tools/batch_report.py runs/latest                  # 10 runs with 100 simulated players, saved as tables
bash test_local.sh tests/run_health.gd days=1095 seeds=666,1,2                          # 3 years of Japan on 3 seeds, fails on collapse
bash test_local.sh tests/test_paths.gd && bash test_local.sh tests/test_detail.gd && bash test_local.sh tests/test_review_fixes.gd   # paths and detail at scale (docs/22)
bash test_local.sh tests/bench_paths.gd places=20000 search=astar                       # route speed on a big made-up map
```

`tests/test_auto_life_world.gd` checks:
- The goblin story, every step.
- A player taking and finishing a contract.
- Smart goblins fencing and buying magic.
- Sieges before towns fall, and no town flipping back within 15 days.
- Town histories.
- Save and load giving the same future.
- A year of Japan, with its scripted deaths and successions.
- No game words inside the engine code.

**Status, 2026-12-06:** 313 passed, 1 failed (the calendar-cache check, in calendar code another chat is changing right now).

**Three years on its own:** a 140-place world with people, laws and items runs three years on three seeds with no collapse, about 0.25 s per game day headless.

**Speed, on this PC (headless):**
- The random continent (125 markets, 179 places): about 0.13 s per game day with a few hundred named people, and about 0.27 s with **30,000 named people** (step 4, 2026-12-07; measure with `tests/bench.gd world=continent named=30000`). The economy is about 95 ms of it; hourly movement about 4 ms.
- Speed pass (2026-12-09): about 1.5–1.8x faster on full runs with players, with exactly the same results (checked with `tests/fingerprint.gd`: 120 and 400 days on the continent, 120 and 300 days on Japan, the same hash before and after). Per game day without players: the continent 194 → 121 ms, Japan about 195 → 135 ms. What changed: the route finder uses a heap; happenings are indexed by the event they follow (they were all checked on every event); each market's fixed facts are worked out once and its day's numbers in one pass; merchants ask about news and travel rights once per place.
- How it stays cheap at that size: people decide on wake days, quiet people (no renown, post or family) are looked at every 4th look, lookup lists by faction and role are rebuilt once a week, renown fades once a week, and old events go to an archive file (`set_archive`) instead of staying in memory.
- With 30,000 named people a save (`to_bytes`) is about 28 MB and takes under a second; the world uses about 220 MB of memory.
- The historical example (28 markets): about 2 ms per in-game hour.
- Fine for a world server. For single player, run it on a thread or split the day across frames.

## Controls

The add-on reads no input at all, so `../controls.md` does not apply to it. Any viewer or debug screen built on it later must use named Input Map actions with keyboard and pad defaults, never hard-coded keys.

## Words

Event lines in the code are test text, and names in the data are PLACEHOLDER, apart from real historical places and people in the Japan demo. The game writes the real words.

## Optional bridges and the demo

Three small add-ons, each optional (the main add-on never needs them):

- **`addons/auto_life_world_limbo/`** (needs [LimboAI](https://github.com/limbonaut/limboai) 1.8+): when a player is near, the game shows an A-Life person and a behaviour tree runs them.
  - `LifeBrain` fills the tree's blackboard from the person's A-Life record each time it thinks. That covers their motives, danger at their place, how known they and the player are there, whether they hold a pass, and the A-Life world itself.
  - The tasks `BTLifeMotive`, `BTLifeCheck`, `BTLifeTravel`, `BTLifeAskSeal` and `BTLifeSay` act through the A-Life, so what the NPC does in the scene is what the living world remembers.
  - `LifeTrees.townsperson()` is a ready-made tree: flee danger, greet a player they've heard of, get a pass, go where the money is, go home.
- **`addons/auto_life_world_console/`** (uses [Limbo Console](https://github.com/limbonaut/limbo_console) when it's there; works without it):
  - Commands: `al_date`, `al_advance`, `al_town`, `al_who`, `al_stories`, `al_since`, `al_fates`, `al_push`, `al_risings`, `al_heard`, `al_seal`.
  - Each is also a plain method returning text, so a game's debug screen can use it.
- **`addons/auto_life_world_dialogue/`** (for [Dialogue Manager](https://github.com/nathanhoad/godot_dialogue_manager) 4.x; has none of its code): `LifeTalk`, one per conversation, is passed to Dialogue Manager as extra game state (`talk.states()`).
  - `.dialogue` lines read the living world: `talk.opinion()`, `talk.why()`, `talk.remembers()`, `talk.known_here()`, `talk.player_title()`, `talk.has_right("trade")`, `talk.news(0)`, `talk.heard_how(0)` (who brought it, with word of mouth), `talk.as_told(0)` (the news as told here, maybe wrong), `talk.tale(0)` (songs sung here), `talk.changed(0)` (what happened here since the player was last here), `talk.job(0)`, `talk.fate_text()`.
  - And change it: `do talk.meet("talk")` (a face from the crowd gets a name after enough talks), `talk.feat(kind)`, `talk.like(15, why)`, `talk.remember(text)`, `talk.take_job(0)`, `talk.push_fate(id, amount)`.
  - Run the changes where the world lives (the server); clients only show lines. Every word comes from the game's `.dialogue` files or the world data.

**The demo** (`demo/`): the random continent running live, with one shown townsperson driven by `LifeTrees.townsperson()`, a sample talk (`demo/dialogue/townsperson.dialogue`, all PLACEHOLDER), and the console (press ` to open it).
- `bash demo/setup.sh` builds a runnable copy in `~/.cache/auto-life-demo` and opens it. `bash demo/setup.sh check` runs the headless checks instead.
- LimboAI, Limbo Console and Dialogue Manager are MIT-licensed third-party code. They are not in this repo: `setup.sh` copies them in from the owner's AssetLibrary, or from `ASSETS=/path`.

