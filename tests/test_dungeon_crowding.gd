extends SceneTree
## Dungeon crowding (owner DG-27, docs/12-dungeons.md): many open dungeons in a region drink each other's mana, so
## every neglect gain there is slowed (dungeon_rules.crowding) and they all break later.
## Run: godot --headless --path . -s tests/test_dungeon_crowding.gd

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
	_breaks_later()
	_floor()
	_closing()
	_event()
	_pool()
	_ecology()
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


## n dungeons in north (n1..), m in south (s1..), all rank F, mana, the same break_days.
func _lay(n: int, m: int, days := 10) -> Array:
	var out := []
	for i in range(1, n + 1):
		out.append({ "id": "dn%d" % i, "place": "n%d" % i, "type": "mana", "rank": "F", "break_days": days, "monsters": { "faction": "beasts", "size": 2 } })
	for i in range(1, m + 1):
		out.append({ "id": "ds%d" % i, "place": "s%d" % i, "type": "mana", "rank": "F", "break_days": days, "monsters": { "faction": "beasts", "size": 2 } })
	return out


func _first_break(w: LifeWorld, id: String) -> int:
	for e: Dictionary in w.events_of("dungeon_break"):
		if e.get("dungeon", "") == id:
			return int(e.hour)
	return -1


## Without the key: no state, factor 1, and a crowding that never bites gives the same world as none at all.
func _no_data() -> void:
	var plain := _vale({}, _lay(4, 1))
	var a := LifeWorld.new(plain)
	a.advance_days(30)
	check(not a.s.has("dungeon_crowding") and not a.dungeons.crowding_on(), "no crowding: no new state")
	var rc := a.dungeons.region_crowd("north")
	check(float(rc.factor) == 1.0 and float(rc.crowd) == 0.0, "no crowding: region_crowd factor 1, crowd 0")
	var b := LifeWorld.new(plain.duplicate(true))
	b.advance_days(30)
	check(a.to_bytes() == b.to_bytes(), "no crowding: the same future twice")
	var inert := plain.duplicate(true)
	inert.dungeon_rules.crowding = { "free": 1000 }
	var c := LifeWorld.new(inert)
	c.advance_days(30)
	c.s.erase("dungeon_crowding")
	check(a.to_bytes() == c.to_bytes(), "a free count too big to matter: the same world (no extra rng draws)")


## The same dungeons in two regions: four in north, one in south; the crowded north ones break later.
func _breaks_later() -> void:
	var w := LifeWorld.new(_vale({ "crowding": { "free": 1, "per": 0.5, "min": 0.1 } }, _lay(4, 1)))
	w.advance_days(1)
	var rc := w.dungeons.region_crowd("north")
	check(int(rc.open) == 4 and is_equal_approx(float(rc.crowd), 3.0) and is_equal_approx(float(rc.factor), 0.4),
		"north: open 4, crowd 3, factor 1 / (1 + 0.5 * 3) = 0.4 (%s)" % str(rc))
	var rs := w.dungeons.region_crowd("south")
	check(int(rs.open) == 1 and float(rs.crowd) == 0.0 and float(rs.factor) == 1.0, "south: open 1, crowd 0, factor 1")
	w.advance_days(40)
	var hs := _first_break(w, "ds1")
	var hn := _first_break(w, "dn1")
	check(hs > 0 and hs <= 11 * 24, "the lone south dungeon breaks on time (hour %d)" % hs)
	check(hn > hs + 10 * 24, "the crowded north one breaks much later (hour %d vs %d)" % [hn, hs])
	var plain := LifeWorld.new(_vale({}, _lay(4, 1)))
	plain.advance_days(12)
	check(_first_break(plain, "dn1") > 0 and absi(_first_break(plain, "dn1") - _first_break(plain, "ds1")) <= 1,
		"without crowding both break at the same time")


## min holds the floor.
func _floor() -> void:
	var w := LifeWorld.new(_vale({ "crowding": { "free": 0, "per": 10.0, "min": 0.3 } }, _lay(3, 0)))
	var rc := w.dungeons.region_crowd("north")
	check(is_equal_approx(float(rc.crowd), 3.0) and is_equal_approx(float(rc.factor), 0.3), "min 0.3 holds against per 10 (%s)" % str(rc))
	w.advance_days(2)
	var d := w.dungeons.dungeon("dn1")
	var n0 := float(d.neglect)
	w.advance_days(1)
	check(is_equal_approx(float(d.neglect) - n0, 0.3 / 10.0), "a day of neglect at the floor: 0.3 / break_days (%f)" % (float(d.neglect) - n0))
	check(is_equal_approx(w.dungeons.neglect_gain(d, 1.0), 0.3), "neglect_gain scales any gain by the factor")


