@tool
class_name BTLifeSay
extends BTAction
## The NPC says something (the LifeBrain's "said" signal; the game shows it). The line is a key for the game's own
## words, never shipped text from here (e.g. "greet_known", "warn_danger"). Optionally remembered in the A-Life.

@export var line := "greet"
@export var remember := false


func _generate_name() -> String:
	return "Say %s" % line


func _tick(_delta: float) -> Status:
	var brain := agent as LifeBrain
	if brain != null:
		brain.say(line)
	if remember:
		var w: LifeWorld = blackboard.get_var(&"world", null)
		var a := w.agents.agent(blackboard.get_var(&"agent_id", ""))
		if not a.is_empty():
			w.agents.remember(a, "said %s" % line)
	return SUCCESS
