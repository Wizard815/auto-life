class_name LifeFate
extends LifeModule
## Fate: events the world is heading for (owner, 2026-12-06: "a fate string where some events are going to happen
## but stuff can change it"). Each fated event has a date, what happens, a rarity TIER and the things it rests on.
##
## Every fated event has a HOLD (1 = certain). When the things it rests on stop being true (its side lost the town,
## its lord died, the war ended), the hold slips a little each check; while they are true it creeps back. A game
## (mostly players) can push it either way with push(). The tier sets how much of any push or slip it shrugs off:
## a common fate turns easily, a golden one (a sword hunt that shuts the caste system) takes a great deal.
## On its date: hold at or above the threshold -> it happens (the actions run, a major event "fate").
## Below -> it is turned aside (a major event "fate_turned": the players changed the course of history).
## When a fate first slips below the threshold there is an "omen" event, so rumours can tell players it wavers.
##
## Data "fate": {
##   tiers: { tier: resist 0..1 }        share of every push and slip ignored (golden 0.95)
##   check_every: 7, slip: 0.1, recover: 0.02, threshold: 0.5
##   events: [{ id, tier, date ("y-m-d") or day, do: action or [actions] (LifeHistory.do_action), text, turned_text,
##              rests_on: [{ alive: f } | { holds: [f, place] } | { lord: [f, agent] } | { agent_alive: id }
##                         | { at_war: [a, b] } | { at_peace: [a, b] } | { has_law: [f, law] }] }] }

signal fated(id: String, happened: bool)


func _cfg() -> Dictionary:
	return data.get("fate", {})


func setup() -> void:
	s.fate = {}
	for e: Dictionary in _cfg().get("events", []):
		s.fate[e.id] = { "hold": 1.0, "state": "waiting", "pushes": [], "omen": false }


func _def(id: String) -> Dictionary:
	for e: Dictionary in _cfg().get("events", []):
		if e.id == id:
			return e
	return {}


func resist(id: String) -> float:
	return float(_cfg().get("tiers", {}).get(_def(id).get("tier", ""), 0.5))


## How sure a fate still is (0..1), or -1 when there is no such fate.
func hold(id: String) -> float:
	return float(s.get("fate", {}).get(id, {}).get("hold", -1.0))


## What a UI or rumour shows: [{ id, tier, date, hold, state, text }].
func fates() -> Array:
	var out := []
	for e: Dictionary in _cfg().get("events", []):
		var f: Dictionary = s.fate.get(e.id, {})
		out.append({ "id": e.id, "tier": e.get("tier", ""), "date": e.get("date", str(e.get("day", ""))), "hold": f.get("hold", 1.0),
			"state": f.get("state", "waiting"), "text": e.get("text", e.id) })
	return out


## A deed that bends fate (a player saves the lord, burns the order, wins the battle). amount < 0 turns it away.
func push(id: String, amount: float, by := "", why := "") -> void:
	if not s.get("fate", {}).has(id) or s.fate[id].state != "waiting":
		return
	var f: Dictionary = s.fate[id]
	f.hold = clampf(float(f.hold) + amount * (1.0 - resist(id)), 0.0, 1.0)
	f.pushes.append({ "day": w.day(), "by": by, "amount": amount, "why": why })
	_omen(id)


func _is_due(e: Dictionary) -> bool:
	if e.has("day"):
		return w.day() >= int(e.day)
	return e.has("date") and str(e.date) <= w.date_string()


func rests(c: Dictionary) -> bool:
	if c.has("alive"):
		return s.factions.get(c.alive, {}).get("alive", false)
	if c.has("holds"):
		return w.factions.owner_of(c.holds[1]) == c.holds[0]
	if c.has("lord"):
		return w.agents.lord_of(c.lord[0]) == c.lord[1]
	if c.has("agent_alive"):
		return w.agents.alive(c.agent_alive)
	if c.has("at_war"):
		return w.factions.enemies_of(c.at_war[0]).has(c.at_war[1])
	if c.has("at_peace"):
		return not w.factions.enemies_of(c.at_peace[0]).has(c.at_peace[1])
	if c.has("has_law"):
		return w.laws.has_law(c.has_law[0], c.has_law[1])
	return true


func daily() -> void:
	if _cfg().is_empty():
		return
	if not s.has("fate"):
		setup()
	var check := w.day() % int(_cfg().get("check_every", 7)) == 0
	for e: Dictionary in _cfg().get("events", []):
		var f: Dictionary = s.fate.get(e.id, {})
		if f.is_empty() or f.state != "waiting":
			continue
		if check:
			var r := 1.0 - resist(e.id)
			var broken := 0
			for c: Dictionary in e.get("rests_on", []):
				if not rests(c):
					broken += 1
			if broken > 0:
				f.hold = maxf(0.0, float(f.hold) - float(_cfg().get("slip", 0.1)) * broken * r)
			else:
				f.hold = minf(1.0, float(f.hold) + float(_cfg().get("recover", 0.02)) * r)
			_omen(e.id)
		if _is_due(e):
			_come(e, f)


func _omen(id: String) -> void:
	var f: Dictionary = s.fate[id]
	if not f.omen and float(f.hold) < float(_cfg().get("threshold", 0.5)):
		f.omen = true
		var e := _def(id)
		w.event("omen", e.get("place", ""), "what was fated wavers: %s" % e.get("text", id), { "fate": id, "tier": e.get("tier", "") })


func _come(e: Dictionary, f: Dictionary) -> void:
	if float(f.hold) >= float(_cfg().get("threshold", 0.5)):
		f.state = "done"
		var acts: Array = e.do if e.get("do", {}) is Array else [e.get("do", {})]
		for a: Dictionary in acts:
			if not a.is_empty():
				w.history.do_action(a)
		w.event("fate", e.get("place", ""), e.get("text", e.id), { "fate": e.id, "tier": e.get("tier", ""), "major": true })
		fated.emit(e.id, true)
	else:
		f.state = "turned"
		var by := {}
		for p: Dictionary in f.pushes:
			if float(p.amount) < 0.0 and p.by != "":
				by[p.by] = float(by.get(p.by, 0.0)) - float(p.amount)
		w.event("fate_turned", e.get("place", ""), e.get("turned_text", "fate is turned aside: %s" % e.get("text", e.id)),
			{ "fate": e.id, "tier": e.get("tier", ""), "by": by.keys(), "major": true })
		fated.emit(e.id, false)