## Closing dungeons speeds the rest back up (from the next day's count).
func _closing() -> void:
	var w := LifeWorld.new(_vale({ "crowding": { "free": 1, "per": 1.0, "min": 0.1 } }, _lay(4, 0)))
	w.advance_days(2)
	var d := w.dungeons.dungeon("dn1")
	var n0 := float(d.neglect)
	w.advance_days(1)
	var slow := float(d.neglect) - n0
	check(is_equal_approx(slow, 0.25 / 10.0), "four open: crowd 3, factor 0.25 (%f a day)" % slow)
	for id: String in ["dn2", "dn3", "dn4"]:
		w.dungeons.beat_boss(id, "hero")
	w.advance(24)
	var n1 := float(d.neglect)
	w.advance_days(1)
	var fast := float(d.neglect) - n1
	check(is_equal_approx(fast, 0.1), "three beaten and gone: back to full speed (%f a day)" % fast)
	check(int(w.dungeons.region_crowd("north").open) == 1, "region_crowd counts only open dungeons")


## dungeons_cluttered: once when a region goes over free, again only after it dropped back to 0.
func _event() -> void:
	var w := LifeWorld.new(_vale({ "crowding": { "free": 1 } }, _lay(2, 1, 900)))
	w.advance_days(3)
	var ev := w.events_of("dungeons_cluttered")
	check(ev.size() == 1 and ev[0].region == "north", "told once for north, never for south (%d)" % ev.size())
	check(w.s.dungeon_crowding.cluttered == ["north"], "the flag is kept in w.s")
	w.dungeons.beat_boss("dn2", "hero")
	w.advance_days(3)
	check(w.events_of("dungeons_cluttered").size() == 1 and w.s.dungeon_crowding.cluttered.is_empty(), "back to 0: flag cleared, no new event")
	w.dungeons.make("dn9", "n5", "mana", 900, { "faction": "beasts", "size": 2 })
	w.advance_days(3)
	ev = w.events_of("dungeons_cluttered")
	check(ev.size() == 2 and ev[1].region == "north" and int(ev[1].open) == 2, "over free again: told a second time")


## count "pool": the pool's use share over free, in dungeons; with equal costs the same as counting dungeons.
func _pool() -> void:
	var w := LifeWorld.new(_vale({ "region_pool": { "default": 10, "cost": { "F": 2 } },
		"crowding": { "count": "pool", "free": 0.4, "per": 0.5, "min": 0.1 } }, _lay(4, 1)))
	var rc := w.dungeons.region_crowd("north")
	# 4 dungeons x 2 = 8 of 10; free 0.4 = 4 points = 2 dungeons; crowd 2.
	check(is_equal_approx(float(rc.crowd), 2.0) and is_equal_approx(float(rc.factor), 0.5), "pool: 8 of 10 used, free 0.4: crowd 2, factor 0.5 (%s)" % str(rc))
	check(float(w.dungeons.region_crowd("south").crowd) == 0.0, "pool: 2 of 10 used is under free")


## Ecology's crowd_to_neglect goes through the same factor (a food chain's crowd is slowed too).
func _ecology() -> void:
	var run := func(n: int) -> float:
		var data := _vale({ "crowding": { "free": 1, "per": 0.5, "min": 0.1 },
			"ecology": { "room": 20, "prey_over": 2.0, "crowd_to_neglect": 0.2, "mana": { "base": 0, "per_floor": 1 } } }, _lay(n, 0, 900))
		data.species = { "small_a": { "tier": 0, "faction": "beasts", "mana": [0, 10] },
			"top_a": { "tier": 3, "faction": "beasts", "eats": ["small_a"] } }
		for dd: Dictionary in data.dungeons:
			dd.type = "ancient"
			dd.rebirth_days = 900
		var w := LifeWorld.new(data)
		# A real imbalance: no boss, the kind below booms (DG-30: a living boss's chain overshooting by prey_over isn't
		# crowding).
		var ids: Array = w.s.dungeons.keys()
		ids.sort()
		for id: String in ids:
			w.dungeons.beat_boss(id, "player_1")
		w.advance_days(6)
		check(int(w.dungeons.dungeon("dn1").breaks) == 0, "ecology: no break yet (%d open)" % n)
		return float(w.dungeons.dungeon("dn1").neglect)
	var alone: float = run.call(1)
	var crowded: float = run.call(4)
	check(alone > 0.05 and crowded < alone * 0.6, "ecology crowd neglect is slowed in a crowded region (%f vs %f)" % [crowded, alone])


func _save_load() -> void:
	var make_data := func() -> Dictionary:
		return _vale({ "crowding": { "free": 1, "per": 0.5, "min": 0.2 } }, _lay(4, 2, 6))
	var a := LifeWorld.new(make_data.call())
	a.advance(3 * 24 + 7)
	a.dungeons.beat_boss("dn3", "hero")
	a.advance(5)
	var b := LifeWorld.new(make_data.call())
	b.from_bytes(a.to_bytes())
	a.advance_days(40)
	b.advance_days(40)
	check(a.to_bytes() == b.to_bytes(), "save and load mid-day: the same future")
	check(a.events_of("dungeon_break").size() > 0, "and dungeons broke (%d)" % a.events_of("dungeon_break").size())
