# Ready-made game systems to use with Auto-Life World

Survey made 2026-12-08 by a read-only helper, for the owner's question: "see if there is prebuilt systems for like dialog or anything else we need for game system stuff". Nothing was downloaded, installed or bought. Library folders were checked by their SOURCE.txt, plugin.cfg, README and LICENSE files only.

**Licence rule (owner):** MIT, Apache-2.0, BSD and zlib code is fine, but it never goes inside the Auto-Life repo (PolyForm Shield, owner code only). It is copied into a game or demo project. A bridge in this repo may *call* another add-on's classes, the way `auto_life_world_limbo` calls LimboAI, but must not contain its code. GPL, LGPL, AGPL, no-commercial and no-licence code is risky. Anything that makes shipped content with generative AI is out.

## 1. What the library already has

| Folder in `AssetLibrary/` | What it is | Licence | Use with Auto-Life |
|---|---|---|---|
| `dialogue-manager` | Dialogue Manager 4.2.0, Nathan Hoad (zip plus unpacked `files/`) | MIT | **Yes: the dialogue pick** (section 2) |
| `quest-manager` | "Quest Graph Editor" v1.0 / store v0.1, HellboyHeaven. Node-graph quest editor, quests saved as `.tres` | MIT | Weak: publisher marks it unstable, editor text is in Russian, and the store thumbnail's file name mentions Gemini (art only, not the code). Keep, but don't build on it |
| `cogito` | Cogito 1.2.0-rc, first-person immersive-sim template: inventory (grid), basic quests, save/load with scene persistence, attributes, NPC state machine, menus, localization. Says no generative AI | MIT (sub-add-ons have their own LICENSE files) | Good for KillTheWizard. Too first-person and single-player to be the base of BloodJapan or OpenBlood; borrow ideas |
| `yard` | YARD 1.3.2: a table editor for Godot resources, with runtime queries | MIT | Handy for item and quest data tables made by hand |
| `limboai`, `limbo-console` | Behaviour trees and debug console | MIT | Bridges already exist (`auto_life_world_limbo`, `auto_life_world_console`) |
| `gwj-accessibility-scripts`, `frog-subtitles`, `subtitles-importer`, `controller-icons`, `maaack-*` menus and options | Accessibility and settings UI | MIT (icons CC0) | Accessibility is already covered (section 2) |
| `footstepper`, `async-scene-loader`, `forge-logger`, `playtest-telemetry`, `gdunit4` | Small helpers | MIT | Not game systems |
| `godot-ai` | MCP bridge for AI coding tools in the editor | MIT | Editor tool only; never ship it |
| `AI/ps1-maker` | Kept in the AI folder (AI art) | — | Out |

Auto-Life itself already covers some "systems" other games buy: reputation (`world.reputation_of`, `agents.opinion` with reasons), job boards (`contracts`), rumours and news (`rumours_at`, `news_at`, `history.story_at`), needs and motives (`agents.motives`, people classes), named items (`items`), name pools (`names` data), and exact saves (`to_bytes`, `to_dict`).

## 2. One pick per area

| Area | Pick | Licence | Godot | Kept up? | AI mark | Have it? |
|---|---|---|---|---|---|---|
| Dialogue | **Dialogue Manager 4.x** (Nathan Hoad) | MIT | 4.6+ (store lists up to 4.8) | Yes: 4.2.0 changelog 2026-10-30, store updated 2026-12-07 | None | Yes, 4.2.0 |
| Quests and journal | **QuestSystem 2** (shomykohai) | MIT | 4.4+ | Yes: v2, 157 commits, GdUnit4 tests | None seen | No |
| Save/load | **Auto-Life's own `to_bytes`/`to_dict`** + **Godot-SQLite** (2shady4u) for the servers | MIT | 4.5+ (listing 4.7, 2026-01-16) | Yes | None seen | No |
| Inventory and items | **GLoot 3** (peter-kish) | MIT | 4.4+ | Yes: v3.0.2, 2026-07-05 | None | No |
| Reputation / factions UI | **None: build it** on Auto-Life data | — | — | — | — | — |
| News, rumours, notice boards | **None: build it** on `rumours_at` and `contracts_at` | — | — | — | — | — |
| NPC schedules and needs | **None new: Auto-Life + LimboAI** | MIT | 4.7 | Yes | None | Yes |
| Procedural names | **None: Auto-Life `names` pools** | — | — | — | — | — |
| Localization | **Godot's built-in TranslationServer** (CSV or PO); optional Godot Localization Editor 2.0.1 | MIT | 4.7 | Yes (2026-07-07) | None seen | Built in |
| Accessibility | **What's in the library** + Godot 4.5+ built-in screen reader (AccessKit) | MIT | 4.5+ | Yes | None | Yes |

