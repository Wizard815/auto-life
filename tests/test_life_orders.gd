extends SceneTree
## Orders cards and offline characters (life_orders.gd, life_offline.gd; OpenBlood owner S8-S25, 2026-12-06).
## A made-up world of three places: "town" (safe), "camp" (wild, 6 hours from town) and "far" (safe, 30 hours on).
## Run with: bash test_local.sh tests/test_life_orders.gd

var failures := 0

const LINKS := { "town": ["camp"], "camp": ["town", "far"], "far": ["camp"] }
const HOURS := { "town:camp": 6.0, "camp:far": 30.0, "town:far": 36.0 }


func _initialize() -> void:
	_cards()
	_decide()
	_work_and_limits()
	_offline_life()
	print("RESULT: ", "all passed" if failures == 0 else "%d failed" % failures)
	quit(failures)


func _config() -> Dictionary:
	var dig := [{ "if": "health_below", "then": "run_back" }, { "if": "attacked", "then": "defend" }, { "if": "tool_below", "then": "repair" },
		{ "if": "weight_above", "then": "carry_back" }, { "if": "shift_over", "then": "sleep" }, { "if": "always", "then": "work" }]
	return {
		"jobs": {
			"dig": { "tool": "spade", "per_hour": 2, "unit_weight": 5, "unit_value": 2, "wear_per_hour": 0.05, "danger_per_hour": 0.0 },
			"walk": { "tool": "", "danger_per_hour": 0.0 },
			"rest": { "tool": "" },
		},
		"rules": { "capacity": 100, "damage": [0.2, 0.2], "travel_floor": 0.05, "death_tool_wear": 0.1, "repair_cost": 10,
			"rest_heal_per_hour": 0.05, "trip_hours": 1, "sleeper_danger_per_hour": 0.0 },
		"presets": [{ "id": "none", "job": "rest", "lines": [] }, { "id": "digger", "job": "dig", "lines": dig },
			{ "id": "walker", "job": "walk", "lines": [{ "if": "attacked", "then": "defend" }, { "if": "always", "then": "travel" }] }],
		"default_limits": { "health": 0.4, "weight": 0.9, "tool": 0.1 },
		"shift_hours": 12,
		"limit_steps": { "health": [0.2, 0.4, 0.6], "weight": [0.5, 0.9], "tool": [0.0, 0.1] },
	}


func _hours(a: String, b: String) -> float:
	if a == b:
		return 0.0
	return float(HOURS.get(a + ":" + b, HOURS.get(b + ":" + a, INF)))


func _offline() -> LifeOffline:
	var o := LifeOffline.new(_config())
	o.hours = _hours
	o.links = func(p: String) -> Array: return LINKS.get(p, [])
	o.safe = ["town", "far"]
	o.rng.seed = 7
	return o


func _cards() -> void:
	var o := _offline()
	var card := o.make_card("digger")
	_check("a preset makes a valid card", LifeOrders.validate(card, o.config.jobs) == "")
	var bad := card.duplicate(true)
	bad.lines.append({ "if": "always", "then": "attack" })
	_check("attacking first is not on the menus", LifeOrders.validate(bad, o.config.jobs) != "")
	o.set_card("p1", card)
	_check("limits step to the next value", o.next_limit("p1", "health") == 0.6 and o.next_limit("p1", "health") == 0.2)
	var guard := { "preset": "guard", "job": "rest", "lines": [{ "if": "leader_fighting", "then": "assist" }, { "if": "always", "then": "follow" }],
		"endpoint": { "kind": "home" } }
	_check("companion fight lines are not for sleepers", LifeOrders.validate(guard, o.config.jobs) != "")
	_check("but a companion's card may have them", LifeOrders.validate(guard, o.config.jobs, true) == "")
	_check("a companion helps a fighting leader", LifeOrders.decide(guard, { "health": 1.0, "weight": 0.0, "tool": -1.0, "attacked": false, "shift": 0.0, "leader_fighting": true }) == "assist")
	_check("and follows otherwise", LifeOrders.decide(guard, { "health": 1.0, "weight": 0.0, "tool": -1.0, "attacked": false, "shift": 0.0 }) == "follow")
	var walker := o.make_card("walker", o.card_of("p1"))
	_check("changing preset keeps the limits", walker.limits.health == 0.2 and walker.job == "walk")


func _decide() -> void:
	var card := _offline().make_card("digger")
	var state := { "health": 1.0, "weight": 0.0, "tool": 1.0, "attacked": false, "shift": 0.0 }
	_check("healthy and empty: work", LifeOrders.decide(card, state) == "work")
	state.health = 0.3
	_check("below the health limit: run back", LifeOrders.decide(card, state) == "run_back")
	state.health = 1.0
	state.weight = 0.95
	_check("pack over the weight limit: carry back", LifeOrders.decide(card, state) == "carry_back")
	state.weight = 0.0
	state.tool = 0.05
	_check("tool under its limit: repair", LifeOrders.decide(card, state) == "repair")
	state.tool = -1.0
	_check("no tool: the tool line never fires", LifeOrders.decide(card, state) == "work")
	var known := ["camp", "town", "far"]
	_check("nearest safe place it knows", LifeOrders.endpoint(card, "camp", known, ["town", "far"], "far", _hours) == "town")
	_check("it only knows what its map knows", LifeOrders.endpoint(card, "camp", ["camp", "far"], ["town", "far"], "far", _hours) == "far")


