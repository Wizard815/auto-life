class_name LifeStates
extends LifeModule
## Timed states of towns and sides (owner 2026-12-10, research report #7; the Elite Dangerous background sim's states):
## a town or a faction can be in a state (a famine, a boom, unrest, war weariness...), each going pending -> active ->
## recovering -> over, each phase for a number of days. A state starts after an event ("triggers"), when a weekly check
## finds its conditions true ("checks"), or when the game starts it (start()). While active (and, weaker, while
## recovering) it changes the world through a few effects: what a town makes ("produce", x), its unrest a day
## ("unrest", +), a side's wish for war ("war_chance", x); happenings can require a state ("requires": { "state": id }).
##
## Data "states": {
##   kinds: { <state>: { target: "town" | "faction", pending: 3, active: 30, recovering: 15 (days),
##     effects: { produce: 0.8, unrest: 0.01, war_chance: 1.5 }, recovering_effects: { ... } (default: half way to none),
##     again_after: 0 (days before the same state can start again on the same target) } },
##   triggers: [{ on: <event kind>, state, target: "place" | "faction" | "a" | "b" | "from" | "both" (a and b),
##     chance: 1.0 }],
##   checks: [{ state, when: { staple_above, staple_below, unrest_above, unrest_below, at_war, ruined, besieged },
##     chance: 0.3 (a week) }] }
## API: start(target, state, why), end(target, state), has(target, state, phase := ""), phase(target, state),
##   states_of(target), factor(target, key) (1.0 without a state that changes it), add(target, key).
## Events "state" with { state, phase: pending | active | recovering | over, target } (and the because of what started
## it). Words come from the game: the event text is the ids.

func _cfg() -> Dictionary:
	return data.get("states", {})


func on() -> bool:
	return not _cfg().get("kinds", {}).is_empty()


func _kind(state: String) -> Dictionary:
	return _cfg().get("kinds", {}).get(state, {})


func setup() -> void:
	if on():
		s.states = {}
		s.states_last = {}
		if not _cfg().get("triggers", []).is_empty() and not w.event_added.is_connected(_on_event):
			w.event_added.connect(_on_event)


func loaded() -> void:
	if on() and not _cfg().get("triggers", []).is_empty() and not w.event_added.is_connected(_on_event):
		w.event_added.connect(_on_event)


func _list(target: String) -> Array:
	if not s.has("states"):
		s.states = {}
	if not s.states.has(target):
		s.states[target] = []
	return s.states[target]


# --- Reading ---------------------------------------------------------------------------------

func states_of(target: String) -> Array:
	return s.get("states", {}).get(target, [])


func phase(target: String, state: String) -> String:
	for x: Dictionary in states_of(target):
		if x.state == state:
			return str(x.phase)
	return ""


func has(target: String, state: String, in_phase := "") -> bool:
	var p := phase(target, state)
	return p != "" and (in_phase == "" or p == in_phase)


## The product of the states' multipliers for this key on this target (1.0 when none change it).
func factor(target: String, key: String) -> float:
	var out := 1.0
	for x: Dictionary in states_of(target):
		var v: Variant = _effect(x, key)
		if v != null:
			out *= float(v)
	return out


## The sum of the states' additions for this key on this target (0 when none).
func add(target: String, key: String) -> float:
	var out := 0.0
	for x: Dictionary in states_of(target):
		var v: Variant = _effect(x, key)
		if v != null:
			out += float(v)
	return out


func _effect(x: Dictionary, key: String) -> Variant:
	var k := _kind(str(x.state))
	if x.phase == "active":
		return k.get("effects", {}).get(key, null)
	if x.phase == "recovering":
		var rec: Dictionary = k.get("recovering_effects", {})
		if rec.has(key):
			return rec[key]
		var full: Variant = k.get("effects", {}).get(key, null)
		if full == null:
			return null
		# Half way back to none: a multiplier half way to 1, an addition halved.
		return (float(full) + 1.0) * 0.5 if key in ["produce", "war_chance"] else float(full) * 0.5
	return null


# --- Changing ---------------------------------------------------------------------------------

## Starts a state on a town or faction (pending first). False if it is already on, or too soon after the last one.
func start(target: String, state: String, why := "") -> bool:
	var k := _kind(state)
	if k.is_empty() or target == "" or has(target, state):
		return false
	var last_key := target + "|" + state
	if w.day() - int(s.get("states_last", {}).get(last_key, -99999)) < int(k.get("again_after", 0)):
		return false
	var first := "pending" if int(k.get("pending", 0)) > 0 else "active"
	_list(target).append({ "state": state, "phase": first, "day": w.day(), "why": why })
	_tell(target, state, first, why)
	return true


