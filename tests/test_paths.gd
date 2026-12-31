extends SceneTree
## Big-map routes (LifePaths, docs/22-paths-at-scale.md): A* with landmarks gives the same days as a full search,
## kept answers repaired after links shut and open are exactly what a fresh map gives, passes and islands work.
## Run: bash test_local.sh tests/test_paths.gd

const Bench := preload("res://tests/bench_paths.gd")

var failed := 0
var passed := 0


func check(ok: bool, what: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("FAIL: ", what)


func _init() -> void:
	var data: Dictionary = Bench.make(1500, 5)
	var tree := LifeMap.new(data)
	var dbig := data.duplicate(true)
	dbig.paths = { "search": "astar" }
	var big := LifeMap.new(dbig)
	check(not tree.big and big.big, "auto stays on trees under tree_below; search=astar forces A*")
	var ids: Array = tree.places.keys()
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var pairs := []
	for i in 300:
		pairs.append([ids[rng.randi() % ids.size()], ids[rng.randi() % ids.size()]])
	# 1. A* days = tree days (both shortest), and the stops add up.
	var same := 0
	var adds := 0
	for p: Array in pairs:
		if is_equal_approx(tree.days(p[0], p[1]), big.days(p[0], p[1])):
			same += 1
		var r := big.route(p[0], p[1])
		var sum := 0.0
		for i in r.stops.size() - 1:
			sum += big.leg_days(r.stops[i], r.stops[i + 1])
		if is_equal_approx(sum, r.days):
			adds += 1
	check(same == pairs.size(), "A* days match the route tree on %d/%d pairs" % [same, pairs.size()])
	check(adds == pairs.size(), "A* stops add up to its days on %d/%d" % [adds, pairs.size()])
	var near_ok := 0
	for i in 40:
		var a: String = ids[i * 7]
		var x := tree.within(a, 3.0)
		var y := big.within(a, 3.0)
		if x.size() == y.size() and x.all(func(e): return y.any(func(f): return f.id == e.id and is_equal_approx(f.days, e.days))):
			near_ok += 1
	check(near_ok == 40, "near (bounded search) holds the same places and days as the tree on %d/40" % near_ok)
	# 2. Repair: shut and open links at random; every kept answer must equal a fresh map's answer.
	var links: Array = data.links
	var bad := 0
	var asked := 0
	for round in 30:
		for k in 4:
			var l: Dictionary = links[rng.randi() % links.size()]
			big.closed[LifeMap.link_key(l.a, l.b)] = true
			if rng.randf() < 0.5 and not big.closed.is_empty():
				big.closed.erase(big.closed.keys()[rng.randi() % big.closed.size()])
		big.clear_cache()
		var fresh_d := dbig.duplicate(true)
		var fresh := LifeMap.new(fresh_d)
		for key: String in big.closed:
			fresh.closed[key] = true
		fresh.clear_cache()
		for p: Array in pairs.slice(0, 60):
			asked += 1
			if str(big.route(p[0], p[1])) != str(fresh.route(p[0], p[1])):
				bad += 1
		for i in 10:
			var a: String = ids[i * 11]
			asked += 1
			if str(big.within(a, 2.5)) != str(fresh.within(a, 2.5)):
				bad += 1
	check(bad == 0, "after 30 rounds of shut/open links, %d of %d kept answers differ from a fresh map" % [bad, asked])
	check(int(big.stats.get("dropped", 0)) > 0, "repair dropped some answers (%d)" % int(big.stats.get("dropped", 0)))
	# 3. Passes: a faction with a pass may use a shut kind; others may not. Islands fail without a search.
	var d3 := { "places": [{ "id": "a" }, { "id": "b" }, { "id": "c" }, { "id": "z" }],
		"links": [{ "a": "a", "b": "b", "days": 1 }, { "a": "b", "b": "c", "days": 1 },
			{ "a": "a", "b": "c", "days": 0.5, "by": "waystone", "closed": true }], "paths": { "search": "astar" } }
	var m3 := LifeMap.new(d3)
	check(is_equal_approx(m3.days("a", "c"), 2.0), "shut waystone: the road way (2 days)")
	m3.give_pass("waystone", "mages")
	check(is_equal_approx(m3.days("a", "c", "mages"), 0.5), "a pass holder takes the waystone (0.5 days)")
	check(is_equal_approx(m3.days("a", "c"), 2.0), "others still take the road")
	var before := int(m3.paths.stats.astar)
	check(m3.route("a", "z").is_empty() and m3.days("a", "z") == INF, "an island place has no route")
	check(int(m3.paths.stats.astar) == before, "and finding that out ran no search")
	m3.set_link_open("a", "b", false)
	check(is_equal_approx(m3.days("a", "b"), 2.0) == false and m3.days("a", "b") == INF, "a and b cut off once their road shuts (waystone shut too)")
	m3.set_kind_open("waystone", true)
	check(is_equal_approx(m3.days("a", "b"), 1.5), "opening the waystone joins them again (0.5 + 1)")
	print("test_paths: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)
