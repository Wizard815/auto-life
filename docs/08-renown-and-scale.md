# 08: Renown, rising, and a bigger world (design, PROPOSED)

The owner (2026-12-06): "one soldier to get enough renown to change the world if it happens so", like real Japan, with NPCs acting on their own across generations, from whole factions down to one person.

Research was done on 2026-12-06 by two research helpers. Each point keeps its source. Where something comes from memory and not from a page, it says so. Parts A to E and G, and story sifting, are built (see the order of work at the end). Part F's scale work is next.

## 1. What the engine does today, and the gap

| Today | Gap for "one soldier changes the world" |
|---|---|
| Fame: +1 per contract, +2 per dungeon boss, +0.1 small deeds | Fame unlocks nothing. No ranks, no posts, no land for deeds |
| Armies are a strength number | No soldiers inside them, and no commander. Nobody can stand out in a battle |
| Lords come from the script or from heirs | A low-born person can never be given land or a post, start a house, or take a domain |
| Town allegiance flips (defection, betrayal, revolt) | Single people don't defect with their followers |
| Named people: promoted from classes, families, heirs, at most 450, fading at the cap | Most named people are made at random, not by something they did. The cap is low |
| News spreads at travel speed (`rumours_at`) | Nobody keeps track of who has heard of whom |
| One pass a day over everyone | Fine for 450 people. It won't hold tens of thousands |

## 2. What others do (what to copy)

**Real Japan (Wikipedia: Toyotomi Hideyoshi, Ashigaru, Gekokujō, Kondō Isami):**
- Hideyoshi went from an ashigaru's son to sandal-bearer, then got noticed for deeds (the Sunomata fort, winning over Mino lords).
- He took a new name, Hashiba, and was given three districts and a castle. He won the war that followed his lord's death.
- He was adopted into the Fujiwara and made kampaku, the first commoner to hold it. His heir lost everything at Sekigahara.
- **Gekokujō**, "the low overthrows the high", was normal in the Sengoku period. The 1588 sword hunt and the Tokugawa then shut the caste system.
- In 1866 it is cracking open again: Kondō Isami, a farmer's son, was adopted into a sword school and made a hatamoto in 1867.
- **The rule:** a deed gets you noticed by a patron, then comes a new name, then land, then adoption into a house, then a title. Chaos opens the caste system, and the winner shuts it behind him.

**Shadow of Mordor / Shadow of War, the Nemesis system** (gamesradar; shadowofwar wiki; GDC 2018):
- Ranks are a fixed set of slots. A grunt rises only when a slot is empty and after a notable event: killing the player, a feast, a duel, an ambush, a trial, or betrayal.
- When a warchief dies, his captains fight for the seat. A promotion gives a title and a visible change.
- This is the main guard against everyone rising.

**Mount & Blade II: Bannerlord** (gamerguides; gamebanshee dev blogs; TaleWorlds patch notes):
- Renown fills a tier ladder (50 / 150 / 350 / 900 / 2,350 / 6,150). Tiers unlock party size, companions, mercenary contracts and vassalage. Tier 4 can found a kingdom.
- **Influence** is a second currency you spend: calling lords to an army, keeping it together, and voting.
- An AI clan votes on its own interest, how much influence it can spare, whether the vote can win, and how it feels about the proposer.
- A ruler can raise a companion to a noble clan.
- Notables in each town supply recruits by relation, and their power sets troop quality.

**Total War: Three Kingdoms** (PC Gamer; Total War wiki):
- Each character's satisfaction comes from traits, relationships and the leader's standing.
- Unhappy officers leave and **take their retinue**, sometimes to the enemy.
- Faction prestige caps how many generals and court posts it has, so ambitious men compete for seats.

**Crusader Kings 3** (Prima; dev diaries 104 and 152):
- Personal prestige dies with the person; dynasty renown carries on and gives heirs a head start.
- Landless adventurers sell their swords, build power, then claim land.
- AI personality sets how often a character even tries something (energy), and how much stronger it must be before it starts a war (rationality).

**Battle Brothers / Wildermyth / Kenshi** (their wikis):
- Fixed renown per deed (Battle Brothers: battle +5, contract +25, ambition +100), with a capped payoff.
- Legends retire and teach the next generation (Wildermyth).
- Skill grows by use, slowest at the start (Kenshi).

**Warhammer:**
- Total War: Warhammer lords and heroes rank up from battles, auto-resolved ones included.
- Warhammer 40K: Gladius, the turn-based 4X, has plain unit experience, with no NPC careers.