### Notes per area

**Dialogue: Dialogue Manager.** Plain-text `.dialogue` files with branches, `if` conditions, `do`/`set` mutations, and calls into any object passed as an "extra game state". It is stateless, so it fits a server that owns the truth. It exports lines for translation. Dialogic 2 (MIT) was looked at too, but it is still alpha and is built for visual-novel scenes, not open-world talk.

How it joins Auto-Life: a new owner-code folder `addons/auto_life_world_dialogue/` with one node, `LifeTalk`, in the LifeBrain style. The game makes one per conversation and passes it to Dialogue Manager as an extra game state. LifeTalk holds `world`, `agent_id`, `player_id` and `place`, and offers short names the writer can use:

```
~ greet
if talk.opinion() > 20
    Innkeeper: Back again, friend.
elif talk.renown_here() > 5
    Innkeeper: I've heard of you.
if talk.has_right("trade")
    - Show the trade seal => trade
- What's the news? => news
- I'll help you. [if talk.is_fated()]
    do talk.feat("kept_word")
do talk.meet("chat")
```

LifeTalk methods map straight onto the add-on: `opinion()` → `world.agents.opinion(agent_id, player_id)`, `why()` → `agents.opinion_reasons`, `renown_here()` → `world.renown.renown_at(player_id, place)`, `has_right(r)` → `world.seals.has_right(player, r)`, `is_fated()` → `agent_id in world.fate.fates()`, `news(n)` → `world.rumours_at(place, n)` / `rumour_line`, `story()` → `world.history.story_at(place, since_day)`, `meet(kind)` → `world.meetings.meet(player_id, place, kind, face, agent_id)` (store the returned id: the face now has a name), `feat(kind)` → `world.renown.feat(player, kind, place, agent_id)`, `jobs()`/`take(cid)` → `world.contracts.contracts_at` / `accept`. About 150 lines, no Dialogue Manager code inside. The bridge must stay usable on a headless server: the server runs the mutations, clients only show lines.

**Quests and journal: QuestSystem 2.** Code-first quests (Resources), a quest manager singleton, custom quest types, serialization, and CSV/POT localization. That suits Auto-Life, whose jobs are generated, not hand-drawn. Bridge `LifeQuests`: when a player accepts a contract (`world.contracts.accept(cid, player)`), make a quest from the contract dictionary. Mark it done on `world.contract_paid(cid, actor, amount)`, or failed when the contract leaves `contracts_at`. Fate, ambition and relic goals (`fate.fated`, `relics.goal_reached`) can make journal entries the same way. Questify (TheWalruzz, MIT, graph editor) is the other good one if the owner wants hand-made story quests drawn as graphs. BLUE Quest Editor is "free, no resale" with its own licence, not MIT: skip.

**Save/load.** Auto-Life already saves exactly (`to_bytes`; `to_dict` with full-precision JSON; see `03-using-in-a-game.md`). Its offline characters have `offline.to_dict()`. For 30 to 50 player persistent servers, store the world blob and per-player rows (inventory, quest state, card) in SQLite through **Godot-SQLite** (GDExtension, MIT). No Auto-Life bridge is needed, only a small save script in each game. The single-player games can use Cogito's save system or plain `FileAccess`.

**Inventory: GLoot 3.** Items from JSON prototypes, weight/grid/count limits, slots, and ready UI controls. JSON prototypes match Auto-Life's data style. Bridge `LifeLoot` (small): goods in Auto-Life markets are numbers, so buying and selling turns `economy` prices and stock into GLoot items. Named items (`world.items.of(owner)`, `items.give(id, to)`, `items.loot`) map to GLoot items with the Auto-Life item id kept as a property, so a stolen sword is still the same sword in the world history. For KillTheWizard, Cogito's own inventory is enough.

**Reputation / factions UI: build it.** No free, solid Godot 4 add-on was found. Paid ones (Dynamic Faction Pro, itch.io, $5+; Relationship Web, $5) duplicate what Auto-Life already simulates, and their licences weren't read. A standing page is a plain Control list over `world.reputation_of(player, f)`, `factions.feeling`, `renown.titles_of` and the opinion reasons, inside the Maaack menu template.

