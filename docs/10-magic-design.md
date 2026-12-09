# 10: Magic and mana (design, PROPOSED, nothing built)

The owner (2026-12-08): "what if you add magic into the world? ... see how to build it."

This is a design to say yes or no to. No code has changed. Numbers are PROPOSED tuning. Names and texts are PLACEHOLDER, as always.

## 1. In one paragraph

Some places in the world are **wells** (places of power). Each well gives mana every day to whoever holds the place. Mana goes into a **pool per faction**. It is not a market good. A faction with mana and **casters** (its mage class, or a few gifted named people) can cast **spells** from the data. A spell has a cost, a cooldown and an effect: help an army, stiffen a siege, ward a town against monsters, stop a plague or a drought, speed the news, make a charm, curse an enemy town. A lord or an order picks a spell the same way lords pick laws: a short score from the situation. Magic has a price: **surges** (a spell goes wrong), **taint** (dark casting fouls a well, and fouled wells draw monsters), and **laws** (a witch hunt stops a faction casting and catches its mages). A world without `magic` data runs exactly as it does now.

## 2. What already exists to build on

- **Classes:** the continent has a `hedge_mage` class (1%) with `banned_by: "magic"` and the named role `mystic`.
- **Laws:** `witch_hunt` bans `magic`; `sanctuary` opposes it; a faction can `refuses` a law. Laws are scored with `wants` against a `situation()` (war, crime, banned...).
- **Relics:** light and dark sides, attune and corrupt, `ward_factor` against named raiders, effects that move world **knobs** (sliders that make storyteller events likelier).
- **Items:** charms with `magic: true`, made by the mage class, give `power` to their holder.
- **Happenings:** plague, drought, fire with effects and spread. **Storyteller:** storms that shut links.
- **Battles:** `battle(a, b)`; armies already get a multiplier from their commander (`renown.lead`). Sieges compare `strength x might x lead` with `guards x might x fort`.
- **Renown:** `deed`, `feat`, epithets. **Ambition:** wake days in buckets, so only a few people act each day.
- **Map:** `closed` link kinds (waystones) and `open_links`.

Magic should plug into these, not copy them.

## 3. What other games do (what to copy)

- **Total War: Warhammer III, the Winds of Magic:** each army has a reserve that rises or falls with how strong the winds are where it stands, up to a cap. Copy: a **tide** per region that drifts, and a **cap** on the pool. (Total War blog, "Magic in Total War: WARHAMMER III - the storm cometh".)
- **Ars Magica, vis:** magic power in solid form, harvested from places with a magical aura; it can be traded; how much one mage can use is capped. Copy: **wells** with a strength (the aura). Do not copy trading (see choice 4.2). (redcap.org, "Vis"; "Ars Magica 5E, Chapter Eight: Laboratory".)
- **Master of Magic:** nodes on the map give mana, so the AI fights over them; a game setting makes nodes weak or strong; enchantments cost mana every turn. Copy: wells are **worth taking** (towns near wells are better targets), a world **magic strength** slider, and **upkeep** for lasting spells. (StrategyWiki, "Master of Magic/Magic"; Master of Magic manual, magmap.sourceforge.net.)
- **Age of Wonders 4:** mana pays upkeep as well as casting; when income falls short, enchantments drop. Copy: a ward that can't be paid **falls** (an event). (Steam discussions and resource guides; community sources, not official.)
- **Dominions:** magic sites are hidden until a mage searches for them, and each gives gems every turn. Copy: wells can start **hidden** and be found, like relics. (StrategyWiki, "Dominions 3: The Awakening/Magic sites"; illwiki.com/dom5/sites.)
- **Dwarf Fortress:** necromancy is a secret learned from a book; necromancers build towers and raise the dead; the number of towers is set at world creation. Copy: a **dark path** that a few named people take, and that makes a place dangerous. Later, not step 1. (dwarffortresswiki.org, "Necromancer" and "Tower (necromancy)".)
- **The Witcher:** places of power are standing stones over crossings of power that boost signs. This is the flavour for wells. (Witcher Wiki, "Place of power"; "Intersection".)
- **Crusader Kings III:** being a witch is a secret, easier where the faith accepts witchcraft, and found out it can be used for blackmail. Copy: a mage in a banned land is **caught** sometimes, not always. (Paradox forum, CK3 dev diary 24; CK3 coven guides, community.)

## 4. The choices (one recommendation each)

### 4.1 Where mana comes from: wells, tides, relics, happenings

