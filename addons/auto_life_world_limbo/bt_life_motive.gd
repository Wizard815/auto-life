@tool
class_name BTLifeMotive
extends BTCondition
## Succeeds when the A-Life person's motive is at least "at_least" (and, with "must_be_top", is their strongest).
## Motives: wealth, glory, safety, duty, revenge (LifeAgents.motives). Needs a LifeBrain blackboard.

@export_enum("wealth", "glory", "safety", "duty", "revenge") var motive := "safety"
@export var at_least := 0.3
@export var must_be_top := false


func _generate_name() -> String:
	return "Motive %s >= %.2f%s" % [motive, at_least, " (top)" if must_be_top else ""]


func _tick(_delta: float) -> Status:
	var v := float(blackboard.get_var(StringName("motive_" + motive), 0.0, false))
	if v < at_least:
		return FAILURE
	if must_be_top and blackboard.get_var(&"top_motive", "", false) != motive:
		return FAILURE
	return SUCCESS
