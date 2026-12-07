extends SceneTree
## Prints the fantasy test world day by day (for tuning): godot --headless --path . -s tests/run_vale.gd -- days=120

func _init() -> void:
	var days := 120
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("days="):
			days = int(arg.substr(5))
	var w := LifeWorld.new(LifeWorld.load_json("res://tests/data/fantasy_vale.json"))
	print("day  ford.ore ford.iron ford.tools king.iron king.weap  mine        lairs   goblins")
	for d in days:
		w.advance_days(1)
		if d % 3 == 0:
			var gob := ""
			if w.s.lairs.has("old_fort"):
				gob = "%d hunger %.2f" % [w.s.lairs.old_fort.members, w.s.lairs.old_fort.hunger]
			print("%3d  %-8.1f %-9.1f %-10.1f %-9.1f %-9.1f %-11s %-7d %s" % [w.day(), w.economy.price("ironford", "iron_ore"),
				w.economy.price("ironford", "iron"), w.economy.price("ironford", "tools"), w.economy.price("kingsreach", "iron"),
				w.economy.price("kingsreach", "weapons"), w.sites.state("deepcut_mine"), w.s.lairs.size(), gob])
	for l in w.log_lines():
		if not l.contains("normal price"):
			print(l)
	quit()
