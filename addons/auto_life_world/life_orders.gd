class_name LifeOrders
extends RefCounted
## Orders cards: how a character behaves while its player is away, and later how a companion behaves (OpenBlood owner
## S9-S25, 2026-12-06). Generic: the game names the jobs, presets, places and numbers. This file only knows the
## shapes, the safe menus and the hour-by-hour numbers for a character nobody is watching.
##
## A card is plain data, so it saves and syncs as JSON:
##   { "preset": id, "job": job id,
##     "lines": [{ "if": condition, "then": action }, ...],   first line whose condition holds wins
##     "limits": { "health": 0.4, "weight": 0.9, "tool": 0.1 },   the thresholds the conditions read
##     "endpoint": { "kind": "nearest_safe" | "home" | "place" | "spot", "place": id, "at": [x, y, z] },
##     "target": place id (where a "travel" job goes), "shift_hours": 12 }
## The menus hold only safe things: nothing on them starts a fight (owner S9: PvE only, no killing, defend only).
## A character always defends itself when attacked, whatever the card says.
## Companions (owner S21-S23: NPCs in your group, the same brain) also get COMPANION_CONDITIONS and
## COMPANION_ACTIONS, which let them fight beside their leader. Those only pass validate(..., true), so a sleeper's
## card can never hold them. They are PvE: the game only gives them enemies to hit, never players.
##
## The offline record run() moves along (the game keeps it in its save):
##   { "phase": "work" | "going" | "back" | "travel" | "asleep", "at": place, "work_at": place, "dest": place,
##     "hours_left": float, "health": 0..1, "tool": 0..1 (-1: the job needs none), "haul": units, "weight": 0..1,
##     "shift": hours worked, "money": earned minus spent, "want": why it is heading back, "safe_here": bool,
##     "shown": bool }
## shown: the game has the character in the world as a body right now (a player is near: the online side of the
## S.T.A.L.K.E.R. split), so the dice don't attack it here; the game reports real hits with LifeOffline.hurt().

const CONDITIONS := ["health_below", "weight_above", "tool_below", "attacked", "shift_over", "always"]
const ACTIONS := ["run_back", "defend", "carry_back", "repair", "sell", "work", "guard", "follow", "travel", "sleep"]
const ENDPOINTS := ["nearest_safe", "home", "place", "spot"]
## Up close, next to a leader: is the leader fighting, is an enemy near me, am I far from the leader.
const COMPANION_CONDITIONS := ["leader_fighting", "enemy_near", "far_from_leader"]
## Hit what the leader is fighting; hit the enemy nearest me.
const COMPANION_ACTIONS := ["assist", "fight_near"]
## Actions that send the character to its endpoint, and what it does there.
const GO_BACK := { "run_back": "rest", "carry_back": "sell", "repair": "repair", "sell": "sell", "sleep": "sleep" }


## Why a card can't be used, or "". jobs: the game's job ids. companion: the card drives a companion, so the
## companion lines are allowed too.
static func validate(card: Dictionary, jobs: Dictionary, companion := false) -> String:
	if not jobs.has(card.get("job", "")):
		return "unknown job"
	for line: Dictionary in card.get("lines", []):
		if not (CONDITIONS.has(line.get("if", "")) or companion and COMPANION_CONDITIONS.has(line.get("if", ""))):
			return "unknown condition %s" % line.get("if", "")
		if not (ACTIONS.has(line.get("then", "")) or companion and COMPANION_ACTIONS.has(line.get("then", ""))):
			return "unknown action %s" % line.get("then", "")
	if not ENDPOINTS.has(card.get("endpoint", {}).get("kind", "")):
		return "unknown endpoint"
	return ""


## What the card says to do now. state: { health, weight, tool, attacked, shift } (tool -1: no tool); a
## companion's also has leader_fighting, enemy_near and far_from_leader (missing: false).
static func decide(card: Dictionary, state: Dictionary) -> String:
	for line: Dictionary in card.get("lines", []):
		if _holds(str(line.if), card, state):
			return str(line.then)
	return "sleep"


## One condition of a card's line, for games that run cards as behaviour trees (a condition task per line).
static func holds(condition: String, card: Dictionary, state: Dictionary) -> bool:
	return _holds(condition, card, state)


static func _holds(condition: String, card: Dictionary, state: Dictionary) -> bool:
	var limits: Dictionary = card.get("limits", {})
	match condition:
		"health_below":
			return float(state.health) < float(limits.get("health", 0.0))
		"weight_above":
			return float(state.weight) >= float(limits.get("weight", 1.0))
		"tool_below":
			# A limit of 0 means "work until it breaks".
			return float(state.tool) >= 0.0 and float(state.tool) <= float(limits.get("tool", 0.0))
		"attacked":
			return bool(state.attacked)
		"shift_over":
			return float(state.shift) >= float(card.get("shift_hours", 1e9))
		"always":
			return true
		"leader_fighting", "enemy_near", "far_from_leader":
			return bool(state.get(condition, false))
	return false


