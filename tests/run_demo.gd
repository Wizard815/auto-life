extends SceneTree
## Runs a demo world for N days (default 720) and prints what happened.
##   bash test_local.sh tests/run_demo.gd days=720 watch=edo,osaka,izumo goods=iron,rice world=japan dm=yes
## world: japan (the shared Games/Japan world), a folder in worlds/ (continent), or a file in data/ (japan_1866). dm=no leaves out the DM overlay.

func _init() -> void:
	var days := 720
	var watch := ["matsue", "osaka", "edo"]
	var goods := ["iron", "tools", "rice"]
	var world_name := "japan"
	var use_dm := true
	for arg: String in OS.get_cmdline_user_args():
		var kv := arg.split("=")
		match kv[0]:
			"days": days = int(kv[1])
			"watch": watch = Array(kv[1].split(","))
			"goods": goods = Array(kv[1].split(","))
			"world": world_name = kv[1]
			"dm": use_dm = kv[1] != "no"
	var data := {}
	if world_name == "japan":
		data = LifeWorld.load_world_dir("res://japan_alife", use_dm)   # Games/Japan/alife, copied in by test_local.sh
	elif DirAccess.dir_exists_absolute("res://worlds/" + world_name):
		data = LifeWorld.load_world_dir("res://worlds/" + world_name)   # e.g. continent (tools/make_continent.py)
		print("(the Japan world folder%s)" % (", with the DM overlay" if use_dm else ""))
	else:
		data = LifeWorld.load_json("res://data/%s.json" % world_name)
	var w := LifeWorld.new(data)
	var t0 := Time.get_ticks_msec()
	var header := "date        "
	for p: String in watch:
		for g: String in goods:
			header += "%-10s" % (p.substr(0, 4) + "." + g)
	print(header)
	for d in days:
		w.advance_days(1)
		if d % 15 == 0:
			var line := w.date_string() + "  "
			for p: String in watch:
				for g: String in goods:
					line += "%-10s" % ("%.1f" % w.economy.price(p, g))
			print(line + " ruined: %s  lairs: %s" % [",".join(w.s.settlements.keys().filter(func(p): return w.factions.is_ruined(p))), ",".join(w.s.lairs.keys())])
	print("\n--- events (%d) ---" % w.s.events.size())
	var skip := ["price_normal", "newcomer"]
	for e: Dictionary in w.s.events:
		if not skip.has(e.kind):
			print(e.date, "  ", e.text)
	print("\n--- chronicle ---")
	for l in w.history.chronicle_lines():
		print(l)
	print("\n--- legends ---")
	for a: Dictionary in w.history.legends(8):
		print("%-22s %-10s fame %.1f deeds %d %s" % [a.get("name", a.id), a.role, a.fame, a.deeds, a.state])
	print("\nowners: ", str(w.s.settlements.keys().map(func(p): return p + "=" + w.s.settlements[p].owner)))
	print("ran %d days in %d ms, %d groups now, save %d KB" % [days, Time.get_ticks_msec() - t0, w.s.groups.size(), JSON.stringify(w.to_dict()).length() / 1024])
	quit()
