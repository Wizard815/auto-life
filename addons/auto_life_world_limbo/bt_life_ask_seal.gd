@tool
class_name BTLifeAskSeal
extends BTAction
## Asks the lord of the place the person is in for a seal (LifeSeals.ask: renown, money, or a forgery).
## SUCCESS when they hold one after asking. kind "": the world's first seal kind that gives "pass".

@export var kind := ""


func _generate_name() -> String:
	return "Ask for a %s seal" % (kind if kind != "" else "pass")


func _tick(_delta: float) -> Status:
	var w: LifeWorld = blackboard.get_var(&"world", null)
	var a := w.agents.agent(blackboard.get_var(&"agent_id", ""))
	var owner := w.factions.owner_of(a.get("at", ""))
	if a.is_empty() or owner == "":
		return FAILURE
	var k := kind
	if k == "":
		for id: String in w.data.get("seals", {}).get("kinds", {}):
			if w.data.seals.kinds[id].get("rights", []).has("pass"):
				k = id
				break
	if k == "":
		return FAILURE
	if w.seals.has_seal(a, k, owner) or w.seals.ask(a, k, owner):
		return SUCCESS
	return FAILURE