## Where the card's endpoint is, from here: a place id ("" when there's nowhere it knows).
## known: places this character knows (it only knows what its player's map knows, owner); safe: safe places
## (towns, shops); home: its sleep point; hours: Callable(from, to) -> travel hours, INF when there's no way.
static func endpoint(card: Dictionary, here: String, known: Array, safe: Array, home: String, hours: Callable) -> String:
	var end: Dictionary = card.get("endpoint", {})
	match str(end.get("kind", "nearest_safe")):
		"home":
			return home
		"place", "spot":
			var place := str(end.get("place", ""))
			return place if known.has(place) else home
		_:
			var best := ""
			var best_hours := INF
			for place: String in known:
				if not safe.has(place):
					continue
				var h: float = hours.call(here, place)
				if h < best_hours:
					best_hours = h
					best = place
			return best if best != "" else home


## Moves an offline character along for some whole hours. Returns events for the "while you were away" note:
## { "hour", "kind": "attacked" | "died" | "limit" | "arrived" | "sold" | "repaired" | "broke" | "asleep"
##   | "back_to_work" | "supplies", ... }.
## world: { "jobs": {id: job}, "rules": {...}, "known": [], "safe": [], "home": place, "hours": Callable }
##   job: { "per_hour", "unit_weight", "unit_value", "wear_per_hour", "danger_per_hour", "wage_per_hour", "tool" }
##   rules: { "capacity", "damage": [min, max], "travel_floor", "death_tool_wear", "repair_cost", "money_scale" (100),
##     "rest_heal_per_hour", "trip_hours", "sleeper_danger_per_hour" }
## rng: a LifeRng (LifeOffline.rng), or anything with the same methods (a Godot RandomNumberGenerator still works).
static func run(card: Dictionary, rec: Dictionary, hours: int, world: Dictionary, rng) -> Array:
	var events := []
	var rules: Dictionary = world.rules
	var job: Dictionary = world.jobs.get(card.get("job", "sleep"), {})
	for h in hours:
		match str(rec.phase):
			"asleep":
				if rec.safe_here:
					rec.health = minf(float(rec.health) + float(rules.rest_heal_per_hour), 1.0)
				elif not rec.get("shown", false) and rng.randf() < float(rules.sleeper_danger_per_hour):
					_attacked(rec, rules, rng, events, h, 0.0)
			"work":
				rec.shift = float(rec.shift) + 1.0
				var attacked: bool = not rec.get("shown", false) and rng.randf() < float(job.get("danger_per_hour", 0.0))
				if attacked:
					_attacked(rec, rules, rng, events, h, 0.0)
					if str(rec.phase) == "asleep":
						continue
				_work_hour(rec, job, rules, events, h)
				var action := decide(card, { "health": rec.health, "weight": rec.weight, "tool": rec.tool, "attacked": attacked, "shift": rec.shift })
				if GO_BACK.has(action):
					events.append({ "hour": h, "kind": "limit", "action": action })
					_head_back(card, rec, GO_BACK[action], world)
				elif action == "travel":
					set_off(card, rec, world)
			"going", "back", "travel":
				if rng.randf() < float(job.get("danger_per_hour", 0.0)) * 0.5:
					# On the move a character is almost unkillable (owner S8): it can't drop below travel_floor.
					_attacked(rec, rules, rng, events, h, float(rules.travel_floor))
				rec.hours_left = float(rec.hours_left) - 1.0
				if float(rec.hours_left) <= 0.0:
					_arrive(card, rec, world, events, h)
	return events


static func _work_hour(rec: Dictionary, job: Dictionary, rules: Dictionary, events: Array, h: int) -> void:
	if float(rec.tool) == 0.0:
		return
	var units := float(job.get("per_hour", 0.0))
	var room := (1.0 - float(rec.weight)) * float(rules.capacity) / maxf(float(job.get("unit_weight", 1.0)), 0.001)
	units = minf(units, maxf(room, 0.0))
	rec.haul = float(rec.haul) + units
	rec.weight = minf(float(rec.weight) + units * float(job.get("unit_weight", 0.0)) / float(rules.capacity), 1.0)
	rec.money = int(rec.money) + LifeWorld.units_of(float(job.get("wage_per_hour", 0.0)), int(rules.get("money_scale", 100)))
	if float(rec.tool) > 0.0:
		rec.tool = maxf(float(rec.tool) - float(job.get("wear_per_hour", 0.0)), 0.0)
		if float(rec.tool) == 0.0:
			events.append({ "hour": h, "kind": "broke" })


