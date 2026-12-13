extends SceneTree
## Auto-Life Lite checks (docs/15-lite.md). Run: godot --headless --path . -s tests/test_lite.gd
## The Lite profile, reactions, mood, opinions that refresh and cap, bonds, memories, the leave rule, the line picker,
## the public calls that replace touching w.s, JSON and exact saves, a seed's determinism, and speed:
## 12 people stepped by the second for 30 minutes of play, and a few hundred people with factions for a year.

var failed := 0
var passed := 0


func check(ok: bool, what: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("FAIL: ", what)


func village() -> LifeWorld:
	return LifeWorld.lite(LifeWorld.load_json("res://tests/data/lite_village.json"))


func _init() -> void:
	_profile()
	_full_unchanged()
	_reactions()
	_mood_wears_off()
	_refresh_and_cap()
	_bonds()
	_memories()
	_leave()
	_lines()
	_small_game_port()
	_accessors()
	_clock()
	_saves()
	_determinism()
	_factions_lite()
	_no_game_words()
	_speed()
	print("lite: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _profile() -> void:
	var d := LifeWorld.lite_data({})
	check(d.profile == "lite" and d.places.size() == 1 and d.places[0].id == "here" and not d.has("links"), "lite: one place, no links")
	check(int(d.calendar.days_per_month) == 360 and int(d.calendar.months) == 1, "lite: a year of 360 days by default")
	check(d.opinions.repeat == "refresh" and float(d.opinions.cap) == 20.0 and int(d.memory.keep) == 12, "lite: refresh, cap 20, 12 memories")
	var d2 := LifeWorld.lite_data({ "days_per_year": 120, "places": ["a", "b", { "id": "c", "kind": "fort" }], "opinions": { "repeat": "add" } })
	check(int(d2.calendar.days_per_month) == 120 and d2.places.map(func(p): return p.id) == ["a", "b", "c"] and d2.places[2].kind == "fort", "lite: ordered places, own days per year")
	check(d2.opinions.repeat == "add", "lite: the game's own data wins over the defaults")
	var w := village()
	check(w.is_lite() and w.reactions.on() and w.s.agents.size() == 30, "the village: 30 people")
	w.advance(48)
	check(w.hour == 48 and w.s.events.is_empty(), "nothing happens by itself in a plain Lite world")
	check(w.news_at("square").is_empty() and w.rumours_at("square", 3).is_empty() and w.history.digest("square", 0).is_empty(), "news calls are safe with no map")
	check(w.map.days("square", "mill") == INF, "no links: places are only an ordered list")


func _full_unchanged() -> void:
	var w := LifeWorld.new(LifeWorld.load_json("res://tests/data/fantasy_vale.json"))
	check(not w.reactions.on() and not w.s.has("reaction_marks"), "a full world without reactions keeps no Lite state")
	var ids: Array = w.s.agents.keys()
	w.agents.add_opinion(ids[0], ids[1], 5.0, "PLACEHOLDER same")
	w.agents.add_opinion(ids[0], ids[1], 5.0, "PLACEHOLDER same")
	check(w.agents.opinion(ids[0], ids[1]) == 10.0 and w.agents.opinion_reasons(ids[0], ids[1]).size() == 2, "full worlds still stack reasons")
	check(not w.agents.opinion_reasons(ids[0], ids[1])[0].has("until_h"), "full worlds keep day reasons")
	w.agents.remember(w.s.agents[ids[0]], "PLACEHOLDER x")
	check(": PLACEHOLDER x" in str(w.s.agents[ids[0]].memory[-1]), "full worlds date their memories")


func _reactions() -> void:
	var w := village()
	check(w.reactions.react("joined", "v00") and w.reactions.mood("v00") == 10.0, "joining cheers someone up")
	check(not w.reactions.react("PLACEHOLDER nothing", "v00"), "an unknown kind moves nobody")
	check(not w.reactions.react("saved_by", "v00", "nobody"), "no b: an opinion about b does nothing")
	w.reactions.react("saved_by", "v00", "v01")
	check(w.reactions.opinion("v00", "v01") == 10.0 and w.reactions.opinion("v01", "v00") == 0.0, "one-sided: a about b")
	w.reactions.react("teamup", "v02", "v03")
	check(w.reactions.opinion("v02", "v03") == 4.0 and w.reactions.opinion("v03", "v02") == 4.0, "both ways")
	w.s.agents.v04.traits = { "greed": 0.9, "bravery": 0.5, "loyalty": 0.5, "honor": 0.5, "ambition": 0.1 }
	w.s.agents.v05.traits = { "greed": 0.1, "bravery": 0.5, "loyalty": 0.5, "honor": 0.5, "ambition": 0.1 }
	check(w.reactions.react("kill_taken", "v04", "v05") and w.reactions.opinion("v04", "v05") == -5.0, "a greedy one minds a stolen kill")
	check(not w.reactions.react("kill_taken", "v05", "v04") and w.reactions.opinion("v05", "v04") == 0.0, "a modest one does not")
	# alike: same traits push up, opposite ones push down
	w.s.agents.v06.traits = w.s.agents.v04.traits.duplicate()
	w.s.agents.v07.traits = { "greed": 0.1, "bravery": 0.1, "loyalty": 0.9, "honor": 0.9, "ambition": 0.9 }
	w.reactions.react("road_with", "v04", "v06")
	w.reactions.react("road_with", "v04", "v07")
	check(absf(w.reactions.opinion("v04", "v06") - 12.0 * 0.36) < 0.001, "alike pairs warm up (value x (alike - middle))")
	check(w.reactions.opinion("v04", "v07") < 0.0, "unalike pairs cool")
	check(w.reactions.alike("v04", "v06") == 1.0 and w.reactions.main_trait("v04") == "greed", "alike and main trait")
	w.reactions.react("chat", "v04", "v07")
	check(w.reactions.reasons("v04", "v07").any(func(r): return r.why == "PLACEHOLDER grates on me"), "a bad chat has its own reason")
	check(w.reactions.react("hurt", "v00") and w.reactions.memories("v00")[-1] == "PLACEHOLDER downed on a job", "a memory from a reaction")


func _mood_wears_off() -> void:
	var w := village()
	w.reactions.react("won", "v00")
	w.reactions.react("paid", "v00")
	check(w.reactions.mood("v00") == 8.0 and w.reactions.mood_reasons("v00").size() == 2, "mood is the sum of its reasons")
	w.advance(299)
	check(w.reactions.mood("v00") == 8.0, "still both at 299 s")
	w.advance(1)
	check(w.reactions.mood("v00") == 6.0 and w.reactions.mood_reasons("v00")[0].why == "PLACEHOLDER won a job", "paid on time wore off at 300 s")
	w.advance(300)
	check(w.reactions.mood("v00") == 0.0 and w.reactions.mood_reasons("v00").is_empty(), "all gone at 600 s")
	w.advance(24 * 7)
	check(w.s.agents.v00.mood.is_empty(), "expired reasons are pruned from the save")


func _refresh_and_cap() -> void:
	var w := village()
	w.reactions.react("insult", "v00", "v01")
	w.advance(100)
	w.reactions.react("insult", "v00", "v01")
	check(w.reactions.opinion("v00", "v01") == -15.0 and w.reactions.reasons("v00", "v01").size() == 1, "a repeated reason refreshes, never stacks")
	check(int(w.reactions.reasons("v00", "v01")[0].until_h) == 100 + 3600, "and its time starts again")
	w.agents.add_opinion("v00", "v02", 50.0, "PLACEHOLDER huge", 0, 10)
	check(w.reactions.opinion("v00", "v02") == 20.0, "capped at +20")
	w.agents.add_opinion("v00", "v02", -80.0, "PLACEHOLDER awful", 0, 10)
	check(w.reactions.opinion("v00", "v02") == 0.0, "capped at -20")
	w.agents.add_opinion("v00", "v03", 5.0, "PLACEHOLDER days", 2)
	check(int(w.reactions.reasons("v00", "v03")[0].until_h) == (w.day() + 3) * 24, "a reason by days lasts to the end of its last day")
	# "add": a repeated reason adds up to the cap
	var d := LifeWorld.load_json("res://tests/data/lite_village.json")
	d.opinions = { "repeat": "add", "cap": 20.0 }
	var w2 := LifeWorld.lite(d)
	for i in 3:
		w2.reactions.react("saved_by", "v00", "v01")
	check(w2.reactions.opinion("v00", "v01") == 20.0 and w2.reactions.reasons("v00", "v01").size() == 1, "add: repeats add up, to the cap")
	w2.advance(1300)
	w2.reactions.react("saved_by", "v00", "v01")
	check(w2.reactions.opinion("v00", "v01") == 10.0, "add: an expired reason starts again from nothing")


func _bonds() -> void:
	var w := village()
	check(w.reactions.bond("v00", "v01") == "neutral", "strangers are neutral")
	w.agents.add_opinion("v00", "v01", 20.0, "PLACEHOLDER a", 0, 100)
	w.agents.add_opinion("v00", "v01", 10.0, "PLACEHOLDER b", 0, 100)
	check(w.reactions.bond("v00", "v01") == "neutral", "friend needs both ways")
	w.agents.add_opinion("v01", "v00", 20.0, "PLACEHOLDER a", 0, 100)
	w.agents.add_opinion("v01", "v00", 6.0, "PLACEHOLDER b", 0, 100)
	check(w.reactions.bond("v00", "v01") == "friend" and w.reactions.bond("v01", "v00") == "friend", "friend at +25 both ways")
	for who in [["v00", "v01"], ["v01", "v00"]]:
		w.agents.add_opinion(who[0], who[1], 20.0, "PLACEHOLDER c", 0, 100)
		w.agents.add_opinion(who[0], who[1], 20.0, "PLACEHOLDER d", 0, 100)
	check(w.reactions.bond("v00", "v01") == "sworn", "sworn at +60")
	w.agents.add_opinion("v02", "v03", -20.0, "PLACEHOLDER a", 0, 100)
	w.agents.add_opinion("v02", "v03", -6.0, "PLACEHOLDER b", 0, 100)
	check(w.reactions.bond("v03", "v02") == "rival", "rival when either side is at -25")
	w.agents.add_opinion("v04", "v05", 12.0, "PLACEHOLDER a", 0, 100)
	w.agents.add_opinion("v05", "v04", 12.0, "PLACEHOLDER a", 0, 100)
	w.reactions.mark("v05", "v04", "lover")
	check(w.reactions.marked("v04", "v05") == "lover" and w.reactions.bond("v04", "v05") == "lover", "a marked pair: the game's own bond (lover)")
	w.reactions.mark("v04", "v05", "")
	check(w.reactions.bond("v04", "v05") == "neutral", "a mark can be cleared")
	check(w.reactions.bonded("v00", "sworn") == ["v01"], "who someone is sworn to")
	w.advance(100)
	check(w.reactions.bond("v00", "v01") == "neutral", "bonds fade with their reasons")


func _memories() -> void:
	var w := village()
	for i in 15:
		w.reactions.react("saved_by", "v00", "v%02d" % (i + 1))
	var m: Array = w.reactions.memories("v00")
	check(m.size() == 12 and m[-1] == "PLACEHOLDER PLACEHOLDER villager 15 saved me", "the last 12, naming the other one")
	w.reactions.react("saved_by", "v00", "v01", "PLACEHOLDER B")
	check(w.reactions.memories("v00")[-1] == "PLACEHOLDER PLACEHOLDER B saved me", "the game may give the name")


func _leave() -> void:
	var w := village()
	check(w.reactions.who_leaves().is_empty(), "nobody leaves when content")
	w.reactions.react("unpaid", "v00")
	w.reactions.react("lost", "v00")
	for who in [["v00", "v01"], ["v01", "v00"]]:
		w.agents.add_opinion(who[0], who[1], 20.0, "PLACEHOLDER a", 0, 1000)
		w.agents.add_opinion(who[0], who[1], 10.0, "PLACEHOLDER b", 0, 1000)
	w.reactions.add_mood("v01", -1.0, "PLACEHOLDER low", 1000)
	check(w.reactions.who_leaves().is_empty(), "unhappy, but not for long yet")
	w.advance(119)
	check(w.reactions.who_leaves().is_empty(), "not yet at 119 s")
	w.advance(1)
	var going := w.reactions.who_leaves()
	check(going.size() == 2 and going[0].id == "v00" and going[1].id == "v01" and going[1].why == "with", "after 120 s, and a low friend goes too")
	w.reactions.leave("v00")
	check(not w.s.agents.has("v00") and not w.s.agents.v01.opinions.has("v00"), "leave: gone, and out of the others' opinions")


func _lines() -> void:
	var lines := LifeLines.parse("# PLACEHOLDER\nchat | any | any | PLACEHOLDER a / PLACEHOLDER b\nchat | greed | rival | PLACEHOLDER c / PLACEHOLDER d\nteamup | any | friend | PLACEHOLDER e\nbad line\n")
	check(lines.size() == 3, "lines parsed from the game's text")
	var p := LifeLines.new(lines, 30.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	check(p.pick("chat", { "cls": "PLACEHOLDER", "trait": "greed", "feel": "rival" }, 0.0, rng) == ["PLACEHOLDER c", "PLACEHOLDER d"], "the best fit wins")
	check(p.pick("chat", { "trait": "greed", "feel": "rival" }, 1.0, rng) == ["PLACEHOLDER a", "PLACEHOLDER b"], "then the next best while it cools down")
	check(p.pick("chat", { "trait": "greed", "feel": "rival" }, 2.0, rng).is_empty(), "nothing when all are cooling")
	check(p.pick("teamup", { "feel": "rival" }, 0.0, rng).is_empty(), "no friend line for rivals")
	var q := LifeLines.new(lines, 30.0)
	q.from_dict(JSON.parse_string(JSON.stringify(p.to_dict())))
	check(q.pick("chat", { "feel": "rival" }, 10.0, rng).is_empty() and not q.pick("chat", { "feel": "rival" }, 31.0, rng).is_empty(), "cooldowns survive a save")
	var w := village()
	var ctx := w.reactions.talk_ctx("v00", "v01", { "cls": "PLACEHOLDER" })
	check(ctx["trait"] == w.reactions.main_trait("v00") and ctx.feel == "neutral" and ctx.cls == "PLACEHOLDER", "talk_ctx")


## A small game's own people script, rewritten on Lite, must still answer its checks (the guild idle game's _talk()).
func _small_game_port() -> void:
	var d := LifeWorld.load_json("res://tests/data/lite_village.json")
	d.agents = []
	var p := LifeWorld.lite(d)
	var same := { "greed": 0.9, "bravery": 0.5, "loyalty": 0.5, "honor": 0.5, "ambition": 0.1 }
	for id in ["a", "b"]:
		p.reactions.join(id, same, { "name": "PLACEHOLDER " + id })
		p.reactions.react("joined", id)
	check(p.reactions.mood("a") > 0.0, "port: joining cheers them up")
	check(p.reactions.react("won", "a") and p.reactions.mood_reasons("a").any(func(r): return r.why == "PLACEHOLDER won a job"), "port: mood has reasons")
	for e in ["saved_by", "won_with", "teamup", "chat"]:
		p.reactions.react(e, "a", "b", "B")
		p.reactions.react(e, "b", "a", "A")
	check(p.reactions.bond("a", "b") == "friend", "port: saves, wins, team-ups and talk make friends (%d)" % p.reactions.opinion("a", "b"))
	check(p.reactions.memories("a").any(func(m): return "B" in m), "port: a remembers who saved them")
	check(p.reactions.react("kill_taken", "a", "b"), "port: a greedy one minds a stolen kill")
	p.reactions.join("c", { "greed": 0.1, "bravery": 0.5, "loyalty": 0.5, "honor": 0.5, "ambition": 0.1 })
	check(not p.reactions.react("kill_taken", "c", "a"), "port: a modest one does not")
	var q := LifeWorld.lite(d)
	q.from_dict(JSON.parse_string(JSON.stringify(p.to_dict())))
	check(q.reactions.bond("a", "b") == "friend", "port: save and load keep bonds")
	p.advance_to(100000)
	check(p.reactions.bond("a", "b") == "neutral" and p.reactions.mood("a") == 0.0, "port: reasons fade")
	check(p.s.agents.a.state == "idle" and p.s.events.is_empty(), "port: nobody ages away or dies in a Lite world by default")


func _accessors() -> void:
	var w := _tribes(5)
	check(w.last_event_id() == 0 and w.events_since(0).is_empty(), "no events yet")
	w.factions.declare_war("f_0", "f_2")
	w.factions.make_peace("f_0", "f_2")
	var seen := w.last_event_id()
	check(w.events_since(0).map(func(e): return e.kind) == ["war", "peace"], "events since an id, oldest first")
	check(w.events_since(0, ["peace"]).size() == 1 and w.events_since(seen).is_empty(), "by kind; nothing after the newest")
	check(w.find_agents("lord").size() == 6 and w.find_agents("fighter", "f_1").size() == 1, "people by role and faction")
	w.agents.kill(w.find_agents("fighter", "f_1")[0].id, "PLACEHOLDER")
	check(w.find_agents("fighter", "f_1").is_empty() and w.find_agents("fighter", "f_1", true).size() == 1, "living only unless asked for all")
	w.set_pool("f_1", 33.0)
	check(w.pool("f_1") == 33.0, "set_pool")
	w.set_alive("f_1", false)
	check(not w.faction_alive("f_1"), "set_alive")
	var before := w.last_event_id()
	w.set_owner("p_1", "home")
	check(w.place_owner("p_1") == "home" and w.factions.owner_of("p_1") == "home" and w.last_event_id() == before, "set_owner, quietly")
	var n := w.next_count()
	check(w.next_count() == n + 1, "next_count")
	check(w.year_hours() == 120 * 24, "a year's hours from the calendar")


func _clock() -> void:
	var w := LifeWorld.lite({ "hour_seconds": 1.0 / 6.0, "days_per_year": 120 })
	var years := []
	w.reactions.new_year.connect(func(y): years.append(y))
	for i in 480 * 2:
		w.advance_seconds(1.0)
	check(w.hour == 2880 * 2 and years == [2], "480 s of play = one year of 120 days (%d hours)" % w.hour)
	w.advance(1)
	check(years == [2, 3], "a yearly hook at the start of each new year")
	var w2 := LifeWorld.lite({ "hour_seconds": 4.0 })
	for i in 10:
		w2.advance_seconds(1.0)
	check(w2.hour == 2 and absf(float(w2.s.lite_carry) - 0.5) < 0.0001, "parts of an hour are kept for later")
	var d := LifeWorld.load_json("res://tests/data/lite_village.json")
	d.hour_seconds = 0.5
	var w3 := LifeWorld.lite(d)
	w3.reactions.react("paid", "v00")
	check(int(w3.reactions.mood_reasons("v00")[0].until_h) == 600, "reasons in seconds follow the world's hour")
	w3.advance_to(10)
	w3.advance_to(5)
	check(w3.hour == 10, "advance_to never goes back")


func _busy(w: LifeWorld, steps: int) -> void:
	var ids: Array = w.s.agents.keys()
	ids.sort()
	var kinds := ["won", "lost", "paid", "won_with", "road_with", "saved_by", "kill_taken", "loot_envy", "teamup", "chat", "insult"]
	for i in steps:
		w.advance(1)
		var a: String = ids[w.rng.randi() % ids.size()]
		var b: String = ids[w.rng.randi() % ids.size()]
		if a != b:
			w.reactions.react(kinds[w.rng.randi() % kinds.size()], a, b)


func _saves() -> void:
	var w := village()
	_busy(w, 500)
	var text := JSON.stringify(w.to_dict())
	var w2 := village()
	w2.from_dict(JSON.parse_string(text))
	var same := true
	for a: String in w.s.agents:
		if absf(w.reactions.mood(a) - w2.reactions.mood(a)) > 0.0001:
			same = false
		for b: String in w.s.agents:
			if a != b and (absf(w.reactions.opinion(a, b) - w2.reactions.opinion(a, b)) > 0.0001 or w.reactions.bond(a, b) != w2.reactions.bond(a, b)):
				same = false
	check(same, "a JSON round trip keeps every mood, opinion and bond")
	_busy(w, 500)
	_busy(w2, 500)
	check(w.s.agents.keys().all(func(a): return absf(w.reactions.mood(a) - w2.reactions.mood(a)) < 0.01), "and goes on the same after a JSON load")
	check(text.length() < 60000, "a busy 30-person save is small (%d bytes of JSON)" % text.length())
	var w3 := village()
	_busy(w3, 300)
	var bytes := w3.to_bytes()
	var w4 := village()
	w4.from_bytes(bytes)
	_busy(w3, 700)
	_busy(w4, 700)
	check(w3.to_bytes() == w4.to_bytes(), "an exact save gives exactly the same future")
	var g := _tribes(12)
	g.advance(2880)
	var g2 := _tribes(12)
	g2.from_dict(JSON.parse_string(JSON.stringify(g.to_dict())))
	g2.advance(2880)
	check(g2.hour == 2880 * 2 and g2.s.events.size() > 0, "a Lite world with factions loads from JSON and runs on")


func _determinism() -> void:
	var a := village()
	var b := village()
	_busy(a, 1000)
	_busy(b, 1000)
	check(a.to_bytes() == b.to_bytes(), "the same seed gives the same world")
	var d := LifeWorld.load_json("res://tests/data/lite_village.json")
	d.seed = 12
	var c := LifeWorld.lite(d)
	_busy(c, 1000)
	check(c.to_bytes() != a.to_bytes(), "another seed, another world")
	var t1 := _tribes(12)
	var t2 := _tribes(12)
	t1.advance(2880 * 3)
	t2.advance(2880 * 3)
	check(t1.to_bytes() == t2.to_bytes(), "factions-lite is deterministic too")


## Factions with no map: groups at war and peace by their lords' ambition, champions who defect, a fate the game
## bends. n groups along an ordered list of places, a few named people each.
func _tribes(n: int, extra_people := 0) -> LifeWorld:
	var places := ["home"]
	var settlements := { "home": { "owner": "home", "guards": 5 } }
	var factions := { "home": { "kind": "player" } }
	var agents := []
	for i in n:
		var f := "f_%d" % i
		places.append("p_%d" % i)
		settlements["p_%d" % i] = { "owner": f, "guards": 10 }
		var rivals := []
		for j in [i - 2, i + 2, i - 1 if i % 2 == 1 else -1]:
			if j >= 0 and j < n:
				rivals.append("f_%d" % j)
		factions[f] = { "kind": "kingdom", "pool": 20 + i * 3, "might": 1.0 + 0.1 * i, "aggression": 0.0, "recruit_per_town": 0.0,
			"rivals": rivals, "lord": "lord_%d" % i, "seat": "p_%d" % i }
		agents.append({ "id": "lord_%d" % i, "name": "PLACEHOLDER lord", "role": "lord", "faction": f, "home": "p_%d" % i, "born": -(25 + i % 20) })
		agents.append({ "id": "fighter_%d" % i, "name": "PLACEHOLDER fighter", "role": "fighter", "faction": f, "home": "p_%d" % i, "born": -20, "fame": 5.0 })
	places.append("edge")
	settlements["edge"] = { "owner": "far", "guards": 50 }
	factions["far"] = { "kind": "kingdom", "pool": 100, "might": 1.3, "aggression": 0.0, "recruit_per_town": 0.0, "lord": "far_lord", "seat": "edge" }
	agents.append({ "id": "far_lord", "name": "PLACEHOLDER", "role": "lord", "faction": "far", "home": "edge", "born": -40 })
	for i in extra_people:
		var f := "f_%d" % (i % n)
		agents.append({ "id": "x_%d" % i, "name": "PLACEHOLDER", "role": "folk", "faction": f, "home": "p_%d" % (i % n), "born": -(i % 40) })
	return LifeWorld.lite({ "seed": 5, "days_per_year": 120, "hour_seconds": 1.0 / 6.0, "places": places,
		"settlements": settlements, "factions": factions, "agents": agents,
		"names": { "surnames": [""], "male": ["PLACEHOLDER"], "female": ["PLACEHOLDER"] },
		"lifespan": { "old_age": 50, "death_per_year_after": 0.05 },
		"diplomacy": { "peace_after_days": 30, "peace_chance": 0.05, "war_chance": 0.02 },
		"ambition": { "wake_days": 20, "min_fame": 0.0, "content": { "loyalty": 1.0, "opinion": 0.5, "post": 0.0, "losing": 0.3, "outshine": 0.3 },
			"mobility": { "start": 0.5 }, "defect": { "below": 0.45, "chance": 0.5, "retinue_per_fame": 0.01, "retinue_max": 0.2, "follow_margin": 10.0 },
			"seek": { "fame": 1000000.0, "reach": 0.0 } },
		"fate": { "tiers": { "rare": 0.5 }, "check_every": 7, "slip": 0.1, "recover": 0.02, "threshold": 0.5,
			"events": [{ "id": "march", "tier": "rare", "day": 360, "place": "edge", "text": "PLACEHOLDER", "rests_on": [{ "lord": ["far", "far_lord"] }] }] } })


func _factions_lite() -> void:
	var w := _tribes(12)
	w.advance(2880 * 5)
	var kinds := {}
	for e: Dictionary in w.events_since(0):
		kinds[e.kind] = true
	check(kinds.has("war") and kinds.has("peace"), "factions-lite: wars and peace with no map (%s)" % str(kinds.keys()))
	check(w.s.groups.is_empty(), "factions-lite: nobody marches")
	check(kinds.has("fate") or kinds.has("fate_turned"), "factions-lite: the fate came on its day")
	var v := _tribes(12)
	v.advance(24 * 350)
	v.fate.push("march", -3.0, "home", "PLACEHOLDER")
	v.advance(2880 * 4)
	check(v.events_since(0, ["fate_turned"]).size() == 1, "factions-lite: the game bends the fate with push")
	var amb := _tribes(12)
	for i in 12:
		amb.agents.add_opinion("fighter_%d" % i, "lord_%d" % i, -60.0, "PLACEHOLDER insult", 0, 2880 * 5)
	amb.advance(2880 * 3)
	check(amb.events_since(0, ["defects", "leaves_service"]).size() > 0, "factions-lite: unhappy fighters defect or leave service")


func _no_game_words() -> void:
	var words := ["guild", "hero", "goth", "tribe", "legate", "champion", "village", "squad", "quest", "loot", "wage"]
	for f in ["life_reactions.gd", "life_lines.gd"]:
		var text := FileAccess.get_file_as_string("res://addons/auto_life_world/" + f).to_lower()
		for word in words:
			check(not word in text, "no game word '%s' in %s" % [word, f])


func _speed() -> void:
	# 12 people, 1-second steps, 30 minutes of play, an event or two every second.
	var d := LifeWorld.load_json("res://tests/data/lite_village.json")
	d.agents = d.agents.slice(0, 12)
	var w := LifeWorld.lite(d)
	var t := Time.get_ticks_usec()
	for i in 1800:
		w.advance_seconds(1.0)
		var a: String = "v%02d" % (i % 12)
		var b: String = "v%02d" % ((i * 7 + 3) % 12)
		w.reactions.react("won", a)
		if a != b:
			w.reactions.react("chat" if i % 2 == 0 else "teamup", a, b)
			w.reactions.bond(a, b)
		w.reactions.who_leaves()
	var ms := (Time.get_ticks_usec() - t) / 1000.0
	print("speed: 12 people, 1800 one-second steps with reactions: %.1f ms" % ms)
	check(ms < 2000.0, "30 minutes of play for 12 people is cheap (%.1f ms)" % ms)
	# Catching up 30 minutes away at once.
	t = Time.get_ticks_usec()
	w.advance_seconds(1800.0)
	print("speed: catching up 1800 s at once: %.1f ms" % ((Time.get_ticks_usec() - t) / 1000.0))
	# A small strategy game's year: 13 factions and about 300 people, run hour by hour.
	var g := _tribes(12, 270)
	t = Time.get_ticks_usec()
	for i in 2880:
		g.advance(1)
	ms = (Time.get_ticks_usec() - t) / 1000.0
	print("speed: %d people, 13 factions, one year (2880 hours) hour by hour: %.1f ms" % [g.s.agents.size(), ms])
	check(ms < 3000.0, "a year for a few hundred people is cheap (%.1f ms)" % ms)
	t = Time.get_ticks_usec()
	g.advance(2880 * 3)
	print("speed: 3 more years at once: %.1f ms; save %d bytes (JSON)" % [(Time.get_ticks_usec() - t) / 1000.0, JSON.stringify(g.to_dict()).length()])
