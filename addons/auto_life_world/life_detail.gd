class_name LifeDetail
extends RefCounted
## Distance detail (docs/08 part F, docs/22-paths-at-scale.md): regions near a watcher (a player, a party, a loaded area)
## run every day; regions far from all of them run once every `far_every` days and do that many days' work in one go.
## STALKER's online/offline idea, per region. Off (everything every day, the world exactly as before) without data
## "detail": { "near_days": 3, "linger_days": 3, "far_every": 7, "no_watchers": "far" }.
##   near_days: a region is near when one of its places is within this many travel days of a watcher.
##   linger_days: a region stays near this long after the last watcher leaves (so walking along a border doesn't flip
##     a region back and forth).
##   far_every: days between a far region's runs. Regions take turns (by their order), so the work is spread out.
##   no_watchers: "far" (a server with nobody on: the whole world runs slow) or "near" (everything daily).
## Saved in w.s.detail (only when on): { "near": region -> the last day it was near, "ran": region -> the last day it ran,
## "day" and "span": today's answer }.

var _w: WeakRef
var on := false
var near_days := 3.0
var linger_days := 3
var far_every := 7
var no_watchers_far := true
var _regions: Dictionary = {}   # region -> its turn (0 .. far_every-1)
var _day := -1
var _near: Dictionary = {}      # today: region -> true
var _span: Dictionary = {}      # today: region -> days of work it does today


func _init(world: LifeWorld) -> void:
	_w = weakref(world)
	var d: Dictionary = world.data.get("detail", {})
	on = not d.is_empty()
	if not on:
		return
	near_days = float(d.get("near_days", 3.0))
	linger_days = int(d.get("linger_days", 3))
	far_every = maxi(1, int(d.get("far_every", 7)))
	no_watchers_far = str(d.get("no_watchers", "far")) == "far"
	var names := {}
	for id: String in world.map.places:
		names[world.map.region_of(id)] = true
	var list := names.keys()
	list.sort()
	for i in list.size():
		_regions[list[i]] = i % far_every


var w: LifeWorld:
	get:
		return _w.get_ref()


func _today() -> void:
	var day := w.day()
	if day == _day:
		return
	_day = day
	_near.clear()
	_span.clear()
	if not w.s.has("detail"):
		w.s.detail = { "near": {}, "ran": {}, "day": -1, "span": {} }
	# Worked out already today (before a save that was loaded): use the same answer, or a far region would run twice.
	if int(w.s.detail.day) == day:
		_span = w.s.detail.span
		for r: String in _span:
			if int(w.s.detail.near.get(r, -1000000)) >= day - linger_days:
				_near[r] = true
		return
	var last: Dictionary = w.s.detail.near
	var ran: Dictionary = w.s.detail.ran
	if w.s.watchers.is_empty() and not no_watchers_far:
		for r: String in _regions:
			last[r] = day
	for wt: Dictionary in w.s.watchers.values():
		last[w.map.region_of(str(wt.place))] = day
		for near: Dictionary in w.map.within(str(wt.place), near_days):
			last[w.map.region_of(near.id)] = day
	for r: String in _regions:
		# A region seen for the first time (world start, or detail just switched on in an old save) owes no days
		# before today.
		if not ran.has(r):
			ran[r] = day - 1
		if day - int(last.get(r, -1000000)) <= linger_days:
			_near[r] = true
			# A far region turning near catches up the days since it last ran (1 for a region that stayed near).
			_span[r] = clampi(day - int(ran[r]), 1, far_every)
			ran[r] = day
		elif (day + int(_regions[r])) % far_every == 0:
			# Catch up every day since this region last ran (it may have gone far only yesterday).
			_span[r] = clampi(day - int(ran[r]), 1, far_every)
			ran[r] = day
		else:
			_span[r] = 0
	w.s.detail.day = day
	w.s.detail.span = _span


## "near" or "far" for a place's region today ("near" for everything when detail is off).
func tier(place: String) -> String:
	if not on:
		return "near"
	_today()
	return "near" if _near.has(w.map.region_of(place)) else "far"


## How many days of work a place's region does today: 1 when near (or detail off), on a far region's turn the days
## since it last ran (at most far_every), 0 on its other days.
func span(place: String) -> int:
	if not on:
		return 1
	_today()
	return int(_span.get(w.map.region_of(place), 1))


## Regions near a watcher today, for games and tools (all of them when detail is off).
func near_regions() -> Array:
	if not on:
		return _regions.keys()
	_today()
	return _near.keys()
