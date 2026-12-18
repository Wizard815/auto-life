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
	npc.money = w.to_units(1000.0)   # stored in units (docs/19)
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
	_dialogue.call_deferred(w, town)


## Dialogue Manager runs the demo talk (dialogue/townsperson.dialogue) against the living world through LifeTalk.
func _dialogue(w: LifeWorld, town: String) -> void:
	var dm: Node = root.get_node_or_null("DialogueManager")
	var res: Resource = load("res://dialogue/townsperson.dialogue")
	if dm == null or res == null:
		print("Dialogue Manager not in the project: talk check skipped")
	else:
		w.event("raid", town, "PLACEHOLDER demo raid", { "faction": "outlaws" })
		var talk := LifeTalk.new(w, "", "player_1", town, "PLACEHOLDER baker")
		var line: Variant = await dm.get_next_dialogue_line(res, "start", talk.states())
		check(line != null and talk.agent_id == "" and line.text.contains("I have heard of you"), "a face who has heard of the player greets them (%s)" % (line.text if line else "none"))
		var picks: Array = line.responses.map(func(r): return r.text) if line else []
		check(picks.any(func(x): return x.contains("what news")), "the news choice shows, because news reached the town (%s)" % [picks])
		var news_id: String = line.responses.filter(func(r): return r.text.contains("what news"))[0].next_id
		line = await dm.get_next_dialogue_line(res, news_id, talk.states())
		# Something that follows the raid in the same hour (a happening) may be told first: the raid is among the first few.
		check(line != null and (line.text.contains("PLACEHOLDER demo raid") or [0, 1, 2].any(func(i): return talk.news(i).contains("PLACEHOLDER demo raid"))),
			"and they tell it (%s)" % (line.text if line else "none"))
		for i in 8:
			talk.meet("talk")
		line = await dm.get_next_dialogue_line(res, "start", talk.states())
		var gift: String = line.responses.filter(func(r): return r.text.contains("gift"))[0].next_id
		var before := talk.opinion()
		line = await dm.get_next_dialogue_line(res, gift, talk.states())
		# The gift moves the opinion by its own amount (personality may start them warmer or cooler).
		check(talk.agent_id != "" and line.character == talk.their_name() and talk.opinion() - before >= 14.9,
			"the face got a name, and a gift in the dialogue moves their opinion in the world (%.0f -> %.0f)" % [before, talk.opinion()])
	print("bridges: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)