func end(target: String, state: String) -> void:
	var l := _list(target)
	for i in range(l.size() - 1, -1, -1):
		if l[i].state == state:
			l.remove_at(i)
			_over(target, state, "ended")


func _over(target: String, state: String, why: String) -> void:
	if not s.has("states_last"):
		s.states_last = {}
	s.states_last[target + "|" + state] = w.day()
	_tell(target, state, "over", why)


func _tell(target: String, state: String, ph: String, why: String) -> void:
	var place := target if s.get("settlements", {}).has(target) else str(w.factions.fdata(target).get("seat", ""))
	w.event("state", place, "%s: %s (%s)" % [target, state, ph], { "state": state, "phase": ph, "target": target, "_because": why })


## After an event: the triggers that match start their state on the target they name.
func _on_event(e: Dictionary) -> void:
	if e.kind == "state":
		return
	for tr: Dictionary in _cfg().get("triggers", []):
		if str(tr.get("on", "")) != e.kind:
			continue
		if w.rng.randf() >= float(tr.get("chance", 1.0)):
			continue
		var tk := str(tr.get("target", "place"))
		var targets: Array = [e.get("a", ""), e.get("b", "")] if tk == "both" else [e.get(tk, "")]
		for t: Variant in targets:
			if str(t) != "":
				start(str(t), str(tr.state), "on:" + str(e.kind))


# --- The day ---------------------------------------------------------------------------------

func daily() -> void:
	if not on() or not s.has("states"):
		return
	var day := w.day()
	# Phases move on by their days.
	for target: String in s.states.keys():
		var l: Array = s.states[target]
		for i in range(l.size() - 1, -1, -1):
			var x: Dictionary = l[i]
			var k := _kind(str(x.state))
			var length := int(k.get(str(x.phase), 0))
			if day - int(x.day) < length:
				continue
			var nxt: String = { "pending": "active", "active": "recovering", "recovering": "over" }.get(str(x.phase), "over")
			if nxt == "recovering" and int(k.get("recovering", 0)) <= 0:
				nxt = "over"
			if nxt == "over":
				l.remove_at(i)
				_over(target, str(x.state), "time")
			else:
				x.phase = nxt
				x.day = day
				_tell(target, str(x.state), nxt, "time")
		if l.is_empty():
			s.states.erase(target)
	# Unrest the states add, a day.
	for target: String in s.states:
		if s.get("settlements", {}).has(target):
			var u := add(target, "unrest")
			if u != 0.0:
				var st: Dictionary = s.settlements[target]
				st.unrest = clampf(float(st.unrest) + u, 0.0, 1.0)
	# Weekly checks.
	if day % 7 == 5:
		for c: Dictionary in _cfg().get("checks", []):
			var state := str(c.get("state", ""))
			var target_kind := str(_kind(state).get("target", "town"))
			var pool: Array = s.get("settlements", {}).keys() if target_kind == "town" else s.get("factions", {}).keys()
			for t: String in pool:
				if not has(t, state) and _when(t, target_kind, c.get("when", {})) and w.rng.randf() < float(c.get("chance", 0.3)):
					start(t, state, "check:" + ",".join(c.get("when", {}).keys()))


func _when(t: String, target_kind: String, wh: Dictionary) -> bool:
	if target_kind == "faction":
		if wh.has("at_war") and w.factions.at_war(t) != bool(wh.at_war):
			return false
		return true
	var st: Dictionary = s.settlements[t]
	if wh.has("unrest_above") and float(st.unrest) <= float(wh.unrest_above):
		return false
	if wh.has("unrest_below") and float(st.unrest) >= float(wh.unrest_below):
		return false
	if wh.has("ruined") and w.factions.is_ruined(t) != bool(wh.ruined):
		return false
	if wh.has("besieged") and (str(st.get("besieged_by", "")) != "") != bool(wh.besieged):
		return false
	if wh.has("at_war") and w.factions.at_war(str(st.owner)) != bool(wh.at_war):
		return false
	if wh.has("staple_above") or wh.has("staple_below"):
		var staple := str(data.get("people", {}).get("staple", ""))
		if staple == "" or not w.economy.has_market(t):
			return false
		var ratio := w.economy.price(t, staple) / maxf(0.01, w.economy.base_price(staple))
		if wh.has("staple_above") and ratio <= float(wh.staple_above):
			return false
		if wh.has("staple_below") and ratio >= float(wh.staple_below):
			return false
	return true
