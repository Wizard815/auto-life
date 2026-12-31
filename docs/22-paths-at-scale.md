# 22. Paths and detail at scale

Built 2026-12-29/30 on branch `paths-at-scale`. Tests: `tests/test_paths.gd`, `tests/test_detail.gd`; benches:
`tests/bench_paths.gd`, `tests/bench.gd detail=7`; whole-world checks take `search=astar` (fingerprint, save_load_check)
and `detail=7` (run_health, bench). Research was done the same day by a research helper using web
search. Its sources are listed at the end, and points from memory or estimates are marked.

The goal is to make the sim's travel and its far-away work cheap enough for imported maps of thousands of places and
for a huge background world, without changing any world that doesn't ask for it.

## 1. What was slow

- **Every route was a whole-map search.** `LifeMap` kept one Dijkstra tree per start place, so the first ask from a
  new place searched the whole map. On a made-up map of 20,000 places that took 110 ms. Memory also grows with
  starts × places.
- **One road change threw every answer away.** Each closure (a war, a landslide, snow, a waystone) cleared every
  cached tree. Every later ask then searched the whole map again. In the bench this cost 124 ms per ask at 20,000
  places, and at 2,000 places the old code didn't finish.
- **The far world cost as much as the near world.** The economy was half of a day at 5,000 named people
  (150 of 300 ms). Most of that was carters passing gossip on in towns no player was near.

## 2. What was built

### Faster search on number arrays (every map)
- `LifeMap` now searches packed arrays (CSR: each place's half-links in one run of `PackedInt32Array` and
  `PackedFloat64Array`) instead of one Dictionary per place.
- Ties break exactly as before, so **every existing world is the same bit for bit**. `tests/fingerprint.gd` gives
  the same hash on the continent and on Japan.
- Speed: 3.7x faster per tree (2,000 places: 34 → 9 ms).
- `_adj`, `closed`, `passes`, `version` and every public call are unchanged.

### Big maps: A* with landmarks (`life_paths.gd`)
- **When it is used:** maps of `tree_below` places or more (3,000 by default), or any map with data
  `"paths": { "search": "astar" }`.
- **Landmarks (ALT):** 12 far-apart places, with the days from each to every place, worked out once at load **with
  every link open**.
  - Closing a link only ever makes trips longer, so these stay a true lower bound for every closure and every faction
    pass. They are never redone while the game runs (Delling & Wagner 2007).
  - Places on separate islands each get their own landmark, so "no road joins them" is known at once.
- **route / days:** A* guided by that bound. Ties break on (estimate, place number), so an answer depends only on the
  map as it is now, never on what was asked before. A loaded save routes exactly like the running game.
- **within:** a search that stops at the given days, nearest first, ties by place number.
- **Unreachable places fail at once.** Places get labels per traveller showing which can reach which, so asking for an
  unreachable place costs no search. That is A*'s worst case otherwise.
- **Repair instead of clearing.** Kept answers are dropped only if a changed link can alter them:
  - a shut link, only for routes that use it;
  - an opened link, only for routes where the landmark bound says a trip through it could be as quick;
  - a `within` answer, only if it holds one of the link's ends.

  Everything else is still exactly what a fresh search gives. `tests/test_paths.gd` checks this against a fresh map
  after 30 rounds of random closures.
- **Numbers (`tests/bench_paths.gd`, made-up maps, each place linked to its 7 nearest):**

  | places | new route (tree → A*) | within 3 days | asks around closures | load |
  |---|---|---|---|---|
  | 2,000 | 9.0 → 1.5 ms | 9.3 → 0.17 ms | 10.5 → 0.5 ms | 0.2 → 0.3 s |
  | 20,000 | 110 → 16 ms | 114 → 0.14 ms | 124 → 5 ms | 2.0 → 4.1 s |

- **Why small maps keep trees.** On the 179-place continent the whole sim runs about as fast or slightly faster on trees, because the
  same starts are asked again and again. It also keeps today's worlds bit for bit. A big-map world runs the whole sim
  fine: save/load is exact with `search=astar`, and event counts sit in the same range over seeds.

