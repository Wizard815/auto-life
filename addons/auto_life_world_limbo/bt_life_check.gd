@tool
class_name BTLifeCheck
extends BTCondition
## Compares one LifeBrain blackboard number or flag: danger, money, fame, renown_here, player_renown_here,
## opinion_of_player, has_pass, hostile_to_player... ("above": var > value; "below": var < value; "is": var == true).

@export var var_name := "danger"
@export_enum("above", "below", "is", "is_not") var test := "above"
@export var value := 0.5


func _generate_name() -> String:
	return "Check %s %s %s" % [var_name, test, value]


func _tick(_delta: float) -> Status:
	var v: Variant = blackboard.get_var(StringName(var_name), null, false)
	if v == null:
		return FAILURE
	var ok := false
	match test:
		"above":
			ok = float(v) > value
		"below":
			ok = float(v) < value
		"is":
			ok = bool(v)
		"is_not":
			ok = not bool(v)
	return SUCCESS if ok else FAILURE
