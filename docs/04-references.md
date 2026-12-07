# References

Research done 2026-12-04 by a research helper using web search, checked lightly. Where a point came from memory and not a page, it says so.

## Games: what's worth copying

| Game | Mechanism | Used here |
|---|---|---|
| S.T.A.L.K.E.R. A-Life | an online tier near the player and a cheap offline tier everywhere else; "smart terrains" hold NPCs and give them jobs | the whole two-layer split; watchers, show_group, hand_back |
| Mount & Blade | villages feed towns; prosperity and food; caravans chase price gaps; lords with relations; fiefs change hands | markets, background trade, caravans, lords answering calls |
| Dwarf Fortress | centuries of coarse history; only notable people get full records; legends are a view over the event log | the chronicle, legends, the floors rule, aging and heirs |
| Kenshi | squads as the unit; world states change when a leader dies (from memory, not fetched) | factions falling, succession |
| RimWorld | a storyteller paces events against tension; calm, then trouble | the storyteller |
| Elite / X4 | stock against target sets the price; production chains; real traders, so blockades starve chains | the price formula, workshops, blockades by lairs and sieges |
| Crusader Kings | opinion is a sum of timed reasons; traits; succession | opinions with reasons, traits, heirs |
| Ultima Online | its planned ecology was never visible to players, who killed everything (Raph Koster disputes the popular telling) | floors; events everywhere so the player can see causes |

Sources:
- gamedeveloper.com interview on the AI of S.T.A.L.K.E.R.
- moddb.com smart terrains tutorial
- pcgamesn.com on Bannerlord's economy
- pcgamer.com interview with Tarn Adams
- dwarffortresswiki.org (Legends)
- rimworldwiki.com (AI storytellers)
- raphkoster.com/?p=46439
- ultimacodex.com, 2018 article on the UO ecology

## Living worlds at scale (research 2026-12-04, for people, laws and items)

A research helper read these pages; claims are the pages' own, our use is marked.

| Source | What it says | Used here |
|---|---|---|
| Songs of Syx wiki (Citizen, Law, Slaves) and patch notes | classes; happiness from fulfilment categories; criminals from law × happiness; law from catching and punishing | classes per town with happiness from food, safety, work and laws; crime from unhappiness against guards and laws |
| Songs of Syx developer (Steam forum, 2020 interview) | single-threaded; "late game you no longer need to pay attention to individuals" | people are counts per class, not objects |
| Dwarf Fortress wiki (Historical figure, World activities) | most population is abstract; only some are historical figures; people are made figures on contact; culling of minor figures | named people promoted from classes; the least remembered fade at the cap |
| RimWorld wiki (storytellers, raid points) | threat scales with wealth; eases off after losses; rest between trouble | (storyteller already); not yet: threat from wealth |
| Bannerlord (kingdom policies; patch notes) | laws as flat modifiers; anti-snowball fixes to mass defection | laws as multipliers; overextension unrest and revolts back |
| Crusader Kings 3 dev diary 5 | schemes, secrets, hooks; opinions that decay | not yet (opinions already exist) |
| Caves of Qud (Grinblat & Bucklew 2017) | pick an event, then find its cause in the world state | not yet: a good fit for the storyteller |
| Shadows of Doubt devblogs | plan citizens' days ahead, replan only exceptions; update near the player | the weekly spread of town looks |
| Kenshi wiki (World States) | a leader's death flips world flags that rewrite towns | not yet |

Links: songsofsyx.com/wiki (Citizen, Law, Slaves); steamcommunity.com/app/1162750/discussions/3/3419934814481362952; indiegamepicks.wordpress.com/2020/04/18/songs-of-syx-interview; dwarffortresswiki.org (Historical_figure, World_activities); rimworldwiki.com (AI_Storytellers, Raid_points); mountandblade2bannerlord.wiki.fextralife.com/kingdom+management; forum.paradoxplaza.com (CK3 dev diary 5); pcgworkshop.com/archive/grinblat2017subverting.pdf; colepowered.com/?p=34142; kenshi.wiki/w/World_States.

