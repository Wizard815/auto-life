class_name LifeRisings
extends LifeModule
## Risings: a monster people wakes all over the land, grows angry as its bands are killed, and then unites under a
## warlord into a host that marches on the towns (owner, 2026-12-07: "trolls start coming out of caves all over and
## start uniting after the first few die").
##
## How it goes, for each rising:
##   1. Waking: from its start day, bands wake in empty wild places (caves, fells, old forts) and become lairs. They
##      eat, raid and are hunted like any lair. Each band that dies (a lair cleared, raiders killed) adds FURY, and
##      fury wakes more bands, faster.
##   2. Uniting: at enough fury, the biggest lair becomes the RALLY. A WARLORD (a named agent) rises there, and every
##      other lair sends a share of its members to it.
##   3. Hosts: every few weeks the rally sends out a HOST. It marches on the nearest town, sacks it if it wins
##      (the town is ruined), and goes on to the next one, up to "rampage" towns, before it goes home.
##   4. Breaking: when the host carrying the warlord is beaten, the warlord dies and the rising breaks apart (its
##      lairs carry on alone), with less fury. With enough fury it can unite again under a new warlord. When the
##      rally lair is destroyed, the warlord moves to the next biggest lair.
##
## Data "risings": [{ id, faction, start ("y-m-d") or start_day, from_kinds: ["wild", "fort"] or from_places: [...],
##   biomes: [the biomes they wake in], regions: [the regions they wake in] (both optional),
##   wake_chance (per day), wake_boost (x per fury), band: [min, max], max_lairs, fury_per_death, unite_at,
##   gather_share, rally_days, host_every, host_share, rampage, rampage_reach (days to the next town), foes (monster factions it feuds with: a host may go for their lairs), foe_chance, foe_reach, fury_cap (most fury that
##   speeds waking), fury_cool (share lost a day), wake_cooldown (days none wake after a band dies), max_per_year, warlord: { power, role }, text: { wake, unite, host,
##   broken } }]   Events: rising_wakes, rising_unites, host_marches, town_sacked (as town_ruined), rising_broken.

signal rising_changed(id: String, what: String)


func _defs() -> Array:
	return data.get("risings", [])


func setup() -> void:
	s.risings = {}
	for r: Dictionary in _defs():
		s.risings[r.id] = { "fury": 0.0, "deaths": 0, "woken": 0, "united": false, "rally": "", "warlord": "", "next_host": -1,
			"hosts": 0, "sacked": 0, "times_united": 0 }


func _def(id: String) -> Dictionary:
	for r: Dictionary in _defs():
		if r.id == id:
			return r
	return {}


func _of_faction(f: String) -> Dictionary:
	for r: Dictionary in _defs():
		if r.faction == f:
			return r
	return {}


func state(id: String) -> Dictionary:
	return s.get("risings", {}).get(id, {})


func _started(r: Dictionary) -> bool:
	if r.has("start_day"):
		return w.day() >= int(r.start_day)
	return str(r.get("start", "")) <= w.date_string()


func lairs_of(f: String) -> Array:
	return s.lairs.keys().filter(func(p): return s.lairs[p].faction == f)


func daily() -> void:
	if _defs().is_empty():
		return
	if not s.has("risings"):
		setup()
	for r: Dictionary in _defs():
		if _started(r):
			_day(r, s.risings[r.id])


func _day(r: Dictionary, st: Dictionary) -> void:
	var f: String = r.faction
	var mine := lairs_of(f)
	# 1. Waking: more bands, faster, the angrier they are, up to a point (fury_cap); none for a while after a band
	# dies (wake_cooldown: the rest lie low), and at most max_per_year a year. Fury cools slowly when nothing happens.
	st.fury = float(st.fury) * (1.0 - float(r.get("fury_cool", 0.0)))
	var boost := minf(float(st.fury), float(r.get("fury_cap", 6.0))) * float(r.get("wake_boost", 0.3))
	var chance := float(r.get("wake_chance", 0.05)) * (1.0 + boost)
	var year := int(w.history.year())
	if int(st.get("year", -1)) != year:
		st.year = year
		st.woken_year = 0
	var room := int(st.woken_year) < int(r.get("max_per_year", 999999)) and w.day() >= int(st.get("quiet_until", -1))
	if room and mine.size() < int(r.get("max_lairs", 12)) and w.rng.randf() < chance:
		var place := _waking_place(r)
		if place != "":
			var band: Array = r.get("band", [20, 40])
			w.factions.make_lair(place, f, float(w.rng.randi_range(int(band[0]), int(band[1]))), false)
			st.woken = int(st.woken) + 1
			st.woken_year = int(st.get("woken_year", 0)) + 1
			w.event("rising_wakes", place, r.get("text", {}).get("wake", "%s wake at %s") % [f, place], { "faction": f, "rising": r.id })
			mine.append(place)
	# 2. Uniting.
	if not st.united and float(st.fury) >= float(r.get("unite_at", 4)) and mine.size() >= 2:
		_unite(r, st, mine)
	if not st.united:
		return
	if st.rally == "" or not s.lairs.has(st.rally) or s.lairs[st.rally].faction != f:
		_move_rally(r, st)
		if not st.united:
			return
	# 3. Hosts: the others keep feeding the rally, and the rally marches.
	if w.day() >= int(st.next_host):
		for p: String in mine:
			if p != st.rally:
				var l: Dictionary = s.lairs[p]
				var n := float(l.members) * float(r.get("gather_share", 0.5))
				if n >= 3.0 and not w.factions.send(f, "warband", p, st.rally, n, "settle").is_empty():
					l.members = float(l.members) - n
		_host(r, st)
		st.next_host = w.day() + int(r.get("host_every", 30))


