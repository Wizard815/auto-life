extends SceneTree
## Lair ranges, weighted picks, prowling bands, return deadlines, untraceable sightings and heralds (research report
## #16, life_roam.gd). More roam checks (home range API, strays, homeless bands) are in test_auto_life_world.gd.
## Run: godot --headless --path . -s tests/test_lair_ranges.gd

var failed := 0
var passed := 0


func check(ok: bool, what: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("FAIL: ", what)


func _init() -> void:
	_range()
	_weights()
	_prowl_bands()
	_deadline()
	_blocked_and_stranded()
	_home_gone()
	_beaten_band()
	_settle_kinds()
	_sightings()
	_heralds()
	_herald_before()
	_no_data()
	_save_load()
	print("%d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


## The test vale with a goblin lair at old_fort. From old_fort: deepcut 1.5 (the iron mine), millbrook 2, wilds 2,
## ironford 2.5, fenwick 4, kingsreach 5.5, stonegate 6.
func _vale(roam := {}, extra := {}) -> Dictionary:
	var data := LifeWorld.load_json("res://tests/data/fantasy_vale.json")
	data.lairs = [{ "place": "old_fort", "faction": "goblins", "members": 40 }]
	data.factions.goblins.raid_range = 6
	data.factions.goblins.raid_hunger = -1
	if not roam.is_empty():
		data.factions.goblins.roam = roam
	for k: String in extra:
		if k == "factions":
			for f: String in extra.factions:
				data.factions[f].merge(extra.factions[f], true)
		else:
			data[k] = extra[k]
	return data


## Runs days, noting where every goblin group out of the lair went: { raid: {place: true}, prowl: {...}, stops: {...} }.
func _watch(w: LifeWorld, days: int) -> Dictionary:
	var seen := { "raid": {}, "prowl": {}, "stops": {}, "late": 0, "max_prowl": 0.0, "cargo": 0.0 }
	for h in days * 24:
		w.advance(1)
		for g: Dictionary in w.s.groups:
			if g.faction != "goblins" or g.home != "old_fort":
				continue
			if g.job == "raid":
				seen.raid[g.target] = true
			if g.job == "prowl":
				seen.prowl[g.target] = true
			if g.kind == "prowlers" and float(g.leg_left) <= 0.0:
				seen.stops[g.at] = true
			if g.kind == "prowlers":
				seen.cargo = maxf(float(seen.cargo), float(g.cargo.get("food", 0.0)))
			# Past its turn_by, standing at a stop, and not heading home: never.
			if g.has("turn_by") and w.hour > int(g.turn_by) + 1 and float(g.leg_left) <= 0.0 and not g.returning:
				seen.late = int(seen.late) + 1
		if w.s.lairs.has("old_fort"):
			seen.max_prowl = maxf(float(seen.max_prowl), float(w.s.lairs.old_fort.get("prowl", 0.0)))
	return seen


func seen_late(x: Dictionary) -> int:
	return int(x.late)


func _range() -> void:
	var plain := _watch(LifeWorld.new(_vale()), 90)
	var far: Array = plain.raid.keys().filter(func(p): return p in ["ironford", "fenwick", "kingsreach", "stonegate"])
	check(int(seen_late(plain)) == 0, "plain groups have no deadline")
	check(not far.is_empty(), "without roam, raids go past 2 days (%s)" % [plain.raid.keys()])
	var w := LifeWorld.new(_vale({ "range_days": 2.0 }))
	var seen := _watch(w, 90)
	check(not seen.raid.is_empty(), "a roaming lair still raids (%s)" % [seen.raid.keys()])
	var out: Array = seen.raid.keys().filter(func(p): return w.map.days("old_fort", p) > 2.0)
	check(int(seen.late) == 0, "no group stays out past turn_by")
	check(out.is_empty(), "every raid target is within range_days of the lair (%s)" % [seen.raid.keys()])


func _weights() -> void:
	var w := LifeWorld.new(_vale({ "range_days": 3.0, "site_weights": { "village": 10.0, "default": 0.0 } }))
	var seen := _watch(w, 90)
	check(seen.raid.keys() == ["millbrook"], "site_weights: only the village in range is raided (%s)" % [seen.raid.keys()])
	var w2 := LifeWorld.new(_vale({ "range_days": 3.0, "site_weights": { "iron_ore": 5.0, "default": 0.0 } }))
	var seen2 := _watch(w2, 90)
	check(seen2.raid.keys() == ["deepcut"], "site_weights by a good its sites make (%s)" % [seen2.raid.keys()])
	check(is_equal_approx(w2.factions.roam.weight("goblins", "deepcut"), 5.0) and w2.factions.roam.weight("goblins", "millbrook") == 0.0,
		"weight(): matched keys, else default")
	var w3 := LifeWorld.new(_vale({ "site_weights": { "village": 2.0, "road": 1.0 } }))
	check(is_equal_approx(w3.factions.roam.weight("goblins", "millbrook"), 3.0), "several matching keys add up (village + road)")
	check(is_equal_approx(w3.factions.roam.weight("goblins", "wilds"), 1.0), "a place with a road only weighs the road")


func _prowl_bands() -> void:
	var w := LifeWorld.new(_vale({ "range_days": 2.5, "prowl": 0.5, "prowl_share": 0.3, "stops": 3, "linger_hours": 6,
		"turn_days": 9.0, "finds": { "food": 0.5 }, "site_weights": { "town": 0.0, "default": 1.0 } },
		{ "factions": { "goblins": { "raid_hunger": 2.0 } } }))
	var seen := _watch(w, 40)
	check(not seen.stops.is_empty(), "prowlers go out (%s)" % [seen.stops.keys()])
	var out: Array = seen.stops.keys().filter(func(p): return w.map.days("old_fort", p) > 2.5)
	check(out.is_empty(), "prowlers stop only within range of home (%s)" % [seen.stops.keys()])
	check(not seen.prowl.has("ironford"), "a town is never a stop (%s)" % [seen.prowl.keys()])
	var stops: Array = seen.stops.keys().filter(func(p): return p != "old_fort")
	check(stops.size() >= 2, "stops: a band goes on to more than one place (%s)" % [stops])
	check(seen.raid.is_empty(), "fed lair (raid_hunger 2): no raids, only prowling")
	check(float(seen.max_prowl) > 0.0, "the lair counts its prowlers")
	check(w.events_of("lair_founded").is_empty(), "prowlers found no lairs")
	# They come back: run until none are out.
	w.factions.data.factions.goblins.roam.prowl = 0.0
	w.advance_days(15)
	var l: Dictionary = w.s.lairs.old_fort
	check(w.factions.bands_of("old_fort").is_empty() and float(l.prowl) == 0.0, "prowlers come home and the count goes back to 0")
	check(float(seen.cargo) > 0.0, "finds: prowlers carry food home (%.1f)" % float(seen.cargo))
	# site_weights steer the stops: weight 0 = never.
	var w2 := LifeWorld.new(_vale({ "range_days": 2.5, "prowl": 1.0, "linger_hours": 6, "site_weights": { "iron_ore": 1.0, "default": 0.0 } },
		{ "factions": { "goblins": { "raid_hunger": 2.0 } } }))
	var seen2 := _watch(w2, 20)
	check(seen2.prowl.keys() == ["deepcut"], "prowl stops are drawn by site_weights (%s)" % [seen2.prowl.keys()])


func _deadline() -> void:
	var w := LifeWorld.new(_vale({ "range_days": 9.0, "turn_days": 1.25, "return_days": 16.0 },
		{ "factions": { "goblins": { "raid_hunger": 2.0 } } }))
	var l: Dictionary = w.s.lairs.old_fort
	l.members = float(l.members) - 10.0
	l.out = 10.0
	var x := w.factions.roam.stamp("goblins")
	x.merge({ "members": 10.0 })
	var g := w.factions.send("goblins", "raiders", "old_fort", "stonegate", 10.0, "raid", x)
	check(int(g.turn_by) == 30, "a group out of a roaming lair with turn_days carries turn_by (%d)" % int(g.turn_by))
	var reached := false
	var turned := -1
	for h in 24 * 20:
		w.advance(1)
		if not w.s.groups.has(g):
			break
		if g.at == "stonegate":
			reached = true
		if turned < 0 and g.returning:
			turned = w.hour
	check(not reached, "the deadline turns it home before the far target")
	check(turned >= 30 and turned <= 30 + 24 * 3, "it turns home at the first stop past turn_by (hour %d)" % turned)
	check(not w.s.groups.has(g) and float(l.out) == 0.0, "it gets home and the lair takes it back")


func _blocked_and_stranded() -> void:
	for mode: String in ["scatter", "settle"]:
		var w := LifeWorld.new(_vale({ "range_days": 3.0, "turn_days": 1.25, "return_days": 3.5, "late": mode },
			{ "factions": { "goblins": { "raid_hunger": 2.0 } } }))
		var l: Dictionary = w.s.lairs.old_fort
		l.members = float(l.members) - 8.0
		l.prowl = 8.0
		var x := w.factions.roam.stamp("goblins")
		x.merge({ "members": 0.0, "wait_hours": 200 })
		var g := w.factions.send("goblins", "prowlers", "old_fort", "wilds", 8.0, "prowl", x)
		w.advance(50)
		check(g.at == "wilds", "%s: the prowler is at the wilds" % mode)
		w.map.set_link_open("old_fort", "wilds", false)
		w.advance(10)
		check(w.s.groups.has(g) and g.returning and g.at == "wilds", "%s: no way home: it waits where it is, heading home" % mode)
		w.advance(40)
		check(not w.s.groups.has(g) and w.events_of("lair_strays").size() == 1, "%s: past return_days it strays" % mode)
		check(float(l.prowl) == 0.0, "%s: the lair stops counting it" % mode)
		if mode == "settle":
			check(w.s.lairs.has("wilds") and w.s.lairs.wilds.faction == "goblins", "settle: a new lair where it stood")
		else:
			check(not w.s.lairs.has("wilds"), "scatter: no new lair")
	# Blocked for a while only: it waits, then goes home when the road opens.
	var w2 := LifeWorld.new(_vale({ "range_days": 3.0, "turn_days": 1.25, "return_days": 12.5 },
		{ "factions": { "goblins": { "raid_hunger": 2.0 } } }))
	var x2 := w2.factions.roam.stamp("goblins")
	x2.merge({ "members": 0.0, "wait_hours": 200 })
	w2.s.lairs.old_fort.prowl = 8.0
	var g2 := w2.factions.send("goblins", "prowlers", "old_fort", "wilds", 8.0, "prowl", x2)
	w2.advance(50)
	w2.map.set_link_open("old_fort", "wilds", false)
	w2.advance(30)
	w2.map.set_link_open("old_fort", "wilds", true)
	w2.advance(24 * 4)
	check(not w2.s.groups.has(g2) and float(w2.s.lairs.old_fort.prowl) == 0.0, "the road opens again: it gets home")


## Its lair gone while it was out (A's rule, "homeless"): back home it finds nothing, and with no lair of its own in
## range it makes a new one there.
func _home_gone() -> void:
	var w := LifeWorld.new(_vale({ "range_days": 3.0, "turn_days": 1.25 },
		{ "factions": { "goblins": { "raid_hunger": 2.0 } } }))
	var x := w.factions.roam.stamp("goblins")
	x.merge({ "members": 0.0, "wait_hours": 10 })
	var g := w.factions.send("goblins", "prowlers", "old_fort", "wilds", 8.0, "prowl", x)
	w.advance(50)
	w.s.lairs.erase("old_fort")   # starved out while they were away
	w.advance(24 * 4)
	var re := w.events_of("lair_rehomed")
	check(not w.s.groups.has(g) and w.s.lairs.has("old_fort") and re.size() == 1 and re[0].how == "settle",
		"its lair gone: back home it makes a new lair (%s)" % [re.map(func(e): return e.how)])


## A lair whose raiders are beaten stops waiting for them and raids again (fixed for roam factions only).
func _beaten_band() -> void:
	for roams: bool in [false, true]:
		var w := LifeWorld.new(_vale({ "range_days": 6.0 } if roams else {}, { "factions": { "goblins": { "raid_hunger": 2.0 } } }))
		var l: Dictionary = w.s.lairs.old_fort
		l.members = float(l.members) - 10.0
		l.out = 10.0
		var g := w.factions.send("goblins", "raiders", "old_fort", "millbrook", 10.0, "raid", { "members": 10.0 })
		w.factions.group_lost(g, "test")
		check(float(l.out) == (0.0 if roams else 10.0), "roam %s: a beaten band's lair counts out %.0f" % [roams, float(l.out)])


## settle_kinds: a band past its deadline only makes a lair at those place kinds; elsewhere it scatters.
func _settle_kinds() -> void:
	for kinds: Array in [["fort"], ["wild"]]:
		var w := LifeWorld.new(_vale({ "range_days": 3.0, "return_days": 1.0, "settle_kinds": kinds },
			{ "factions": { "goblins": { "raid_hunger": 2.0 } } }))
		var g := w.factions.send("goblins", "prowlers", "old_fort", "wilds", 8.0, "prowl", { "members": 0.0, "wait_hours": 24 * 10 })
		w.advance_days(5)
		check(not w.s.groups.has(g) and w.s.lairs.has("wilds") == kinds.has("wild"), "settle_kinds %s: a new lair at the wilds = %s" % [kinds, w.s.lairs.has("wilds")])


func _sightings() -> void:
	var w := LifeWorld.new(_vale({ "range_days": 3.0, "prowl": 1.0, "prowl_share": 0.3, "stops": 3, "linger_hours": 6,
		"sight": { "reach_days": 2.5, "every_hours": 12 } }))
	w.advance_days(60)
	var sights: Array = w.events_of("sighting")
	check(sights.size() >= 5, "roaming bands are seen (%d sightings)" % sights.size())
	var bad: Array = sights.filter(func(e): return e.has("lair") or e.has("home") or e.place == "old_fort" or str(e.text).contains("old_fort"))
	check(bad.is_empty(), "no sighting names the lair (%d do)" % bad.size())
	check(sights.all(func(e): return e.faction == "goblins" and e.region != "" and e.near != "" and e.what != ""),
		"a sighting names the faction, the kind, the region and the nearest town")
	var places := {}
	for e: Dictionary in sights:
		places[e.place] = true
	check(places.size() >= 2, "sightings come from several places around the lair (%s): enough to triangulate" % [places.keys()])
	check(sights.any(func(e): return e.how == "struck"), "a raid is also a sighting (struck)")
	# Out in the far wilds with no town in sight reach: nobody sees it.
	var w2 := LifeWorld.new(_vale({ "range_days": 3.0, "sight": { "reach_days": 0.5 } },
		{ "factions": { "goblins": { "raid_hunger": 2.0 } } }))
	w2.factions.send("goblins", "prowlers", "old_fort", "wilds", 8.0, "prowl", { "members": 0.0, "wait_hours": 10 })
	w2.advance(60)
	check(w2.events_of("sighting").is_empty(), "no town near: no sighting")
	# With data "events", the reason code comes through.
	var w3 := LifeWorld.new(_vale({ "range_days": 3.0, "prowl": 1.0, "sight": { "reach_days": 2.5 } }, { "events": {} }))
	w3.advance_days(30)
	var s3 := w3.events_of("sighting")
	check(not s3.is_empty() and str(s3[0].because).begins_with("sighted:"), "because: sighted:<how>")


func _heralds() -> void:
	var w := LifeWorld.new(_vale({}, { "heralds": [{ "on": "raid", "reach_days": 3.0, "key": "herald_raid", "text": "heralds cry: %s" }] }))
	w.advance_days(30)
	var raids := w.events_of("raid")
	var cries := w.events_of("herald")
	check(not raids.is_empty() and not cries.is_empty(), "a raid is heralded (%d raids, %d cries)" % [raids.size(), cries.size()])
	var first: Dictionary = raids[0]
	var for_it: Array = cries.filter(func(e): return int(e.about) == int(first.id))
	var want: Array = w.map.within(first.place, 3.0).filter(func(p): return w.s.settlements.has(p.id)).map(func(p): return p.id)
	want.sort()
	var got: Array = for_it.map(func(e): return e.place)
	got.sort()
	check(got == want, "heralds reach every town within reach_days (%s vs %s)" % [got, want])
	check(for_it.all(func(e): return e.on == "raid" and e.key == "herald_raid" and str(e.text) == "heralds cry: " + str(first.text)),
		"a cry carries the event kind, the text key and the words")
	var w2 := LifeWorld.new(_vale({}, { "heralds": [{ "on": ["raid", "swarm"], "major": true }] }))
	w2.advance_days(30)
	check(w2.events_of("herald").is_empty(), "major: only major events are heralded")


func _herald_before() -> void:
	var data := _vale({}, { "heralds": [{ "on": "rising_wakes", "days_before": 3, "key": "omen", "text_before": "the %s stir; %d days" }],
		"risings": [{ "id": "r", "faction": "goblins", "start_day": 10, "from_kinds": ["wild"], "wake_chance": 0.0 }] })
	var w := LifeWorld.new(data)
	var days := {}
	for d in 14:
		w.advance_days(1)
		for e: Dictionary in w.events_of("herald"):
			days[int(e.day)] = true
	var cries := w.events_of("herald")
	check(days.keys() == [7], "a rising is heralded days_before its start, once (%s)" % [days.keys()])
	var good: Array = cries.filter(func(e): return e.rising == "r" and e.key == "omen" and int(e.days_before) == 3 and str(e.text) == "the goblins stir; 3 days")
	check(cries.size() == w.s.settlements.size() and good.size() == cries.size(), "everywhere (no place given), with its key and words (%d)" % cries.size())


## Without the data: no new state, the same rng, the same world.
func _no_data() -> void:
	var a := LifeWorld.new(_vale())
	var b := LifeWorld.new(_vale({}, { "heralds": [] }))
	a.advance_days(60)
	b.advance_days(60)
	check(a.rng.state == b.rng.state and a.s.events.size() == b.s.events.size(), "empty heralds: the same world")
	var keys := false
	for g: Dictionary in a.s.groups:
		keys = keys or g.has("turn_by") or g.has("seen_hour") or g.has("stops_left")
	for p: String in a.s.lairs:
		keys = keys or a.s.lairs[p].has("prowl")
	check(not keys and a.events_of("sighting").is_empty() and a.events_of("herald").is_empty(), "no roam data: no new state, no sightings")


func _save_load() -> void:
	var make := func() -> Dictionary:
		return _vale({ "range_days": 3.0, "prowl": 0.7, "prowl_share": 0.3, "stops": 2, "turn_days": 2.5, "late": "settle",
			"site_weights": { "village": 3.0, "site": 2.0, "default": 1.0 }, "finds": { "food": 0.2 }, "sight": { "reach_days": 2.5, "chance": 0.7 } },
			{ "heralds": [{ "on": ["raid", "swarm"], "reach_days": 3.0 }] })
	var a := LifeWorld.new(make.call())
	a.advance(24 * 20 + 7)
	var b := LifeWorld.new(make.call())
	b.from_bytes(a.to_bytes())
	a.advance_days(60)
	b.advance_days(60)
	check(var_to_bytes(a.to_dict()) == var_to_bytes(b.to_dict()), "same future after a save and load")
	check(not a.events_of("sighting").is_empty() and not a.events_of("herald").is_empty(), "the saved world did roam and herald")
