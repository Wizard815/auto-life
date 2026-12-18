class_name LifeOffline
extends RefCounted
## Characters that keep going while their player is away (OpenBlood owner S8-S25, 2026-12-06: "like rust where u
## just go to sleep but can set guy to go into ai mode to do tasks and works or walk"). Generic: any game with
## players and places. The game owns the people and their money; this keeps, per owner (a player's character key):
## - the orders card they set (LifeOrders), with presets from the game's data;
## - the places they know: they only know what their player's map knows (owner S24);
## - their sleep point (home), and their tools' durability (owner S20: tools wear, and can be repaired);
## - while they're away, an offline record that run() moves along hour by hour.
## When the player comes back, come_back() hands the game what happened: money earned or spent, where they are now,
## and events for a "while you were away" note.
##
## config: { "jobs": {...}, "rules": {...}, "presets": [{ id, label, job, lines }], "default_limits": {...},
##   "shift_hours": n, "limit_steps": { "health": [...], ... } } (see LifeOrders for jobs and rules).
## The game supplies: hours: Callable(from, to) -> travel hours (INF: no way); links: Callable(place) -> [places];
## safe: [places] where a character can sell, repair and sleep safely (towns); danger: optional
## Callable(place) -> multiplier on a job's danger (the living world: a lair nearby, a war).

var config: Dictionary
var hours: Callable
var links: Callable
var danger: Callable
var safe: Array = []
var rng := LifeRng.new()
## Owner -> orders card.
var cards: Dictionary = {}
## Owner -> [places it knows].
var known: Dictionary = {}
## Owner -> its sleep point.
var homes: Dictionary = {}
## Owner -> { tool id: durability 0..1 }.
var tools: Dictionary = {}
## Owner -> offline record (LifeOrders), with "card" (the card it runs) and "events".
var records: Dictionary = {}
var _part_hour := 0.0


func _init(config_in: Dictionary) -> void:
	config = config_in


func preset(id: String) -> Dictionary:
	for p: Dictionary in config.presets:
		if p.id == id:
			return p
	return config.presets[0]


## A card from a preset, keeping the limits, endpoint and target of the old card.
func make_card(preset_id: String, old: Dictionary = {}) -> Dictionary:
	var p := preset(preset_id)
	return {
		"preset": p.id, "job": p.job, "lines": p.lines.duplicate(true),
		"limits": old.get("limits", config.default_limits).duplicate(),
		"endpoint": old.get("endpoint", { "kind": "nearest_safe" }).duplicate(),
		"target": old.get("target", ""), "shift_hours": float(config.shift_hours),
	}


func card_of(owner: String) -> Dictionary:
	if not cards.has(owner):
		cards[owner] = make_card(config.presets[0].id)
	return cards[owner]


## Sets an owner's card. Returns why not, or "".
func set_card(owner: String, card: Dictionary) -> String:
	var problem := LifeOrders.validate(card, config.jobs)
	if problem == "":
		cards[owner] = card
	return problem


## Steps a limit to the next value on the game's list (wrapping round).
func next_limit(owner: String, which: String) -> float:
	var card := card_of(owner)
	var steps: Array = config.limit_steps[which]
	var now := float(card.limits.get(which, steps[0]))
	var i := 0
	while i < steps.size() and float(steps[i]) <= now + 0.0001:
		i += 1
	card.limits[which] = float(steps[i % steps.size()])
	return card.limits[which]


# --- What a character knows -------------------------------------------------------

## A new character knows its start place, the places linked to it, and extra places (its class or background,
## owner S24). Its home is the start place. Nothing changes for one that already knows places.
func ensure_known(owner: String, start: String, extra: Array = []) -> void:
	if known.has(owner):
		return
	known[owner] = []
	homes[owner] = start
	learn(owner, start)
	for place: String in extra:
		if not known[owner].has(place):
			known[owner].append(place)


## Being somewhere: the place and the places linked to it (its roads are in sight).
func learn(owner: String, place: String) -> void:
	if not known.has(owner):
		known[owner] = []
	for p: String in [place] + (links.call(place) as Array if links.is_valid() else []):
		if not known[owner].has(p):
			known[owner].append(p)


func knows(owner: String, place: String) -> bool:
	return known.get(owner, []).has(place)


func tool_of(owner: String, tool: String) -> float:
	return float(tools.get(owner, {}).get(tool, 1.0))


# --- Going offline and coming back ----------------------------------------------

## The player logs off at a place. health: 0..1. follow_only: the character goes along with its party (a party on
## the road, or a follower card): no job runs, the game moves it with the party.
func go_offline(owner: String, place: String, health: float, follow_only := false) -> Dictionary:
	var card := card_of(owner).duplicate(true)
	var job: Dictionary = config.jobs.get(card.job, {})
	var tool := str(job.get("tool", ""))
	var rec := {
		"card": card, "phase": "asleep" if card.lines.is_empty() else "work", "at": place, "work_at": place, "dest": place,
		"hours_left": 0.0, "health": clampf(health, 0.0, 1.0), "tool": tool_of(owner, tool) if tool != "" else -1.0,
		"haul": 0.0, "weight": 0.0, "shift": 0.0, "money": 0, "want": "", "safe_here": safe.has(place),
		"follow": follow_only or card.lines.any(func(l: Dictionary) -> bool: return l.then == "follow"), "events": [], "hours": 0, "shown": false,
	}
	records[owner] = rec
	learn(owner, place)
	# A travel card sets off at once (on the move it's almost unkillable, owner S8).
	if rec.phase == "work" and not rec.follow and LifeOrders.decide(card, { "health": rec.health, "weight": 0.0, "tool": rec.tool, "attacked": false, "shift": 0.0 }) == "travel":
		LifeOrders.set_off(card, rec, _world_for(owner, rec))
	return rec