- **Wells** (data `magic.wells`): a place with a `strength` (mana per day). The holder is the owner of the town at that place, or of the nearest town within `claim_days` for a wild place. A well can start `hidden` and be found by a faction with casters (like `seeks_relics`'s `discover`).
- **Tide** per region: a number from `tide.min` to `tide.max` that drifts a little each week (Warhammer's winds). Seasons can lean it (`tide.seasons: { winter: -0.2 }`). A well gives `strength x tide`.
- **Relics:** an attuned relic on a well adds `relic_bonus` to it. A corrupted one turns it dark (see 4.6).
- **Happenings and script:** a happening can carry a new effect `mana: +-n` (a comet, a thin night), and a script action `tide` sets a region's tide (a fated age of magic).
- **Ley lines:** not in step 1. Later, links of kind `ley` let a well share part of its flow with the next well along. It looks good on a map but adds little to the sim.

### 4.2 Market good or a separate pool: a separate pool

Mana is a **pool per faction**, like a treasury, capped at `cap_per_well x wells held + cap_base`. Why not a good:
- The economy is the most expensive part of a day (about 95 ms on the continent). A new good in 125 markets adds cost and price noise for nothing.
- Mana sold in a market would let the richest faction buy all magic. Wells you must **hold** give a reason to fight over places, which is what the sim is good at.
- If a world wants something tradeable, it can already add a reagent good made by a site at the well (no code). A spell can then also ask for `goods` from the caster's town market.

### 4.3 Who can cast

- **Factions** cast with their pool. A faction can cast only with **casters**: people of any class marked `caster` in `magic.casters` (the hedge mages, priests if the world says so) in its towns. Casting power = `1 + log(1 + casters / 100)`, so more mages help a little, not a lot.
- **Orders:** a faction with `"magic": { "order": true }` (the continent's holy order, a mages' circle) casts more often, gets `order_discount` off costs, and may cast for friends who ask (step 3).
- **Gifted people:** when a named person is made, a small chance per class (`gift: { hedge_mage: 0.5, "*": 0.002 }`) gives them a `gift` trait. So a peasant can be a mage. Only gifted people with renown or a post act on their own, on their ambition wake day. Everyone else is a number.
- **Players:** the game calls `world.magic.report_cast(actor, spell, place)` after a player casts on screen (like `report_lair_cleared`). The world applies the effect, the risks, the renown and the law. Whether it costs the world's mana is L27.

### 4.4 Spells: data with a cost, a cooldown and an effect

Each spell is a data entry. The engine knows only a few **effect kinds**:

| effect | what it does | hooks into |
|---|---|---|
| `battle` | the faction's armies within `reach` days fight at `x factor` for `days` | `_clash`, sieges, next to `renown.lead` |
| `walls` | a town's `fort` counts `x factor` for `days` (or `-` on an enemy: breach) | `_sieges_daily` |
| `ward` | towns in `reach` days are `x factor` harder to raid for the listed factions; costs `upkeep` a day; falls if unpaid | `relics.ward_factor`, `_raid_market`, risings' hosts |
| `blocks` | listed happenings (plague, drought, fire) and storms can't happen in `reach` days for `days`; `restore` gives back part of what the last one took | `happenings.happen`, storyteller `storm` |
| `scry` | news reaches the faction's seat at `x speed` from `reach` days for `days` | `news_at`, contracts, war choices |
| `enchant` | makes an item kind (`magic: true`) in the caster's town | `items.make` |
| `happen` | makes a happening at the target (a curse, a blessing) | `happenings.happen` |
| `do` | any script action (spawn a summoned host, open waystones for days, set a tide) | the script runner |

`do` and `happen` are the escape hatch: most new ideas need no code, only data.

### 4.5 How a lord or an order decides (utility scoring, like laws)

Every `think_every` days (7), each faction with casters and at least the cheapest cost in its pool looks at its spells. Each spell has `wants` over a **magic situation**, just like laws:

```
score = sum(wants[k] x situation[k]) x lord tilt - cost / pool - risk
```

- Situation keys (0..1): `war`, `besieged` (own town under siege), `besieging`, `raided` (raids or risings near its towns), `plague`, `drought` (happened in its towns lately), `losing`, `unrest`, `rich` (pool near cap).
- Lord tilt: ambition tilts toward attack spells, honour away from curses (`foul: true`), bravery toward battle spells.
- `risk`: surge chance x harm, plus the law risk (see 4.6).
- It casts the best spell if its score is above `cast_above`, at most one spell per think. A spell is skipped while its `cooldown_days` runs.

This is the same pattern as `laws._score` and ambition's moves: cheap, readable, easy to tune.

### 4.6 Risks

- **Surges:** each cast has `surge.base + surge.per_cost x cost - surge.per_power x power` chance, times the tide (a high tide is stronger and wilder). A surge picks from `surge.happenings` (a fire, a sickness, a monster drawn in) at the caster's town, and the spell still works half the time.
- **Taint:** spells marked `foul` add `taint` to the well that paid. A well with taint over `taint.dark_at` turns **dark**: it gives more mana but only to dark-side factions (relic `sides`), and moves knobs (`taint.knobs`, e.g. `wyrm_pressure`), so monsters come more often. A light faction holding it can **cleanse** it (a spell with `cleanse: true`). Taint fades slowly.
- **Mana draws monsters:** total mana held near a cave or lair raises the chance of a rising waking there (`pull` per 100 mana, through the rising's `wake_chance`). Step 2.
- **Laws:**
  - A faction whose own laws ban `magic` can't cast at all, and its gifted people hide or flee (people code already does this for the class).
  - A named caster in a banned land who casts may be **caught** (`caught`): fined, jailed or killed, an event, and their lord's opinion drops.
  - Surges and curses felt in a faction's towns raise a new law situation key, `sorcery`, so the `witch_hunt` law gets likelier to pass after magic goes wrong nearby. One line in `laws.situation`.
- **Relics:** casting on a light relic's place gives `relic_bonus` to light spells; a `foul` spell there may corrupt it (`foul_corrupts` chance). So a dark order wants to cast at relics.

### 4.7 Renown and stories

- A spell with `feat` gives its caster (the named gifted person, or the faction's most renowned caster, or the player) a feat of that kind; `major: true` puts it in the chronicle. Epithets come from the existing `renown.feats` data ("the stormcaller").
- Stories: a new sifted kind `archmage` (a gifted nobody whose castings turned battles) can come later, through `life_stories.gd`'s weights.

### 4.8 Scale: cheap at 30,000 people

- **Wells:** a few dozen, each one add a day. **Tides:** once a week per region.
- **Factions think weekly**, in buckets by faction index, so a few a day. About 20 kingdoms x 8 spells = 160 small scores a week.
- **Named casters:** only gifted people with renown or a post, and only on their ambition wake day. Expect 20 to 100 in a 30,000 world.
- **Active spells:** kept in one list with an end day; `battle_factor`, `ward_factor` and `news` read a small index by place and faction, rebuilt when a spell starts or ends.
- Budget: under 2 ms per game day on the continent, checked with `tests/bench.gd`.

## 5. Data format

All under one key, `magic`. Leave it out and nothing changes.

```json
"magic": {
  "think_every": 7, "cast_above": 0.8, "cap_base": 50, "cap_per_well": 100,
  "casters": { "hedge_mage": 1.0, "clergy": 0.2 },
  "gift": { "hedge_mage": 0.5, "*": 0.002 }, "gift_acts_fame": 5,
  "tide": { "min": 0.5, "max": 1.5, "drift": 0.1, "seasons": { "winter": -0.1 } },
  "wells": [
    { "id": "well_1", "place": "relic_stone", "strength": 6, "state": "known", "claim_days": 0.5 },
    { "id": "well_2", "place": "PLACEHOLDER_town", "strength": 3, "state": "hidden" }
  ],
  "discover": 0.005, "relic_bonus": 0.5,
  "surge": { "base": 0.01, "per_cost": 0.0005, "per_power": 0.02,
             "happenings": ["wild_fire", "sickness"] },
  "taint": { "dark_at": 1.0, "fade_per_week": 0.02, "knobs": { "wyrm_pressure": 0.1 } },
  "caught": { "chance": 0.15, "fine": 0.5, "jail_days": 60, "death": 0.1 },
  "spells": [
    { "id": "battle_hymn", "cost": 40, "cooldown_days": 30, "target": "own_army",
      "effect": { "battle": 1.2, "days": 20, "reach": 1.0 },
      "wants": { "war": 1.0, "besieging": 1.5, "losing": 1.0 }, "feat": "great_casting",
      "text": "PLACEHOLDER %s's mages sing over the host" },
    { "id": "ward_town", "cost": 30, "upkeep": 1, "cooldown_days": 60, "target": "own_town",
      "effect": { "ward": 1.5, "against": ["wyrm", "barrow_dead"], "reach": 0.7 },
      "wants": { "raided": 2.0 } },
    { "id": "lift_plague", "cost": 50, "cooldown_days": 90, "target": "own_town",
      "effect": { "blocks": ["plague"], "days": 120, "reach": 1.0, "restore": 0.5 },
      "wants": { "plague": 3.0, "unrest": 0.5 } },
    { "id": "call_rain", "cost": 35, "cooldown_days": 120, "target": "own_town",
      "effect": { "blocks": ["drought"], "days": 90, "reach": 2.0, "restore": 0.5 },
      "wants": { "drought": 3.0 } },
    { "id": "far_sight", "cost": 15, "cooldown_days": 30, "target": "seat",
      "effect": { "scry": 4.0, "days": 30, "reach": 5.0 }, "wants": { "war": 0.8 } },
    { "id": "bind_charm", "cost": 25, "cooldown_days": 60, "target": "own_town",
      "effect": { "enchant": "charm" }, "wants": { "rich": 1.0 } },
    { "id": "blight", "cost": 60, "cooldown_days": 120, "target": "enemy_town", "foul": true,
      "effect": { "happen": "sickness" }, "wants": { "war": 1.0, "losing": 1.5 } }
  ]
}
```

Also: a faction's own `"magic": { "order": true, "spells": [ids], "refuses": [ids], "discount": 0.2 }`; a happening effect `"mana": 10`; script actions `tide` (`region`, `value`) and `cast` (`faction`, `spell`, `place`), so history and fate can force a great casting.

For the continent (`tools/make_continent.py`): wells at the old relic stones and at 6 to 10 random towns, `hedge_mage` and a little `clergy` as casters, the holy order as an `order`, the `cult` as a dark order with foul spells, `wyrm` and `barrow_dead` as what wards keep out.

## 6. Code

**New module `addons/auto_life_world/life_magic.gd`** (`LifeMagic`, about 400 lines), in `ORDER` after `relics` and before `laws` (so laws see this week's sorcery). State in `s.magic`: `pools`, `wells`, `tides`, `active` (spells running), `cooldowns`, `sorcery` per faction. It saves with everything else.

**Small hooks in existing files** (each a no-op without magic data):
- `life_factions.gd`: in `_clash` and `_sieges_daily`, multiply by `w.magic.battle_factor(faction, place)` beside `renown.lead`; fort by `w.magic.walls_factor(place)`.
- `life_relics.gd`: `ward_factor` also multiplies `w.magic.ward_factor(place, raider)`.
- `life_happenings.gd`: `happen()` returns early if `w.magic.blocks(id, place)`; new effect `mana`.
- `life_history.gd` (storyteller `storm`, script): skip blocked storms; new actions `tide` and `cast`.
- `life_world.gd`: `news_at` uses `w.magic.news_speed(place)`.
- `life_laws.gd`: `situation()` adds `sorcery`.
- `life_people.gd` / `life_agents.gd`: give `gift` when a named person is made.
- `life_ambition.gd`: on a gifted person's wake day, call `w.magic.person_acts(a)`.

**API for a game:**
- `world.magic.pool(faction)`, `wells()`, `well(id)`, `tide(region)`, `active_at(place)` (spells on a place, for visuals), `casters(faction)`
- `world.magic.cast(faction, spell, target, by := "")` (returns ok or why not), `can_cast(...)`
- `world.magic.report_cast(actor, spell, place)` (a player cast on screen)
- `world.magic.set_well_state(id, state, by)` (a player cleansed or fouled a well)
- signals `cast(spell_id, faction, place, by)`, `surged(spell_id, place)`, `well_changed(id, state, by)`

**Events:** `spell_cast`, `surge`, `ward_fell` (unpaid), `well_found`, `well_dark`, `well_cleansed`, `caster_caught`, `tide_turns` (a big shift; major only at the extremes).

**Tests** (in `tests/test_auto_life_world.gd`, on a small magic overlay of the vale):
1. A world with no `magic` key gives the same history as today on 3 seeds (byte-equal save after a year).
2. A held well fills its holder's pool, capped; losing the town moves the flow to the new owner.
3. A besieged faction with mana casts `walls` or `battle`, and the factor shows in the next siege.
4. `ward_town` makes raids by the listed faction fail more often; an unpaid ward falls with an event.
5. `lift_plague` blocks the plague from a town and from its spread.
6. A faction with `witch_hunt` never casts; a gifted caster there can be caught.
7. Foul spells taint a well; it turns dark, moves the knob, and a light faction cleanses it.
8. A surge makes one of its happenings.
9. `report_cast` from a player gives a feat and applies the effect.
10. Save and load in the middle of an active spell give the same future.
11. No game words in `life_magic.gd`.
12. Bench: the continent with 30,000 named people stays within 2 ms a day of today.

## 7. Staged build

1. **Step 1, wells and faction spells (about 1.5 to 2 days of work):** wells, pools and caps, tides (seasons and drift), faction casters, utility choice, effects `battle`, `walls`, `ward` (with upkeep), `blocks`, `happen`, `do`, `enchant`; magic ban stops a faction casting; events; tests 1 to 6, 10, 11; continent data. After this, kingdoms near old stones fight over them, ward towns against wyrms, lift plagues, and witch-hunting realms go without.
2. **Step 2, the price of magic (about 1.5 days):** surges, foul spells, taint and dark wells, knobs, relic links, the `sorcery` law key, `scry`, renown feats for great castings, hidden wells found by searching; tests 7 to 9.
3. **Step 3, people and players (about 2 days):** gifted named people of any class acting on wake days, being caught, orders casting for allies, `report_cast` and player wells, script `cast` and `tide` for fate, mana drawing risings, optional ley links, the `archmage` story; bench test 12; then 3 continent years on 3 seeds.

## 8. Open questions for the owner

- **L26 - Mana as a pool, not a good.** Mana is a pool per faction from wells it holds, not traded in markets (a world can still add a reagent good). OK?
- **L27 - Players and mana.** Should a player's spells draw on the world's mana (their faction's pool, so players fight over wells too), or does the game keep its own mana bar and only report casts to the world?
- **L28 - How much magic.** PROPOSED low magic: a spell shifts a battle by about 20%, a ward by 50%, and mages are 1% of people. Or high magic, where an order can win a war alone? (One `magic_strength` slider will scale it either way.)
- **L29 - Dark magic.** May foul casting and dark wells start monster risings and turn relics, so a dark order becomes a world threat? Or keep dark magic small (curses only)?
- **L30 - Which worlds.** Continent only at first, or other worlds too (their sacred places as wells)?

## Sources

- Total War blog, "Magic in Total War: WARHAMMER III - the storm cometh", https://www.totalwar.com/?p=15964
- Gamepressure, "Total War Warhammer: What are Winds of Magic", https://www.gamepressure.com/totalwarwarhammer/what-are-winds-of-magic/z78ef4
- redcap.org, "Vis", https://redcap.org/page/Vis ; "Ars Magica 5E Standard Edition, Chapter Eight: Laboratory", https://www.redcap.org/page/Ars_Magica_5E_Standard_Edition,_Chapter_Eight:_Laboratory
- StrategyWiki, "Master of Magic/Magic", https://strategywiki.org/wiki/Master_of_Magic/Magic ; Master of Magic manual, https://magmap.sourceforge.net/data/mommanual.pdf
- Gameplay.tips, "Age of Wonders 4 - Comprehensive Resource Guide", https://gameplay.tips/guides/age-of-wonders-4-comprehensive-resource-guide.html ; Paradox, "Age of Wonders 4 Dev Diary 8", https://www.paradoxinteractive.com/games/age-of-wonders-4/news/age-of-wonders-4-dev-diary-8
- StrategyWiki, "Dominions 3: The Awakening/Magic sites", https://strategywiki.org/wiki/Dominions_3:_The_Awakening/Magic_sites ; illwiki, "magic sites", https://illwiki.com/dom5/sites
- Dwarf Fortress Wiki, "Necromancer", https://dwarffortresswiki.org/necromancer ; "Tower (necromancy)", https://dwarffortresswiki.org/index.php/Tower_(necromancy) ; "Magic", https://dwarffortresswiki.org/Magic
- Witcher Wiki, "Place of power", https://witcher.gamepedia.com/Place_of_power ; "Intersection", https://witcher.fandom.com/wiki/Intersection
- Paradox forum, "Dev Diary 24: Fervor, Religious Hostility and Doctrine Showcase", https://forum.paradoxplaza.com/forum/threads/dev-diary-24-fervor-religious-hostility-and-doctrine-showcase.1386925/ ; Nerds and Scoundrels, "How to Found a Witch Coven in CK3", https://www.nerdsandscoundrels.com/ck3-witch/

Mount & Blade mods and Songs of Syx were not used: neither has a world-scale magic economy worth copying (from memory, not checked).
