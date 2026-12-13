# How Auto-Life works

Plain words, no code. Numbers in brackets are the defaults; every one can be changed in the data file.

## 1. Two layers

- **Offline (this add-on):** the whole world as numbers. Places on a travel map, stocks and prices, groups walking roads, fights settled by dice, lairs eating, towns deciding, people ageing. It runs on one machine (the host or world server) and knows everything.
- **Online (each game):** the few NPCs near a player, shown for real with models, animation and a LimboAI or Beehave brain. The game asks the add-on what is near a player, shows it, and when the fight or visit is over hands back what is left.

This is the S.T.A.L.K.E.R. idea: online is just a closer look at offline. There is one truth, the offline record, and the game never keeps its own second copy.

## 2. Time

- One step is one in-game hour. Every hour, groups move and hostile groups standing in the same place fight.
- Once a day, at hour 0, the parts run in this order:
  **history** (script, storyteller, new year) → **economy** → **sites** → **factions** (diplomacy, recruiting, war, sieges, allegiance, lairs) → **contracts** → **agents**.
- The calendar comes from the data. The Japan demo starts on 1866-03-01 and uses 12 months of 30 days, with seasons by month.

## 3. Economy

Each market (a town or village) has a stock of every good it deals in.

Each day a market:
1. Makes goods (fields, nets, forests), scaled by season. In the demo, rice is 2.4× in autumn and 0.4× in spring.
2. Runs its workshops. A workshop turns inputs into outputs only as far as the inputs are in stock: no iron, no tools.
3. Uses goods (people eat, wear and build), scaled by season and by war. A town at war wants more weapons, rifles and food.
4. Re-prices every good.

**Price** compares the stock with what the town wants to keep. That target is a day's use × "days of cover" (20 by default, 200 for rice, because granaries hold a year).
- Half the target: the price is about 1.6× normal. Double the target: about 0.6× normal. It stays between 0.35× and 5×.
- Made goods never sell below what their inputs cost, so dear iron makes dear tools and blades.
- Prices move only 15% of the way each day, so a shock takes days to show and weeks to settle.

**Goods move two ways:**
- **Background trade** (porters, pack horses, coastal boats): between every pair of markets within 16 days, goods flow from cheap to dear. The bigger the gap, the more flows, and long routes carry less. A shipment takes the travel time to arrive. It stops between factions at war, past a lair or a fallen site, into or out of a besieged town, and over a closed link (a typhoon, or winter ice on the northern sea).
- **Named merchants** pick the best trade they know of, buy, travel and sell. They avoid roads they have heard bad news about, more so if they are cautious. They can be robbed. A robbed merchant remembers who did it and may put money on a bounty.

**What the player feels:** iron prices in Osaka rise every winter, because ice closes the Japan Sea route from Izumo. They rise again when Chōshū's war cuts the road. Nobody scripted either; both come from the map and the rules.

## 4. Sites

A site (a mine, works or fishing ground) makes goods each day and sends them to its town. It has four states:
- **open:** it works. A raid damages it for a while and kills some workers.
- **overrun:** it fell to a lair after being raided twice within 10 days. It makes nothing for its town, and the lair takes a share of what it makes.
- **collapsed:** a disaster (cave-in or earthquake) stops it for a set number of days.
- **recovering:** after it is freed or rebuilt, output climbs back over its recover days as workers return.

## 5. Lairs: what monsters and bandits do

A lair is a camp of a monster or bandit faction at a fort, ruin or wild place.

- **They eat.** Every member needs goods every day: goblins need food and ore, rōnin need rice and iron.
  - Fed lairs grow, up to a cap. Starving lairs shrink, and at the end they scatter.
  - Hunger makes them raid. They pick the target with the most of what they want, weighed against how far away it is and how well it is guarded. The hungrier they are, the less they care about guards.
- **They take over** a site they keep raiding, then live partly off it.
- **What they do with loot** is set per faction:
  - **crafts:** stolen ore becomes crude blades. Gear makes the lair stronger per member, so a lair nobody deals with keeps getting more dangerous. This is the raider goblin.
  - **fence:** spare loot is sold at a black-market town (stolen goods turn up for sale there, which is a clue for the player), and the lair gets money.
  - **buys:** the money is spent on things: magic for smart goblins, rifles for rōnin bought through Nagasaki or Shimonoseki.
  - **caution:** a smart faction weighs guards more and picks weaker targets. A reckless one raids anything when hungry.
