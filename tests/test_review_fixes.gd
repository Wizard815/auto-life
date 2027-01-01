extends SceneTree
## Swarm 2026-12-31 independent review of PR #7 (paths at scale). Each section proves or disproves one suspected bug.
## Run: AL_LOCAL=~/.cache/auto-life-review bash test_local.sh tests/test_review_fixes.gd

var failed := 0
var passed := 0


func check(ok: bool, what: String) -> void:
	if ok:
		passed += 1
		print("ok:   ", what)
	else:
		failed += 1
		print("FAIL: ", what)


func _d5() -> Dictionary:
	return { "places": [{ "id": "a", "at": [0, 0] }, { "id": "b", "at": [10, 0] }, { "id": "c", "at": [20, 0] }],
		"links": [{ "a": "a", "b": "b", "days": 1 }, { "a": "b", "b": "c", "days": 1 }], "factions": { "f": { "places": ["a"] } } }


func _continent(detail: Dictionary) -> LifeWorld:
	var d := LifeWorld.load_world_dir("res://worlds/continent")
	d.seed = 5
	d.detail = detail
	return LifeWorld.new(d)


## Days of work each region did, as covered day numbers: span s on day d covers days d-s+1 .. d.
func _coverage(w: LifeWorld, days: int, on_day := Callable()) -> Dictionary:
	var place_of := {}
	for id: String in w.map.places:
		var r := w.map.region_of(id)
		if not place_of.has(r):
			place_of[r] = id
	var cov := {}
	for r: String in place_of:
		cov[r] = {}
	for d in days:
		w.s.hour = d * 24
		if on_day.is_valid():
			on_day.call(d)
		for r: String in place_of:
			var sp := w.detail.span(place_of[r])
			for x in range(d - sp + 1, d + 1):
				cov[r][x] = int(cov[r].get(x, 0)) + 1
	return cov