func _waking_place(r: Dictionary) -> String:
	var kinds: Array = r.get("from_kinds", ["wild"])
	var pool: Array = r.get("from_places", [])
	if pool.is_empty():
		pool = w.map.places.keys().filter(func(p): return kinds.has(w.map.places[p].get("kind", "")))
	# Only the biomes or regions this people live in (data "biomes", "regions"; e.g. a region's own folklore creatures).
	var bio: Array = r.get("biomes", [])
	var regs: Array = r.get("regions", [])
	if not bio.is_empty():
		pool = pool.filter(func(p): return bio.has(w.map.biome_of(p)))
	if not regs.is_empty():
		pool = pool.filter(func(p): return regs.has(w.map.region_of(p)))
	pool = pool.filter(func(p): return not s.lairs.has(p) and not s.settlements.has(p))
	if pool.is_empty():
		return ""
	return pool[w.rng.randi() % pool.size()]


func _unite(r: Dictionary, st: Dictionary, mine: Array) -> void:
	var rally: String = mine[0]
	for p: String in mine:
		if float(s.lairs[p].members) > float(s.lairs[rally].members):
			rally = p
	st.united = true
	st.rally = rally
	st.times_united = int(st.times_united) + 1
	st.next_host = w.day() + int(r.get("rally_days", 20))
	var wd: Dictionary = r.get("warlord", {})
	var nm := w.new_name("male", { "faction": r.faction, "role": "warlord", "place": rally })
	var id := "%s_warlord_%d" % [r.id, w.new_id()]
	var a := w.agents.add_agent({ "id": id, "name": nm if nm != "" else "PLACEHOLDER warlord of %s" % r.faction, "role": wd.get("role", "warlord"),
		"faction": r.faction, "home": rally, "power": float(wd.get("power", 40.0)) })
	a.fame = float(wd.get("fame", 20.0))
	st.warlord = id
	for p: String in mine:
		if p != rally:
			var l: Dictionary = s.lairs[p]
			var n := float(l.members) * float(r.get("gather_share", 0.5))
			if n >= 3.0 and not w.factions.send(r.faction, "warband", p, rally, n, "settle").is_empty():
				l.members = float(l.members) - n
	w.event("rising_unites", rally, r.get("text", {}).get("unite", "the %s unite under %s at %s") % [r.faction, a.name, rally],
		{ "faction": r.faction, "rising": r.id, "agent": id, "major": true })
	rising_changed.emit(r.id, "united")


func _move_rally(r: Dictionary, st: Dictionary) -> void:
	var mine := lairs_of(r.faction)
	if mine.is_empty() or not w.agents.alive(st.warlord):
		_break(r, st, "")
		return
	var best: String = mine[0]
	for p: String in mine:
		if float(s.lairs[p].members) > float(s.lairs[best].members):
			best = p
	st.rally = best
	w.agents.agent(st.warlord).at = best


func _host(r: Dictionary, st: Dictionary) -> void:
	var l: Dictionary = s.lairs[st.rally]
	var strength := float(l.members) * float(r.get("host_share", 0.7))
	if strength < 10.0:
		return
	# A blood feud with another monster people ("foes"): sometimes the host goes for their lairs instead of a town.
	var foe := _foe_lair(r, st.rally)
	if foe != "" and w.rng.randf() < float(r.get("foe_chance", 0.4)):
		var gf := w.factions.send(r.faction, "host", st.rally, foe, strength * w.factions.gear_bonus(l), "clear",
			{ "members": strength, "warlord": st.warlord, "rising": r.id })
		if not gf.is_empty():
			l.members = float(l.members) - strength
			st.hosts = int(st.hosts) + 1
			w.event("host_marches", st.rally, r.get("text", {}).get("feud", "a host of %d %s marches on the %s at %s") % [int(strength), r.faction,
				s.lairs[foe].faction, foe], { "faction": r.faction, "rising": r.id, "target": foe, "foe": s.lairs[foe].faction, "major": true })
			return
	var target := _next_town(st.rally, [])
	if target == "":
		return
	var fd := w.factions.fdata(r.faction)
	var g := w.factions.send(r.faction, "host", st.rally, target, strength * w.factions.gear_bonus(l), "raid",
		{ "members": strength, "wants": fd.get("needs", {}).keys(), "carry": strength * float(fd.get("carry", 1.0)), "sacks": true,
		  "rampage": int(r.get("rampage", 3)), "visited": [target], "warlord": st.warlord, "rising": r.id })
	if g.is_empty():
		return
	l.members = float(l.members) - strength
	l.out = float(l.out) + strength
	st.hosts = int(st.hosts) + 1
	var a := w.agents.agent(st.warlord)
	if not a.is_empty():
		a.state = "away"
	w.event("host_marches", st.rally, r.get("text", {}).get("host", "a host of %d %s marches on %s") % [int(strength), r.faction, target],
		{ "faction": r.faction, "rising": r.id, "target": target, "major": true })