## Renown, rising and scale (research 2026-12-06)

See `08-renown-and-scale.md` for sources: Hideyoshi and gekokujō, the Nemesis system, Bannerlord renown and influence, Three Kingdoms satisfaction, CK3 renown, Battle Brothers, Wildermyth, Kenshi, Dwarf Fortress figures, LOD AI, Talk of the Town, story sifting (Felt, Winnow), utility AI and GOAP.

## Godot 4 add-ons that could pair with this

| Add-on | Licence | Kind | Notes |
|---|---|---|---|
| LimboAI (github.com/limbonaut/limboai) | MIT | C++ GDExtension; tasks in GDScript | already in BloodJapan (1.8.1); the owner's pick for NPC brains |
| Beehave (github.com/bitbrain/beehave) | MIT (confirm on the repo) | GDScript behaviour trees | 2.9.3 notes Godot 4.7 |
| GOAP (Asset Library 4888) | MIT (from search) | GDScript | for 4.6; not confirmed whose it is |
| GdPlanningAI (Asset Library 4156) | MIT or Apache (from search) | GDScript on a Rust core | updated 2025 |
| Utility AI (Pennycook) | MIT | GDScript | last release January 2024, probably stale |
| Relationship Web (Godot forum) | paid, $5 | GDScript | NPC opinions, grudges and families at scale; not checked; check its AI disclosure before buying (RULES.md 3) |
| Dynamic Faction Pro (itch.io) | not checked | Godot 4 | not checked |

No maintained Godot add-on does a whole living world (economy, factions, lairs, history), which is why this one exists.

## Japan 1866: the facts behind the demo

- **Calendar:** sources mix the old lunar calendar with Western dates. The demo uses Western dates and 30-day months, PROPOSED.
- **Satsuma–Chōshū alliance:** concluded in Kyoto with Sakamoto Ryōma between them. The lunar date is Keiō 2, month 1, day 21, about 7 March 1866.
- **Second Chōshū expedition:** fighting began in summer 1866. The exact Western date is uncertain (7 June in one source, about mid-July in others); the demo uses 18 July. The shogunate lost.
- **Tokugawa Iemochi** died at Osaka Castle on 29 August 1866. Yoshinobu followed, and a truce came in the autumn.
- **Emperor Kōmei** died around 30 January 1867.
- **Takasugi Shinsaku** died in 1867, of tuberculosis.
- **Power returned to the court:** 9 November 1867. **Ryōma** was killed on 10 December 1867.
- **The restoration** was declared on 3 January 1868, and the Boshin War began with Toba–Fushimi on 27 January 1868.
- **Trade:**
  - rice through Osaka
  - salt from Akō
  - silk and tea exported through Yokohama and Nagasaki
  - tatara iron from Izumo
  - Sado gold (a shogunate mine)
  - sake from Nada
  - cotton from Kinai
  - herring from Ezo by kitamaebune ships, which stop in winter
  - rifles from Glover in Nagasaki
- **Travel:** the Tōkaidō took about 13 to 17 days on foot. The 1866 example's road speed gives Edo to Kyoto in about 14 days. A game can shrink that (1:70 gives about 2.5 game days).
- **Seasons:** rice harvest in September and October; typhoons from August to October; snow on the Japan Sea side and in the north.

Sources:
- en.wikipedia.org: Satchō Alliance, Second Chōshū expedition, Tokugawa Iemochi, Boshin War, Kitamaebune, Thomas Blake Glover
- samurai-archives.com/wiki/1866
- nippon.com

Simplified in the demo (PROPOSED):
- Neutral Kyushu towns are rolled into Hizen, and the north into Sendai.
- Hiroshima is shown as shogunate.
- Gassan-Toda is a real ruined castle near Yasugi. Rōnin camping there is invented.
- Sado's gold isn't modelled yet.
