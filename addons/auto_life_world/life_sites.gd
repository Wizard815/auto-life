class_name LifeSites
extends LifeModule
## Resource sites: mines, works, fisheries, forests, quarries. Each one produces goods every day and hauls them to the
## market of the town that looks after it.
##
## States:
##   open        works normally (less while damaged from a raid; damage heals day by day)
##   overrun     taken by a hostile lair: makes nothing, workers flee to the town
##   collapsed   a disaster (cave-in, flood, fire): makes nothing for collapse_days, then recovers by itself
##   recovering  freed or rebuilt: output climbs back over recover_days as workers return
##
## Data "sites": [{ "id", "place", "town", "produces": {good: per_day}, "workers", "defense", "recover_days",
##                  "fall_after_raids": 2, "collapse_chance": per day }]

signal site_changed(id: String, state: String)


func setup() -> void:
	s.sites = {}
	for d: Dictionary in data.get("sites", []):
		s.sites[d.id] = { "state": "open", "store": {}, "workers": float(d.get("workers", 10)), "damage": 0.0,
			"raids": [], "recover_left": 0.0, "held_by": "", "lair": "", "last_raider": "", "until": 0 }


func site_data(id: String) -> Dictionary:
	for d: Dictionary in data.get("sites", []):
		if d.id == id:
			return d
	return {}


func state(id: String) -> String:
	return s.sites[id].state


var _at: Dictionary = {}


func sites_at(place: String) -> Array:
	if _at.is_empty():
		for d: Dictionary in data.get("sites", []):
			if not _at.has(d.place):
				_at[d.place] = []
			_at[d.place].append(d.id)
		_at["~"] = []
	return _at.get(place, [])


## Sites a town looks after.
func sites_of_town(town: String) -> Array:
	return data.get("sites", []).filter(func(d): return d.town == town).map(func(d): return d.id)


## How well it works today, 0..1.
func output_factor(id: String) -> float:
	var st: Dictionary = s.sites[id]
	var d := site_data(id)
	var f := clampf(float(st.workers) / maxf(1.0, float(d.get("workers", 10))), 0.0, 1.0) * (1.0 - float(st.damage))
	match st.state:
		"overrun", "collapsed":
			return 0.0
		"recovering":
			f *= 1.0 - 0.8 * float(st.recover_left) / maxf(1.0, float(d.get("recover_days", 10)))
	return f


func defense(id: String) -> float:
	var d := site_data(id)
	return float(d.get("defense", 2.0)) * clampf(float(s.sites[id].workers) / maxf(1.0, float(d.get("workers", 10))), 0.1, 1.0)


func daily() -> void:
	for d: Dictionary in data.get("sites", []):
		var st: Dictionary = s.sites[d.id]
		var f := output_factor(d.id)
		for g: String in d.get("produces", {}):
			st.store[g] = float(st.store.get(g, 0.0)) + float(d.produces[g]) * f * w.economy.season_mult(g, "produce")
		# Haul to the town when the town is reachable and the site is working.
		if st.state in ["open", "recovering"] and w.map.days(d.place, d.town) < INF:
			for g: String in st.store:
				w.economy.add_stock(d.town, g, float(st.store[g]))
				st.store[g] = 0.0
		st.damage = maxf(0.0, float(st.damage) - w.rule("site_repair_per_day", 0.05))
		match st.state:
			"open":
				var full := float(d.get("workers", 10))
				st.workers = minf(full, float(st.workers) + full * 0.05)
				if w.rng.randf() < float(d.get("collapse_chance", 0.0)):
					collapse(d.id, int(d.get("collapse_days", 20)))
			"recovering":
				st.recover_left = float(st.recover_left) - 1.0
				st.workers = minf(float(d.get("workers", 10)), float(st.workers) + float(d.get("workers", 10)) * 0.1)
				if float(st.recover_left) <= 0.0:
					_set_state(d.id, "open", "%s is working fully again" % d.id)
			"collapsed":
				if w.day() >= int(st.until):
					reopen(d.id)


## A raid arrives. Returns { "won", "loot": {good: qty} }.
func raid(id: String, faction: String, strength: float, wants: Array, carry: float, lair: String) -> Dictionary:
	var st: Dictionary = s.sites[id]
	var d := site_data(id)
	var guard := defense(id) + w.factions.guards_posted(id)
	var r := w.factions.battle(strength, guard)
	st.raids.append(w.day())
	st.last_raider = lair
	if not r.a_wins:
		w.event("raid_failed", d.place, "%s raiders are beaten off at %s" % [faction, id], { "site": id, "faction": faction, "lair": lair })
		return { "won": false, "left": r.a_left, "loot": {} }
	var loot := {}
	var space := carry
	for g: String in wants:
		var take := minf(float(st.store.get(g, 0.0)), space)
		if take > 0.0:
			loot[g] = take
			st.store[g] = float(st.store[g]) - take
			space -= take
	st.damage = minf(0.9, float(st.damage) + 0.3)
	st.workers = maxf(0.0, float(st.workers) - float(d.get("workers", 10)) * 0.2)
	w.event("raid", d.place, "%s raid %s" % [faction, id], { "site": id, "faction": faction, "lair": lair, "loot": loot })
	var recent: Array = st.raids.filter(func(x): return w.day() - int(x) <= 10)
	st.raids = recent
	if st.state != "overrun" and (recent.size() >= int(d.get("fall_after_raids", 2)) or strength > guard * 4.0):
		st.held_by = faction
		st.lair = lair
		st.workers = 0.0
		_set_state(id, "overrun", "%s falls to %s: no more %s from it" % [id, faction, ", ".join(d.get("produces", {}).keys())])
	return { "won": true, "left": r.a_left, "loot": loot }


## The lair holding it is gone (or the game freed it): workers start coming back.
func free_site(id: String, by: String) -> void:
	var st: Dictionary = s.sites[id]
	if st.state != "overrun":
		return
	st.held_by = ""
	st.lair = ""
	st.recover_left = float(site_data(id).get("recover_days", 10))
	_set_state(id, "recovering", "%s is freed by %s; work starts again" % [id, by])


func collapse(id: String, days: int) -> void:
	var st: Dictionary = s.sites[id]
	st.until = w.day() + days
	_set_state(id, "collapsed", "disaster at %s: it stops working" % id)


func reopen(id: String) -> void:
	s.sites[id].recover_left = float(site_data(id).get("recover_days", 10))
	_set_state(id, "recovering", "%s is rebuilt and starts again" % id)


func free_sites_of_lair(lair: String, by: String) -> void:
	for id: String in s.sites:
		if s.sites[id].lair == lair:
			free_site(id, by)


func _set_state(id: String, new_state: String, text: String) -> void:
	s.sites[id].state = new_state
	w.event("site_" + new_state, site_data(id).place, text, { "site": id })
	site_changed.emit(id, new_state)
