extends SceneTree
## Many runs of a world, each saved as data to compare (owner, 2026-12-08: "run like 10 simulations and hold the data").
##   bash test_local.sh tests/batch.gd world=continent seeds=1,2,3 days=1095 players=100 out=/abs/folder
## For each seed: the world with that seed, plus that many simulated players (tests/sim_players.gd), run for "days".
## Writes <out>/run_<seed>.json: a monthly series (towns per side, people, prices, monsters, wars, players), totals of
## every event kind and happening, feelings between nations, the best stories, epithets, what became of each player,
## and the major chronicle. tools/run_batch.sh runs seeds in parallel; tools/batch_report.py makes the graphs page.


func _init() -> void:
	var world_name := "continent"
	var seeds := [1]
	var days := 1095
	var players := 100
	var out := "user://runs"
	for arg: String in OS.get_cmdline_user_args():
		var kv := arg.split("=")
		match kv[0]:
			"world": world_name = kv[1]
			"seeds": seeds = Array(kv[1].split(",")).map(func(x): return int(x))
			"days": days = int(kv[1])
			"players": players = int(kv[1])
			"out": out = kv[1]
	DirAccess.make_dir_recursive_absolute(out)
	for sd: int in seeds:
		_run(world_name, sd, days, players, out)
	quit()


func _load(world_name: String) -> Dictionary:
	if world_name == "japan":
		return LifeWorld.load_world_dir("res://japan_alife", true)
	if DirAccess.dir_exists_absolute("res://worlds/" + world_name):
		return LifeWorld.load_world_dir("res://worlds/" + world_name)
	return LifeWorld.load_json("res://data/%s.json" % world_name)


func _run(world_name: String, sd: int, days: int, players: int, out: String) -> void:
	var t0 := Time.get_ticks_msec()
	var data := _load(world_name)
	data.seed = sd
	var w := LifeWorld.new(data)
	var sim := SimPlayers.new(w, players)
	var totals := {}
	var what := {}
	var weather := {}
	w.event_added.connect(func(e: Dictionary) -> void:
		totals[e.kind] = int(totals.get(e.kind, 0)) + 1
		if e.kind == "happening":
			what[e.what] = int(what.get(e.what, 0)) + 1
		if e.kind == "weather":
			weather[e.weather] = int(weather.get(e.weather, 0)) + 1)
	var series := []
	var staple: String = data.get("people", {}).get("staple", "")
	for d in days:
		w.advance_days(1)
		sim.day()
		if d % 30 == 0 or d == days - 1:
			series.append(_sample(w, sim, staple))
	var res := {
		"seed": sd, "world": world_name, "days": days, "players": players, "start": data.calendar.start, "end": w.date_string(),
		"seconds": (Time.get_ticks_msec() - t0) / 1000.0, "feelings": w.s.get("feelings", {}), "series": series, "events": totals, "happenings": what,
		"stories": w.stories.top(15).map(func(x): return { "kind": x.kind, "name": x.name, "score": x.score, "player": w.agents.agent(x.agent).get("sim_player", false) }),
		"epithets": _epithets(w), "players_end": sim.summary(), "risings": w.s.get("risings", {}),
		"towns_end": _towns(w), "carriers": _carriers(w), "folklore": _folklore(w), "weather": weather, "chronicle": Array(w.history.chronicle_lines()).slice(0, 400),
	}
	var f := FileAccess.open(out.path_join("run_%d.json" % sd), FileAccess.WRITE)
	f.store_string(JSON.stringify(res, " "))
	f.close()
	print("run %d: %s to %s in %.0f s" % [sd, data.calendar.start, w.date_string(), res.seconds])


func _towns(w: LifeWorld) -> Dictionary:
	var held := {}
	for p: String in w.s.settlements:
		var o: String = w.s.settlements[p].owner
		held[o] = int(held.get(o, 0)) + 1
	return held


func _sample(w: LifeWorld, sim: SimPlayers, staple: String) -> Dictionary:
	var pop := 0.0
	for p: String in w.s.get("people", {}):
		for c: String in w.s.people[p].pop:
			pop += float(w.s.people[p].pop[c])
	var price := 0.0
	var n := 0
	var unrest := 0.0
	for p: String in w.s.settlements:
		unrest += float(w.s.settlements[p].unrest)
		if staple != "" and w.economy.has_market(p):
			price += w.economy.price(p, staple) / w.economy.base_price(staple)
			n += 1
	var monsters := {}
	for l: String in w.s.lairs:
		var f: String = w.s.lairs[l].faction
		monsters[f] = int(monsters.get(f, 0)) + 1
	var fame := []
	var alive := 0
	for id: String in sim.ids:
		if w.agents.alive(id):
			alive += 1
			fame.append(float(w.agents.agent(id).fame))
	fame.sort()
	var named := 0
	for a: Dictionary in w.s.agents.values():
		if a.state != "dead" and a.state != "faded":
			named += 1
	# Word of mouth (LifeGossip): rumours a town holds, and how far the last month's great events have got.
	var talk := 0
	var reach := 0.0
	var greats := 0
	if w.gossip.on():
		for p: String in w.s.settlements:
			talk += w.s.gossip.get(p, {}).size()
		for e: Dictionary in w.s.events:
			if e.get("major", false) and w.day() - int(e.day) <= 30 and str(e.get("place", "")) != "":
				greats += 1
				var knew := 0
				for p: String in w.s.settlements:
					if w.gossip.knows(p, e.id):
						knew += 1
				reach += float(knew) / maxf(1, w.s.settlements.size())
	return { "talk": snappedf(float(talk) / maxf(1, w.s.settlements.size()), 0.1), "reach": snappedf(reach / maxf(1, greats), 0.001),
		"date": w.date_string(), "day": w.day(), "towns": _towns(w), "pop": int(pop), "staple_price": snappedf(price / maxf(1, n), 0.01),
		"unrest": snappedf(unrest / maxf(1, w.s.settlements.size()), 0.001), "lairs": monsters, "wars": w.s.wars.size(), "named": named,
		"ruined": w.s.settlements.keys().filter(func(p): return w.factions.is_ruined(p)).size(),
		"players_alive": alive, "players_fame_top": fame[-1] if not fame.is_empty() else 0.0,
		"players_fame_median": fame[fame.size() / 2] if not fame.is_empty() else 0.0, "mobility": snappedf(float(w.s.get("mobility", 0.0)), 0.01) }


