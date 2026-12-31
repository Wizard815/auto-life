extends SceneTree
## Times the travel map on a made-up map of N places (each joined to its nearest few), to see how routes scale.
##   bash test_local.sh tests/bench_paths.gd places=5000 trees=50 closures=20
## places: how many places. trees: route trees built from different starts. closures: roads shut and reopened one at a
## time, each followed by `trees` route asks (shows what a cache clear costs).

func _init() -> void:
	var n := 5000
	var trees := 50
	var closures := 20
	var search := "auto"
	for arg: String in OS.get_cmdline_user_args():
		var kv := arg.split("=")
		match kv[0]:
			"places": n = int(kv[1])
			"trees": trees = int(kv[1])
			"closures": closures = int(kv[1])
			"search": search = kv[1]
	var data := make(n, 7)
	data.paths = { "search": search }
	var t0 := Time.get_ticks_usec()
	var m := LifeMap.new(data)
	print("places %d links %d, built in %.0f ms" % [n, data.links.size(), (Time.get_ticks_usec() - t0) / 1000.0])
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var ids: Array = m.places.keys()
	t0 = Time.get_ticks_usec()
	for i in trees:
		m.days(ids[rng.randi() % n], ids[rng.randi() % n])
	var per_tree := (Time.get_ticks_usec() - t0) / 1000.0 / trees
	print("%s: %.1f ms per first ask from a new start" % ["A* route" if m.big else "route tree", per_tree])
	t0 = Time.get_ticks_usec()
	for i in trees:
		m.within(ids[rng.randi() % n], 3.0)
	print("within 3 days: %.2f ms each" % ((Time.get_ticks_usec() - t0) / 1000.0 / trees))
	t0 = Time.get_ticks_usec()
	var asks := 0
	for c in closures:
		var l: Dictionary = data.links[rng.randi() % data.links.size()]
		m.set_link_open(l.a, l.b, false)
		for i in trees:
			m.route(ids[i % n], ids[(i * 7919) % n])
			asks += 1
		m.set_link_open(l.a, l.b, true)
	print("%d closures x %d route asks: %.0f ms (%.2f ms per ask), trees built %d, answers dropped by repair %d" % [closures, trees,
			(Time.get_ticks_usec() - t0) / 1000.0, (Time.get_ticks_usec() - t0) / 1000.0 / maxi(asks, 1), m.stats.get("trees", -1),
			m.stats.get("dropped", 0)])
	if m.big:
		print("A* searches %d, places expanded per search %.0f" % [m.paths.stats.astar, float(m.paths.stats.expanded) / maxi(1, m.paths.stats.astar)])
	print("memory %.0f MB" % (OS.get_static_memory_usage() / 1e6))
	quit()


## A made-up world: places scattered on a square, each linked by road to its k nearest (a grid of buckets finds them).
static func make(n: int, k: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	var side := sqrt(float(n)) * 30.0
	var places := []
	var cell := 60.0
	var grid := {}
	for i in n:
		var p := Vector2(rng.randf() * side, rng.randf() * side)
		places.append({ "id": "p%d" % i, "kind": "town" if i % 10 == 0 else "village", "region": "r%d" % (i % 16), "at": [p.x, p.y] })
		var c := Vector2i(int(p.x / cell), int(p.y / cell))
		if not grid.has(c):
			grid[c] = []
		grid[c].append(i)
	var seen := {}
	var links := []
	for i in n:
		var p := Vector2(places[i].at[0], places[i].at[1])
		var c := Vector2i(int(p.x / cell), int(p.y / cell))
		var near := []
		for dx in range(-2, 3):
			for dy in range(-2, 3):
				for j: int in grid.get(c + Vector2i(dx, dy), []):
					if j != i:
						near.append([p.distance_to(Vector2(places[j].at[0], places[j].at[1])), j])
		near.sort_custom(func(a, b): return a[0] < b[0])
		for q in mini(k, near.size()):
			var j: int = near[q][1]
			var key := "%d|%d" % [mini(i, j), maxi(i, j)]
			if not seen.has(key):
				seen[key] = true
				links.append({ "a": "p%d" % i, "b": "p%d" % j, "by": "road" })
	return { "places": places, "links": links, "speeds": { "road": 20.0 } }
