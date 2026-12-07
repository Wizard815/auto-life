class_name LifeTrees
extends RefCounted
## Ready-made behaviour trees built in code (a game can make its own in LimboAI's editor from the same tasks).


## A townsperson near the player: flee danger, greet a player they've heard of, else go about their wants
## (wealth: to the richest town; duty or anything else: home).
static func townsperson() -> BehaviorTree:
	var root := BTSelector.new()
	root.add_child(_seq([_check("danger", "above", 0.4), _say("warn_danger"), _travel("safest")]))
	root.add_child(_seq([_check("hostile_to_player", "is", 0.0), _say("threaten")]))
	root.add_child(_seq([_check("player_renown_here", "above", 10.0), _say("greet_known", true)]))
	root.add_child(_seq([_check("has_pass", "is_not", 0.0), _ask("")]))
	root.add_child(_seq([_motive("wealth", 0.3, true), _travel("richest")]))
	root.add_child(_travel("home"))
	var bt := BehaviorTree.new()
	bt.set_root_task(root)
	return bt


static func _seq(tasks: Array) -> BTSequence:
	var s := BTSequence.new()
	for t: BTTask in tasks:
		s.add_child(t)
	return s


static func _check(v: String, test: String, value: float) -> BTLifeCheck:
	var c := BTLifeCheck.new()
	c.var_name = v
	c.test = test
	c.value = value
	return c


static func _motive(m: String, at_least: float, top: bool) -> BTLifeMotive:
	var c := BTLifeMotive.new()
	c.motive = m
	c.at_least = at_least
	c.must_be_top = top
	return c


static func _travel(to: String) -> BTLifeTravel:
	var t := BTLifeTravel.new()
	t.to = to
	return t


static func _say(line: String, remember := false) -> BTLifeSay:
	var t := BTLifeSay.new()
	t.line = line
	t.remember = remember
	return t


static func _ask(kind: String) -> BTLifeAskSeal:
	var t := BTLifeAskSeal.new()
	t.kind = kind
	return t
