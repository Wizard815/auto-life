extends SceneTree
## Dungeon makers (docs/12-dungeons.md): start dungeons and the first-tame gate (DG-5), the region rank pool (DG-6)
## and partial taming (DG-13).
## Run: godot --headless --path . -s tests/test_dungeon_makers.gd

var failed := 0
var passed := 0


func check(ok: bool, what: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("FAIL: ", what)


func _init() -> void:
	_no_data()
	_start()
	_gate()
	_pool()
	_share()
	_save_load()
	print("%d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


## The test vale plus two wild regions: north (n1..n6, a chain off wilds) and south (s1..s6, a chain off kingsreach).
func _vale(rules := {}, dungeons := []) -> Dictionary:
	var data := LifeWorld.load_json("res://tests/data/fantasy_vale.json")
	for side: String in ["n", "s"]:
		var prev := "wilds" if side == "n" else "kingsreach"
		for i in range(1, 7):
			var id := "%s%d" % [side, i]
			data.places.append({ "id": id, "kind": "wild" if i % 2 == 1 else "hill", "region": "north" if side == "n" else "south", "at": [0, 0] })
			data.links.append({ "a": prev, "b": id, "days": 1 })
			prev = id
	data.factions.beasts = { "kind": "monster", "might": 1.0 }
	data.dungeon_rules = { "ranks": ["F", "E", "D", "C", "B", "A", "S"], "floors": { "F": 1, "C": 3, "S": [10, 12] },
		"leak_at": 0.6, "leak_chance": 0.0, "after_break": 0.3, "rebirth_days": 5, "crumble_hours": 1,
		"breaks": [{ "kind": "flood", "weight": 1, "days": 2 }] }
	data.dungeon_rules.merge(rules, true)
	data.dungeons = dungeons
	return data


func _maker(m := {}) -> Dictionary:
	var out := { "every_days": 1, "first_day": 1, "max": 20, "break_days": 900, "rank": "F",
		"places": ["n1", "n2", "n3", "n4", "n5", "n6", "s1", "s2", "s3", "s4", "s5", "s6"], "monsters": { "faction": "beasts", "size": 3 } }
	out.merge(m, true)
	return out


func _made(w: LifeWorld, f := "mother") -> Array:
	return w.s.dungeons.values().filter(func(x): return x.made_by == f and x.state != "gone")


## Without the new keys (or with them inert) the world is the same, bit for bit, and no state is added.
func _no_data() -> void:
	var plain := _vale()
	plain.factions.mother = { "kind": "free", "makes_dungeons": _maker({ "block_relic_states": ["attuned"], "block_by": "region" }) }
	plain.relics = [{ "id": "h1", "place": "n3", "state": "known" }]
	var a := LifeWorld.new(plain)
	a.advance_days(20)
	var inert := plain.duplicate(true)
	inert.dungeon_rules.start = { "count": 0 }
	inert.factions.mother.makes_dungeons.block_by = "share"
	inert.factions.mother.makes_dungeons.block_range = 0.0
	var b := LifeWorld.new(inert)
	b.advance_days(20)
	check(a.to_bytes() == b.to_bytes(), "start count 0 and block_by share with nothing tamed: the same world as before")
	var big := plain.duplicate(true)
	big.dungeon_rules.region_pool = { "default": 1000000 }
	var c := LifeWorld.new(big)
	c.advance_days(20)
	check(a.to_bytes() == c.to_bytes(), "a pool too big to matter: the same world")
	check(not a.s.has("maker_open") and a.dungeons.pool_left("north") == INF and not a.dungeons.pool_on(), "no pool: pool_left is INF, no new state")


func _start() -> void:
	var st := { "count": 8, "ranks": ["F", "C"], "neglect": [0.1, 0.4], "claimed": 0.5, "break_days": 900,
		"monsters": { "faction": "beasts", "size": 3 } }
	var dd := _vale({ "start": st })
	dd.relics = [{ "id": "h1", "place": "n2", "state": "known" }]
	var w := LifeWorld.new(dd)
	var all: Array = w.s.dungeons.values()
	var places: Array = all.map(func(x): return x.place)
	var bad: Array = places.filter(func(p): return w.s.settlements.has(p) or p == "deepcut" or p == "n2")
	check(all.size() == 8, "8 start dungeons (%d)" % all.size())
	check(bad.is_empty(), "never at a town, a site or a relic's place (%s)" % [bad])
	var unique := {}
	for p: String in places:
		unique[p] = true
	check(unique.size() == 8, "one per place")
	check(all.all(func(x): return str(x.id).begins_with("start_") and x.rank in ["F", "C"] and float(x.neglect) >= 0.1 and float(x.neglect) <= 0.4),
		"ids start_N, ranks from the list, neglect inside [0.1, 0.4]")
	var empty: Array = all.filter(func(x): return not x.boss_alive)
	check(not empty.is_empty() and empty.size() < 8 and empty.all(func(x): return x.type == "ancient" and int(x.reborn_at) > 0 and x.claim.holder == ""),
		"about half are empty ancient ones waiting for a boss (%d)" % empty.size())
	check(LifeWorld.new(dd).to_bytes() == w.to_bytes(), "seeded: the same start every time")
	var other := dd.duplicate(true)
	other.seed = int(dd.get("seed", 1)) + 7
	var wo := LifeWorld.new(other)
	check(wo.s.dungeons.values().map(func(x): return x.place) != places, "another seed, other places")
	# Place kinds.
	var hd := _vale({ "start": { "count": 20, "places": ["hill"], "ranks": ["F"] } })
	var wh := LifeWorld.new(hd)
	check(wh.s.dungeons.size() == 6 and wh.s.dungeons.values().all(func(x): return wh.map.kind_of(x.place) == "hill"),
		"only the given place kinds, and no more than there are free places (%d)" % wh.s.dungeons.size())
	# They run: a claimed start dungeon builds neglect.
	var claimed: Dictionary = all.filter(func(x): return x.boss_alive)[0]
	var n0 := float(claimed.neglect)
	w.advance_days(2)
	check(float(w.dungeons.dungeon(claimed.id).neglect) > n0, "a claimed start dungeon builds neglect")


## start_after "first_tame": nothing until a region is tamed, no knob counts before; open stays open.
func _gate() -> void:
	var dd := _vale()
	dd.settings = [{ "id": "spawn_pace", "label": "pace", "min": 0, "max": 100, "step": 1, "default": 1.0 }]
	dd.factions.mother = { "kind": "free", "makes_dungeons": _maker({ "start_after": "first_tame", "every_days": 2, "every_knob": "spawn_pace",
		"block_relic_states": ["attuned"], "block_by": "share" }) }
	dd.relics = [{ "id": "h1", "place": "n6", "state": "known" }, { "id": "h2", "place": "s6", "state": "known" }]
	var w := LifeWorld.new(dd)
	w.advance_days(15)
	check(_made(w).is_empty() and w.dungeons.maker_opened("mother") == -1 and not w.s.has("maker_open"), "before any region is tamed: nothing is made")
	w.s.settings.spawn_pace = 50.0
	w.advance_days(5)
	check(_made(w).is_empty(), "a knob can't speed it up before the gate opens")
	w.s.settings.spawn_pace = 1.0
	w.relics.set_state("h1", "attuned", "crown")
	w.advance_days(1)
	var opened := w.dungeons.maker_opened("mother")
	check(opened == w.day() or opened == w.day() - 1, "a region tamed: the gate opens (day %d)" % opened)
	check(_made(w).is_empty(), "the first one comes every_days after the gate opens")
	w.advance_days(6)
	var after: Array = _made(w)
	check(not after.is_empty() and after.all(func(x): return w.map.region_of(x.place) == "south"),
		"then dungeons form, never in the tamed region (%d)" % after.size())
	w.relics.set_state("h1", "known", "crown")
	var n := after.size()
	w.advance_days(6)
	check(w.dungeons.maker_opened("mother") == opened and _made(w).size() > n, "once open it stays open, even when the region goes wild again")
	check(not w.events_of("dungeon_makers_open").is_empty(), "the opening is told")


func _pool() -> void:
	var rules := { "region_pool": { "default": 4, "by_region": { "north": 5 }, "cost": { "F": 1, "C": 3, "S": 7 } } }
	var dd := _vale(rules, [{ "id": "placed", "place": "s1", "type": "ancient", "rank": "C", "break_days": 900, "monsters": { "faction": "beasts", "size": 3 } }])
	dd.factions.mother = { "kind": "free", "makes_dungeons": _maker({ "rank": ["F", "C", "S"], "places": ["n1", "n2", "n3", "n4", "n5", "s2", "s3", "s4"] }) }
	var w := LifeWorld.new(dd)
	check(w.dungeons.pool_on() and w.dungeons.pool_size("north") == 5.0 and w.dungeons.pool_size("south") == 4.0 and w.dungeons.pool_size("vale") == 4.0,
		"pool sizes: by_region, else default")
	check(w.dungeons.pool_left("south") == 1.0 and w.dungeons.rank_cost("E") == 2.0 and w.dungeons.rank_cost("") == 0.0,
		"a placed dungeon takes its cost; a rank without a cost costs its place in the rank list")
	w.advance_days(12)
	var north: Array = _made(w).filter(func(x): return w.map.region_of(x.place) == "north")
	var south: Array = _made(w).filter(func(x): return w.map.region_of(x.place) == "south")
	var nr: Array = north.map(func(x): return x.rank)
	nr.sort()
	check(w.dungeons.pool_left("north") >= 0.0 and w.dungeons.pool_used("north") <= 5.0 and not nr.has("S"), "never over the pool, S never fits north (%s)" % [nr])
	check(nr.has("C") and w.dungeons.pool_left("north") < 1.0, "the highest rank that fits, then smaller ones until it is full (%s)" % [nr])
	check(south.size() == 1 and south[0].rank == "F", "south (one point left) gets one F (%d)" % south.size())
	check(w.dungeons.pool_fits("north", "F") == (w.dungeons.pool_left("north") >= 1.0) and not w.dungeons.pool_fits("south", "C"), "pool_fits")
	# Points come back when a dungeon is gone (sealed here).
	w.dungeons.beat_boss("placed", "hero")
	check(w.dungeons.seal("placed", "hero") and w.dungeons.pool_left("south") == 3.0, "sealed: its points come back")
	w.advance_days(3)
	var south2: Array = _made(w).filter(func(x): return w.map.region_of(x.place) == "south")
	check(south2.size() > 1 and w.dungeons.pool_left("south") >= 0.0, "and new ones use them (%d)" % south2.size())
	# Start dungeons take from the pool too, "highest" picks the biggest that fits.
	var sd := _vale({ "region_pool": { "default": 0, "by_region": { "north": 7, "south": 3 }, "cost": { "F": 1, "C": 3, "S": 7 } },
		"start": { "count": 30, "ranks": ["F", "C", "S"], "pick": "highest" } })
	var ws := LifeWorld.new(sd)
	var sr: Array = ws.s.dungeons.values().map(func(x): return [ws.map.region_of(x.place), x.rank])
	check(sr.size() == 2 and sr.has(["north", "S"]) and sr.has(["south", "C"]), "start dungeons fill each pool with the highest that fits (%s)" % [sr])
	var rd := _vale({ "region_pool": { "default": 0, "by_region": { "north": 6, "south": 6 } }, "start": { "count": 30, "ranks": { "F": 1, "C": 1 } } })
	var wr := LifeWorld.new(rd)
	check(wr.dungeons.pool_left("north") >= 0.0 and wr.dungeons.pool_left("south") >= 0.0 and wr.dungeons.pool_used("vale") == 0.0
		and wr.s.dungeons.size() >= 4, "weighted random ranks stay inside the pools (%d)" % wr.s.dungeons.size())


## block_by "share": a half-tamed region gets dungeons at half the chance, a fully tamed one none, and never near a
## tamed relic.
func _share() -> void:
	var dd := _vale()
	dd.relics = [{ "id": "h1", "place": "n1", "state": "attuned" }, { "id": "h2", "place": "n6", "state": "known" }]
	var w := LifeWorld.new(dd)
	var att := ["attuned"]
	check(w.dungeons.tame_share("north", att) == 0.5 and w.dungeons.tame_share("south", att) == 0.0 and w.dungeons.tame_share("", att) == 0.0,
		"tame_share: one of two = 0.5; none, or no relic, = 0")
	check(not w.dungeons.region_tamed("north", att) and w.dungeons.region_tamed("north", att, "any"), "region_tamed unchanged")
	var hits := { "north": 0, "south": 0 }
	var near := 0
	for sd in 80:
		for side: String in ["north", "south"]:
			var md := dd.duplicate(true)
			md.seed = 100 + sd
			if side == "south":
				md.relics = [{ "id": "h1", "place": "s1", "state": "known" }, { "id": "h2", "place": "s6", "state": "known" }]
			md.factions.mother = { "kind": "free", "makes_dungeons": _maker({ "max": 1, "first_day": 1, "every_days": 100,
				"places": ["n1", "n2", "n3", "n4", "n5"] if side == "north" else ["s1", "s2", "s3", "s4", "s5"],
				"block_relic_states": att, "block_by": "share", "block_range": 1.5 }) }
			var wm := LifeWorld.new(md)
			wm.advance_days(2)
			var made := _made(wm)
			hits[side] += made.size()
			near += made.filter(func(x): return x.place in ["n1", "n2"]).size()
	check(hits.south == 80, "no tamed relic: always made (%d of 80)" % hits.south)
	check(hits.north > 20 and hits.north < 60, "half tamed: about half the chance (%d of 80)" % hits.north)
	check(near == 0, "never within block_range of a tamed relic")
	var fd := dd.duplicate(true)
	fd.relics[1].state = "attuned"
	fd.factions.mother = { "kind": "free", "makes_dungeons": _maker({ "block_relic_states": att, "block_by": "share", "block_range": 0.5 }) }
	var wf := LifeWorld.new(fd)
	wf.advance_days(10)
	check(_made(wf).all(func(x): return wf.map.region_of(x.place) == "south") and not _made(wf).is_empty(), "fully tamed: none there, others go on")


func _save_load() -> void:
	var make_data := func() -> Dictionary:
		var dd := _vale({ "region_pool": { "default": 6, "cost": { "F": 1, "C": 3 } },
			"start": { "count": 5, "ranks": ["F", "C"], "neglect": [0.0, 0.5], "claimed": 0.6, "break_days": [6, 12], "monsters": { "faction": "beasts", "size": 3 } } })
		dd.relics = [{ "id": "h1", "place": "n6", "state": "known" }, { "id": "h2", "place": "n4", "state": "known" }, { "id": "h3", "place": "s6", "state": "known" }]
		dd.factions.mother = { "kind": "free", "makes_dungeons": _maker({ "start_after": "first_tame", "rank": ["F", "C"], "break_days": [5, 9],
			"block_relic_states": ["attuned"], "block_by": "share", "block_range": 0.5 }) }
		return dd
	var a := LifeWorld.new(make_data.call())
	a.advance_days(4)
	a.relics.set_state("h3", "attuned", "crown")
	a.relics.set_state("h1", "attuned", "crown")
	a.advance_days(5)
	var b := LifeWorld.new(make_data.call())
	b.from_bytes(a.to_bytes())
	check(b.dungeons.maker_opened("mother") == a.dungeons.maker_opened("mother") and a.dungeons.maker_opened("mother") >= 0, "the open gate is saved")
	a.advance_days(40)
	b.advance_days(40)
	check(a.to_bytes() == b.to_bytes(), "save and load: the same future")
	check(_made(a).size() > 0, "and the maker made some (%d)" % _made(a).size())
