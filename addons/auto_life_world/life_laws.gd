class_name LifeLaws
extends LifeModule
## Laws: each kingdom keeps a few (data faction "laws"), and its lord passes or repeals one now and then as the
## situation calls for it (Bannerlord-style flat modifiers). A law changes numbers the other parts ask for:
##   tax, recruit, crime, unrest (per week): multipliers or additions (value())
##   happy: { class: change }    how each class feels about it (LifePeople)
##   flows: { from: { to: share per week } }   moves people between classes (a sword hunt, hiring the masterless)
##   bans:  [ "..." ]            a class with "banned_by" that matches flees or suffers (LifePeople)
## Lords decide every rules.law_every days. Each law not in force scores its "wants" against the faction's
## situation: war (at war: 1), peace (not at war: 1), crime, unrest, masterless (that class's share x 10), poor (treasury low), banned
## (how many of a banned class live there, share x 30). A high score passes it (up to rules.max_laws), a law whose
## score falls low is repealed. The lord's traits tilt it: ambition (war), honor (crime, banned), greed (poor).
##
## A faction's "refuses": [law ids] are never passed there (a shrine domain never bans its own priests).
## Data "laws": { id: { tax, recruit, crime, unrest, happy, flows, bans, wants: { situation: weight }, opposes } }

const TRAIT_OF := { "war": "ambition", "crime": "honor", "poor": "greed", "banned": "honor" }


func setup() -> void:
	s.laws = {}
	for f: String in data.get("factions", {}):
		var list: Array = data.factions[f].get("laws", [])
		if not list.is_empty():
			s.laws[f] = list.duplicate()


func _defs() -> Dictionary:
	return data.get("laws", {})


func laws_of(f: String) -> Array:
	return s.laws.get(f, [])


func has_law(f: String, id: String) -> bool:
	return laws_of(f).has(id)


## A number every law of the faction scales (tax, recruit, crime) or adds to (unrest). default: with no law.
func value(f: String, key: String, default := 0.0) -> float:
	var v := default
	for id: String in laws_of(f):
		var d: Dictionary = _defs().get(id, {})
		if not d.has(key):
			continue
		if default == 0.0:
			v += float(d[key])
		else:
			v *= float(d[key])
	return v


func happy_delta(f: String, cls: String) -> float:
	var v := 0.0
	for id: String in laws_of(f):
		v += float(_defs().get(id, {}).get("happy", {}).get(cls, 0.0))
	return v


func flows(f: String) -> Dictionary:
	var out := {}
	for id: String in laws_of(f):
		var fl: Dictionary = _defs().get(id, {}).get("flows", {})
		for from: String in fl:
			if not out.has(from):
				out[from] = {}
			for to: String in fl[from]:
				out[from][to] = float(out[from].get(to, 0.0)) + float(fl[from][to])
	return out


func has_ban(f: String, what: String) -> bool:
	for id: String in laws_of(f):
		if _defs().get(id, {}).get("bans", []).has(what):
			return true
	return false


## How things stand for a faction, each about 0..1 (what laws "want").
func situation(f: String) -> Dictionary:
	var towns := w.factions.settlements_of(f)
	var crime := 0.0
	var unrest := 0.0
	var treasury := 0.0
	var pop := 0.0
	var by_class := {}
	for p: String in towns:
		crime += w.people.crime(p)
		unrest += float(s.settlements[p].unrest)
		treasury += w.coins(s.settlements[p].treasury)
		for c: String in s.people.get(p, {}).get("pop", {}):
			by_class[c] = float(by_class.get(c, 0.0)) + float(s.people[p].pop[c])
			pop += float(s.people[p].pop[c])
	var n := maxf(1.0, towns.size())
	var at_war := w.factions.at_war(f)
	var out := { "war": 1.0 if at_war else 0.0, "peace": 0.0 if at_war else 1.0, "crime": crime / n, "unrest": unrest / n,
		"poor": clampf(1.0 - treasury / n / 500.0, 0.0, 1.0), "masterless": 0.0, "banned": 0.0 }
	for c: String in by_class:
		var cd: Dictionary = data.get("people", {}).get("classes", {}).get(c, {})
		if cd.has("band"):
			out.masterless = maxf(float(out.masterless), clampf(float(by_class[c]) / maxf(1.0, pop) * 10.0, 0.0, 1.0))
		if cd.has("banned_by"):
			out.banned = maxf(float(out.banned), clampf(float(by_class[c]) / maxf(1.0, pop) * 30.0, 0.0, 1.0))
	return out


