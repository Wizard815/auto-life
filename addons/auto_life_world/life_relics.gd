class_name LifeRelics
extends LifeModule
## Relics: special places that factions race for, and whose state changes the world (a game's sacred stones,
## a holy grail, a dragon egg...). Everything comes from the data; nothing here knows what a relic is.
##
## Data "relics": [{ id, place, state: hidden | known | found, known_by: [factions], holder, ward (defenders' strength),
##                   effects: { state: { "knobs": { knob_id: change } } } }]
##   hidden   nobody knows where it is (except factions in known_by)
##   known    talked about: every faction that seeks relics knows it
##   found    someone has been there; it can now be attuned, poisoned or destroyed
##   attuned  held by a faction (holder), guarded by its ward; others can try to take or break it
##   poisoned turned bad (still there; effects differ)
##   destroyed gone for good
## "relic_rules": { effects: {...} } apply to every relic, then each relic's own effects on top.
## A knob changed by an effect is a world-settings slider value (LifeWorld.knob), so any rule or storyteller event
## that names that knob feels it: e.g. a storyteller event with "weight_knob": "beast_pressure".
##
## Faction "seeks_relics": { chance (per day), team (men), action: attune | corrupt | destroy | poison, range_days,
##   discover (chance per day to learn of a hidden relic in reach of its towns) }
## The game reports what players do: set_state(id, state, by).
##
## Capture: a relic held by another faction (attuned or corrupted) can be taken by beating its ward. The taker's
## action decides the new state: a "light" side attunes (and so cleanses a corrupted one), a "dark" side corrupts.
## relic_rules:
##   "sides": { faction: "light" | "dark" }   (unlisted factions are light)
##   "no_destroy": true                     relics can't be destroyed
##   "prestige": 0.15                      each relic a faction holds makes nearby towns lean its way that much more
##   "ward": { "against": [factions], "range_days", "bonus" }  light-held relics shield towns in reach from those raiders
##   "goals": [{ "id", "state", "at_least", "side", "text", "do": {script action} }]  checked daily, each fires once

signal relic_changed(id: String, state: String, by: String)
## A goal in relic_rules.goals was reached (all gathered, the dark side won...). The game decides what follows.
signal goal_reached(goal_id: String)


func setup() -> void:
	s.relics = {}
	for r: Dictionary in data.get("relics", []):
		s.relics[r.id] = { "state": r.get("state", "hidden"), "known_by": r.get("known_by", []).duplicate(),
			"holder": r.get("holder", ""), "ward": float(r.get("ward", 0.0)), "history": [] }
	# Starting states already count (a relic destroyed before the world begins).
	for id: String in s.relics:
		_apply_effects(id, "", s.relics[id].state)


func relic_data(id: String) -> Dictionary:
	for r: Dictionary in data.get("relics", []):
		if r.id == id:
			return r
	return {}


func state(id: String) -> String:
	return s.relics.get(id, {}).get("state", "")


func place_of(id: String) -> String:
	return relic_data(id).get("place", "")


## Relics a faction knows the place of.
func known_to(f: String) -> Array:
	return s.relics.keys().filter(func(id): return s.relics[id].state != "hidden" or s.relics[id].known_by.has(f))


func count(state_name: String) -> int:
	return s.relics.values().filter(func(r): return r.state == state_name).size()


func side_of(f: String) -> String:
	return data.get("relic_rules", {}).get("sides", {}).get(f, "light")


## Relics held (attuned or corrupted) by a faction.
func held_by(f: String) -> int:
	return s.relics.values().filter(func(r): return r.holder == f and r.state in ["attuned", "corrupted"]).size()


## Relics in a state whose holders are on one side ("" = any side).
func count_side(state_name: String, side: String) -> int:
	return s.relics.values().filter(func(r): return r.state == state_name and (side == "" or side_of(r.holder) == side)).size()


## A raid by "raider" on a town: how much a light-held relic in reach strengthens the defence (1 = none).
func ward_factor(place: String, raider: String) -> float:
	var ward: Dictionary = data.get("relic_rules", {}).get("ward", {})
	if ward.is_empty() or not ward.get("against", []).has(raider):
		return 1.0
	for id: String in s.relics:
		var r: Dictionary = s.relics[id]
		if r.state == "attuned" and side_of(r.holder) == "light" and w.map.days(place, place_of(id)) <= float(ward.get("range_days", 3.0)):
			return 1.0 + float(ward.get("bonus", 1.0))
	return 1.0


func _goals() -> void:
	s.relic_goals = s.get("relic_goals", [])
	for g: Dictionary in data.get("relic_rules", {}).get("goals", []):
		if s.relic_goals.has(g.id):
			continue
		if count_side(g.get("state", "attuned"), g.get("side", "")) >= int(g.at_least):
			s.relic_goals.append(g.id)
			w.event("relic_goal", "", g.get("text", g.id), { "goal": g.id, "major": true })
			if g.has("do"):
				w.history.do_action(g.do)
			goal_reached.emit(g.id)


## The game (or a quest) changes a relic: players attuned, poisoned or destroyed it.
func set_state(id: String, new_state: String, by: String) -> void:
	var r: Dictionary = s.relics.get(id, {})
	if r.is_empty() or r.state == "destroyed" or (new_state == "destroyed" and data.get("relic_rules", {}).get("no_destroy", false)):
		return
	if r.state == new_state and (r.holder == by or not new_state in ["attuned", "corrupted"]):
		return
	var old: String = r.state
	r.state = new_state
	if new_state in ["attuned", "corrupted"]:
		r.holder = by
	elif new_state == "destroyed":
		r.holder = ""
		r.ward = 0.0
	r.history.append([w.date_string(), new_state, by])
	_apply_effects(id, old, new_state)
	w.event("relic_" + new_state, place_of(id), "%s: %s is %s" % [by, id, new_state], { "relic": id, "by": by, "major": true })
	relic_changed.emit(id, new_state, by)


