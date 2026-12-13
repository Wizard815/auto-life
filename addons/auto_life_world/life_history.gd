class_name LifeHistory
extends LifeModule
## The long run (Dwarf Fortress style): years pass, people age and die, titles pass to heirs, new people appear,
## a storyteller paces disasters and troubles, scripted history happens on its date, and everything major goes into
## a chronicle you can read back like legends.
##
## Data:
##   "calendar": { "start": [year, month, day], "days_per_month": 30, "months": 12, "season_of_month": [...] }
##   "script":   [{ "date": "1866-08-29" or "day": n, "do": war|peace|join_war|death|spawn|collapse|close_link|
##                  open_link|event|set_lord|pass_law|repeal_law|mobility|open_links, ... }]           (history that must happen)
##   "storyteller": { "calm_days": 20, "events": [{ "id", "weight", "seasons": [...], "do", ... }] }
##   "floors":   [{ "role", "min", "home_kinds": ["town"], "template": {...} }]  (keep the world from emptying)
##   "lifespan": { "old_age": 55, "death_per_year_after": 0.08 }

func setup() -> void:
	s.chronicle = []
	s.lords = {}
	s.tension = 0.0
	s.last_story_day = 0
	s.script_done = []
	s.gen_count = 0


# --- Calendar -----------------------------------------------------------------------

func _cal() -> Dictionary:
	return data.get("calendar", {})


## [year, month, day] for a world day.
## Month lengths: data "month_days" (e.g. [31, 28, 31, ...], no leap years), or "days_per_month" x "months".
func _month_days() -> Array:
	var cal := _cal()
	if cal.has("month_days"):
		return cal.month_days
	var out := []
	for i in int(cal.get("months", 12)):
		out.append(int(cal.get("days_per_month", 30)))
	return out


## calendar "leap": "gregorian" adds a day to month 2 every 4 years, except centuries not divisible by 400.
func is_leap(year: int) -> bool:
	if _cal().get("leap", "") != "gregorian":
		return false
	return (year % 4 == 0 and year % 100 != 0) or year % 400 == 0


func _days_in(year: int, month_index: int) -> int:
	var md := _month_days()
	return int(md[month_index]) + (1 if month_index == 1 and is_leap(year) else 0)


func _year_days(year: int) -> int:
	var n := 0
	for i in _month_days().size():
		n += _days_in(year, i)
	return n


## Cached calendar (not saved: rebuilt from data). A world asks for dates many times a day, so date_of keeps the
## first world day of every year it has reached and the last answer, instead of walking every year since the start.
## The calendar is read once: replace data.calendar (a new Dictionary) rather than editing it in place.
var _cal_ref = null
var _md: PackedInt32Array
var _leap := false
var _year0 := 1
var _year_starts: PackedInt32Array  # world day each year begins, index 0 = the start year (negative or 0)
var _last_day := -2147483648
var _last_date: Array = []


func _calendar_cache() -> void:
	var cal := _cal()
	if is_same(cal, _cal_ref):
		return
	_cal_ref = cal
	_md = PackedInt32Array(_month_days())
	_leap = cal.get("leap", "") == "gregorian"
	var start: Array = cal.get("start", [1, 1, 1])
	_year0 = int(start[0])
	var before := int(start[2]) - 1
	for i in int(start[1]) - 1:
		before += _days_in(_year0, i)
	_year_starts = PackedInt32Array([-before])
	_last_day = -2147483648
	_last_date = []


func date_of(world_day: int) -> Array:
	_calendar_cache()
	if world_day == _last_day:
		return _last_date.duplicate()
	if world_day < 0:
		return _date_of_walk(world_day)
	var year_len := 0
	for m in _md:
		year_len += m
	while _year_starts[_year_starts.size() - 1] <= world_day:
		var y := _year0 + _year_starts.size() - 1
		var leap := 1 if _leap and _md.size() > 1 and ((y % 4 == 0 and y % 100 != 0) or y % 400 == 0) else 0
		_year_starts.append(_year_starts[_year_starts.size() - 1] + year_len + leap)
	# The last year starting on or before world_day.
	var i := _year_starts.bsearch(world_day, false) - 1
	var year := _year0 + i
	var rest := world_day - _year_starts[i]
	var feb := 1 if _leap and ((year % 4 == 0 and year % 100 != 0) or year % 400 == 0) else 0
	var month := 0
	while rest >= _md[month] + (feb if month == 1 else 0):
		rest -= _md[month] + (feb if month == 1 else 0)
		month += 1
	_last_day = world_day
	_last_date = [year, month + 1, rest + 1]
	return _last_date.duplicate()


