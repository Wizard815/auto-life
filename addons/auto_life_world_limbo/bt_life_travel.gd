@tool
class_name BTLifeTravel
extends BTAction
## Sends the A-Life person somewhere through the living world (the A-Life moves them; the game shows the walk).
## RUNNING while they travel, SUCCESS when they are there, FAILURE when there is no way or no such place.
## "to": home | safest (the nearest town with no bad news this week) | richest (the nearest market with the most
## coin) | a place id | "@var" (a blackboard variable holding a place id).

@export var to := "home"
@export var reach_days := 2.0

var _target := ""


func _generate_name() -> String:
	return "Travel to %s" % to


func _enter() -> void:
	_target = ""


func _tick(_delta: float) -> Status:
	var w: LifeWorld = blackboard.get_var(&"world", null)
	var a := w.agents.agent(blackboard.get_var(&"agent_id", ""))
	if a.is_empty() or a.state == "dead":
		return FAILURE
	if _target == "":
		_target = _pick(w, a)
		if _target == "":
			return FAILURE
		if a.at == _target:
			return SUCCESS
		if a.state != "idle":
			return FAILURE
		w.agents._travel(a, _target)
		if a.state != "away":
			return FAILURE
		w.agents.remember(a, "set out for %s" % _target)
		return RUNNING
	if a.state == "away":
		return RUNNING
	return SUCCESS if a.at == _target else FAILURE


func _pick(w: LifeWorld, a: Dictionary) -> String:
	if to.begins_with("@"):
		return str(blackboard.get_var(StringName(to.substr(1)), ""))
	match to:
		"home":
			return a.home
		"safest":
			var bad := {}
			for e: Dictionary in w.news_at(a.at, 7):
				if e.kind in ["raid", "clash", "town_taken", "host_marches", "town_ruined"]:
					bad[e.place] = true
			for near: Dictionary in w.map.within(a.at, reach_days):
				if w.s.settlements.has(near.id) and not bad.has(near.id) and near.id != a.at and w.seals.may_go(a, near.id):
					return near.id
		"richest":
			var best := ""
			for near: Dictionary in w.map.within(a.at, reach_days):
				if w.s.settlements.has(near.id) and near.id != a.at and (best == "" or float(w.s.settlements[near.id].treasury) > float(w.s.settlements[best].treasury)):
					best = near.id
			return best
		_:
			return to if w.map.places.has(to) else ""
	return ""