func _init() -> void:
	# --- R1: detail over-counts work on a far region's first run (default "ran" = day - far_every) ----------------
	print("R1")
	var w1 := _continent({ "near_days": 1.0, "linger_days": 2, "far_every": 7, "no_watchers": "far" })
	var cov1 := _coverage(w1, 21)
	var bad1 := []
	for r: String in cov1:
		for x: int in cov1[r]:
			if x < 0 or int(cov1[r][x]) > 1:
				bad1.append("%s:%d" % [r, x])
				break
	check(bad1.is_empty(), "R1 no far region does work for days before day 0 or twice (bad: %s)" % str(bad1))

	# --- R2: far -> near loses the days between the last far run and the day it turned near ---------------------
	print("R2")
	var w2 := _continent({ "near_days": 0.01, "linger_days": 0, "far_every": 7, "no_watchers": "far" })
	var regs := []
	var first_place := {}
	for id: String in w2.map.places:
		var r := w2.map.region_of(id)
		if not first_place.has(r):
			first_place[r] = id
			regs.append(r)
	regs.sort()
	# Watch a place in every region from day 24 on (24 is no region's run day for all of them), so each one turns near.
	var turn_near := func(d: int) -> void:
		if d == 24:
			for r: String in regs:
				w2.s.watchers["p_" + r] = { "place": first_place[r], "radius": 0.5 }
	var cov2 := _coverage(w2, 30, turn_near)
	var lost2 := []
	for r: String in cov2:
		for x in range(7, 30):
			if int(cov2[r].get(x, 0)) == 0:
				lost2.append("%s:%d" % [r, x])
	check(lost2.is_empty(), "R2 a far region that turns near catches up the days since it last ran (lost: %s)" % str(lost2))

	# --- R3: hand_back at the group's target runs its arrival before the loss is applied -----------------------
	print("R3")
	var w3 := LifeWorld.new(_d5())
	var amb := w3.factions.send("f", "band", "a", "c", 1.0, "ambush")
	check(not amb.is_empty(), "R3 an ambush band sets out a -> c")
	w3.advance(2)
	w3.show_group(int(amb.id), "p")
	w3.hand_back(int(amb.id), 0.0, "player", { "from": "c", "to": "c", "t": 0.0 })
	check(str(amb.job) == "ambush", "R3 a band wiped out on screen at its target does not arrive first (job now %s)" % str(amb.job))
	var w3b := LifeWorld.new(_d5())
	var tr := w3b.factions.send("f", "band", "a", "c", 10.0, "travel")
	w3b.advance(2)
	w3b.show_group(int(tr.id), "p")
	# The engine's arrival reads g.strength: record what it is when the group reaches its target.
	w3b.hand_back(int(tr.id), 2.0, "", { "from": "c", "to": "c", "t": 0.0 })
	check(float(tr.strength) == 2.0, "R3b strength is set (%.1f)" % float(tr.strength))

	# --- R4: danger cache keyed on hour + next_event misses group moves within the hour -------------------------
	print("R4")
	var w4 := LifeWorld.new(_d5())
	var raid := w4.factions.send("f", "raiders", "a", "c", 1.0, "raid")
	w4.advance(1)
	var da := w4.danger_at("a")
	check(da > 0.0, "R4 a raid band leaving a makes a dangerous (%.2f)" % da)
	w4.show_group(int(raid.id), "p")
	w4.hand_back(int(raid.id), 1.0, "", { "from": "b", "to": "c", "t": 0.5 })
	var fresh := w4._danger_table(7)
	check(is_equal_approx(w4.danger_at("a"), minf(1.0, float(fresh.get("a", 0.0)))) and is_equal_approx(w4.danger_at("c"), minf(1.0, float(fresh.get("c", 0.0)))),
		"R4 danger after the band moved (same hour, no event) matches a fresh table (a %.2f vs %.2f, c %.2f vs %.2f)" % [w4.danger_at("a"), float(fresh.get("a", 0.0)), w4.danger_at("c"), float(fresh.get("c", 0.0))])
	# And across a load of a different state at the same hour and event count.
	var w4b := LifeWorld.new(_d5())
	w4b.advance(1)
	var saved := w4b.to_bytes()
	var before_d := w4b.danger_at("a")
	var r4b := w4b.factions.send("f", "raiders", "a", "c", 1.0, "raid")
	var bytes2 := w4b.to_bytes()
	w4b.from_bytes(saved)
	w4b.danger_at("a")
	w4b.from_bytes(bytes2)
	check(is_equal_approx(w4b.danger_at("a"), minf(1.0, float(w4b._danger_table(7).get("a", 0.0)))), "R4b danger after from_bytes matches the loaded state (%.2f vs %.2f; before %.2f)" % [w4b.danger_at("a"), float(w4b._danger_table(7).get("a", 0.0)), before_d])

	# --- R5: LifeOnline after a load: groups the save marks shown_by this watcher are stuck ----------------------
	print("R5")
	var w5 := LifeWorld.new(_d5())
	var on5 := LifeOnline.new()
	on5.world = w5
	on5.watcher = "p"
	on5.radius_days = 0.6
	var walker := w5.factions.send("f", "traveller", "a", "c", 1.0, "travel")
	w5.advance(6)
	on5.place = "a"
	on5.check()
	check(walker.shown_by == "p", "R5 shown before the save")
	var w5b := LifeWorld.new(_d5())
	w5b.from_bytes(w5.to_bytes())
	var on5b := LifeOnline.new()
	on5b.world = w5b
	on5b.watcher = "p"
	on5b.radius_days = 0.6
	var shown5 := []
	on5b.group_shown.connect(func(id, _p, _g): shown5.append(id))
	on5b.place = "a"
	on5b.check()
	var g5b := w5b.factions.group(int(walker.id))
	check(shown5.has(int(walker.id)) or str(g5b.shown_by) == "", "R5 after load, a group saved as shown is shown again or free (shown %s, shown_by %s)" % [str(shown5), str(g5b.shown_by)])
	on5b.place = "c"
	on5b.check()
	check(str(g5b.shown_by) == "", "R5 after load, walking away gives it back to the sim (shown_by %s)" % str(g5b.shown_by))
	var at0 := str(g5b.at)
	w5b.advance(48)
	check(str(g5b.at) != at0 or g5b.is_empty(), "R5 after load the group moves again (at %s)" % str(g5b.at))
	on5b.free()
	on5.free()

	# --- R6: a late give_back from watcher A frees a group watcher B is now showing --------------------------------
	print("R6")
	var w6 := LifeWorld.new(_d5())
	var a6 := LifeOnline.new()
	var b6 := LifeOnline.new()
	for o: LifeOnline in [a6, b6]:
		o.world = w6
		o.radius_days = 0.6
	a6.watcher = "A"
	b6.watcher = "B"
	var g6 := w6.factions.send("f", "traveller", "a", "c", 1.0, "travel")
	w6.advance(6)
	a6.place = "a"
	a6.check()
	check(g6.shown_by == "A", "R6 A shows it")
	a6.place = "c"
	a6.check()   # A hides it; the game's despawn is deferred, so check() hands it back itself
	b6.place = "a"
	b6.check()
	check(g6.shown_by == "B", "R6 B shows it next")
	a6.give_back(int(g6.id), 1.0, "", Vector3(50, 0, 0))   # A's scene finally frees and reports
	check(g6.shown_by == "B", "R6 A's late give_back leaves B's group alone (shown_by %s)" % str(g6.shown_by))
	a6.free()
	b6.free()

	# --- R7: big-map cache repair on a tie-heavy grid with passes: kept answers == a fresh map ----------------------
	print("R7")
	var n := 24
	var places := []
	var links := []
	for y in n:
		for x in n:
			places.append({ "id": "p%02d_%02d" % [x, y], "at": [x * 10, y * 10] })
			if x + 1 < n:
				links.append({ "a": "p%02d_%02d" % [x, y], "b": "p%02d_%02d" % [x + 1, y], "days": 1.0, "by": "gate" if (x + y) % 7 == 0 else "road" })
			if y + 1 < n:
				links.append({ "a": "p%02d_%02d" % [x, y], "b": "p%02d_%02d" % [x, y + 1], "days": 1.0 })
	var gd := { "places": places, "links": links, "paths": { "search": "astar", "landmarks": 6 } }
	var big := LifeMap.new(gd)
	big.set_kind_open("gate", false)
	big.give_pass("gate", "f")
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var ids: Array = big.places.keys()
	var asks := []
	for i in 120:
		asks.append([ids[rng.randi() % ids.size()], ids[rng.randi() % ids.size()], "f" if i % 3 == 0 else ""])
	var mism := 0
	var mism_w := 0
	var first_bad := ""
	for step in 40:
		for q: Array in asks:
			big.route(q[0], q[1], q[2])
		for q: Array in asks.slice(0, 20):
			big.within(q[0], 3.0)
		var li := rng.randi() % links.size()
		var l: Dictionary = links[li]
		var key := LifeMap.link_key(l.a, l.b)
		big.set_link_open(l.a, l.b, big.closed.has(key))
		var fresh_m := LifeMap.new(gd)
		fresh_m.closed = big.closed.duplicate()
		fresh_m.passes = big.passes.duplicate(true)
		fresh_m.clear_cache()
		for q: Array in asks:
			var r1: Dictionary = big.route(q[0], q[1], q[2])
			var r2: Dictionary = fresh_m.route(q[0], q[1], q[2])
			if r1.is_empty() != r2.is_empty() or (not r1.is_empty() and (r1.stops != r2.stops or not is_equal_approx(r1.days, r2.days))):
				mism += 1
				if first_bad == "":
					first_bad = "%s>%s>%s kept %s fresh %s" % [q[0], q[1], q[2], str(r1.get("days")), str(r2.get("days"))]
		for q: Array in asks.slice(0, 20):
			if big.within(q[0], 3.0) != fresh_m.within(q[0], 3.0):
				mism_w += 1
	check(mism == 0, "R7 kept routes after 40 shut/open steps on a tie-heavy grid equal a fresh map (%d differ; %s)" % [mism, first_bad])
	check(mism_w == 0, "R7 kept within answers equal a fresh map (%d differ)" % mism_w)

	# --- R8: a save made before the data gained a market or a good loads and runs --------------------------------
	print("R8")
	var w8 := LifeWorld.new(LifeWorld.load_json("res://tests/data/fantasy_vale.json"))
	w8.advance(48)
	var ids8: Array = w8.s.markets.keys()
	var m0: String = ids8[0]
	var g0: String = w8.s.markets[m0].stock.keys()[0]
	var old8: Dictionary = w8.s.duplicate(true)
	old8.markets[m0].stock.erase(g0)
	old8.markets[m0].price.erase(g0)
	var gone: String = ids8[ids8.size() - 1]
	old8.markets.erase(gone)
	w8.from_dict(old8)
	w8.advance(72)
	check(w8.s.markets[m0].stock.has(g0) and float(w8.s.markets[m0].price.get(g0, 0.0)) > 0.0,
		"R8 a good missing from an old save is filled in and priced (%s at %s)" % [g0, m0])
	check(w8.s.markets.has(gone) and not w8.s.markets[gone].stock.is_empty(), "R8 a market missing from an old save is filled in (%s)" % gone)

	print("test_review_fixes: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)