## The plain walk from the calendar start (kept for days before the start).
func _date_of_walk(world_day: int) -> Array:
	var start: Array = _cal().get("start", [1, 1, 1])
	var year := int(start[0])
	var rest := int(start[2]) - 1 + world_day
	for i in int(start[1]) - 1:
		rest += _days_in(year, i)
	while rest >= _year_days(year):
		rest -= _year_days(year)
		year += 1
	var month := 0
	while rest >= _days_in(year, month):
		rest -= _days_in(year, month)
		month += 1
	return [year, month + 1, rest + 1]


func date_string(world_day: int) -> String:
	var d := date_of(world_day)
	return "%d-%02d-%02d" % d


func season_for(world_day: int) -> String:
	var by_month: Array = _cal().get("season_of_month", [])
	if by_month.is_empty():
		return "all_year"
	return by_month[(int(date_of(world_day)[1]) - 1) % by_month.size()]


var _year_day := -1
var _year := 0


func year() -> int:
	var d := int(s.hour) / 24
	if d != _year_day:
		_year_day = d
		_year = int(date_of(d)[0])
	return _year


# --- The day ------------------------------------------------------------------------

func daily() -> void:
	_script()
	_storyteller()
	var d := date_of(w.day())
	if int(d[1]) == 1 and int(d[2]) == 1 and w.day() > 0:
		_new_year()
	if w.day() % 30 == 0:
		_floors()


func _script() -> void:
	var today := date_string(w.day())
	for i in data.get("script", []).size():
		var step: Dictionary = data.script[i]
		if s.script_done.has(str(i)):
			continue
		if (step.has("date") and step.date <= today) or (step.has("day") and int(step.day) <= w.day()):
			s.script_done.append(str(i))
			do_action(step)


