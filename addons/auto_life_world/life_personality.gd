class_name LifePersonality
extends LifeModule
## Personality (owner, 2026-12-09, L43: "general personality traits like from the Sims", plus talkative, honest/liar,
## pious, kind/cruel, curious, proud). The core traits (greed, bravery, loyalty, honor, ambition: numbers 0..1) drive
## decisions; personality is a few named traits per person that colour them: a cheerful, talkative liar.
##
## With data "personality", everyone named gets "count" traits from the list (weighted, never two opposites), and a
## child may take after its parents. Each trait may carry effects, all optional:
##   shift: { <core trait>: n }      nudges the core traits (a hot-headed person is braver and less honorable)
##   likes: [event kinds]            stories they love to hear and tell (LifeGossip liking)
##   gossip: { per_trip: n, lie: x, boast: x }   how they tell: more news per trip, more drift (a liar 2.0, an
##                                    honest person 0.3), their own deeds told hotter
##   claim: x                        how much they are tempted to claim a nameless deed as their own (impostors)
## People who share traits like each other a little; opposites less (chemistry, used when people meet).
## Data "personality": { count: 3, inherit: 0.4 (chance a child takes each parent trait), chemistry: { same: 4,
##   opposite: -6 }, traits: [{ id, label, opposite, weight, classes: { <class>: weight }, shift, likes, gossip, claim }] }
## API: of(a) -> [ids], has(a, id), label(id), sum(a, group, key), chemistry(a, b), give(a), inherit(child, p1, p2).
## Words: labels come from the data (PLACEHOLDER in the demo worlds).


func _cfg() -> Dictionary:
	return data.get("personality", {})


func on() -> bool:
	return not _cfg().get("traits", []).is_empty()


var _by_id := {}


func _trait(id: String) -> Dictionary:
	if _by_id.is_empty():
		for t: Dictionary in _cfg().get("traits", []):
			_by_id[t.id] = t
	return _by_id.get(id, {})


func of(a: Dictionary) -> Array:
	return a.get("personality", [])


func has(a: Dictionary, id: String) -> bool:
	return of(a).has(id)


func label(id: String) -> String:
	return str(_trait(id).get("label", id))


## The sum of one effect over a person's traits: sum(a, "gossip", "per_trip"). For "claim", group is the key itself.
func sum(a: Dictionary, group: String, key := "", def := 0.0) -> float:
	var out := 0.0
	var found := false
	for id: String in of(a):
		var t := _trait(id)
		var v: Variant = t.get(group, null) if key == "" else t.get(group, {}).get(key, null)
		if v != null:
			out += float(v)
			found = true
	return out if found else def


## A product of one effect (for multipliers such as "lie": a liar 2.0 and an honest person 0.3).
func product(a: Dictionary, group: String, key: String) -> float:
	var out := 1.0
	for id: String in of(a):
		out *= float(_trait(id).get(group, {}).get(key, 1.0))
	return out


## Event kinds this person loves hearing about.
func likes(a: Dictionary, kind: String) -> int:
	var n := 0
	for id: String in of(a):
		if _trait(id).get("likes", []).has(kind):
			n += 1
	return n


## How well two people get on by their personalities (an opinion offset).
func chemistry(a: Dictionary, b: Dictionary) -> float:
	if not on() or a.is_empty() or b.is_empty():
		return 0.0
	var ch: Dictionary = _cfg().get("chemistry", {})
	var out := 0.0
	for id: String in of(a):
		if has(b, id):
			out += float(ch.get("same", 4.0))
		elif has(b, str(_trait(id).get("opposite", ""))):
			out += float(ch.get("opposite", -6.0))
	return out


## Gives a new person their traits (LifeAgents.add_agent; a person given "personality" in the data keeps theirs).
func give(a: Dictionary) -> void:
	if not on() or a.has("personality"):
		return
	a.personality = []
	var n := int(_cfg().get("count", 3))
	for i in n:
		var id := _pick(a)
		if id == "":
			break
		_add(a, id)


func _pick(a: Dictionary) -> String:
	var cls := str(a.get("class", a.get("role", "")))
	var total := 0.0
	var pool := []
	for t: Dictionary in _cfg().get("traits", []):
		if has(a, t.id) or has(a, str(t.get("opposite", ""))):
			continue
		var wt := float(t.get("classes", {}).get(cls, t.get("weight", 1.0)))
		if wt <= 0.0:
			continue
		total += wt
		pool.append([t.id, wt])
	if pool.is_empty():
		return ""
	var roll := w.rng.randf() * total
	for x: Array in pool:
		roll -= float(x[1])
		if roll <= 0.0:
			return x[0]
	return pool[-1][0]


func _add(a: Dictionary, id: String) -> void:
	a.personality.append(id)
	var shift: Dictionary = _trait(id).get("shift", {})
	if not a.has("traits"):
		a.traits = {}
	for k: String in shift:
		a.traits[k] = snappedf(clampf(float(a.traits.get(k, 0.5)) + float(shift[k]), 0.0, 1.0), 0.01)


## A child takes after its parents: each of their traits passes with chance "inherit", replacing a random one.
func inherit(child: Dictionary, p1: Dictionary, p2: Dictionary) -> void:
	if not on() or child.is_empty():
		return
	var chance := float(_cfg().get("inherit", 0.4))
	for p: Dictionary in [p1, p2]:
		for id: String in of(p):
			if has(child, id) or w.rng.randf() >= chance:
				continue
			# Make room: drop its opposite if the child has it, else the last trait given.
			var opp := str(_trait(id).get("opposite", ""))
			if has(child, opp):
				child.personality.erase(opp)
			elif child.personality.size() >= int(_cfg().get("count", 3)):
				child.personality.pop_back()
			_add(child, id)