- **Full lairs swarm:** a band leaves to found a new lair nearby, so the problem spreads if it is ignored.
- **Home and range** (optional, faction `roam`): a lair keeps to its range. Raids pick targets within `range_days` of home, and with `site_weights` they are weighed by the places it likes (water, fields, roads), with some chance in the pick. Prowling bands wander the range a few stops, pick up what they find, fight whoever they meet on the roads and come back. A band out too long turns home (`turn_days`); if the road is shut it waits; past `return_days` it strays and settles a new lair or scatters. A band whose lair was destroyed joins kin or makes a new lair. Towns near a band see it: a `sighting` names the area and the kind, never the lair, so players find the lair by putting sightings together. Heralds (data `heralds`) cry big events in the towns around, and a rising some days before it starts.

The same rules give very different monsters. Tune needs, crafts, fence, buys and caution in the data, and you get mindless raiders, a goblin trading clan, or rōnin arming themselves with Western rifles.

## 6. Threats and the response ladder

Each day every town looks at its own place and the sites it cares for. A raid there, or a fallen site, makes a **threat** against the lair behind it. The town **guesses** how strong the lair is, and the guess can be 30% off either way.

1. **Guards.** If half its guards are clearly enough, the town sends them. It is weaker until they return.
2. **Contract.** If the guards aren't enough, it posts a job on its board: a reward and a minimum strength.
   - NPC mercenaries weigh the money. Adventurers weigh fame, and their grudges against that faction.
   - Weak heroes can't take a job far above them, and brave ones stretch a little.
   - A player can take it too.
   - Unanswered, the reward climbs about 6% a day, plus more for every new raid. Robbed merchants add bounties.
3. **Lord.** If the job is still unanswered after 8 days, the town asks its lord.
   - The lord may send an army from his town nearest the trouble.
   - He may also refuse: not enough men, not worth it, or the war comes first, which is likely if he isn't loyal and is at war.
   - After a refusal the town asks again 12 days later.

A failed attempt teaches the town: the guess goes up, and so does the reward. Whoever clears the lair is paid, including a player who never took the job (bounty style). Heroes gain fame, money and memories, and the lord's opinion of them goes up.

## 7. Kingdoms, sieges and towns changing sides

