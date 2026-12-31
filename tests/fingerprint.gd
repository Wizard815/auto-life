extends SceneTree
## A fingerprint of a whole run: the exact save after N days, hashed. For speed work: a faster version of the code
## must print the same fingerprint as the old one (the same world, bit for bit), unless a change is meant to alter it.
##   bash test_local.sh tests/fingerprint.gd world=continent seed=1 days=120 players=50
## search=astar runs the map as a big map (LifePaths, docs/22) whatever its size.
## Prints the hash, the number of events, and the seconds the run took.


func _init() -> void:
	var world_name := "continent"
	var sd := 1
	var days := 120
	var players := 50
	var search := ""
	for arg: String in OS.get_cmdline_user_args():
		var kv := arg.split("=")
		match kv[0]:
			"world": world_name = kv[1]
			"seed": sd = int(kv[1])
			"days": days = int(kv[1])
			"players": players = int(kv[1])
			"search": search = kv[1]
	var data := {}
	if world_name == "japan":
		data = LifeWorld.load_world_dir("res://japan_alife", true)
	elif DirAccess.dir_exists_absolute("res://worlds/" + world_name):
		data = LifeWorld.load_world_dir("res://worlds/" + world_name)
	else:
		data = LifeWorld.load_json("res://data/%s.json" % world_name)
	data.seed = sd
	if search != "":
		data.paths = { "search": search }
	var t0 := Time.get_ticks_msec()
	var w := LifeWorld.new(data)
	var sim := SimPlayers.new(w, players) if players > 0 else null
	var events := [0]
	w.event_added.connect(func(_e: Dictionary) -> void: events[0] += 1)
	for d in days:
		w.advance_days(1)
		if sim != null:
			sim.day()
	var secs := (Time.get_ticks_msec() - t0) / 1000.0
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(w.to_bytes())
	print("fingerprint %s world=%s seed=%d days=%d players=%d events=%d seconds=%.1f" % [
		ctx.finish().hex_encode().substr(0, 16), world_name, sd, days, players, events[0], secs])
	quit()