### Distance detail (`life_detail.gd`, docs/08 part F)
- Regions near a watcher (a player, a party, a loaded area) run every day. Regions far from all of them run once every
  `far_every` days and do that many days' work in one go.
- It is **off without data `"detail"`**: nothing changes and nothing extra goes in the save.

```json
"detail": { "near_days": 3, "linger_days": 3, "far_every": 7, "no_watchers": "far" }
```

- **near_days:** a region is near when one of its places is within this many travel days of a watcher.
- **linger_days:** a region stays near this long after the watcher leaves, so walking along a border doesn't flip a
  region back and forth (the hysteresis STALKER-likes use).
- **far_every:** regions take turns by their order, so the slow work is spread over the days.
- **Catching up:** a far region catches up only the days since it last ran.
- **Save/load:** today's answer is saved, so a loaded save never runs a far region twice in one day
  (`tests/test_detail.gd`).
- **Who uses it so far:**
  - **Markets:** production, workshops, use, spoilage and the price's pull to target are done for the whole span.
    Price moves `1 − (1 − smoothing)^span` of the way.
  - **Carters' gossip between two far towns:** passed on only on the far region's turn, and at most once per
    `far_every` days per road. News far from every player travels a bit slower.
- **Numbers:** continent, 5,000 named people, one watcher, near_days 1 (`tests/bench.gd detail=7`): economy
  150 → 69 ms a day, whole day 298 → 225 ms.
- **For other modules:** ask `w.detail.span(place)`. It returns 0 (skip today), 1 (a normal day) or n (do n days).
  `w.detail.tier(place)` gives "near" or "far". `w.detail.near_regions()` lists the near regions.

### Online hand-off helpers (`life_world.gd`)
The online layer already had `watch`, `show_group`, `hand_back` and `group_position`. Added:

- **`group_point(g)`:** where a group is on the map, in the map's "at" units, part way along its road. The game turns
  it into game metres and snaps it to its navmesh (`NavigationServer3D.map_get_closest_point`) when it shows the group.
- **`hand_back(id, strength, beaten_by, where)`:** `where = { from, to, t }` says where the game left the group, so the
  sim goes on from that spot and not from where it was shown. Half-way along a 1-day road it arrives 12 hours later.
- **`groups_to_hide(watcher, keep = 1.25)`:** shown groups now past the watcher's radius × keep. Show at R, give back
  past 1.25R, so a group on the edge isn't shown and hidden over and over.
- **`groups_seen_by`:** now one search around the watcher instead of a route per group. It gives the same answer (tested).

### The online node (`addons/auto_life_world_online/life_online.gd`, optional)
`LifeOnline` is a Node a game adds once per watcher. It decides which groups to show and where; the game spawns and frees
its own scenes on two signals.

- Every `every_seconds` it hands back groups past `radius_days x keep`, then shows up to `max_shown_per_check` new ones
  nearest first, so spawning is spread over frames.
- `group_shown(id, position, group)`: the position is the group's spot on its road in game metres (`metres_per_unit`),
  snapped to the navmesh when `nav_map` is set.
- `group_hidden(id)`: the game frees the scene and, from that handler, calls `give_back(id, strength_left, beaten_by,
  position)`. The sim goes on from the closest spot on the road the group was on.
- When the node leaves the tree it gives back everything it shows and stops watching.

### Danger (read only, `life_world.gd`)
For games, GM tools and encounter tables (the D&D kit asked for it). Each answer is 0..1, reads the state only (no
dice, nothing saved), and is worked out once per hour.

