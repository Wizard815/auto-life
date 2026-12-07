extends SceneTree
## Times each part of a world for 60 days: bash test_local.sh tests/bench.gd world=japan

func _init() -> void:
	var world_name := "japan"
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("world="):
			world_name = arg.substr(6)
	var w := LifeWorld.new(LifeWorld.load_world_dir("res://japan_alife") if world_name == "japan" else LifeWorld.load_json("res://data/%s.json" % world_name))
	var t := {}
	for d in 60:
		for m: String in LifeWorld.ORDER:
			var t0 := Time.get_ticks_usec()
			w.get(m).daily()
			t[m] = int(t.get(m, 0)) + Time.get_ticks_usec() - t0
		var t1 := Time.get_ticks_usec()
		for h in 24:
			w.dungeons.hourly()
			w.factions.hourly()
			w.s.hour = int(w.s.hour) + 1
		t["hourly x24"] = int(t.get("hourly x24", 0)) + Time.get_ticks_usec() - t1
	for k: String in t:
		print("%-12s %6.1f ms per day" % [k, t[k] / 60000.0])
	quit()