## One world action (used by the script and the storyteller; a game can call it too).
func do_action(a: Dictionary) -> void:
	match a.get("do", ""):
		"war":
			w.factions.declare_war(a.a, a.b, "scripted")
		"peace":
			w.factions.make_peace(a.a, a.b, "scripted")
		"join_war":
			for enemy: String in w.factions.enemies_of(a.side):
				w.factions.declare_war(a.faction, enemy, "scripted")
		"death":
			w.agents.kill(a.agent, a.get("why", "dies"), "scripted")
		"set_lord":
			set_lord(a.faction, a.agent, "scripted")
		"aggression":
			# Change how warlike a faction is from now on (a cold war turning hot).
			s.factions[a.faction].aggression = float(a.value)
			if a.has("text"):
				w.event("policy", "", a.text, { "faction": a.faction, "major": true })
		"spawn":
			var from: String = a.get("from", "")
			if a.has("from_any"):
				from = a.from_any[w.rng.randi() % a.from_any.size()]
			var to: String = a.get("to", "")
			var job: String = a.get("job", "settle")
			if a.has("to_places"):
				to = a.to_places[w.rng.randi() % a.to_places.size()]
			elif to == "" or a.has("to_any"):
				to = _free_wild(a.get("to_any", []))
			if from == "":
				from = to  # it rises right there (out of the sea, out of the ground)
			if to != "":
				var strength: float = float(a.strength[w.rng.randi() % a.strength.size()]) if a.strength is Array else float(a.strength)
				strength *= w.knob(a.get("strength_knob", ""))
				w.factions.send(a.faction, a.get("kind", "band"), from, to, strength, job,
					{ "wants": w.factions.fdata(a.faction).get("needs", {}).keys(), "carry": strength })
				w.event("arrival", from, a.get("text", "%s gather at %s" % [a.faction, from]), { "faction": a.faction })
		"open_links":
			# Shut links of a kind (waystones) opened: for listed factions, for one side's kingdoms, or for everyone.
			var who: Array = a.get("factions", []).duplicate()
			if a.has("side"):
				for f: String in data.get("factions", {}):
					if w.relics.side_of(f) == a.side and data.factions[f].get("kind", "") in a.get("kinds", ["kingdom"]) and not who.has(f):
						who.append(f)
			if who.is_empty():
				w.map.set_kind_open(a.by, true)
			for f: String in who:
				w.map.give_pass(a.by, f)
			w.event("links_opened", "", a.get("text", "%s open to %s" % [a.by, ", ".join(who) if who.size() > 0 else "all"]), { "by": a.by, "major": true })
		"pass_law":
			# A law forced by history or fate (a sword hunt), whatever the lord would choose.
			w.laws.enact(a.faction, a.law, a.get("text", ""))
		"repeal_law":
			w.laws.repeal(a.faction, a.law)
		"mobility":
			# How open the caste system is (LifeAmbition): set it, or add to it.
			if a.has("value"):
				s.mobility = clampf(float(a.value), 0.0, 1.0)
			else:
				s.mobility = clampf(float(s.get("mobility", 0.5)) + float(a.get("add", 0.0)), 0.0, 1.0)
		"collapse":
			var site: String = a.get("site", "")
			if site == "":
				var ids: Array = s.sites.keys().filter(func(id): return s.sites[id].state == "open")
				if ids.is_empty():
					return
				site = ids[w.rng.randi() % ids.size()]
			w.sites.collapse(site, int(a.get("days", 20)))
		"close_link":
			w.map.set_link_open(a.a, a.b, false)
			w.event("road_closed", a.a, a.get("text", "the way %s - %s is closed" % [a.a, a.b]))
			if a.has("days"):
				s.reopen = s.get("reopen", [])
				s.reopen.append([w.day() + int(a.days), a.a, a.b])
		"open_link":
			w.map.set_link_open(a.a, a.b, true)
			w.event("road_open", a.a, "the way %s - %s is open again" % [a.a, a.b])
		"storm":
			_storm(a)
		"unrest":
			_unrest(a)
		"event":
			w.event(a.get("kind", "story"), a.get("place", ""), a.text, { "major": a.get("major", false) })


func _free_wild(kinds: Array) -> String:
	var options := []
	for id: String in w.map.places:
		if (kinds.is_empty() and w.map.kind_of(id) in ["fort", "wild"]) or kinds.has(w.map.kind_of(id)):
			if not s.lairs.has(id) and not s.settlements.has(id):
				options.append(id)
	return "" if options.is_empty() else options[w.rng.randi() % options.size()]


## Pacing (RimWorld-style): calm days build tension; when it is high enough something happens, then it drops.
func _storyteller() -> void:
	for r: Array in s.get("reopen", []).duplicate():
		if w.day() >= int(r[0]):
			w.map.set_link_open(r[1], r[2], true)
			s.reopen.erase(r)
	# Seasonal closures, e.g. northern sea routes in winter: { "by": kind, "seasons": [...] }.
	for c: Dictionary in data.get("seasonal_closures", []):
		var shut: bool = c.seasons.has(w.season())
		var key := "shut_" + str(c.by)
		if shut != bool(s.get(key, false)):
			s[key] = shut
			for l: Array in w.map.links_by(c.by):
				w.map.set_link_open(l[0], l[1], not shut)
			w.event("season_routes", "", c.get("text_closed" if shut else "text_open", "%s routes %s" % [c.by, "close for the season" if shut else "open again"]))
	var st: Dictionary = data.get("storyteller", {})
	if st.is_empty():
		return
	s.tension = float(s.tension) + 1.0 / float(st.get("calm_days", 20))
	if w.rng.randf() > float(s.tension) * 0.25:
		return
	var options: Array = st.get("events", []).filter(func(e): return e.get("seasons", []).is_empty() or e.seasons.has(w.season()))
	# An event's "weight_knob" scales its weight (relics, sliders and the game can push a kind of trouble up or down).
	var weight := func(e): return float(e.get("weight", 1.0)) * w.knob(e.get("weight_knob", ""))
	var total := 0.0
	for e: Dictionary in options:
		total += float(weight.call(e))
	var pick := w.rng.randf() * total
	for e: Dictionary in options:
		pick -= float(weight.call(e))
		if pick <= 0.0:
			do_action(e)
			s.tension = 0.0
			s.last_story_day = w.day()
			return