func _effects(id: String) -> Dictionary:
	var e: Dictionary = data.get("relic_rules", {}).get("effects", {}).duplicate(true)
	for st: String in relic_data(id).get("effects", {}):
		e[st] = relic_data(id).effects[st]
	return e


## Leaving a state takes its effect back; entering one adds it.
func _apply_effects(id: String, old: String, new_state: String) -> void:
	var e := _effects(id)
	for pair: Array in [[old, -1.0], [new_state, 1.0]]:
		var knobs: Dictionary = e.get(pair[0], {}).get("knobs", {})
		for k: String in knobs:
			s.settings[k] = float(s.settings.get(k, 1.0)) + float(knobs[k]) * float(pair[1])


func daily() -> void:
	_goals()
	for f: String in data.get("factions", {}):
		var seek: Dictionary = data.factions[f].get("seeks_relics", {})
		if seek.is_empty() or not s.factions.has(f) or not s.factions[f].get("alive", true):
			continue
		_discover(f, seek)
		if w.factions.groups_of(f, "relic").size() > 0 or w.rng.randf() > float(seek.get("chance", 0.02)):
			continue
		_go(f, seek)


func _homes(f: String) -> Array:
	var homes := w.factions.settlements_of(f)
	var home: String = w.factions.fdata(f).get("home", "")
	if home != "":
		homes.append(home)
	return homes


func _discover(f: String, seek: Dictionary) -> void:
	if w.rng.randf() > float(seek.get("discover", 0.0)):
		return
	var reach := float(seek.get("range_days", 8.0))
	for id: String in s.relics:
		var r: Dictionary = s.relics[id]
		if r.state != "hidden" or r.known_by.has(f):
			continue
		for h: String in _homes(f):
			if w.map.days(h, place_of(id)) <= reach:
				r.known_by.append(f)
				w.event("relic_rumour", h, "%s hear of something at %s" % [f, place_of(id)], { "relic": id, "faction": f })
				return


func _go(f: String, seek: Dictionary) -> void:
	var action: String = seek.get("action", "attune")
	var best := ""
	var best_from := ""
	var best_days := INF
	for id: String in known_to(f):
		var r: Dictionary = s.relics[id]
		if r.state == "destroyed" or (action in ["attune", "corrupt"] and r.holder == f) or (action == "poison" and r.state == "poisoned"):
			continue
		# Don't take a relic from a friend on the same side who already holds it the right way.
		if r.holder != "" and r.holder != f and side_of(r.holder) == side_of(f) and not w.factions.hostile(f, r.holder):
			continue
		for h: String in _homes(f):
			var d := w.map.days(h, place_of(id))
			if d < best_days and d <= float(seek.get("range_days", 8.0)):
				best_days = d
				best = id
				best_from = h
	if best == "":
		return
	var team := minf(float(seek.get("team", 10)), float(s.factions[f].pool))
	if team < float(seek.get("team", 10)) * 0.5:
		return
	s.factions[f].pool = float(s.factions[f].pool) - team
	w.factions.send(f, seek.get("kind", "seekers"), best_from, place_of(best), team, "relic", { "relic": best, "action": action })
	w.event("relic_seekers", best_from, "%s send %d men toward %s" % [f, int(team), place_of(best)], { "relic": best, "faction": f })


## A team reaches a relic: beat whoever guards it (a lair there, or the holder's ward), then act.
func team_arrive(g: Dictionary) -> void:
	var id: String = g.get("relic", "")
	var r: Dictionary = s.relics.get(id, {})
	var f: String = g.faction
	if r.is_empty() or r.state == "destroyed":
		w.factions.go_home(g)
		return
	var place: String = g.at
	var guard := float(r.ward) * (w.factions.might(r.holder) if r.holder != "" else 1.0)
	if r.holder == f:
		guard = 0.0
	if s.lairs.has(place):
		guard += w.factions.lair_strength(place)
	if guard > 0.0:
		var res := w.factions.battle(float(g.strength) * w.factions.might(f), guard)
		if not res.a_wins:
			w.event("relic_defended", place, "%s are driven off from %s" % [f, place], { "relic": id, "faction": f })
			if r.holder != "" and r.holder != f:
				r.ward = res.b_left / maxf(0.01, w.factions.might(r.holder))
			w.factions.group_lost(g, r.holder)
			return
		g.strength = res.a_left / w.factions.might(f)
		if s.lairs.has(place):
			w.factions.destroy_lair(place, f)
	var before: String = r.holder
	match g.get("action", "attune"):
		"destroy":
			set_state(id, "destroyed", f)
		"poison":
			set_state(id, "poisoned", f)
		_:
			set_state(id, "corrupted" if g.get("action") == "corrupt" else "attuned", f)
			r.ward = float(g.strength) * 0.5
			g.strength = float(g.strength) * 0.5
			if before != "" and before != f:
				w.event("relic_captured", place, "%s take %s from %s" % [f, id, before], { "relic": id, "by": f, "from": before, "major": true })
	if s.groups.has(g):
		w.factions.go_home(g)
