class_name LifeItems
extends LifeModule
## Notable items (a famous blade, a charm): tracked one by one, each with an owner and a history. Ordinary goods
## stay counts in markets; only items worth a story are objects (Dwarf Fortress artifacts).
##   made     a town that makes a kind's "made_with" good, or a named person of its "made_by_class", sometimes makes
##            one (chance per look). It goes to the best named person there whose role is in "to_roles"
##            (most fame), or to the town's lord.
##   carried  the owner's power goes up by the item's "power" while they hold it.
##   passed   on death to the heir (LifePeople), else left where they fell; a beaten owner's item is taken by
##            whoever beat them (a faction keeps it as plunder).
## Data "items": { max, kinds: { id: { made_with, made_by_class, chance, to_roles, power, magic } } }


func setup() -> void:
	s.items = {}
	s.items_next = 1


func _kinds() -> Dictionary:
	return data.get("items", {}).get("kinds", {})


func of(owner: String) -> Array:
	return s.items.values().filter(func(it): return it.owner == owner)


var _owners_day := -1
var _owners := {}


## Does this person hold any notable item? (A set worked out once a day, for checks over many people.)
func holds_any(owner: String) -> bool:
	var day := int(s.hour) / 24
	if _owners_day != day:
		_owners_day = day
		_owners = {}
		for it: Dictionary in s.items.values():
			_owners[it.owner] = true
	return _owners.has(owner)


func item(id: String) -> Dictionary:
	return s.items.get(id, {})


## Called by LifePeople once per town look.
func look(p: String, every: int) -> void:
	if _kinds().is_empty() or s.items.size() >= int(data.get("items", {}).get("max", 200)):
		return
	var dt := every / 365.0
	for k: String in _kinds():
		var kd: Dictionary = _kinds()[k]
		var chance := float(kd.get("chance", 0.1)) * dt
		if kd.has("made_with"):
			if not _makes(p, kd.made_with):
				continue
		elif kd.has("made_by_class"):
			var makers: Array = w.people.notables_at(p).filter(func(id): return w.agents.agent(id).get("class", "") == kd.made_by_class)
			if makers.is_empty():
				continue
			chance *= makers.size()
		else:
			continue
		if w.rng.randf() < chance:
			make(k, p)


func _makes(p: String, good: String) -> bool:
	var md: Dictionary = data.get("markets", {}).get(p, {})
	if md.get("produce", {}).has(good):
		return true
	for ws: Dictionary in md.get("workshops", []):
		if ws.get("out", {}).has(good):
			return true
	return false


func make(kind: String, p: String) -> Dictionary:
	var kd: Dictionary = _kinds()[kind]
	var id := "%s_%d" % [kind, int(s.items_next)]
	s.items_next = int(s.items_next) + 1
	var it := { "id": id, "kind": kind, "name": "PLACEHOLDER %s %d" % [kind, int(s.items_next) - 1], "owner": "", "place": p,
		"made": w.date_string(), "made_at": p, "magic": kd.get("magic", false), "history": [] }
	s.items[id] = it
	_note(it, "made in " + p)
	var best := {}
	for aid: String in w.people.notables_at(p):
		var a := w.agents.agent(aid)
		if kd.get("to_roles", []).has(a.role) and (best.is_empty() or float(a.fame) > float(best.fame)):
			best = a
	if best.is_empty():
		var lord := w.agents.agent(w.agents.lord_of(s.settlements.get(p, {}).get("owner", "")))
		if not lord.is_empty() and lord.state != "dead":
			best = lord
	if not best.is_empty():
		give(id, best.id)
	w.event("item_made", p, "%s is made in %s" % [it.name, p], { "item": id })
	return it


func give(id: String, to: String) -> void:
	var it: Dictionary = s.items[id]
	var power := float(_kinds().get(it.kind, {}).get("power", 0.0))
	var old := w.agents.agent(it.owner)
	if not old.is_empty():
		old.power = maxf(1.0, float(old.power) - power)
	it.owner = to
	var a := w.agents.agent(to)
	if not a.is_empty():
		a.power = float(a.power) + power
		it.place = a.at
		_note(it, "held by " + a.get("name", to))
	else:
		_note(it, "taken by " + to)


## Owner died: to the heir, else it lies where they fell.
func on_death(a: Dictionary, heir: String) -> void:
	for it: Dictionary in of(a.id):
		if heir != "" and w.agents.alive(heir):
			give(it.id, heir)
		else:
			it.owner = ""
			it.place = a.at
			_note(it, "lost at " + a.at)


## Owner beaten in a fight: the winner (a faction or a named person) takes it.
func loot(owner: String, by: String) -> void:
	for it: Dictionary in of(owner):
		give(it.id, by)
		w.event("item_taken", it.place, "%s takes %s" % [by, it.name], { "item": it.id })


func _note(it: Dictionary, text: String) -> void:
	it.history.append("%s: %s" % [w.date_string(), text])
	if it.history.size() > 20:
		it.history.pop_front()