## A storm/typhoon: closes the listed sea links for a few days and spoils food in coastal markets.
func _storm(a: Dictionary) -> void:
	var links: Array = a.get("links", []) if a.has("links") else w.map.links_by(a.get("by", "sea"))
	if links.is_empty():
		return
	var l: Array = links[w.rng.randi() % links.size()]
	var days := int(a.get("days", 5))
	w.map.set_link_open(l[0], l[1], false)
	s.reopen = s.get("reopen", [])
	s.reopen.append([w.day() + days, l[0], l[1]])
	for p: String in [l[0], l[1]]:
		if w.economy.has_market(p):
			if a.has("spoils"):
				w.economy.add_stock(p, a.spoils, -w.economy.stock(p, a.spoils) * 0.25)
	w.event("storm", l[0], a.get("text", "a storm closes the sea between %s and %s" % [l[0], l[1]]), { "days": days })


## Riots where a staple is dear (data "good"): unrest up, stock looted.
func _unrest(a: Dictionary) -> void:
	var good: String = a.get("good", "")
	var places: Array = s.markets.keys()
	places.sort_custom(func(x, y): return w.economy.price(x, good) > w.economy.price(y, good))
	for p: String in places:
		if not s.settlements.has(p) or w.day() - int(s.settlements[p].get("last_riot", -999)) < int(a.get("cooldown_days", 90)):
			continue
		if w.economy.price(p, good) > w.economy.base_price(good) * float(a.get("ratio", 1.6)):
			s.settlements[p].last_riot = w.day()
			s.settlements[p].unrest = minf(1.0, float(s.settlements[p].unrest) + 0.3)
			w.economy.add_stock(p, good, -w.economy.stock(p, good) * 0.3)
			w.event("riot", p, a.get("text", "riots in %s over the price of %s" % [p, good]), { "major": true })
			return


# --- People over the years ------------------------------------------------------------

func set_lord(f: String, id: String, because := "") -> void:
	s.lords[f] = id
	var a := w.agents.agent(id)
	if not a.is_empty():
		a.title = "lord of " + f
		w.lineage.on_lord(a, f)
	w.event("new_lord", a.get("at", ""), "%s now leads %s" % [a.get("name", id), f], { "faction": f, "agent": id, "major": true, "_because": because })


func on_death(a: Dictionary) -> void:
	if a.role != "lord":
		return
	var f: String = a.faction
	if w.agents.lord_of(f) != "":
		return
	var heir: String = a.get("heir", "")
	var how := "heir"
	var usurper := w.ambition.claim(f, heir)
	if usurper != "":
		heir = usurper
		how = "usurper"
	if heir == "" or not w.agents.alive(heir):
		heir = w.lineage.blood_heir(f, a)   # the nearest living blood of the realm (data "lineage")
		how = "blood"
	if heir == "" or not w.agents.alive(heir):
		s.gen_count = int(s.gen_count) + 1
		var heir_name := w.new_name("male", { "faction": f, "role": "lord", "house": a.get("house", "") })
		var h := w.agents.add_agent({ "id": "%s_heir_%d" % [a.id, s.gen_count], "name": heir_name if heir_name != "" else "PLACEHOLDER heir of %s" % a.get("name", a.id),
			"role": "lord", "faction": f, "home": a.home, "born": year() - 20 })
		w.lineage.made_heir(h, a)
		heir = h.id
		how = "made_heir"
	set_lord(f, heir, how)