## The game shows this character in the world as a body (or stops showing it).
func set_shown(owner: String, shown: bool) -> void:
	if records.has(owner):
		records[owner].shown = shown


## A real hit on the body in the world: share of its health lost. Travelling it can't drop below travel_floor
## (owner S8). Killed, it follows the soft offline death (S10) and wakes at its sleep point. Returns true if killed.
func hurt(owner: String, share: float) -> bool:
	if not records.has(owner):
		return false
	var rec: Dictionary = records[owner]
	var floor := float(config.rules.travel_floor) if str(rec.phase) in ["travel", "going", "back"] else 0.0
	rec.health = maxf(float(rec.health) - share, floor)
	if float(rec.health) > 0.0:
		return false
	var events := []
	LifeOrders.die(rec, config.rules, events, int(rec.hours))
	rec.events.append_array(events)
	rec.at = homes.get(owner, rec.at)
	rec.safe_here = safe.has(str(rec.at))
	rec.shown = false
	return true


func is_away(owner: String) -> bool:
	return records.has(owner)


## Runs every offline character for some world days (whole hours run; the rest waits for the next call).
func advance_days(days: float) -> void:
	_part_hour += days * 24.0
	var whole := int(floor(_part_hour))
	if whole <= 0:
		return
	_part_hour -= whole
	advance(whole)


func advance(hour_count: int) -> void:
	for owner: String in records:
		var rec: Dictionary = records[owner]
		if rec.follow:
			rec.hours = int(rec.hours) + hour_count
			continue
		var world := _world_for(owner, rec)
		var events := LifeOrders.run(rec.card, rec, hour_count, world, rng)
		for e: Dictionary in events:
			e.hour = int(e.hour) + int(rec.hours)
		rec.events.append_array(events)
		rec.hours = int(rec.hours) + hour_count
		learn(owner, str(rec.at))


func _world_for(owner: String, rec: Dictionary) -> Dictionary:
	var jobs: Dictionary = config.jobs
	if danger.is_valid():
		jobs = config.jobs.duplicate(true)
		var job: Dictionary = jobs.get(rec.card.job, {})
		job.danger_per_hour = float(job.get("danger_per_hour", 0.0)) * float(danger.call(str(rec.at)))
	return { "jobs": jobs, "rules": config.rules, "known": known.get(owner, []), "safe": safe,
		"home": homes.get(owner, str(rec.at)), "hours": hours }


## The player is back: what happened. { "hours", "place", "health", "money", "money_units", "follow", "events" }.
## money: earned minus spent in whole coins (rounded half to even); money_units: exactly, in units (rules.money_scale,
## default 100 per coin; docs/19-dice-and-money.md).
## Tool wear is kept here; money and moving the character are the game's.
func come_back(owner: String) -> Dictionary:
	if not records.has(owner):
		return {}
	var rec: Dictionary = records[owner]
	records.erase(owner)
	var tool := str(config.jobs.get(rec.card.job, {}).get("tool", ""))
	if tool != "":
		if not tools.has(owner):
			tools[owner] = {}
		tools[owner][tool] = float(rec.tool)
	return { "hours": int(rec.hours), "place": str(rec.at), "health": float(rec.health), "money": LifeWorld.units_of(float(rec.money) / float(_scale()), 1), "money_units": int(rec.money),
		"follow": bool(rec.follow), "events": rec.events }


func _scale() -> int:
	return maxi(1, int(config.get("rules", {}).get("money_scale", 100)))


# --- Saves ----------------------------------------------------------------------

func to_dict() -> Dictionary:
	return { "cards": cards.duplicate(true), "known": known.duplicate(true), "homes": homes.duplicate(),
		"tools": tools.duplicate(true), "records": records.duplicate(true), "part_hour": _part_hour, "rng_state": str(rng.state),
		"rng_seed": str(rng.seed), "rng_stream": str(rng.stream), "rng_kind": "pcg32",
		"money_units": true }


func from_dict(state: Dictionary) -> void:
	cards = state.get("cards", {}).duplicate(true)
	known = state.get("known", {}).duplicate(true)
	homes = state.get("homes", {}).duplicate()
	tools = state.get("tools", {}).duplicate(true)
	records = state.get("records", {}).duplicate(true)
	for owner: String in records:
		records[owner].hours = int(records[owner].get("hours", 0))
		records[owner].follow = bool(records[owner].get("follow", false))
		records[owner].safe_here = bool(records[owner].get("safe_here", false))
		# Money is kept in units; an old save (no money_units) held float coins: converted once.
		var m := float(records[owner].get("money", 0))
		records[owner].money = int(m) if state.get("money_units", false) else LifeWorld.units_of(m, _scale())
		# Bodies aren't in a freshly loaded world until the game shows them again.
		records[owner].shown = false
	_part_hour = float(state.get("part_hour", 0.0))
	if state.has("rng_state"):
		LifeWorld.load_rng(rng, state)   # an old save (Godot's generator) starts a new sequence from its old state