## How the news held at the end got where it is: the last carrier of every rumour, by kind.
func _carriers(w: LifeWorld) -> Dictionary:
	var out := {}
	for p: String in w.s.get("gossip", {}):
		for r: Dictionary in w.s.gossip[p].values():
			var k: String = r.chain[-1].kind
			out[k] = int(out.get(k, 0)) + 1
	return out


## Word of mouth, step 2, at the end: the songs made (and how long after the event), and how much of the talk is
## told wrong (the name lost, the place moved, grown or shrunk by more than 20%).
func _folklore(w: LifeWorld) -> Dictionary:
	var tales: Dictionary = w.s.get("tales", {})
	var after := []
	var by_kind := {}
	var places := 0
	for tl: Dictionary in tales.values():
		after.append(int(tl.after_days))
		by_kind[tl.kind] = int(by_kind.get(tl.kind, 0)) + 1
		places += int(tl.places)
	after.sort()
	var n := 0
	var lost := 0
	var moved := 0
	var grown := 0
	for p: String in w.s.get("gossip", {}):
		for r: Dictionary in w.s.gossip[p].values():
			if p == r.place:
				continue   # only what reached other places
			n += 1
			var true_who := str(r.get("agent", "")) if str(r.get("agent", "")) != "" else str(r.get("by", ""))
			if true_who != "" and str(r.get("who", "")) == "":
				lost += 1
			if str(r.get("at", r.place)) != str(r.place):
				moved += 1
			if absf(float(r.get("scale", 1.0)) - 1.0) > 0.2:
				grown += 1
	# Lore tiers: the highest tier each event reached anywhere; and how far heroes' deeds went.
	var best_tier := {}
	var deed_towns := {}
	for p: String in w.s.get("gossip", {}):
		for r: Dictionary in w.s.gossip[p].values():
			var k := str(r.id)
			best_tier[k] = maxi(int(best_tier.get(k, 0)), int(r.get("tier", 0)))
			if r.kind in ["feat", "epithet"]:
				deed_towns[k] = int(deed_towns.get(k, 0)) + 1
	var tiers := [0, 0, 0, 0]
	for k: String in best_tier:
		tiers[clampi(int(best_tier[k]), 0, 3)] += 1
	var reach := 0.0
	for k: String in deed_towns:
		reach += float(deed_towns[k]) / maxf(1.0, w.s.settlements.size())
	var heroes: Array = w.s.agents.values().filter(func(a): return a.state != "dead" and float(a.fame) > 0.0)
	heroes.sort_custom(func(a, b): return float(a.fame) > float(b.fame))
	var regions := 0.0
	for a: Dictionary in heroes.slice(0, 10):
		regions += a.get("known", {}).values().filter(func(v): return float(v) >= 0.3).size() + 1   # +1: home region
	return { "tales": tales.size(), "tale_places": places, "by_kind": by_kind, "tiers": tiers,
		"deed_reach": snappedf(reach / maxf(1, deed_towns.size()), 0.001), "deeds_known": deed_towns.size(),
		"top10_regions": snappedf(regions / maxf(1, mini(10, heroes.size())), 0.1),
		"false_claims_made": int(w.s.get("false_claims_made", 0)), "impostors_unfound": w.s.get("false_claims", []).size(),
		"people_with_unclaimed": w.s.agents.values().filter(func(a): return not a.get("unclaimed", {}).is_empty()).size(),
		"after_days_median": after[after.size() / 2] if not after.is_empty() else -1,
		"after_days_min": after[0] if not after.is_empty() else -1, "after_days_max": after[-1] if not after.is_empty() else -1,
		"told_elsewhere": n, "name_lost": lost, "place_moved": moved, "grown_20": grown }


func _epithets(w: LifeWorld) -> Array:
	var out := []
	for a: Dictionary in w.s.agents.values():
		for e: Dictionary in a.get("epithets", []):
			out.append({ "name": a.get("name", a.id), "epithet": e.text, "date": e.date, "player": a.get("sim_player", false), "alive": a.state != "dead" })
	return out
