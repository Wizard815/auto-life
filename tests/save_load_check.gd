extends SceneTree
## A saved world must load into the same future (the rule every module keeps). Runs a world, saves at several points,
## loads each save into a new world and runs both on, comparing the whole state day by day.
##   godot --headless --path . -s tests/save_load_check.gd -- world=japan seed=666 at=60,120,200 after=60 players=0
## search=astar runs the map as a big map (LifePaths, docs/22) whatever its size.
## Prints the first part of the state that differs (closed_links is a copy written only on save, so it is skipped and
## the map's real closed roads are compared instead), or "same".


var search := ""


func _init() -> void:
	var world_name := "japan"
	var sd := 666
	var at := [60, 120]
	var after := 60
	var players := 0
	for arg: String in OS.get_cmdline_user_args():
		var kv := arg.split("=")
		match kv[0]:
			"world": world_name = kv[1]
			"seed": sd = int(kv[1])
			"at": at = Array(kv[1].split(",")).map(func(x): return int(x))
			"after": after = int(kv[1])
			"players": players = int(kv[1])
			"search": search = kv[1]
	var bad := 0
	for day: int in at:
		var d := _load(world_name)
		d.seed = sd
		var a := LifeWorld.new(d)
		var sim := SimPlayers.new(a, players) if players > 0 else null
		for i in day:
			a.advance_days(1)
			if sim != null:
				sim.day()
		var b := LifeWorld.new(_load(world_name))
		b.from_bytes(a.to_bytes())
		var where := ""
		for i in after:
			a.advance_days(1)
			b.advance_days(1)
			where = _diff(a, b)
			if where != "":
				print("DIFFERENT: %s seed %d saved on day %d: day %d after the load, %s" % [world_name, sd, day, i + 1, where])
				bad += 1
				break
		if where == "":
			print("same: %s seed %d saved on day %d, %d days on" % [world_name, sd, day, after])
	print("save_load_check: %d of %d differ" % [bad, at.size()])
	quit()


func _load(world_name: String) -> Dictionary:
	var d := {}
	if world_name == "japan":
		d = LifeWorld.load_world_dir("res://japan_alife")
	elif DirAccess.dir_exists_absolute("res://worlds/" + world_name):
		d = LifeWorld.load_world_dir("res://worlds/" + world_name)
	else:
		d = LifeWorld.load_json("res://data/%s.json" % world_name)
	if search != "":
		d.paths = { "search": search }
	return d


func _diff(a: LifeWorld, b: LifeWorld) -> String:
	for k: String in a.s:
		if k != "closed_links" and var_to_bytes(a.s[k]) != var_to_bytes(b.s.get(k)):
			return k
	var ca: Array = a.map.closed.keys()
	var cb: Array = b.map.closed.keys()
	ca.sort()
	cb.sort()
	if ca != cb:
		return "map.closed"
	if a.rng.state != b.rng.state:
		return "rng"
	return ""
