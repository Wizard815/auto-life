# The random continent (second demo world)

A world with no real history or story behind it (owner, 2026-12-06): a random Europe-style continent that starts on 1300-04-01 after a random 500-year past. It is built for Auto-Life World and uses every part of it: economy, people and classes, laws, realms and wars, monsters, outlaws, relics, dungeons, renown, ambition and fate.

**Everything here is made by `../../tools/make_continent.py` from one seed.** Don't edit these files by hand. Change the generator and run it again:

```
python3 tools/make_continent.py --seed 1300 --preview /tmp/continent.png
```

## Size

MechanicaPlay's Skyrim page (2026-12-06) puts Skyrim's game map at about 37 km², with the "real" province about 100 times wider. This continent has 750,000 km² of land. At 1:100 its game map is about 75 km², two Skyrims.

- Positions (`at`) are in km. Game metres = km × 10.
- Travel uses the Japan demo's pace, about 190 km a game day by road, so crossing the continent takes 6 to 8 game days.

## What the seed makes

- **Land:** noise, a few big land masses and some peninsulas, mountains (the highest 12%) and forests, in 9 regions.
- **Places:** 125 towns and villages, 18 wild places, 7 relic stones, 10 work sites (mines, saltworks, charcoal burners) and 3 dungeons. They are joined by roads, mountain roads and sea lanes.
- **500 years (800 to 1300), played year by year:**
  - Realms go to war with their neighbours and take border towns.
  - Rulers age and die. Heirs follow. Sometimes a vassal house takes the throne, or the realm is divided among heirs.
  - Big realms lose far provinces to rebel lords, who found new realms. Small realms join by marriage.
  - Plagues strike. A holy order takes towns around the old stones, and the free cities form a league. Monsters come out of the wild.
- **The world in 1300:**
  - The realms still standing, each with its lord, an heir (sometimes a child, so a claim can happen), and vassals who keep towns.
  - Houses that fell in the last 80 years are pretenders. They start fallen, and with `revive_fallen` their old towns can rise for them.
  - Each town's true lord (`loyal_to`) is whoever held it longest in the last 150 years. Wars still going in 1300 carry on, and old enemies are rivals.
  - The old houses start with their renown (`ambition.houses`).
- **The past:** each town's `history` lines, plus `past` (the world's record, read with `history.past()`).
- **Trolls** (from 1300-06-01): 16 caves in the mountains. Troll bands wake there; every band killed makes the rest angrier, and after about five deaths they unite under a warlord and send hosts that sack town after town until the warlord is killed. They rose once before, in the past.
- **Busy on purpose:** realms are more warlike than real history, the storyteller strikes every 10 calm days, and wars start and end on their own.
- **Fate:** five fated events, one per tier:
  - golden: the biggest realm's great ban on free companies, which shuts the caste system;
  - epic: an old feud flares into war;
  - rare: the oldest ruler dies;
  - uncommon: a weary peace;
  - common: the beasts come down in autumn.

## Words

All names are made by code from syllables. They are PLACEHOLDER names, for the owner to keep or replace. History lines are plain records ("1294: X rises against Y at Z"), not story text. All numbers are PROPOSED.