func _new_year() -> void:
	var lifespan: Dictionary = data.get("lifespan", {})
	for id: String in s.agents.keys():
		var a: Dictionary = s.agents[id]
		if a.state in ["dead", "faded"]:
			continue
		var age := year() - int(a.born)
		var over := age - int(lifespan.get("old_age", 55))
		if over > 0 and w.rng.randf() < over * float(lifespan.get("death_per_year_after", 0.03)):
			w.agents.kill(id, "old age (%d)" % age, "old_age")
			continue
		# Someone gravely ill (data "illness": chance per year, "illness_text").
		if w.rng.randf() < float(a.get("illness", 0.0)):
			w.agents.kill(id, a.get("illness_text", "illness"), "illness")
	_chronicle_year()


## Never let a role die out: new PLACEHOLDER people turn up (the game names them).
func _floors() -> void:
	for f: Dictionary in data.get("floors", []):
		var have: int = s.agents.values().filter(func(a): return a.role == f.role and a.state != "dead").size()
		if have >= int(f.min):
			continue
		var homes: Array = s.settlements.keys()
		var home: String = homes[w.rng.randi() % homes.size()]
		s.gen_count = int(s.gen_count) + 1
		var d: Dictionary = f.get("template", {}).duplicate(true)
		var nm := w.new_name("", { "place": home, "role": f.role })
		d.merge({ "id": "%s_%d" % [f.role, s.gen_count], "name": nm if nm != "" else "PLACEHOLDER %s %d" % [f.role, s.gen_count], "role": f.role,
			"home": home, "born": year() - w.rng.randi_range(18, 35) }, true)
		var a := w.agents.add_agent(d)
		w.event("newcomer", home, "a new %s, %s, appears in %s" % [f.role, a.name, home], { "agent": a.id })


# --- Chronicle / legends ------------------------------------------------------------

## Every change of hands, kept per town: [date, new owner, old owner, how].
func note_conquest(place: String, by: String, from: String, how := "storm") -> void:
	var st: Dictionary = s.settlements.get(place, {})
	st.owners = st.get("owners", [])
	st.owners.append([date_string(w.day()), by, from, how])


## A town's story: its lore from data ("history" lines), then every change of hands since the world started.
func town_history(place: String) -> Array:
	var out := []
	for line in data.get("settlements", {}).get(place, {}).get("history", []):
		out.append(line)
	for o: Array in s.settlements.get(place, {}).get("owners", []):
		out.append("%s  %s (%s, from %s)" % [o[0], o[1], o[3], o[2]])
	return out


func _chronicle(text: String, place := "", kind := "") -> void:
	s.chronicle.append({ "date": date_string(w.day()), "day": w.day(), "text": text, "place": place, "kind": kind })


## What happened around a place since a day (a player arriving asks "what changed here since I was last here?").
## Major events (kept for ever in the chronicle) and recent news, at the place or within reach days of it, oldest
## first: [{ date, day, place, kind, text }]. World-wide news (no place) is included when everywhere is true.
func story_at(place: String, since_day: int, reach := 1.0, everywhere := false) -> Array:
	var near := { place: true }
	for n: Dictionary in w.map.within(place, reach):
		near[n.id] = true
	var out := []
	var seen := {}
	for c: Dictionary in s.chronicle:
		if int(c.get("day", -1)) >= since_day and (near.has(c.get("place", "")) or (everywhere and c.get("place", "") == "")):
			out.append(c)
			seen[c.text + str(c.get("day", 0))] = true
	var kept: Array = s.events
	# Older than anything still in memory: read the archive (if the world keeps one).
	if w.archive_path != "" and (kept.is_empty() or int(kept[0].day) > since_day):
		kept = w.archived(place, since_day, reach) + kept
	for e: Dictionary in kept:
		if int(e.day) >= since_day and near.has(e.get("place", "")) and not seen.has(str(e.text) + str(e.day)):
			out.append({ "date": e.date, "day": e.day, "place": e.place, "kind": e.kind, "text": e.text })
			seen[str(e.text) + str(e.day)] = true
	out.sort_custom(func(x, y): return int(x.day) < int(y.day))
	return out