## Something attacks: the character defends. floor: it can't drop below this (travelling).
static func _attacked(rec: Dictionary, rules: Dictionary, rng, events: Array, h: int, floor: float) -> void:
	var hurt: float = rng.randf_range(float(rules.damage[0]), float(rules.damage[1]))
	rec.health = maxf(float(rec.health) - hurt, floor)
	events.append({ "hour": h, "kind": "attacked", "hurt": hurt })
	if float(rec.health) <= 0.0:
		die(rec, rules, events, h)


## Dying offline is softer (owner S10): the haul since logging off is lost and the tool wears, nothing else.
## The character then sleeps (the game may move it to its sleep point).
static func die(rec: Dictionary, rules: Dictionary, events: Array, h: int) -> void:
	events.append({ "hour": h, "kind": "died", "lost": rec.haul })
	rec.haul = 0.0
	rec.weight = 0.0
	if float(rec.tool) > 0.0:
		rec.tool = maxf(float(rec.tool) - float(rules.death_tool_wear), 0.0)
	rec.health = 0.25
	rec.phase = "asleep"
	rec.want = ""
	rec.safe_here = false


static func _head_back(card: Dictionary, rec: Dictionary, want: String, world: Dictionary) -> void:
	rec.want = want
	rec.dest = endpoint(card, str(rec.at), world.known, world.safe, str(world.home), world.hours)
	if str(rec.dest) == "":
		rec.dest = str(rec.at)
	rec.hours_left = _hours(world, str(rec.at), str(rec.dest))
	rec.phase = "back"


## A travel card sets off for its target (or its endpoint when it doesn't know the target).
static func set_off(card: Dictionary, rec: Dictionary, world: Dictionary) -> void:
	rec.dest = _travel_target(card, rec, world)
	rec.hours_left = _hours(world, str(rec.at), str(rec.dest))
	rec.phase = "travel"


static func _travel_target(card: Dictionary, rec: Dictionary, world: Dictionary) -> String:
	var target := str(card.get("target", ""))
	if world.known.has(target):
		return target
	return endpoint(card, str(rec.at), world.known, world.safe, str(world.home), world.hours)


## Travel hours between two places; the same place is a short walk from the work spot (rules.trip_hours).
static func _hours(world: Dictionary, from: String, to: String) -> float:
	if from == to:
		return float(world.rules.trip_hours)
	var h: float = world.hours.call(from, to)
	return h if h < INF else float(world.rules.trip_hours)


static func _arrive(card: Dictionary, rec: Dictionary, world: Dictionary, events: Array, h: int) -> void:
	var job: Dictionary = world.jobs.get(card.get("job", "sleep"), {})
	var rules: Dictionary = world.rules
	rec.at = rec.dest
	rec.safe_here = world.safe.has(str(rec.at))
	events.append({ "hour": h, "kind": "arrived", "place": rec.at })
	if str(rec.phase) == "going":
		rec.phase = "work"
		events.append({ "hour": h, "kind": "back_to_work" })
		return
	if str(rec.phase) == "travel":
		rec.phase = "asleep"
		events.append({ "hour": h, "kind": "asleep", "place": rec.at })
		return
	if rec.safe_here and float(rec.haul) > 0.0:
		var worth := float(rec.haul) * float(job.get("unit_value", 0.0))
		rec.money = int(rec.money) + LifeWorld.units_of(worth, int(rules.get("money_scale", 100)))
		events.append({ "hour": h, "kind": "sold", "units": rec.haul, "worth": worth })
		rec.haul = 0.0
		rec.weight = 0.0
	if str(card.get("job", "")) == "sell" and rec.safe_here:
		events.append({ "hour": h, "kind": "supplies" })
	var repaired := false
	if rec.safe_here and float(rec.tool) >= 0.0 and (str(rec.want) == "repair" or float(rec.tool) <= float(card.get("limits", {}).get("tool", 0.0))) and _has_line(card, "repair"):
		rec.tool = 1.0
		rec.money = int(rec.money) - LifeWorld.units_of(float(rules.repair_cost), int(rules.get("money_scale", 100)))
		repaired = true
		events.append({ "hour": h, "kind": "repaired", "cost": rules.repair_cost })
	var broken := float(rec.tool) == 0.0 and not repaired
	var shift_over := float(rec.shift) >= float(card.get("shift_hours", 1e9))
	if str(rec.want) in ["rest", "sleep"] or broken or shift_over or str(card.get("job", "")) == "sell" or not rec.safe_here:
		# The job is over for now: bed at the endpoint (the sleep point, owner).
		rec.phase = "asleep"
		events.append({ "hour": h, "kind": "asleep", "place": rec.at })
	else:
		rec.dest = rec.work_at
		rec.hours_left = _hours(world, str(rec.at), str(rec.work_at))
		rec.phase = "going"
	rec.want = ""


static func _has_line(card: Dictionary, action: String) -> bool:
	return card.get("lines", []).any(func(line: Dictionary) -> bool: return line.get("then", "") == action)