func daily() -> void:
	var every := int(w.rule("law_every", 30))
	if _defs().is_empty() or every <= 0 or w.day() % every != every - 1:
		return
	for f: String in s.factions:
		if w.factions.kind(f) == "kingdom" and s.factions[f].alive and not w.factions.settlements_of(f).is_empty():
			_decide(f)


func _score(f: String, id: String, sit: Dictionary) -> float:
	var lord := w.agents.agent(w.agents.lord_of(f))
	var score := 0.0
	var wants: Dictionary = _defs()[id].get("wants", {})
	for k: String in wants:
		var tilt := 1.0
		if TRAIT_OF.has(k) and not lord.is_empty():
			tilt = 0.5 + float(lord.traits.get(TRAIT_OF[k], 0.5))
		score += float(wants[k]) * float(sit.get(k, 0.0)) * tilt
	return score


func _decide(f: String) -> void:
	var sit := situation(f)
	var mine: Array = s.laws.get(f, []).duplicate()
	# Repeal the law that fits worst, if it fits badly.
	var worst := ""
	var worst_score := float(w.rule("law_repeal_below", -0.3))
	for id: String in mine:
		if _defs().has(id):
			var sc := _score(f, id, sit) + float(_defs()[id].get("keep", 0.0))
			if sc < worst_score:
				worst = id
				worst_score = sc
	if worst != "":
		mine.erase(worst)
		s.laws[f] = mine
		w.event("law_repealed", _seat(f), "%s repeals %s" % [f, worst], { "faction": f, "law": worst })
		return
	if mine.size() >= int(w.rule("max_laws", 4)):
		return
	var best := ""
	var best_score := float(w.rule("law_pass_above", 0.6))
	for id: String in _defs():
		if mine.has(id) or w.factions.fdata(f).get("refuses", []).has(id):
			continue
		if not w._gates.is_empty() and not w.allows("pass_law", { "faction": f, "law": id, "forced": false }):
			continue
		var sc := _score(f, id, sit) + w.rng.randf_range(-0.1, 0.1)
		if sc > best_score:
			best = id
			best_score = sc
	if best == "":
		return
	for other in _defs()[best].get("opposes", []):
		mine.erase(other)
	mine.append(best)
	s.laws[f] = mine
	w.event("law_passed", _seat(f), "%s passes %s" % [f, best], { "faction": f, "law": best, "major": true, "_because": "needed" })


## Puts a law in force now (history, fate or the game), dropping the laws it opposes.
func enact(f: String, id: String, text := "") -> void:
	var mine: Array = s.laws.get(f, []).duplicate()
	if mine.has(id):
		return
	if not w.allows("pass_law", { "faction": f, "law": id, "forced": true }):
		return
	for other in _defs().get(id, {}).get("opposes", []):
		mine.erase(other)
	mine.append(id)
	s.laws[f] = mine
	w.event("law_passed", _seat(f), text if text != "" else "%s passes %s" % [f, id], { "faction": f, "law": id, "major": true, "_because": "decreed" })


func repeal(f: String, id: String) -> void:
	if has_law(f, id):
		s.laws[f] = laws_of(f).filter(func(x): return x != id)
		w.event("law_repealed", _seat(f), "%s repeals %s" % [f, id], { "faction": f, "law": id })


func _seat(f: String) -> String:
	var seat: String = w.factions.fdata(f).get("seat", "")
	if seat == "" or not s.settlements.has(seat):
		var towns := w.factions.settlements_of(f)
		seat = towns[0] if not towns.is_empty() else ""
	return seat
