extends SceneTree
## Distance detail and the online hand-off helpers (docs/22-paths-at-scale.md): far regions run every few days and
## catch up, near regions daily; detail off changes nothing; groups_seen_by from one search equals testing every group;
## hand_back with a spot on the road; groups_to_hide.
## Run: bash test_local.sh tests/test_detail.gd

var failed := 0
var passed := 0


func check(ok: bool, what: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("FAIL: ", what)


func _world(detail: Dictionary) -> LifeWorld:
	var d := LifeWorld.load_world_dir("res://worlds/continent")
	d.seed = 5
	if not detail.is_empty():
		d.detail = detail
	return LifeWorld.new(d)


func _init() -> void:
	print("section 1")
	# 1. Off: no "detail" in the save, every place near, span 1.
	var off := _world({})
	off.advance_days(3)
	check(not off.detail.on and not off.s.has("detail"), "detail is off without data and leaves no trace in the save")
	var any: String = off.s.markets.keys()[0]
	check(off.detail.span(any) == 1 and off.detail.tier(any) == "near", "off: every market works every day")
	print("section 2")
	# 2. On, one watcher: its region is near, others take turns every 7 days and catch up.
	var w := _world({ "near_days": 1.0, "linger_days": 2, "far_every": 7 })
	var home: String = w.s.markets.keys()[0]
	w.watch("p1", home, 0.5)
	w.advance_days(1)
	var near_r := w.map.region_of(home)
	check(w.detail.tier(home) == "near", "the watcher's own region is near")
	var far_m := ""
	for id: String in w.s.markets:
		if w.detail.tier(id) == "far":
			far_m = id
			break
	check(far_m != "", "some market is far (%s)" % far_m)
	var spans := []
	var prices := []
	var g0: String = w.s.markets[far_m].price.keys()[0]
	for i in 14:
		spans.append(w.detail.span(far_m))
		prices.append(float(w.s.markets[far_m].price[g0]))
		w.advance_days(1)
	var runs := spans.filter(func(x): return x > 0)
	check(runs.size() == 2 and runs.all(func(x): return x == 7), "a far market runs twice in 14 days, 7 days each (%s)" % str(spans))
	var changes := 0
	for i in range(1, prices.size()):
		if prices[i] != prices[i - 1]:
			changes += 1
	check(changes <= 2, "its price moves only on its run days (%d changes)" % changes)
	# Watcher leaves: the region lingers, then goes far.
	w.unwatch("p1")
	var tiers := []
	for i in 4:
		w.advance_days(1)
		tiers.append(w.detail.tier(home))
	check(tiers[0] == "near" and tiers[3] == "far", "a region stays near for linger_days after the watcher leaves (%s)" % str(tiers))
	# A region that just went far catches up only the days since it last ran.
	var caught := 0
	for i in 8:
		var sp := w.detail.span(home)
		if sp > 0:
			caught = sp
			break
		w.advance_days(1)
	check(caught >= 1 and caught <= 7, "first far run catches up %d days (never more than 7)" % caught)
	print("section 3")
	# 3. Save and load mid-way: the loaded world gives the same spans and state.
	var b := LifeWorld.new(w.data)
	b.from_bytes(w.to_bytes())
	var same := true
	for i in 10:
		w.advance_days(1)
		b.advance_days(1)
		if var_to_bytes(w.s.markets) != var_to_bytes(b.s.markets) or var_to_bytes(w.s.detail) != var_to_bytes(b.s.detail):
			same = false
	check(same, "a loaded world runs its far markets exactly as the one it was saved from")
	print("section 4")
	# 4. groups_seen_by = the old test on every group.
	var g := _world({})
	g.advance_days(20)
	var ok := 0
	var tries := 0
	for p: String in g.s.settlements.keys().slice(0, 25):
		for r: float in [0.3, 1.0, 2.5]:
			tries += 1
			var fast: Array = g._groups_within(p, r)
			var slow: Array = g.s.groups.filter(func(x): return g.days_from(p, x) <= r)
			if fast == slow:
				ok += 1
	check(ok == tries, "groups seen from one search equal the per-group test (%d/%d, %d groups)" % [ok, tries, g.s.groups.size()])
	print("section 5")
	# 5. hand_back at a spot on the road: half-way along a 1-day road arrives in about 12 hours.
	var d5 := { "places": [{ "id": "a", "at": [0, 0] }, { "id": "b", "at": [10, 0] }, { "id": "c", "at": [20, 0] }],
		"links": [{ "a": "a", "b": "b", "days": 1 }, { "a": "b", "b": "c", "days": 1 }], "factions": { "f": { "places": ["a"] } } }
	var m5 := LifeWorld.new(d5)
	var grp := m5.factions.send("f", "traveller", "a", "c", 1.0, "travel")
	check(not grp.is_empty(), "a group sets out a -> c")
	m5.advance(2)
	check(m5.show_group(int(grp.id), "p"), "the game shows it")
	m5.hand_back(int(grp.id), 1.0, "", { "from": "b", "to": "c", "t": 0.5 })
	check(grp.at == "b" and grp.path == ["c"] and is_equal_approx(float(grp.leg_left), 12.0), "handed back half-way b -> c: 12 hours left (%s %s %.1f)" % [grp.at, str(grp.path), float(grp.leg_left)])
	check(m5.group_point(grp).is_equal_approx(Vector2(15, 0)), "its map point is half-way: %s" % str(m5.group_point(grp)))
	var hours := 0
	while grp.at != "c" and hours < 48:
		m5.advance(1)
		hours += 1
	check(grp.at == "c" and hours >= 12 and hours <= 13, "it reaches c after %d hours" % hours)
	print("section 6")
	# 6. groups_to_hide: shown and far past the watcher's radius.
	var grp2 := m5.factions.send("f", "traveller", "a", "c", 1.0, "travel")
	m5.watch("p", "a", 0.5)
	m5.show_group(int(grp2.id), "p")
	check(m5.groups_to_hide("p").is_empty(), "a shown group at the watcher's place stays shown")
	m5.hand_back(int(grp2.id), 1.0, "", { "from": "b", "to": "c", "t": 0.2 })
	m5.show_group(int(grp2.id), "p")
	check(m5.groups_to_hide("p").has(grp2), "a shown group 1.2 days away is to be given back")
	print("section 7")
	# 7. Danger: read only, raids raise it, it fades after the days window.
	var dz := _world({})
	dz.advance_days(60)
	var before := var_to_bytes(dz.s)
	var any_d := 0.0
	var top := ""
	for p: String in dz.map.places:
		var dv := dz.danger_at(p)
		if dv > any_d:
			any_d = dv
			top = p
	check(var_to_bytes(dz.s) == before, "asking danger changes nothing in the world")
	check(any_d > 0.0 and any_d <= 1.0, "after 60 days somewhere is dangerous (%s %.2f)" % [top, any_d])
	check(dz.road_danger(top, top) >= any_d, "a road through the worst place is at least that dangerous")
	check(dz.region_danger(dz.map.region_of(top)) > 0.0, "and so is its region")
	dz.event("raid", top, "test raid")
	check(dz.danger_at(top) > any_d or any_d >= 1.0, "a new raid there raises it")
	print("section 8")
	# 8. LifeOnline: shows groups near the watcher, gives them back with their spot, hides them past the gap.
	var wo := LifeWorld.new(d5)
	var on := LifeOnline.new()
	on.world = wo
	on.watcher = "p"
	on.radius_days = 0.6
	var got := []
	var lost := []
	on.group_shown.connect(func(id, pos, gg): got.append([id, pos]))
	on.group_hidden.connect(func(id): lost.append(id))
	var walker := wo.factions.send("f", "traveller", "a", "c", 1.0, "travel")
	wo.advance(6)
	on.place = "a"
	var r1 := on.check()
	check(r1.shown.size() == 1 and got.size() == 1, "a traveller 6 hours out of a is shown (%s)" % str(r1))
	check(is_equal_approx(float(got[0][1].x), 100.0 * 5.0 / 24.0) and walker.shown_by == "p", "5 of 24 hours along the road: x = 10 units x 10 m x 5/24 (%s)" % str(got[0][1]))
	check(on.check().shown.is_empty(), "the next check shows it no second time")
	on.give_back(int(walker.id), 1.0, "", Vector3(50, 0, 0))
	check(walker.shown_by == "" and is_equal_approx(float(walker.leg_left), 12.0), "given back half-way along a -> b: 12 hours left (%.1f)" % float(walker.leg_left))
	on.check()
	check(walker.shown_by == "p", "half a day out, inside 0.6 days: shown again")
	on.give_back(int(walker.id), 1.0)
	wo.advance(10)
	check(on.check().shown.is_empty(), "10 hours on it is 0.92 days out: not shown")
	wo.hand_back(int(walker.id), 1.0, "", { "from": "b", "to": "c", "t": 0.5 })
	wo.show_group(int(walker.id), "p")
	on.shown[int(walker.id)] = true
	var r3 := on.check()
	check(r3.hidden.has(int(walker.id)) and lost.has(int(walker.id)) and walker.shown_by == "", "1.5 days off: hidden and handed back (%s)" % str(r3))
	print("test_detail: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)