func _work_and_limits() -> void:
	var o := _offline()
	o.ensure_known("p1", "town")
	_check("a new character knows its start and the places linked to it", o.knows("p1", "camp") and not o.knows("p1", "far"))
	o.set_card("p1", o.make_card("digger"))
	o.go_offline("p1", "camp", 1.0)
	o.advance(10)
	var rec: Dictionary = o.records.p1
	var kinds: Array = rec.events.map(func(e: Dictionary) -> String: return e.kind)
	_check("digging fills the pack, then it carries the haul back (%s)" % [kinds], kinds.has("limit") and rec.phase == "back" and rec.dest == "town")
	o.advance(6)
	kinds = rec.events.map(func(e: Dictionary) -> String: return e.kind)
	_check("in town it sells the haul and heads back to work (%s)" % [kinds], kinds.has("sold") and rec.phase == "going" and float(rec.money) > 0.0)
	o.advance(39)
	var back := o.come_back("p1")
	kinds = back.events.map(func(e: Dictionary) -> String: return e.kind)
	_check("the shift ends and it sleeps in town (%s)" % [kinds], kinds.has("asleep") and back.place == "town" and back.hours == 55)
	_check("tools wear and are repaired, kept for next time (%.2f)" % o.tool_of("p1", "spade"), o.tool_of("p1", "spade") < 1.0 or kinds.has("repaired"))
	_check("nothing is left away", not o.is_away("p1"))
	# Danger: attacked while digging, and dying offline loses only the haul (owner S10).
	var d := _offline()
	d.config.jobs.dig.danger_per_hour = 1.0
	d.config.rules.damage = [0.6, 0.6]
	d.config.default_limits.health = 0.0
	d.ensure_known("p2", "town")
	d.set_card("p2", d.make_card("digger"))
	d.go_offline("p2", "camp", 1.0)
	d.advance(2)
	var died := d.come_back("p2")
	kinds = died.events.map(func(e: Dictionary) -> String: return e.kind)
	_check("attacked, it defends; killed offline, it loses the haul and sleeps (%s)" % [kinds], kinds.has("attacked") and kinds.has("died"))
	_check("dying wears the tool too", d.tool_of("p2", "spade") < 1.0)
	# Travelling is almost unkillable (owner S8).
	var t := _offline()
	t.config.jobs.walk.danger_per_hour = 2.0
	t.config.rules.damage = [0.9, 0.9]
	t.ensure_known("p3", "town")
	t.learn("p3", "camp")
	var card := t.make_card("walker")
	card.target = "far"
	t.set_card("p3", card)
	t.go_offline("p3", "town", 1.0)
	t.advance(60)
	var walked := t.come_back("p3")
	kinds = walked.events.map(func(e: Dictionary) -> String: return e.kind)
	_check("a traveller reaches its endpoint and sleeps there (%s)" % walked.place, walked.place == "far" and kinds.has("asleep"))
	_check("travelling it can't die (health %.2f)" % walked.health, not kinds.has("died") and walked.health > 0.0)
	_check("it learns the places it passes", t.knows("p3", "far"))


func _offline_life() -> void:
	var o := _offline()
	o.ensure_known("p1", "town")
	o.set_card("p1", o.make_card("digger"))
	o.go_offline("p1", "camp", 1.0)
	o.advance_days(0.25)
	var saved := JSON.parse_string(JSON.stringify(o.to_dict(), "", false, true)) as Dictionary
	var copy := _offline()
	copy.from_dict(saved)
	o.advance_days(1.0)
	copy.advance_days(1.0)
	_check("save and load give the same future", JSON.stringify(o.records) == JSON.stringify(copy.records))
	var follow := _offline()
	follow.go_offline("p9", "camp", 1.0, true)
	follow.advance(10)
	_check("a follower runs no job: the game moves it with its party", follow.come_back("p9").events.is_empty())
	var sleeper := _offline()
	sleeper.go_offline("p8", "camp", 0.5)
	_check("no orders: it just sleeps where it logged off (the Rust sleeper)", sleeper.records.p8.phase == "asleep")
	sleeper.config.rules.sleeper_danger_per_hour = 1.0
	sleeper.advance(1)
	_check("asleep in the wild it can be attacked", sleeper.records.p8.events.any(func(e: Dictionary) -> bool: return e.kind == "attacked"))
	# Shown as a body in the world: the dice leave it alone, and real hits count instead.
	var body := _offline()
	body.config.rules.sleeper_danger_per_hour = 1.0
	body.ensure_known("p6", "town")
	body.go_offline("p6", "camp", 1.0)
	body.set_shown("p6", true)
	body.advance(5)
	_check("shown in the world, the dice don't attack it", body.records.p6.events.is_empty())
	_check("a real hit hurts it", not body.hurt("p6", 0.5) and is_equal_approx(body.records.p6.health, 0.5))
	_check("killed in the world: the soft death, and it wakes at its sleep point", body.hurt("p6", 0.6) and body.records.p6.at == "town"
		and body.records.p6.events.any(func(e: Dictionary) -> bool: return e.kind == "died") and not body.records.p6.shown)
	var danger := _offline()
	danger.danger = func(p: String) -> float: return 100.0 if p == "camp" else 0.0
	danger.ensure_known("p7", "town")
	danger.set_card("p7", danger.make_card("digger"))
	danger.config.jobs.dig.danger_per_hour = 0.01
	danger.go_offline("p7", "camp", 1.0)
	danger.advance(1)
	_check("the living world can make a place dangerous", danger.records.p7.events.any(func(e: Dictionary) -> bool: return e.kind == "attacked"))


func _check(what: String, ok: bool) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	if not ok:
		failures += 1
