extends SceneTree
## Does the world keep itself alive? Runs a world for N days on several seeds, prints a line a month and checks for
## collapse at the end (research 2026-12-04: test long runs on many seeds against fixed limits).
##   bash test_local.sh tests/run_health.gd days=1095 seeds=666,1,2 world=japan dm=yes
## detail=7: distance detail on (docs/22), far regions every 7 days, one watcher at the first market (near_days 1).
## world: japan (the shared Games/Japan world, copied in by test_local.sh), a folder in worlds/ (continent), or a file in data/.
## Fails (exit 1) when, on any seed:
##   - one faction holds more than 70% of the towns
##   - a kingdom that started with 3 or more towns is gone before day 180 (one-town clans may go over)
##   - the population ends under half or over double what it started with
##   - any class of people dies out
##   - a staple price ends over 5x normal (the economy ran away)
##   - a 90-day stretch has no events at all, or a month has more than 1500 (spam)
##   - a day takes over 1.5 s on average (too slow for a server)

var failed := 0
var detail := 0


func _init() -> void:
	var days := 1095
	var seeds := [666]
	var world_name := "japan"
	var use_dm := true
	for arg: String in OS.get_cmdline_user_args():
		var kv := arg.split("=")
		match kv[0]:
			"days": days = int(kv[1])
			"seeds": seeds = Array(kv[1].split(",")).map(func(x): return int(x))
			"world": world_name = kv[1]
			"dm": use_dm = kv[1] != "no"
			"detail": detail = int(kv[1])
	for sd: int in seeds:
		_run(world_name, use_dm, sd, days)
	print("\nHEALTH: %s" % ("all seeds healthy" if failed == 0 else "%d problems" % failed))
	quit(1 if failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	print(("  PASS  " if ok else "  FAIL  ") + what)
	if not ok:
		failed += 1


func _run(world_name: String, use_dm: bool, sd: int, days: int) -> void:
	var data := {}
	if world_name == "japan":
		data = LifeWorld.load_world_dir("res://japan_alife", use_dm)
	elif DirAccess.dir_exists_absolute("res://worlds/" + world_name):
		data = LifeWorld.load_world_dir("res://worlds/" + world_name)   # e.g. continent (tools/make_continent.py)
	else:
		data = LifeWorld.load_json("res://data/%s.json" % world_name)
	data.seed = sd
	if detail > 0:
		data.detail = { "far_every": detail, "near_days": 1.0 }
	var w := LifeWorld.new(data)
	if detail > 0:
		w.watch("health", w.s.markets.keys()[0], 0.5)
	var staple: String = data.get("people", {}).get("staple", "")
	var start_pop := _pop(w)
	var started_with := {}
	for p: String in w.s.settlements:
		started_with[w.s.settlements[p].owner] = int(started_with.get(w.s.settlements[p].owner, 0)) + 1
	print("\n=== %s, seed %d, %d days ===" % [world_name, sd, days])
	print("date        top faction (share)        kingdoms  people     named  items  laws  crime  unrest  events")
	var totals := {}
	w.event_added.connect(func(e: Dictionary) -> void: totals[e.kind] = int(totals.get(e.kind, 0)) + 1)
	var t0 := Time.get_ticks_msec()
	var month_events := 0
	var last: int = int(w.s.next_event)
	var quiet := 0
	var worst_month := 0
	var gone_early := []
	for d in days:
		w.advance_days(1)
		if d < 180:
			for f: String in started_with:
				if f != "" and int(started_with[f]) >= 3 and w.factions.kind(f) == "kingdom" and w.factions.settlements_of(f).is_empty() and not gone_early.has(f):
					gone_early.append(f)
		if (d + 1) % 30 == 0:
			month_events = int(w.s.next_event) - int(last)
			last = int(w.s.next_event)
			worst_month = maxi(worst_month, month_events)
			quiet = quiet + 30 if month_events == 0 else 0
			print(_line(w, month_events))
			if quiet >= 90:
				_check(false, "events stopped for 90 days at %s" % w.date_string())
	var ms := Time.get_ticks_msec() - t0
	var share := _top(w)
	_check(float(share[1]) <= 0.7, "no faction holds over 70%% of towns (%s %.0f%%)" % [share[0], 100.0 * float(share[1])])
	_check(gone_early.is_empty(), "no kingdom with 3+ towns is wiped out in the first 180 days (%s)" % [gone_early])
	if start_pop > 0.0:
		var ratio := _pop(w) / start_pop
		_check(ratio > 0.5 and ratio < 2.0, "population stays between half and double (%.2fx)" % ratio)
		for c: String in data.get("people", {}).get("classes", {}):
			_check(w.people.class_total(c) > 1.0, "the %s class still exists (%d)" % [c, int(w.people.class_total(c))])
	if staple != "":
		var worst := 0.0
		for p: String in w.s.markets:
			if w.s.markets[p].price.has(staple):
				worst = maxf(worst, w.economy.price(p, staple) / w.economy.base_price(staple))
		_check(worst < 5.0, "the staple stays under 5x its normal price (worst %.1fx)" % worst)
		var ratios := []
		for p: String in w.s.markets:
			if w.s.markets[p].price.has(staple):
				ratios.append(w.economy.price(p, staple) / w.economy.base_price(staple))
		ratios.sort()
		print("  info  staple: median %.2fx, %d of %d markets over 3x" % [ratios[ratios.size() / 2], ratios.filter(func(r): return r > 3.0).size(), ratios.size()])
	_check(worst_month <= 1500, "no month floods the news (worst %d events)" % worst_month)
	_check(float(ms) / days < 1500.0, "speed: %.0f ms per game day (%d s for the run)" % [float(ms) / days, ms / 1000])
	_summary(w)
	var keys := totals.keys()
	keys.sort_custom(func(x, y): return int(totals[x]) > int(totals[y]))
	print("  all events in the run: ", ", ".join(PackedStringArray(keys.map(func(k): return "%s %d" % [k, int(totals[k])]))))


func _pop(w: LifeWorld) -> float:
	var sum := 0.0
	for p: String in w.s.people:
		sum += w.people.total(p)
	return sum


func _top(w: LifeWorld) -> Array:
	var held := {}
	for p: String in w.s.settlements:
		held[w.s.settlements[p].owner] = int(held.get(w.s.settlements[p].owner, 0)) + 1
	var best := ""
	for f: String in held:
		if best == "" or int(held[f]) > int(held[best]):
			best = f
	return [best, float(held.get(best, 0)) / maxf(1.0, w.s.settlements.size())]


func _line(w: LifeWorld, events: int) -> String:
	var top := _top(w)
	var kingdoms := 0
	for f: String in w.s.factions:
		if w.factions.kind(f) == "kingdom" and not w.factions.settlements_of(f).is_empty():
			kingdoms += 1
	var named: int = w.s.agents.values().filter(func(a): return a.state != "dead").size()
	var laws := 0
	for f: String in w.s.laws:
		laws += w.s.laws[f].size()
	var crime := 0.0
	var unrest := 0.0
	for p: String in w.s.settlements:
		crime += w.people.crime(p)
		unrest += float(w.s.settlements[p].unrest)
	var n := maxf(1.0, w.s.settlements.size())
	return "%s  %-20s %3.0f%%  %8d  %9d  %5d  %5d  %4d  %5.2f  %6.2f  %6d" % [w.date_string(), top[0], 100.0 * float(top[1]), kingdoms,
		int(_pop(w)), named, w.s.items.size(), laws, crime / n, unrest / n, events]


func _summary(w: LifeWorld) -> void:
	var classes := []
	for c: String in w.data.get("people", {}).get("classes", {}):
		classes.append("%s %d" % [c, int(w.people.class_total(c))])
	print("  people: ", ", ".join(PackedStringArray(classes)))
	var laws := []
	for f: String in w.s.laws:
		if not w.s.laws[f].is_empty():
			laws.append("%s %s" % [f, w.s.laws[f]])
	print("  laws: ", "; ".join(PackedStringArray(laws)))
	var houses := {}
	for a: Dictionary in w.s.agents.values():
		if a.has("house") and a.state != "dead":
			houses[a.house] = int(houses.get(a.house, 0)) + 1
	var big := houses.keys().filter(func(h): return int(houses[h]) >= 3)
	if w.s.has("mobility"):
		print("  mobility (how open the ladder is): %.2f" % float(w.s.mobility))
	for f: Dictionary in w.fate.fates():
		print("  fate %s (%s, %s): %s, hold %.2f" % [f.id, f.tier, f.date, f.state, float(f.hold)])
	for e: Dictionary in w.s.events:
		if e.kind in ["defects", "founds", "usurps", "adopted", "leaves_service", "fate", "fate_turned", "omen", "rising_unites", "host_marches", "rising_broken", "town_ruined"] or (e.kind == "town_taken" and e.get("how", "") in ["betrayal", "rising"]):
			print("  %s  %s" % [e.date, e.text])
	for x: Dictionary in w.stories.top(8):
		print("  story %-15s %6.1f  %s" % [x.kind, float(x.score), x.name])
	var hero: Dictionary = w.history.legends(1)[0] if not w.history.legends(1).is_empty() else {}
	if not hero.is_empty():
		var far := 0
		for p: String in w.s.settlements:
			if w.renown.renown_at(hero.id, p) >= float(hero.fame) * 0.5:
				far += 1
		print("  most renowned: %s (%.0f), known well in %d of %d towns" % [hero.get("name", hero.id), float(hero.fame), far, w.s.settlements.size()])
	print("  named people alive: %d, houses with 3+ living members: %d" % [w.s.agents.values().filter(func(a): return a.state != "dead").size(), big.size()])
	for it: Dictionary in w.s.items.values().slice(0, 3):
		print("  item %s: %s" % [it.name, " / ".join(PackedStringArray(it.history))])