- Kingdoms recruit men from their towns every day. They march when the lord's ambition and the odds say so. Armies rest between campaigns (12 days, or 20 in Japan).
- **Sieges, not instant captures.** An army sits down outside a town for its fort value × 5 days (6 in Japan).
  - The garrison goes hungry and the besiegers fall sick. No trade gets in or out, so prices in the town climb.
  - The owner can send a relief army.
  - At the end the town either surrenders (if the garrison is hopeless and the town isn't stubborn) or is stormed.
- **A town just taken is not attacked again for 20 to 30 days**, so towns don't flip back and forth.
- **Changing sides without a battle**, checked every 10 days:
  - **Defection:** most of the towns around it, by size, are held by an enemy of its owner. Its people go over. The more pressure, the likelier.
  - **Betrayal:** the same, but the trigger is the town's leader, if that person has little loyalty and honour.
  - **Revolt:** the town is held by someone who isn't its true lord, and it is unhappy from raids, sieges or hunger. It rises and goes back.
  - **Stubborn** towns (0 to 1) almost never defect and never surrender. They hold out alone while everything around them changes. That's Aizu in 1868.
- **Town history:** every change of hands is kept per town (date, new owner, old owner, how), after the town's lore lines from the data.

**Real-life model (the Boshin War, 1868–69).** These come from general history, not checked against a source this session:
- After the battle of Toba–Fushimi, many western domains went over to the court within weeks. The Tsu domain famously switched sides during the battle itself, and Yodo shut its castle gates on the retreating shogunate army.
- Aizu stayed loyal and was besieged for about a month before it surrendered. Nagaoka fought on too.
- Sendai led the Northern Alliance, then gave in.

So most towns flip by pressure and leaders, and only a few flip by storm.

## 7b. Ruin, and towns that start broken

- A faction marked `ruins` (a giant beast, a great fire) wrecks a town it beats:
  - Its market makes and uses 20% of normal, climbing back as it rebuilds (240 days in the demo).
  - Guards are nearly gone, and goods in stock are mostly lost.
  - The towns within 2.5 days take in refugees and use more for a while.
- A giant beast that is beaten leaves its remains in the nearest market, which makes them cheap there: scholars, armies and the court all want them.
- A town can start the world ruined (`start_ruined`), when the world starts on the day it was attacked.

## 7c. Dungeons, plans, ambushes (from the first library)

- **Dungeons:**
  - Dungeons v2 ([12-dungeons.md](12-dungeons.md)). Two kinds: a **mana** dungeon (v1 "artificial") crumbles away when its boss is beaten; an **ancient** one (v1 "real") never goes.
  - The boss is the core: it holds the dungeon's claim, which can be handed on (`transfer_claim`), but only to monsters (L40; `claim_kinds` lets a game add a monster-type player or NPC).
  - While a monster holds it, neglect builds, faster at higher rank. Near the line the dungeon hums and a few monsters leak out; at the line it breaks (a flood, a spread, the boss walking off, or a game's own kind). A broken mana dungeon is ancient from then on, and can break again.
  - Players and heroes push neglect down by clearing floors and beating the boss. Every beaten boss leaves a spoil (item, curse, buff, debuff: the game's data), unknown until a reveal (`identify`).
  - An empty ancient dungeon gets a new boss after some days, unless a nearby monster group moves in first. Its monsters roam the nearby places while its boss lives.
  - The game says when a boss is beaten; the world does the rest. In the demo (PROPOSED ranks), Cracked Hill outside Aomori is ancient (C, 3 floors) and the Osaka dungeon is mana (D, 2 floors).
- **Plans:** a faction with a plan works through its steps in order. On or after each step's date, if it is strong enough, it sends a team to take the place: walking in, sneaking in, or fighting whoever holds it. Too weak, it waits and buys recruits. Others can get a step first.
- **Ambushers** lie in wait at road spots and jump hostile travellers, caravans included. **Patrols** walk a kingdom's men between its towns and meet raiders on the way.

## 7d. Relics

- A relic is a special place. It can be hidden, known, found, activated (held by a faction), or corrupted (held by a dark faction). Some games may also allow destroyed.
- Factions that seek relics send teams. They beat whatever guards it (keepers, a lair, or the current holder's ward) and take it: a light side activates it, a dark side corrupts it.
- Each state pushes world numbers. Goals fire when enough relics are held.
- A world can say relics are never destroyed (`no_destroy`), and tie their states to knobs (more relics held, more of some monster). Where hidden relics are can live in a DM-only overlay (`secret/dm.json`).

## 8. Wars and diplomacy

- Wars come from the data (`wars` at the start) or from the script on a date. Without a `diplomacy` section they never start or end on their own.
- With `diplomacy`:
  - A war tires both sides. After `peace_after_days`, the chance of peace grows every day.
  - Factions with `rivals` may start a war when one is clearly stronger and its lord is ambitious.
- So a world can be at peace for years, have a civil war that burns out, or have rivals that keep flaring up.

## 9. People

- **Notable people** are the only ones with full records (the Dwarf Fortress rule). Everyone else is a number in a market or a garrison.
- **Traits:** greed, bravery, loyalty, honour, ambition. **Motives** are worked out from traits and circumstances: wealth, glory, safety, duty, revenge.
- **Opinions** are lists of timed reasons, not one number (the Crusader Kings rule), so the game can show "+10: cleared gassan_toda (2 years)".
- **Memories:** the last 30 things that happened to each person.
- **Ageing:** past old age (55) the chance of dying rises every year. A lord's title goes to the named heir, or to a new PLACEHOLDER heir.
- **Floors:** if a role (merchant, mercenary, adventurer) falls below its minimum, new people appear. The world never empties, which is the Ultima Online lesson.

## 9b. Ordinary people, laws and items (2026-12-04)

Research behind it: docs/04-references.md, "Living worlds at scale".

- **Classes, not crowds.** Every town keeps a count per class (data `people.classes`). A town is looked at once a week, and the towns are spread over the week, so the daily cost stays flat.
  - Happiness per class: food (the staple's normal price against today's), safety (unrest, ruin, siege), work (a class that `serves` needs a living kingdom over it), plus each law's `happy`. It moves 30% of the way each look.
  - Happy classes grow, unhappy ones shrink, and very unhappy ones send 3% a week to a happier town nearby.
  - Unrest follows the town's mean happiness, and crime adds to it.
- **Crime** = for each class, its share × its `crime` × its unhappiness, × the laws' crime factor, ÷ (0.5 + how well guarded the town is). A crime wave is news at most once every `crime_news_days`.
- **Masterless men.** When a town changes hands, `lost_on_conquest` of a serving class moves to its `unemployed_to` class. In a town with crime over the band's `crime` and more than its `at` of them, half march to a wild place nearby and make a lair of the band's faction, led by a newly named person.
- **Named people** come from the classes: up to `per_town` at random, and more when an event needs a name.
  - They marry within their town (or a partner is named for them), have children of the father's house, come of age at `adult_age`, and die of illness (`death`, `death_child`) as well as old age.
  - The eldest living child inherits money and items, else the spouse.
  - What they do: see README. At `max`, the least remembered one fades (state `faded`).
- **Laws.** Every `law_every` days each kingdom's lord looks at its situation (war, peace, crime, unrest, poor, masterless, banned) and scores each law's `wants` against it, tilted by the lord's traits. It repeals a law that fits badly, or passes the best one over the bar (up to `max_laws`; `opposes` swaps one out).
  - Laws scale tax and recruiting in the kingdom's towns, crime and unrest, move people between classes (`flows`), and ban classes (`bans` vs a class's `banned_by`).
- **Items.** A town that makes a kind's `made_with` good, or a named person of its `made_by_class`, sometimes makes one. It goes to the most famous named person there with a fitting role, or to the lord. Owners are stronger by its `power`. It passes to the heir on death, goes to whoever beat its owner, or lies where they fell. Each keeps up to 20 lines of history.
- **Anti-snowball.** `overextension_free` and `overextension_unrest`: each town a kingdom took from someone else gets more unrest a day the more towns it holds. `revive_fallen`: a restless town can revolt back to its true lord even if that faction had fallen, which brings the faction back.

## 10. History and the storyteller

- **Script:** events that must happen on their date. The Japan demo has the Satsuma–Chōshū alliance, the war of July 1866, Iemochi's death on 1866-08-29 (Yoshinobu takes over), the peace of October 1866, the Emperor's death, power returned to the court, Ryōma's death, and the war of January 1868.
- **Storyteller:** each calm day builds tension, and when it is high enough something happens: a typhoon, a rice riot (only in towns where rice is dear, at most once in 90 days per town), a rōnin rising or an earthquake. Then the tension drops. This is the RimWorld idea: drama is paced, not left to chance alone.
- **Seasonal closures:** the northern sea routes close in winter.
- **Chronicle:** major events, plus a summary every new year (who holds what, how many lairs, how many notable people are alive). With the legends list it can be read back like Dwarf Fortress legends mode.

## 10b. Demo worlds

- **The random continent** (`worlds/continent/`, made by `tools/make_continent.py`): see its README.
- **A game's own world** lives in that game's project and is loaded with `LifeWorld.load_world_dir(dir)`. The owner's Japan setting is one; its notes are kept outside this repo.

## 11. Two worked runs (headless, this PC)

**Fantasy valley** (`bash test_local.sh tests/run_vale.gd days=150`):
- **Day 8:** goblins take the fort.
- **Days 10 and 14:** they raid the mine, and it falls.
- **The following weeks:** iron in Ironford rises from 10 to about 40, and tools from 18 to about 48. Kingsreach feels it later, at travel speed.
- The goblins forge the stolen ore into blades, and get stronger.
- The king refuses to help ("the war comes first"). The captain takes the job once the reward reaches his price, clears the fort and is paid.
- **About 12 days later:** the mine is working again. Prices take about two months to settle.
- Meanwhile the civil war runs on: sieges, surrenders, one defection, then peace.

**Japan 1866** (`bash test_local.sh tests/run_demo.gd days=900`):
- The scripted history happens on its dates.
- Chōshū and the shogunate besiege and take Shimonoseki, Hamada, Matsue and Nagasaki.
- Rōnin bands rise in the hills. Most starve where nobody feeds them; the Gassan-Toda band raids the tatara works and is cleared by Matsue's guards or the lord's men.
- Typhoons close sea lanes, winter ice cuts Izumo's iron to Osaka, and Edo riots over rice.
- In 1868 Satsuma and Tosa join the war, and towns around the Inland Sea change hands.