- `danger_at(place, days = 7)`: each raid, clash, march, fall or beating there in the last `days` days adds 0.2. Each
  band out fighting (monsters' and bandits', or anyone's raid, siege or attack) standing there or on a road into it
  adds 0.15.
- `road_danger(from, to)`: the worst place on the quickest road.
- `region_danger(region)`: the region's average, with the worst place counting double.

## 3. For games (the near-player layer)

The research points the same way for every game: STALKER, Assassin's Creed Unity's crowd LOD, and the Godot docs.

- Show only what is near (online), as cheap records everywhere else (offline). Hand over with the road position above.
- Use Godot's NavigationServer for walking:
  - reuse the path-query objects;
  - stagger re-asks over frames, not every frame;
  - ask the sim's map first whether the target can be reached at all, since an unreachable target is the navmesh's
    worst case.
- Turn avoidance (RVO) on only for agents within a few tens of metres of the player. It is costly with many agents.
- Use a flow field (one reverse search from the goal, every agent reads its next step) only when many agents share one
  goal: a siege, a mob, pilgrims to one shrine.

## 4. Next, if needed (not built)

1. **Batching on a worker thread.** Group route asks by destination and run them in a `WorkerThreadPool` with a time
   budget. That only pays once a game asks for hundreds of new routes a frame.
2. **A GDExtension (C++) search core** over the same packed arrays: the main speed lever after that, with no change
   to the API. My estimate is 30–100x, unmeasured.
3. **More users of distance detail:** people (23 ms a day), draws (16 ms) and gossip's weekly pass, each with the
   same `span()`. Each needs its own "what does n days at once mean" rule, and the owner should see each one.
4. **A region graph above places**, only if 20,000-place A* is still too slow after (2).
5. **Customizable contraction hierarchies**, only past about 100,000 places.

Not recommended for this sim:
- **D\* Lite:** each traveller would need its own saved search.
- **Contraction hierarchies, transit-node routing:** costly to keep up to date with closures this frequent.

## 5. Sources
- Botea, Müller, Schaeffer 2004, HPA*: https://webdocs.cs.ualberta.ca/~mmueller/ps/hpastar.pdf
- Harabor & Botea, HAA*: https://users.cecs.anu.edu.au/~dharabor/pathfinding.html
- Geisberger et al. 2008, Contraction Hierarchies: https://dblp.uni-trier.de/rec/conf/wea/GeisbergerSSD08.html
- Dibbelt, Strasser, Wagner 2014, Customizable CH: https://arxiv.org/abs/1402.0402
- Goldberg & Harrelson, ALT: https://www.cs.princeton.edu/courses/archive/spring06/cos423/Handouts/GH05.pdf
- Delling & Wagner 2007, landmark-based routing in dynamic graphs: https://i11www.iti.kit.edu/extra/publications/dw-lbrdg-07.pdf
- Bast et al. 2007, transit-node routing: https://ae.iti.kit.edu/956.php
- Koenig & Likhachev, D* Lite: https://www.cs.cmu.edu/~maxim/files/DLite_aaai02_abs.htm
- Ramalingam & Reps, dynamic shortest paths: https://cs.uwaterloo.ca/research/tr/2005/CS-2005-14.pdf
- RimWorld regions: https://ludeon.com/forums/index.php?msg=34212
- Dwarf Fortress paths: https://dwarffortresswiki.org/index.php/Path
- Age of Empires IV pathing (GDC 2022): https://gdcvault.com/play/1028036/Pathing-in-Age-of-Empires
- Flow fields (Supreme Commander 2 write-up): https://howtorts.github.io/2014/01/05/flow-field-improvements.html
- Dijkstra maps: https://roguebasin.com/index.php/Dijkstra
- STALKER A-Life: https://gamedeveloper.com/design/a-life-an-insight-into-ambitious-ai
- Assassin's Creed Unity crowds (GDC 2015): https://www.gdcvault.com/play/1022141/Massive-Crowd-on-Assassin-s
- Godot navigation performance: https://docs.godotengine.org/en/stable/tutorials/navigation/navigation_optimizing_performance.html
- Godot NavigationServer: https://docs.godotengine.org/en/stable/tutorials/navigation/navigation_using_navigationservers.html
- Godot WorkerThreadPool: https://docs.godotengine.org/en/stable/classes/class_workerthreadpool.html
