class_name LifeModule
extends RefCounted
## Base for the parts of a LifeWorld (economy, sites, factions, agents, contracts).
## Holds the world weakly so world <-> module doesn't leak. All changing data lives in w.s (see LifeWorld).

var _w: WeakRef


func _init(world: LifeWorld) -> void:
	_w = weakref(world)
	s = world.s
	data = world.data


var w: LifeWorld:
	get:
		return _w.get_ref()


## Shortcuts every module uses: plain references (not looked up through the world each time, which was the
## economy's biggest cost). LifeWorld.from_dict points them at the loaded state.
var s: Dictionary
var data: Dictionary


## Called once after every module exists. Fill your part of w.s from data here.
func setup() -> void:
	pass


## Called after LifeWorld.from_dict: drop anything worked out from the old state.
func loaded() -> void:
	pass


## Called once per in-game day, in the order LifeWorld.ORDER lists.
func daily() -> void:
	pass


## Called every in-game hour.
func hourly() -> void:
	pass
