class_name LifeOnline
extends Node
## The online layer for one watcher (a player, a party, a loaded area), docs/22-paths-at-scale.md: tells the game which
## travelling groups to show and where, and which to give back, with a gap between the two radii so a group on the edge
## isn't shown and hidden over and over. The game spawns and frees its own scenes on the signals; this node only decides.
##
##   var online := LifeOnline.new()
##   online.world = world; online.watcher = "p1"; online.place = "edo"
##   online.group_shown.connect(_spawn)     # (group_id, position: Vector3, group: Dictionary)
##   online.group_hidden.connect(_despawn)  # (group_id)
##   add_child(online)                      # then set online.place whenever the player reaches a new place
##   ... when a shown group's scene is beaten or walks off: online.give_back(id, strength_left, beaten_by, its_position)
##
## Positions: a map "at" unit becomes `metres_per_unit` game metres on X and Z (Y from `height` or the navmesh). With
## `nav_map` set (a NavigationServer3D map RID), the spot is snapped to the closest navmesh point.

signal group_shown(group_id: int, position: Vector3, group: Dictionary)
signal group_hidden(group_id: int)

var world: LifeWorld
var watcher := "player"
## The place the watcher is at (or nearest to). Setting it re-checks at once.
var place := "":
	set(v):
		place = v
		_due = 0.0
## Show groups within this many travel days; give them back past radius_days x keep.
@export var radius_days := 0.5
@export var keep := 1.25
## How often to re-check, in seconds, and at most how many groups to show per check (spreads spawning over frames).
@export var every_seconds := 1.0
@export var max_shown_per_check := 8
@export var metres_per_unit := 10.0
@export var height := 0.0
var nav_map: RID = RID()

var _due := 0.0
## group id -> true while this watcher shows it.
var shown: Dictionary = {}


func _process(delta: float) -> void:
	_due -= delta
	if _due <= 0.0:
		_due = every_seconds
		check()


## One pass: hide what went out of range, then show up to max_shown_per_check newly in range (nearest first).
## Returns { "shown": [ids], "hidden": [ids] }.
func check() -> Dictionary:
	var out := { "shown": [], "hidden": [] }
	if world == null or place == "":
		return out
	var wt: Dictionary = world.s.watchers.get(watcher, {})
	if str(wt.get("place", "")) != place or float(wt.get("radius", -1.0)) != radius_days:
		world.watch(watcher, place, radius_days)
	# After a load: groups the save marks as shown by this watcher are ours again (show them, or hand them back below).
	for g: Dictionary in world.factions.s.groups:
		var gid := int(g.id)
		if str(g.get("shown_by", "")) == watcher and not shown.has(gid):
			shown[gid] = true
			out.shown.append(gid)
			group_shown.emit(gid, to_game(world.group_point(g)), g)
	for g: Dictionary in world.groups_to_hide(watcher, keep):
		var id := int(g.id)
		out.hidden.append(id)
		# The game frees its scene on the signal, and should call give_back(id, ..., its position) from there; if it
		# doesn't, the sim takes the group back where it was shown.
		group_hidden.emit(id)
		if shown.has(id):
			shown.erase(id)
			if str(world.factions.group(id).get("shown_by", "")) == watcher:
				world.hand_back(id, float(g.strength))
	var fresh := []
	for g: Dictionary in world.groups_seen_by(watcher):
		if str(g.get("shown_by", "")) == "" and not shown.has(int(g.id)):
			fresh.append([world.days_from(place, g), int(g.id), g])
	fresh.sort_custom(func(a, b): return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1]))
	for f: Array in fresh.slice(0, max_shown_per_check):
		var g: Dictionary = f[2]
		if world.show_group(int(g.id), watcher):
			shown[int(g.id)] = true
			out.shown.append(int(g.id))
			group_shown.emit(int(g.id), to_game(world.group_point(g)), g)
	# Groups the sim lost (wiped out elsewhere) stop being ours.
	for id: int in shown.keys():
		if world.factions.group(id).is_empty():
			shown.erase(id)
			group_hidden.emit(id)
	return out


## The game is done with a shown group: what is left of it, who beat it, and where its scene stands now. The sim goes on
## from the closest spot on the road the group was on (from where it stood to its next stop).
func give_back(group_id: int, strength_left: float, beaten_by := "", at := Vector3.INF) -> void:
	var g := world.factions.group(group_id)
	var mine := shown.has(group_id)
	shown.erase(group_id)
	# Only a group this watcher still shows: a late give_back must not free a group someone else took since.
	if g.is_empty() or not mine or str(g.get("shown_by", "")) != watcher:
		return
	var where := {}
	if at != Vector3.INF:
		where = road_spot(g, to_map(at))
	world.hand_back(group_id, strength_left, beaten_by, where)


## The closest spot to a map point on a group's current road: { from, to, t }.
func road_spot(g: Dictionary, p: Vector2) -> Dictionary:
	var from: String = g.at
	var to: String = from if g.path.is_empty() else str(g.path[0])
	if to == from:
		return { "from": from, "to": from, "t": 0.0 }
	var a := world.map.point_between(from, to, 0.0)
	var b := world.map.point_between(from, to, 1.0)
	var ab := b - a
	var t := 0.0 if ab.length_squared() == 0.0 else clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
	return { "from": from, "to": to, "t": t }


func to_game(p: Vector2) -> Vector3:
	var v := Vector3(p.x * metres_per_unit, height, p.y * metres_per_unit)
	if nav_map.is_valid():
		v = NavigationServer3D.map_get_closest_point(nav_map, v)
	return v


func to_map(v: Vector3) -> Vector2:
	return Vector2(v.x / metres_per_unit, v.z / metres_per_unit)


func _exit_tree() -> void:
	if world != null:
		for id: int in shown.keys():
			var g := world.factions.group(id)
			if not g.is_empty():
				world.hand_back(id, float(g.strength))
		shown.clear()
		world.unwatch(watcher)