## What happened since a day, for someone arriving at a place (owner 2026-12-10, research report #6: players
## arriving see the history made since they left): the most important first (salience, else 0.75 for major events and
## 0.3 for the rest), then the newest. With word of mouth (data "gossip") only what has reached the place, as people
## there tell it; without it, what happened within "reach" days of the place or in its region. "who" (a player, an
## agent, a party id, or "gm") filters by the events' "vis": "" sees only events everyone may know.
## Returns [{ id, day, date, place, kind, text, because, salience, heard }] (heard: true when it came by word of mouth).
func digest(place: String, since_day: int, who := "", count := 10, reach := 1.0) -> Array:
	var cands := []
	if w.gossip.on():
		for r: Dictionary in w.gossip.talk_at(place):
			if int(r.get("day", -1)) >= since_day:
				cands.append([r, true])
	else:
		var near := { place: true }
		for n: Dictionary in w.map.within(place, reach):
			near[n.id] = true
		var reg := w.map.region_of(place)
		var kept: Array = s.events
		if w.archive_path != "" and (kept.is_empty() or int(kept[0].day) > since_day):
			kept = w.archived(place, since_day, reach) + kept
		for e: Dictionary in kept:
			if int(e.day) < since_day:
				continue
			var ep := str(e.get("place", ""))
			if near.has(ep) or (ep != "" and w.map.region_of(ep) == reg and reg != "") or (ep == "" and e.get("major", false)):
				cands.append([e, false])
	var out := []
	for c: Array in cands:
		var e: Dictionary = c[0]
		if not may_know(e, who):
			continue
		out.append({ "id": e.id, "day": e.day, "date": e.date, "place": e.get("place", ""), "kind": e.kind, "text": e.text,
			"_because": str(e.get("because", "")), "heard": c[1],
			"salience": float(e.get("salience", 0.75 if e.get("major", false) else 0.3)) })
	out.sort_custom(func(x, y): return x.salience > y.salience or (x.salience == y.salience and int(x.id) > int(y.id)))
	return out.slice(0, count)


## May "who" know of this event (its "vis")? No vis, or "all": everyone. "gm" knows everything.
static func may_know(e: Dictionary, who: String) -> bool:
	var vis: Array = e.get("vis", ["all"])
	if vis.has("all") or who == "gm":
		return true
	return who != "" and (vis.has("agent:" + who) or vis.has("party:" + who))


## The world's deep past from data "past": [{ year, text, place?, kind? }] (written before the world starts, e.g. by a
## history generator). With a place: only lines about it (or with no place when everywhere is true).
func past(place := "", everywhere := false) -> Array:
	return data.get("past", []).filter(func(p): return place == "" or p.get("place", "") == place or (everywhere and p.get("place", "") == ""))


## The named people of a place (living there, or dead there) and what happened to them since a day:
## [{ id, name, state, lines: [memory lines since then] }], the most changed first.
func people_story(place: String, since_day: int) -> Array:
	var since := date_string(since_day)
	var out := []
	for a: Dictionary in s.agents.values():
		if a.get("home", "") != place and a.get("at", "") != place:
			continue
		var lines: Array = a.get("memory", []).filter(func(m): return str(m).substr(0, since.length()) >= since)
		if not lines.is_empty():
			out.append({ "id": a.id, "name": a.get("name", a.id), "state": a.state, "lines": lines })
	out.sort_custom(func(x, y): return x.lines.size() > y.lines.size())
	return out


func _chronicle_year() -> void:
	var owners := {}
	for p: String in s.settlements:
		var o: String = s.settlements[p].owner
		owners[o] = int(owners.get(o, 0)) + 1
	_chronicle("year %d begins. towns held: %s. lairs: %d. people of note alive: %d" % [year(), str(owners), s.lairs.size(),
		s.agents.values().filter(func(a): return a.state != "dead").size()])


## The most famous people, living and dead: [{ id, name, role, fame, deeds, state, memory }].
func legends(count := 10) -> Array:
	var all: Array = s.agents.values().duplicate()
	all.sort_custom(func(x, y): return float(x.fame) > float(y.fame))
	return all.slice(0, count)


## Chronicle lines plus major events, in order.
func chronicle_lines() -> PackedStringArray:
	var out := PackedStringArray()
	for c: Dictionary in s.chronicle:
		out.append("%s  %s" % [c.date, c.text])
	return out
