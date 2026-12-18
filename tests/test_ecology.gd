extends SceneTree
## Dungeon ecosystems (owner L71-L74, docs/12-dungeons.md "Ecosystems", life_ecology.gd).
## Run: godot --headless --path . -s tests/test_ecology.gd

var failed := 0
var passed := 0


func check(ok: bool, what: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("FAIL: ", what)


func _init() -> void:
	_small_rank()
	_mana_and_floors()
	_eat_and_starve()
	_boss_dies()
	_quiet_when_tamed()
	_blocked_leaks()
	_crowding_neglect()
	_hunt()
	_regions()
	_move_in_and_walk()
	_no_species()
	_save_load()
	print("%d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


## The test vale with three regions: east (deepcut, old_fort, wilds), vale (the rest) and far (southport). east and far
## both touch vale, never each other.
func _vale(dungeons: Array, eco := {}, species := {}) -> Dictionary:
	var data := LifeWorld.load_json("res://tests/data/fantasy_vale.json")
	for p: Dictionary in data.places:
		p.region = "east" if p.id in ["deepcut", "old_fort", "wilds"] else ("far" if p.id == "southport" else "vale")
	data.factions.beasts = { "kind": "monster", "might": 1.0 }
	data.factions.crawlers = { "kind": "monster", "might": 1.0 }
	data.dungeon_rules = { "ranks": ["F", "E", "D", "C", "B", "A", "S"], "floors": { "F": 1, "C": 3, "S": [10, 12] },
		"speed": { "F": 1.0, "C": 1.5 }, "leak_at": 0.6, "after_break": 0.3, "rebirth_days": 5, "crumble_hours": 1,
		"breaks": [{ "kind": "flood", "weight": 1, "days": 2 }],
		"ecology": { "room": 20, "full_chain_from": "C", "mana": { "base": 0, "per_floor": 1, "by_rank": { "S": 2 } } } }
	data.dungeon_rules.ecology.merge(eco, true)
	data.species = species if not species.is_empty() else _chain()
	data.dungeons = dungeons
	return data


func _chain() -> Dictionary:
	return {
		"small_a": { "name": "PLACEHOLDER small kind", "tier": 0, "faction": "beasts", "home": "east", "mana": [0, 10], "harvest": { "good_meat": 2, "good_hide": 0.5 } },
		"small_b": { "name": "PLACEHOLDER small kind two", "tier": 0, "home": "east", "mana": [0, 10] },
		"hunter_a": { "name": "PLACEHOLDER hunter", "tier": 1, "faction": "crawlers", "home": "east", "eats": ["small_a", "small_b"], "mana": [1, 10] },
		"big_a": { "name": "PLACEHOLDER big hunter", "tier": 2, "faction": "crawlers", "home": "east", "eats": ["hunter_a"], "mana": [2, 10] },
		"top_a": { "name": "PLACEHOLDER top", "tier": 3, "faction": "beasts", "home": "east", "eats": ["big_a", "small_a"] },
	}


func _heads(w: LifeWorld, id: String, sp: String) -> float:
	var n := 0.0
	for f: Dictionary in w.dungeons.dungeon(id).eco.floors:
		n += float(f.heads.get(sp, 0.0))
	return n


## L74: below full_chain_from a dungeon is one small kind and a boss; from it on, a full chain.
func _small_rank() -> void:
	var w := LifeWorld.new(_vale([{ "id": "tiny", "place": "deepcut", "type": "ancient", "rank": "F", "break_days": 900, "monsters": { "faction": "beasts", "size": 2 } },
		{ "id": "big", "place": "old_fort", "type": "ancient", "rank": "C", "break_days": 900, "monsters": { "faction": "beasts", "size": 2 } }]))
	var tiny := w.dungeons.ecology("tiny")
	var tiers: Array = tiny.cast.map(func(id): return int(w.data.species[id].tier))
	check(tiers == [0, 3] and tiny.top == "top_a", "a small rank is one small kind plus the boss (%s)" % [tiny.cast])
	check(tiny.floors.size() == 1 and tiny.floors[0].heads.get("top_a", 0) == 1 and tiny.floors[0].heads.get(tiny.cast[0], 0) == 20,
		"the small kind fills its floor; the boss is one head (%s)" % [tiny.floors])
	var big := w.dungeons.ecology("big")
	var btiers: Array = big.cast.map(func(id): return int(w.data.species[id].tier))
	check(btiers == [0, 0, 1, 2, 3], "a bigger rank gets the full chain (%s)" % [big.cast])


## Mana is denser deeper down (base + per_floor x depth, x the rank's factor); species live on the floors their mana
## fits; terrains are picked per floor (min_depth); a terrain's room factor sizes the floor.
func _mana_and_floors() -> void:
	var w := LifeWorld.new(_vale([{ "id": "deep", "place": "deepcut", "type": "ancient", "rank": "C", "break_days": 900, "monsters": { "faction": "beasts", "size": 2 } },
		{ "id": "s", "place": "wilds", "type": "ancient", "rank": "S", "floors": 2, "break_days": 900, "monsters": { "faction": "beasts", "size": 2 } }],
		{ "terrains": [{ "id": "ground_a", "weight": 1 }, { "id": "ground_b", "weight": 1, "min_depth": 3, "room": 2.0 }] }))
	var e := w.dungeons.ecology("deep")
	var mana: Array = e.floors.map(func(f): return f.mana)
	check(mana == [1.0, 2.0, 3.0], "mana grows with depth (%s)" % [mana])
	check(is_equal_approx(float(w.dungeons.ecology("s").floors[1].mana), 4.0), "a rank factor scales the mana")
	check(e.floors[0].terrain == "ground_a" and e.floors[1].terrain == "ground_a", "terrains keep their min_depth")
	var t3: String = e.floors[2].terrain
	check(t3 in ["ground_a", "ground_b"] and is_equal_approx(float(e.floors[2].room), 40.0 if t3 == "ground_b" else 20.0), "a terrain's room factor sizes the floor (%s)" % t3)
	check(not e.floors[0].heads.has("big_a") and e.floors[1].heads.has("big_a") and e.floors[0].heads.has("hunter_a"),
		"a kind lives where its mana fits: big hunters only from floor 2 (%s)" % [e.floors.map(func(f): return f.heads.keys())])


## Prey grow back, hunters eat them, and a hunter with nothing to eat starves, shrinks and climbs.
func _eat_and_starve() -> void:
	var w := LifeWorld.new(_vale([{ "id": "d", "place": "deepcut", "type": "ancient", "rank": "C", "floors": 1, "break_days": 900,
		"species": ["small_a", "hunter_a", "top_a"], "monsters": { "faction": "beasts", "size": 2 } }]))
	var e: Dictionary = w.dungeons.dungeon("d").eco
	var h: Dictionary = e.floors[0].heads
	check(is_equal_approx(float(e.floors[0].cap.small_a), 20.0 * 4.0 / 6.0) and is_equal_approx(float(e.floors[0].cap.hunter_a), 20.0 * 2.0 / 6.0),
		"each kind's share of the room goes by tier (%s)" % [e.floors[0].cap])
	h.small_a = 4.0
	w.advance_days(1)
	var after := float(h.small_a)
	check(after > 4.0 - 0.0 and after < 13.4, "thinned prey grow back toward their share (%.2f)" % after)
	var before_hunt := float(h.hunter_a)
	h.small_a = 10.0
	h.hunter_a = 10.0
	w.dungeons._eco().tick(w.dungeons.dungeon("d"))
	check(float(h.small_a) < 10.0 * 1.3 and float(h.small_a) < 10.0 + 10.0 * 0.3 * 0.25, "hunters eat the prey (%.2f)" % float(h.small_a))
	var seen := []
	w.dungeons.dungeon_changed.connect(func(_id, what, detail): seen.append([what, detail]))
	h.erase("small_a")
	h.hunter_a = 6.0
	w.dungeons._eco().tick(w.dungeons.dungeon("d"))
	check(float(h.get("hunter_a", 0.0)) < 6.0 and seen.has(["starving", "hunter_a"]) and e.floors[0].starving == ["hunter_a"],
		"with nothing to eat the hunters starve and shrink (%.2f, %s)" % [float(h.get("hunter_a", 0.0)), seen])
	check(float(e.out.get("hunter_a", 0.0)) > 0.0 or w.s.groups.any(func(g): return g.get("species", "") == "hunter_a"),
		"some starving hunters climb out (overhunting pushes them up)")
	check(before_hunt > 0.0, "the hunters were there to begin with")


## A dead boss: the kind it eats booms, crowds, is pushed up a floor and leaks out, as itself in its faction.
func _boss_dies() -> void:
	var w := LifeWorld.new(_vale([{ "id": "d", "place": "deepcut", "type": "ancient", "rank": "F", "break_days": 900, "rebirth_days": 900,
		"species": ["small_a", "top_a"], "monsters": { "faction": "crawlers", "size": 2 } }]))
	var seen := []
	w.dungeons.dungeon_changed.connect(func(_id, what, detail): seen.append([what, detail]))
	w.advance_days(10)
	check(seen.filter(func(x): return x[0] in ["crowded", "leak", "moved_up"]).is_empty() and float(w.dungeons.dungeon("d").eco.crowd) == 0.0,
		"with its boss the chain holds: no crowding, no leaks (%s)" % [seen])
	w.dungeons.beat_boss("d", "player_1")
	var pic := w.dungeons.ecology("d")
	check(pic.booming == "small_a" and not pic.floors[0].heads.has("top_a"), "no boss: the kind below it booms (%s)" % pic.booming)
	w.advance_days(12)
	var whats: Array = seen.map(func(x): return x[0])
	check(float(w.dungeons.dungeon("d").eco.crowd) > 0.0 and whats.has("crowded") and whats.has("moved_up"), "it booms past the room and crowds (%.2f, %s)" % [float(w.dungeons.dungeon("d").eco.crowd), whats])
	var leaks: Array = w.events_of("dungeon_leak")
	var groups: Array = w.s.groups.filter(func(g): return g.get("dungeon", "") == "d")
	check(not leaks.is_empty() and leaks.all(func(x): return x.species == "small_a"), "the surplus off floor 1 leaks out as that species (%d leaks)" % leaks.size())
	check(not groups.is_empty() and groups.all(func(g): return g.faction == "beasts" and g.species == "small_a" and g.job == "roam"),
		"the leaking group is that species, in its own faction (%s)" % [groups.map(func(g): return [g.faction, g.get("species", "")])])
	check(groups.size() <= 2, "leak_max still caps the groups out at once")
	# A broken one floods with the crowded kind.
	var fd := _vale([{ "id": "f", "place": "deepcut", "type": "ancient", "rank": "F", "break_days": 900, "rebirth_days": 900,
		"species": ["small_a", "top_a"], "monsters": { "faction": "crawlers", "size": 2 } }])
	var fw := LifeWorld.new(fd)
	fw.dungeons.beat_boss("f", "p")
	fw.advance_days(8)
	fw.advance(5)
	var d := fw.dungeons.dungeon("f")
	d.life = int(d.life) + 1
	fw.dungeons._set_claim(d, fw.dungeons._boss_id(d), "boss")
	d.neglect = 1.0
	fw.advance(1)
	var floods: Array = fw.s.groups.filter(func(g): return g.get("flood", false))
	check(not floods.is_empty() and floods.all(func(g): return g.faction == "beasts" and g.species == "small_a"),
		"a break floods with whatever is crowded (%s)" % [floods.map(func(g): return [g.faction, g.get("species", "")])])
	# A reborn boss is a new head of the top kind; the boom stops.
	check(fw.dungeons.ecology("f").booming == "" and fw.dungeons.ecology("f").floors[0].heads.get("top_a", 0) == 1, "a reborn boss ends the boom")


## DG-21 (owner: "stay quiet when tamed"): with ecology.quiet_when_tamed, a bossless dungeon in a tamed region doesn't
## boom; untamed it booms as before; untaming it brings the boom back; the knob off changes nothing.
func _quiet_when_tamed() -> void:
	var make := func(heart: String, quiet: Variant, block := true) -> LifeWorld:
		var eco := {} if quiet == null else { "quiet_when_tamed": quiet }
		var dd := _vale([{ "id": "d", "place": "deepcut", "type": "ancient", "rank": "F", "break_days": 900, "rebirth_days": 900,
			"species": ["small_a", "top_a"], "monsters": { "faction": "crawlers", "size": 2 } }], eco)
		if block:
			dd.dungeon_rules.rebirth_block = { "relic_states": ["attuned"], "when": "all" }
		dd.relics = [{ "id": "heart", "place": "wilds", "state": heart }]
		var w: LifeWorld = LifeWorld.new(dd)
		w.dungeons.beat_boss("d", "player_1")
		return w
	var stirred := func(w: LifeWorld) -> int:
		return w.events_of("dungeon_crowded").size() + w.events_of("dungeon_leak").size() + w.events_of("dungeon_moved_up").size()
	var tw: LifeWorld = make.call("attuned", true)
	check(tw.dungeons.ecology("d").booming == "", "tamed and quiet: nothing booms (%s)" % tw.dungeons.ecology("d").booming)
	tw.advance_days(60)
	check(stirred.call(tw) == 0 and float(tw.dungeons.dungeon("d").eco.crowd) == 0.0 and _heads(tw, "d", "small_a") <= 20.0 + 0.01,
		"tamed and quiet: no crowding, no leaks over 60 days (%d events, %.1f heads)" % [stirred.call(tw), _heads(tw, "d", "small_a")])
	check(not tw.dungeons.dungeon("d").boss_alive, "and still no boss is born (rebirth_block)")
	var uw: LifeWorld = make.call("known", true)
	check(uw.dungeons.ecology("d").booming == "small_a", "untamed: the kind below booms as before")
	uw.advance_days(60)
	check(not uw.events_of("dungeon_leak").is_empty() and float(uw.dungeons.dungeon("d").eco.crowd) > 0.0, "untamed: it crowds and leaks as before")
	var bw: LifeWorld = make.call("attuned", true)
	bw.advance_days(30)
	check(stirred.call(bw) == 0, "quiet while tamed")
	bw.relics.set_state("heart", "known", "goblins")
	check(bw.dungeons.ecology("d").booming == "small_a", "untamed mid-run: the boom is back the same day")
	bw.advance_days(30)
	check(not bw.events_of("dungeon_leak").is_empty(), "untamed mid-run: it crowds and leaks again (%d leaks)" % bw.events_of("dungeon_leak").size())
	# Its own states, without rebirth_block.
	var ow: LifeWorld = make.call("attuned", { "relic_states": ["attuned"] }, false)
	ow.advance_days(30)
	check(ow.dungeons.ecology("d").booming == "" and ow.events_of("dungeon_leak").is_empty(), "quiet_when_tamed can name its own relic states")
	# Off (false or left out): the same future as today.
	var a: LifeWorld = make.call("attuned", null)
	var b: LifeWorld = make.call("attuned", false)
	a.advance_days(40)
	b.advance_days(40)
	check(var_to_str(a.s) == var_to_str(b.s) and not a.events_of("dungeon_leak").is_empty(), "knob off or absent: same world as before, booms in a tamed region")


## DG-30: a leak that can't leave (leak_max groups out) goes back on floor 1 only as far as the floor holds; the rest
## scatters. Before, it piled up on floor 1 and the crowding broke the dungeon every few days.
func _blocked_leaks() -> void:
	var dd := _vale([{ "id": "d", "place": "deepcut", "type": "ancient", "rank": "C", "break_days": 60, "rebirth_days": 900,
		"species": ["small_a", "top_a"], "monsters": { "faction": "beasts", "size": 2 } }], { "prey_over": 1.5 })
	dd.dungeon_rules.leak_max = 0
	var w := LifeWorld.new(dd)
	var worst := 0.0
	for day in 200:
		w.advance_days(1)
		var f0: Dictionary = w.dungeons.dungeon("d").eco.floors[0]
		var total := 0.0
		for k: String in f0.heads:
			total += float(f0.heads[k])
		worst = maxf(worst, total)
	check(worst <= 20.0 * 1.5 + 0.01, "a blocked leak never piles floor 1 past room x prey_over (worst %.1f)" % worst)
	check(w.events_of("dungeon_leak").is_empty(), "with leak_max 0 nothing leaks out")
	var breaks := w.events_of("dungeon_break").size()
	dd.dungeon_rules.ecology.crowd_to_neglect = 0.0
	var tw := LifeWorld.new(dd)
	tw.advance_days(200)
	var timer_only := tw.events_of("dungeon_break").size()
	check(breaks <= timer_only, "it breaks no more often than its timer alone (%d vs %d in 200 days)" % [breaks, timer_only])


## L71: overcrowding adds to neglect (the timer stays), so a crowded dungeon breaks sooner.
func _crowding_neglect() -> void:
	# A real imbalance: the boss is beaten, the kind below booms and crowds until a new boss is born (DG-30: a healthy
	# chain with its boss overshooting by prey_over is not crowding).
	var broke_at := func(to_neglect: float) -> int:
		var w := LifeWorld.new(_vale([{ "id": "d", "place": "deepcut", "type": "ancient", "rank": "F", "break_days": 20, "rebirth_days": 6,
			"species": ["small_a", "top_a"], "monsters": { "faction": "beasts", "size": 2 } }], { "prey_over": 2.0, "crowd_to_neglect": to_neglect }))
		w.dungeons.beat_boss("d", "player_1")
		for i in 60 * 24:
			w.advance(1)
			if int(w.dungeons.dungeon("d").breaks) > 0:
				return w.hour
		return -1
	var plain: int = broke_at.call(0.0)
	var crowded: int = broke_at.call(0.5)
	check(plain > 0 and crowded > 0 and crowded < plain - 48, "overcrowding adds to neglect: it breaks sooner (%d vs %d hours)" % [crowded, plain])
	var steady := func(to_neglect: float) -> int:
		var w := LifeWorld.new(_vale([{ "id": "d", "place": "deepcut", "type": "ancient", "rank": "F", "break_days": 20,
			"species": ["small_a", "top_a"], "monsters": { "faction": "beasts", "size": 2 } }], { "prey_over": 2.0, "crowd_to_neglect": to_neglect }))
		for i in 40 * 24:
			w.advance(1)
			if int(w.dungeons.dungeon("d").breaks) > 0:
				return w.hour
		return -1
	var calm: int = steady.call(0.0)
	check(abs(calm - 20 * 24) <= 2, "with crowd_to_neglect 0 the timer is as before (%d)" % calm)
	check(steady.call(0.5) == calm, "with its boss, a chain that overshoots by prey_over doesn't speed the break (DG-30)")


## L73: hunt takes heads and returns the harvest from data; the boss can't be hunted.
func _hunt() -> void:
	var w := LifeWorld.new(_vale([{ "id": "d", "place": "deepcut", "type": "ancient", "rank": "C", "break_days": 900, "species": ["small_a", "small_b", "hunter_a", "big_a", "top_a"],
		"monsters": { "faction": "beasts", "size": 2 } }]))
	var seen := []
	w.dungeons.dungeon_changed.connect(func(_id, what, detail): seen.append([what, detail]))
	var before := float(w.dungeons.dungeon("d").eco.floors[0].heads.small_a)
	var got := w.dungeons.hunt("d", 1, "small_a", 3, "player_1")
	check(got == { "good_meat": 6.0, "good_hide": 1.5 }, "hunt returns the harvest per head from data (%s)" % [got])
	check(is_equal_approx(float(w.dungeons.dungeon("d").eco.floors[0].heads.small_a), before - 3.0) and seen.has(["hunted", "small_a"]) \
		and not w.events_of("dungeon_hunted").is_empty() and int(w.dungeons.ecology("d").hunted.small_a) == 3, "it takes the heads, counts them and tells")
	check(w.dungeons.hunt("d", 1, "small_b", 2, "p") == {}, "a kind with no harvest data gives nothing (the heads are still taken)")
	check(w.dungeons.hunt("d", 3, "top_a", 1, "p") == {} and w.dungeons.hunt("d", 9, "small_a", 1, "p") == {} and w.dungeons.hunt("nope", 1, "small_a", 1, "p") == {},
		"the boss, a missing floor or dungeon: nothing")
	check(w.dungeons.hunt("d", 1, "small_a", 999, "p").good_meat == 2.0 * floorf(before - 3.0 + 1e-6), "never more heads than there are")
	var c := LifeWorld.new(_vale([{ "id": "d", "place": "deepcut", "type": "ancient", "rank": "C", "break_days": 900, "species": ["small_a", "hunter_a", "top_a"],
		"monsters": { "faction": "beasts", "size": 2 } }]))
	var f1 := float(c.dungeons.dungeon("d").eco.floors[0].heads.small_a)
	var f3 := float(c.dungeons.dungeon("d").eco.floors[2].heads.small_a)
	c.dungeons.clear_floor("d", "p", 1)
	check(is_equal_approx(float(c.dungeons.dungeon("d").eco.floors[0].heads.small_a), f1 * 0.5) and is_equal_approx(float(c.dungeons.dungeon("d").eco.floors[2].heads.small_a), f3),
		"clearing a floor takes heads off that floor only (from the top)")


## L72: species come from the dungeon's region, sometimes from the one next door, never from far away.
func _regions() -> void:
	var sp := {
		"home_kind": { "tier": 0, "home": "east" },
		"next_kind": { "tier": 0, "home": "vale", "spill": 0.5 },
		"far_kind": { "tier": 0, "home": "far" },
		"top_kind": { "tier": 3, "home": "east" },
	}
	var w := LifeWorld.new(_vale([], {}, sp))
	var count := {}
	for i in 300:
		var d := w.dungeons.make("t%d" % i, "deepcut", "ancient", 900, {}, "", false, -1.0, "F")
		count[d.eco.cast[0]] = int(count.get(d.eco.cast[0], 0)) + 1
	check(int(count.get("home_kind", 0)) > int(count.get("next_kind", 0)) and int(count.get("next_kind", 0)) > 40 and not count.has("far_kind"),
		"home region mostly, the next region sometimes, a far one never (%s)" % [count])
	check(w.dungeons._eco().neighbours("east").has("vale") and not w.dungeons._eco().neighbours("east").has("far"), "regions touch where a link joins them")
	var own := _vale([], { "own_faction": 50.0 }, { "a": { "tier": 0, "home": "east" }, "b": { "tier": 0, "home": "east", "faction": "crawlers" } })
	var wo := LifeWorld.new(own)
	var b := 0
	for i in 100:
		if wo.dungeons.make("o%d" % i, "deepcut", "ancient", 900, { "faction": "crawlers" }, "", false, -1.0, "F").eco.cast[0] == "b":
			b += 1
	check(b > 85, "a dungeon's own monster faction weights its species (%d of 100)" % b)


## A move-in brings its faction's species; a walking boss takes its kind along.
func _move_in_and_walk() -> void:
	var data := _vale([{ "id": "d", "place": "wilds", "type": "ancient", "rank": "F", "rebirth_days": 900, "break_days": 900,
		"species": ["small_a", "top_a"], "monsters": { "faction": "beasts", "size": 4 } }], {}, {})
	data.species.wolf_top = { "tier": 2, "faction": "wolves", "home": "east", "eats": ["small_a"] }
	data.dungeon_rules.move_in_chance = 1.0
	data.dungeon_rules.move_in_range = 2.5
	data.factions.wolves = { "kind": "monster", "might": 1.0 }
	data.lairs = [{ "place": "old_fort", "faction": "wolves", "members": 20 }]
	var w := LifeWorld.new(data)
	w.dungeons.beat_boss("d", "p")
	w.advance_days(2)
	var e := w.dungeons.ecology("d")
	check(w.dungeons.holder("d") == "wolves" and e.top == "wolf_top" and not e.cast.has("top_a") and e.booming == "",
		"a group moving in brings its faction's species as the new top (%s)" % [e.cast])
	var bw := _vale([{ "id": "walk", "place": "deepcut", "type": "ancient", "rank": "F", "break_days": 2, "species": ["small_b", "top_a"],
		"monsters": { "faction": "beasts", "size": 3 } }])
	bw.dungeon_rules.breaks = [{ "kind": "boss_walks", "weight": 1 }]
	var ww := LifeWorld.new(bw)
	ww.advance_days(3)
	var walked: Array = ww.s.dungeons.values().filter(func(x): return x.id != "walk")
	check(walked.size() == 1 and walked[0].eco.cast == ["small_b", "top_a"], "a walking boss takes its food chain to new ground")


## Without species data nothing changes: no eco state, no calls that do anything.
func _no_species() -> void:
	var data := _vale([{ "id": "d", "place": "deepcut", "type": "mana", "rank": "C", "break_days": 4, "monsters": { "faction": "beasts", "size": 3 } }])
	data.erase("species")
	var w := LifeWorld.new(data)
	w.advance_days(20)   # long enough that the hourly leak roll comes up on any dice stream
	check(not w.dungeons.ecology_on() and w.s.dungeons.values().all(func(d): return not d.has("eco")), "no species: no ecosystem state")
	check(w.dungeons.ecology("d") == {} and w.dungeons.hunt("d", 1, "small_a", 1, "p") == {}, "no species: ecology() and hunt() give nothing")
	check(not w.events_of("dungeon_leak").is_empty(), "no species: the random leak as before")


## Save then load gives the same future, mid-boom.
func _save_load() -> void:
	var make_data := func() -> Dictionary:
		return _vale([{ "id": "d", "place": "old_fort", "type": "ancient", "rank": "C", "break_days": 6, "rebirth_days": 4, "monsters": { "faction": "beasts", "size": 3 } },
			{ "id": "e", "place": "deepcut", "type": "ancient", "rank": "F", "break_days": 900, "rebirth_days": 900, "monsters": { "faction": "beasts", "size": 3 } }])
	var a := LifeWorld.new(make_data.call())
	a.dungeons.beat_boss("e", "p")
	a.advance_days(9)
	var b := LifeWorld.new(make_data.call())
	b.from_bytes(a.to_bytes())
	for i in 20:
		a.advance_days(1)
		b.advance_days(1)
		a.dungeons.hunt("d", 1, "small_a", 1, "p")
		b.dungeons.hunt("d", 1, "small_a", 1, "p")
	check(var_to_bytes(a.to_dict()) == var_to_bytes(b.to_dict()), "ecosystems: same future after a save and load")
	check(not a.events_of("dungeon_leak").is_empty(), "the saved world did leak (the test runs the ecosystem)")
