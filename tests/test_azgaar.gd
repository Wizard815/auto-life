extends SceneTree
## The Azgaar import (tools/import_azgaar.py) on the hand-written fixture tests/data/azgaar_small.json, whose output
## is kept in tests/data/azgaar_small_world (tests/test_import_azgaar.py checks it is up to date). Run:
##   godot --headless --path . -s tests/test_azgaar.gd
## The world loads with LifeWorld.load_world_dir, runs 30 days, names new people from the map's cultures, saves.

var failed := 0
var passed := 0
const DIR := "res://tests/data/azgaar_small_world"


func check(ok: bool, what: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("FAIL: ", what)


func _init() -> void:
	var d := LifeWorld.load_world_dir(DIR)
	check(d.places.size() == 15 and d.links.size() == 16, "15 places and 16 links from 3 region files")
	var w := LifeWorld.new(d)
	check(w.s.settlements.size() == 8, "8 burgs are settlements")
	check(w.map.kind_of("placeholder_burg_1") == "city" and w.map.kind_of("placeholder_burg_2") == "town" and w.map.kind_of("placeholder_burg_3") == "village", "city, town, village by population")
	check(w.map.places.placeholder_burg_1.get("capital", false) and w.map.places.placeholder_burg_1.get("port", false), "capital and port flagged")
	check(w.map.region_of("placeholder_burg_1") == "placeholder_province_1" and w.map.region_of("placeholder_burg_4") == "placeholder_state_b", "region: province, else state")
	check(w.map.biome_of("placeholder_burg_5") == "wetland", "biome from the burg's cell")
	check(w.s.settlements.placeholder_burg_7.owner == "free_towns", "a burg of no state: the free towns")
	check(w.factions.enemies_of("placeholder_state_a").has("placeholder_state_b"), "Enemy in the diplomacy: at war")
	check(w.map.days("placeholder_burg_1", "placeholder_burg_8") < INF, "every place can be reached")
	check(w.culture_names.on() and w.culture_names.culture_for({ "place": "placeholder_burg_4" }) == "culture_placeholder_culture_b", "the map's cultures name its people")
	check(not w.map.places.has("placeholder_burg_removed"), "removed burgs stay out")
	var n0: int = w.s.agents.size()
	w.advance_days(30)
	check(w.day() == 30, "30 days ran")
	check(w.s.agents.size() > n0, "new people turned up (%d -> %d)" % [n0, w.s.agents.size()])
	var named := 0
	var plain := 0
	for a: Dictionary in w.s.agents.values():
		if str(a.name).begins_with("PLACEHOLDER"):
			plain += 1
		else:
			named += 1
	check(plain == 0, "everyone has a culture name (%d named, %d PLACEHOLDER)" % [named, plain])
	check(w.s.events.size() > 0, "things happened (%d events)" % w.s.events.size())
	var b := LifeWorld.new(LifeWorld.load_world_dir(DIR))
	b.from_bytes(w.to_bytes())
	w.advance_days(10)
	b.advance_days(10)
	check(w.rng.state == b.rng.state and w.s.agents.size() == b.s.agents.size(), "a save at day 30 runs on the same")
	print("azgaar: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)
