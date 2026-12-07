class_name LifeModule
extends RefCounted
## Base for the parts of a LifeWorld (economy, sites, factions, agents, contracts).
## Holds the world weakly so world <-> module doesn't leak. All changing data lives in w.s (see LifeWorld).

var _w: WeakRef


func _init(world: LifeWorld) -> void:
	_w = weakref(world)


var w: LifeWorld:
	get:
		return _w.get_ref()


## Shortcuts every module uses.
var s: Dictionary:
	get:
		return w.s


var data: Dictionary:
	get:
		return w.data


## Called once after every module exists. Fill your part of w.s from data here.
func setup() -> void:
	pass


## Called once per in-game day, in the order LifeWorld.ORDER lists.
func daily() -> void:
	pass


## Called every in-game hour.
func hourly() -> void:
	pass