## The nearest lair of one of the rising's foes, within reach (or "").
func _foe_lair(r: Dictionary, from: String) -> String:
	var foes: Array = r.get("foes", [])
	if foes.is_empty():
		return ""
	var best := ""
	var best_d := float(r.get("foe_reach", 3.0))
	for p: String in s.lairs:
		if foes.has(s.lairs[p].faction):
			var d := w.map.days(from, p)
			if d < best_d:
				best_d = d
				best = p
	return best


## The nearest town not yet ruined and not yet visited by this host.
func _next_town(from: String, visited: Array) -> String:
	var best := ""
	var best_d := INF
	for p: String in s.settlements:
		if visited.has(p) or w.factions.is_ruined(p):
			continue
		var d := w.map.days(from, p)
		if d < best_d:
			best_d = d
			best = p
	return best


## Called by LifeFactions after a host's raid on a town. True when it marches on to another town.
func host_goes_on(g: Dictionary, won: bool) -> bool:
	if not won or int(g.get("rampage", 0)) <= 0:
		return false
	if won and s.settlements.has(g.at):
		var st := state(g.get("rising", ""))
		if not st.is_empty():
			st.sacked = int(st.sacked) + 1
		var wl := w.agents.agent(g.get("warlord", ""))
		if not wl.is_empty():
			wl.sacked = int(wl.get("sacked", 0)) + 1
	var next := _next_town(g.at, g.visited)
	if next == "" or w.map.days(g.at, next) > float(_def(g.get("rising", "")).get("rampage_reach", 2.0)):
		return false
	var way := w.map.route(g.at, next, g.faction)
	if way.is_empty():
		return false
	g.rampage = int(g.rampage) - 1
	g.visited.append(next)
	g.target = next
	g.path = way.stops.duplicate()
	g.path.pop_front()
	return true


## A band of a rising's people died (a lair cleared, raiders or a host beaten).
func on_loss(f: String, g: Dictionary = {}, by := "") -> void:
	var r := _of_faction(f)
	if r.is_empty() or not s.has("risings"):
		return
	var st: Dictionary = s.risings[r.id]
	st.deaths = int(st.deaths) + 1
	st.fury = float(st.fury) + float(r.get("fury_per_death", 1.0))
	st.quiet_until = w.day() + int(r.get("wake_cooldown", 0))
	if g.get("warlord", "") != "" and g.warlord == st.warlord:
		var lord_name: String = w.agents.agent(st.warlord).get("name", st.warlord)
		w.agents.kill(st.warlord, "fell with the host at %s" % g.at, "host_broken")
		# Whoever beat the host slew the warlord: a feat (an agent, or the commander of the army that did it). If a gate
		# kept the warlord alive, they escape: the host still breaks, but nobody slew them.
		var killer := w.agents.agent(by) if not w.agents.alive(st.warlord) else {}
		if killer.is_empty() and not w.agents.alive(st.warlord):
			for og: Dictionary in s.groups:
				if og.get("faction", "") == by and og.get("at", "") == g.at and og.get("commander", "") != "":
					killer = w.agents.agent(og.commander)
		if not killer.is_empty():
			w.renown.feat(killer, "warlord_slain", g.at, lord_name)
		_break(r, st, g.at)


func _break(r: Dictionary, st: Dictionary, at: String) -> void:
	if not st.united:
		return
	st.united = false
	st.rally = ""
	st.warlord = ""
	st.fury = float(st.fury) * 0.5
	w.event("rising_broken", at, r.get("text", {}).get("broken", "the %s host is broken") % r.faction, { "faction": r.faction, "rising": r.id, "major": true })
	rising_changed.emit(r.id, "broken")


## A host back home: the warlord is home too.
func host_home(g: Dictionary) -> void:
	var a := w.agents.agent(g.get("warlord", ""))
	if not a.is_empty() and w.agents.alive(a.id):
		a.state = "idle"