**News, rumours, notice boards: build it.** Nothing usable exists (only toast/notification add-ons). Auto-Life has the hard part: news travels at road speed and `rumours_at` picks lines for innkeepers and papers. A notice board is a Control that lists `contracts_at(place)` with an accept button; a newspaper prints `rumours_at(place, n, true)`; an innkeeper says them through Dialogue Manager (`talk.news(3)`).

**NPC schedules and needs: nothing new.** Auto-Life does needs and motives off-screen; LimboAI runs shown NPCs through the existing `LifeBrain` tasks. A daily routine is a LimboAI state per hour block. Utility AI (JarkkoPar, MIT) and GdPlanningAI (Apache-2.0) exist but would be a second brain system.

**Procedural names: nothing new.** The `names` pools in world data cover newcomers and heirs, and names should be the game's, from history (owner rule: no shipped words written by the add-on). If made-up names are ever wanted, a Markov name generator is ~60 lines of owner GDScript. **Markov Machine (BirDt) is AGPLv3: do not use.**

**Localization: Godot built in.** CSV or gettext PO through TranslationServer, Dialogue Manager's line export, and QuestSystem's CSV/POT. Auto-Life's event text is PLACEHOLDER: the game should turn event kinds into translated keys, not translate the English text. Optional editor: Godot Localization Editor 2.0.1 (CSV only, MIT). **LocalizationAI (store) translates with an LLM: out.**

**Accessibility: done.** Library has text size and other options (gwj-accessibility-scripts), subtitles, button icons per pad, rebinding (Maaack options). Godot 4.5+ adds partial screen-reader support for Control nodes through AccessKit, so standard UI (dialogue boxes, menus) gets it for free.

## 3. Bridges to write (owner code, in this repo)

| Folder | Needs in the game | Size | Order |
|---|---|---|---|
| `auto_life_world_dialogue` (LifeTalk) | Dialogue Manager | ~260 lines | **Built 2026-12-09** |
| `auto_life_world_quests` (LifeQuests) | QuestSystem 2 | ~120 lines | 2nd |
| `auto_life_world_loot` (LifeLoot) | GLoot | ~100 lines | 3rd |

Each follows the LimboAI bridge: optional, separate folder, the main add-on never needs it, tests skip it when the other add-on isn't present.

## 4. Licence warnings

- **AGPLv3:** Markov Machine (names). Don't use.
- **GPLv3:** Player2 AI NPC (already removed from the library).
- **Generative AI:** LocalizationAI (LLM translation): out. The library's `quest-manager` store image file name mentions Gemini; the code itself is MIT.
- **Own licences, not MIT:** BLUE Quest Editor (no resale); Dynamic Faction Pro and Relationship Web (paid, licences not read).
- **Unstable:** library `quest-manager` (v0.1), Dialogic 2 (alpha). The store marks one Dialogue Manager version and one GLoot version as unstable: take the latest stable tag.

## Sources

- Dialogue Manager: https://store.godotengine.org/asset/nathanhoad/dialogue-manager/ , https://github.com/nathanhoad/godot_dialogue_manager , https://godotengine.org/asset-library/asset/3654
- Dialogic: https://github.com/dialogic-godot/dialogic/releases
- QuestSystem: https://github.com/shomykohai/quest-system , https://www.godotengine.org/asset-library/asset/3809
- Questify: https://godotengine.org/asset-library/asset/2674
- Quest Manager (library copy): https://store.godotengine.org/asset/hellboy-heaven/questmanager/
- BLUE Quest Editor: https://store.godotengine.org/asset/tomazod/blue-godot-quest-editor-addon/
- Godot-SQLite: https://godotengine.org/asset-library/asset/1686 , https://github.com/2shady4u/godot-sqlite
- GLoot: https://store.godotengine.org/asset/peter-kish/gloot/ , https://github.com/peter-kish/gloot
- Faction add-ons: https://oceancrow.itch.io/dynamic-faction-pro , https://forum.godotengine.org/t/relationship-web-npcs-who-remember-with-love-grudges-jealousy-and-families/147401
- Notice boards (nothing fit): https://godotengine.org/asset-library/asset/5073
- Utility AI: https://godotengine.org/asset-library/asset/edit/10326 , https://store.godotengine.org/asset/wahahayes/gdplanningai/
- Names: https://github.com/BirDt/markov-machine
- Localization: https://godotengine.org/asset-library/asset/5315 , https://store.godotengine.org/asset/carbonstore/localizationai/
- Accessibility: https://godotengine.org/releases/4.5/
- Cogito: https://store.godotengine.org/asset/philip-drobar/cogito/