**"The Elysium game" (to check, L20):**
- Disco Elysium: inner voices, hand-written NPCs.
- Conquest of Elysium 5: a world of roaming factions, where commanders are rare and come from events.

**Building big simulations:**
- **Dwarf Fortress (wiki: Historical figure):** most people are counts, and a creature becomes a figure when something touches it. History is one event log, and Legends reads from it.
- **STALKER and level-of-detail AI** (Brom et al. 2007): there are steps of detail between "real" and "numbers", and whole groups can be simulated as one.
- **Talk of the Town** (Ryan 2015): people pass on, misremember and forget what they know, by how much it matters to them.
- **Story sifting** (Ryan's thesis 2018; Felt 2019; Winnow 2021; Kreminski 2022): run the world, then pull out stories with patterns over the event log ("a nobody is promoted, leads a win, takes a title"), and rank them by how rare they are.
- **Utility AI** (Dave Mark, GDC) is the cheapest way for thousands of people to decide. A GOAP planner (Orkin, F.E.A.R.) costs more, so use it only for people near players or important ones.
- **Performance** (memory, plus "Egocentric AI" on Game Developer): wake each person on their own day, not every day. Store people as columns of numbers, not one dictionary each. Demote the forgotten.

## 3. The design: six parts

All of it comes from the data, as always: Japan's ranks are ashigaru, kumigashira, samurai, hatamoto, daimyō; another game's could be soldier, sergeant, knight, baron, king.

### A. Renown and a ladder of posts (Bannerlord ladder, Nemesis slots)
- **Renown per person**, from deeds at fixed values (data `renown.deeds`): standing out in a battle, killing a commander, holding a breach, a contract, a dungeon boss, a duel, saving a lord. Old renown fades slowly; legends don't.
- **Posts per faction**, from the data: `posts: [{ id, rank, per_towns / count, needs_renown, needs_class, gives: { command, land, title } }]`. The number of seats grows with the towns a faction holds (Three Kingdoms' prestige cap).
- **You rise only into an empty seat.** Seats open through death, defection, disgrace, or a new town taken. That is the guard against everyone rising.
- **The patron gate:** a seat is filled by its holder's lord, who picks from people in his service by renown, opinion and loyalty. A low-born person can only be picked when the class rules allow it (part D).

### B. People inside armies (the soldier who stands out)
- Every army gets a **commander** (a named person; if none is free, one is promoted from the faction's serving class).
- After each battle, roll a few **standouts** from the army's men: more for a big or close fight, and more for the winners. A standout is a named person made from the crowd (Dwarf Fortress: you become a figure when something happens to you). They get renown, a memory ("held the gate at Aizu") and maybe a wound.
- Standouts who keep surviving build renown. Then their commander's seat or a new captaincy opens, and the patron gate can pick them.
- **Commanders matter:** skill and renown change how well the army fights and when it gives up, and a dead commander leaves a seat for the next person.

### C. Ambition: people act to rise (Nemesis missions, CK3 energy, Three Kingdoms loyalty)
- A new trait, **energy** (how often they act), works with ambition. Most people are low; a few are high.
- When they wake, ambitious people score a short list of moves with utility scoring:
  - seek service with a stronger lord
  - ask for a post
  - challenge a rival to a duel
  - volunteer for the vanguard
  - **defect with their followers**
  - **betray their lord** (seize the town)
  - found a house (adoption)
  - **claim a domain** when a lord dies without a strong heir
- **Loyalty each check** comes from traits, opinions and the lord's renown. Low loyalty means leaving and taking followers, like Three Kingdoms officers. This links to the town allegiance that already exists.

### D. How open the caste system is (gekokujō)
- A world knob, **mobility**, sets how easily someone low-born can be picked for a seat or found a house.
- War, fallen lords and chaos raise it. Long peace and a law like the **sword hunt** (Japan already has this law) lower it.
- **Adoption:** a risen person can be adopted into a house to hold the top seats, the way Hideyoshi was adopted into the Fujiwara. Their **house renown** gives their children a head start (CK3).
- At the very top: someone with enough renown, followers and a free seat can found a new faction, the Hideyoshi path. It's rare, and it's in the chronicle.

### E. Who has heard of whom (renown spreads)
- Renown is **known per region**. A deed is known where it happened, then spreads with the news at travel speed, losing detail.
- The game asks `renown_at(person, place)` ("have the people of Edo heard of this rōnin?"). It's the same for players, so a player's deeds spread the same way.

### F. Stories and scale
- **Story sifting:** a few patterns over the event log, ranked by how rare they are, feed the chronicle, legends, and rumours players hear: from nothing to lord, betrayal and revenge, the last of a house, a duel of rivals.
- **Wake days:** each named person has a day they next decide something, kept in a queue, so most people do nothing on most days. Something that happens to them (a siege, a death in the family, an offer) wakes them early.
- **Columns:** the crowd-level people (the "known but not important" tier) are stored as packed number arrays, not dictionaries. Only the important few keep full records.
- **Three tiers instead of two:**
  - the crowd: numbers per class, as now;
  - known people: a name, a few numbers and a one-line history, cheap enough to keep tens of thousands;
  - notable people: full records and acting each wake day, a few thousand.
  - People move up when something touches them and down when forgotten.
- **Storage (owner asked 2026-12-06: SQLite or something better?):** the live world stays in memory, never in a database during a tick.
  - 30,000 people is small for memory: about 30 MB even at 1 KB each. A database query is roughly a thousand times slower than reading memory, so the sim never asks a database while it runs.
  - Speed comes from doing less, not from storage: wake days (a few hundred people decide each day), columns for the known tier, and **indexes kept in memory** (people by town, by faction, by post). Today `members`, `followers` and `holders` scan every person; that's fine at 700 and must be indexed for 30,000.
  - Save the live state as one binary snapshot (`to_bytes`), as now.
  - Use SQLite (WAL mode) only for the **archive**: the full event and history log over years, written as it happens and read when a player arrives ("what happened here since day X"), and for servers, tools and websites. Old events leave memory once they are in the archive.
  - For a dedicated server: one process owns the world and runs the sim; game servers ask it questions; SQLite keeps the history.
- **Distance detail:** regions far from every player could run their people weekly instead of daily (STALKER's offline idea, per region).

### G. Seals and passes (owner, 2026-12-06: a seal that lets one traveller walk where others can't)
- In real 1866 Japan, travellers needed a pass (tsūkō tegata) at the checkpoints (sekisho) on the big roads, and foreigners had to stay within about 40 km of the treaty ports unless given a permit (memory; check before use).
- **A seal is a right a faction grants a person:** to travel its roads past checkpoints, to trade in its towns, an audience with its lord, or (magic) to use its waystones. It's held by one person and can be revoked, forged or stolen.
- **Anyone can earn one:** a trader, a foreigner, a monster hunter. Each class has a way to earn it (pay, renown, service, a contract), set in the data.
- **Without one:** a person keeps to open roads, risks being stopped at checkpoints (fined, turned back, arrested), and foreigners stay near the ports.
- The faction-wide waystone pass (L19) is the same thing at faction level, so they share one system.

## 4. Order of work (each step tested, then 3 Japan years on 3 seeds)

1. **A + B (built 2026-12-06, `life_renown.gd`):** renown, posts, commanders and standouts. After this, "a soldier stands out, survives, and is made a captain" happens by itself.
2. **C + D (built 2026-12-06, `life_ambition.gd`):** ambition moves, contentment, defecting with followers, betrayal, founding a faction, claims, adoption, mobility, house renown. Also built with it: **fate** (`life_fate.gd`, owner: fated events with rarity tiers that the world and players can turn; L21's sword hunt is golden) and `story_at` / `people_story` (players see what changed since they were last there).
3. **E + G + story sifting (built 2026-12-07):** renown known per region (`renown_at`), seals and passes per person (`life_seals.gd`: checkpoints, trade seals, kept classes, waystone seals, forgeries), and story sifting (`life_stories.gd`).
4. **Scale (first part built 2026-12-07):** measured first (`tests/bench.gd named=N`), then:
   - modules hold plain references to the world's state and data, and the economy reads its rules once a day (the economy went from 161 to about 95 ms a day);
   - lookup lists by faction and role, rebuilt once a week and kept up to date in between;
   - ambition's wake days in day buckets, so only the people waking that day are looked at;
   - renown fades once a week; the cap's "fade the least remembered" list is built once a day;
   - quiet people are looked at every `quiet_every`-th look, with that many looks' worth of chances;
   - marriage looks at a sample of the town, not all of it;
   - old events go to an archive file (`set_archive`, signal `event_archived` for a game's own SQLite), and `story_at` reads it back.
   Result: **30,000 named people at about 0.27 s per game day** (was about 0.65 s at 10,000), a 28 MB save. Japan's cap is now 3,000 named, the continent's 5,000.
   **Still to do for 100,000 and more:** the column tier (known people as packed number arrays instead of one dictionary each, which cuts memory and save size about five times), and distance detail (regions far from every player run weekly).

The same parts go into every game. OpenBlood and BloodJapan get them when their chats copy the engine.
