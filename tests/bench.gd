extends SceneTree
## Times each part of a world per game day.
##   bash test_local.sh tests/bench.gd world=continent named=3000 days=30
## world: japan (the shared Japan folder), a folder in worlds/, or a file in data/.
## named: fill the world with this many named people first (spread over the towns), to see how it scales.
## detail=7: distance detail on (docs/22), far regions every 7 days, with one watcher at the first market.

func _init() -> void:
	var world_name := "japan"
	var named := 0
	var days := 60
	var detail := 0
	for arg: String in OS.get_cmdline_user_args():
		var kv := arg.split("=")
		match kv[0]:
			"world": world_name = kv[1]
			"named": named = int(kv[1])
			"days": days = int(kv[1])
			"detail": detail = int(kv[1])
	var data := {}
	if world_name == "japan":
		data = LifeWorld.load_world_dir("res://japan_alife")
	elif DirAccess.dir_exists_absolute("res://worlds/" + world_name):
		data = LifeWorld.load_world_dir("res://worlds/" + world_name)
	else:
		data = LifeWorld.load_json("res://data/%s.json" % world_name)
	if named > 0 and data.has("people"):
		data.people.notables.max = named + 200
	if detail > 0:
		data.detail = { "far_every": detail, "near_days": 1.0 }
	var w := LifeWorld.new(data)
	if detail > 0:
		w.watch("bench", w.s.markets.keys()[0], 0.5)
	var t0 := Time.get_ticks_usec()
	if named > 0:
		var towns: Array = w.s.settlements.keys()
		var i := 0
		while w.s.agents.size() < named:
			var p: String = towns[i % towns.size()]
			var cls := w.people._pick_class(p)
			if w.people.promote(p, cls).is_empty():
				break
			i += 1
		print("filled to %d named people in %.1f s" % [w.s.agents.size(), (Time.get_ticks_usec() - t0) / 1e6])
	var t := {}
	for d in days:
		for m: String in LifeWorld.ORDER:
			var t1 := Time.get_ticks_usec()
			w.get(m).daily()
			t[m] = int(t.get(m, 0)) + Time.get_ticks_usec() - t1
		var t2 := Time.get_ticks_usec()
		for h in 24:
			w.dungeons.hourly()
			w.factions.hourly()
			w.s.hour = int(w.s.hour) + 1
		t["hourly x24"] = int(t.get("hourly x24", 0)) + Time.get_ticks_usec() - t2
	var total := 0
	var keys := t.keys()
	keys.sort_custom(func(a, b): return t[a] > t[b])
	for k: String in keys:
		total += int(t[k])
		print("%-12s %7.1f ms per day" % [k, t[k] / 1000.0 / days])
	print("TOTAL        %7.1f ms per day, %d named people alive" % [total / 1000.0 / days, w.s.agents.values().filter(func(a): return a.state != "dead" and a.state != "faded").size()])
	var t3 := Time.get_ticks_usec()
	var bytes := w.to_bytes()
	print("save: %.1f MB in %.2f s; memory in use %.0f MB" % [bytes.size() / 1e6, (Time.get_ticks_usec() - t3) / 1e6, OS.get_static_memory_usage() / 1e6])
	quit()
