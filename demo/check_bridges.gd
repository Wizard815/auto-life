extends SceneTree
## Headless check of the optional bridges (run with: bash demo/setup.sh check). LimboAI must be in the project.

var failed := 0
var passed := 0


func check(ok: bool, what: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("FAIL: ", what)


func _init() -> void:
	var w := LifeWorld.new(LifeWorld.load_world_dir("res://worlds/continent"))
	# A player character, renowned at home, and a townsperson in the same town who hears of them.
	var town: String = w.s.settlements.keys()[0]
	var player := w.agents.add_agent({ "id": "player_1", "name": "PLACEHOLDER player", "role": "adventurer", "faction": "free", "home": town })
	player.fame = 40.0
	var npc := w.agents.add_agent({ "id": "npc_1", "name": "PLACEHOLDER townsperson", "role": "commoner", "faction": "free", "home": town })
	npc.money = 1000.0
	var brain := LifeBrain.new()
	root.add_child(brain)
	brain.setup(w, "npc_1", LifeTrees.townsperson(), "player_1")
	var heard := []
	brain.said.connect(func(_id, line): heard.append(line))
	check(brain.blackboard.get_var(&"agent_id", "") == "npc_1" and brain.blackboard.has_var(&"motive_wealth"), "the blackboard is filled from the A-Life record")
	brain.think(1.0)
	check(heard.has("greet_known"), "a townsperson greets a player they have heard of (%s)" % [heard])
	check(npc.memory.any(func(m): return str(m).contains("greet_known")), "and the A-Life remembers it")
	# Danger in town: they warn and set out for the safest town nearby, and the A-Life moves them.
	heard.clear()
	w.event("raid", town, "PLACEHOLDER raid", { "faction": "outlaws" })
	w.event("raid", town, "PLACEHOLDER raid", { "faction": "outlaws" })
	brain.think(1.0)
	check(heard.has("warn_danger") and npc.state == "away", "bad news: they warn and leave (%s, %s)" % [heard, npc.state])
	for i in 6:
		w.advance_days(1)
		brain.think(1.0)
	check(npc.at != town, "the living world carried them to safety (%s)" % npc.at)
	# Console commands work as plain methods (and register when Limbo Console is in the project).
	var c := LifeConsole.new(w)
	check(c.text_date().contains(w.date_string()), "al_date")
	check(c.text_town(town).begins_with(town), "al_town")
	check(c.text_who("npc_1").contains("townsperson"), "al_who")
	check(not c.text_fates().is_empty() and not c.text_risings().is_empty(), "al_fates, al_risings")
	var day0 := w.day()
	var adv := c.text_advance(30)
	check(w.day() == day0 + 30 and adv.contains(w.date_string()), "al_advance runs the world (%s)" % adv.substr(0, 80))
	check(not c.text_stories(5).is_empty() and not c.text_since(town, 0).is_empty(), "al_stories, al_since")
	check(c.text_seal("npc_1", "charter", w.factions.owner_of(town)).contains("now holds"), "al_seal")
	print("console attached to Limbo Console: ", c.attach(w))
	print("bridges: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)
