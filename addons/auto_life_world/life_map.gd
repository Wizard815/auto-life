class_name LifeMap
extends RefCounted
## The travel graph: places joined by links measured in travel days. Pure data, no scene tree.
##
## Data:
##   "places": [{ "id", "kind": town|village|site|fort|lair|offmap|spawn, "region", "at": [x, y] }]
##   "links":  [{ "a", "b", "by": road|sea|..., "days", "closed" }]   (no "days": map distance / speeds[by];
##             "closed": true starts shut, e.g. magic waystones the game opens later with set_kind_open)
##   "speeds": { kind: map units per day }
##   Terrain (optional, owner 2026-12-10): a link may carry "terrain" (a kind: forest, marsh, mountain...), "climb" (metres
##   up and down along it) and "top" (its highest point, metres); a place may carry "biome". With data "terrain":
##   { factor: { <terrain or biome>: days multiplier }, climb_per_100m: 0.03, from_biome: true (a link with no terrain
##   takes the slower of its ends' biomes) }, a link's days are multiplied by its terrain factor and by
##   (1 + climb / 100 x climb_per_100m). Without "terrain" in the data, days are as given.
## Links can be closed (landslide, war, blockade). Routes are cached per start place and rebuilt when a link changes.

var places: Dictionary = {}
## place id -> [{ "to", "days", "key" }]
var _adj: Dictionary = {}
## link key -> true while closed
var closed: Dictionary = {}
## link kind -> [factions] that may travel shut links of that kind (magic waystones for one side). Saved by LifeWorld.
var passes: Dictionary = {}
## start place (or "place|faction" for a faction with passes) -> { "dist": {id: days}, "prev": {id: id} }
var _trees: Dictionary = {}
## Goes up whenever a link opens or closes, so other caches know to rebuild.
var version := 0
var _within: Dictionary = {}
var _routes: Dictionary = {}


func _init(d: Dictionary) -> void:
	for p: Dictionary in d.get("places", []):
		places[p.id] = p
		_adj[p.id] = []
	var speeds: Dictionary = d.get("speeds", {})
	for l: Dictionary in d.get("links", []):
		var by: String = l.get("by", "road")
		var key := link_key(l.a, l.b)
		# A second link between the same two places (a waystone beside a sea lane) gets its own key, so each opens
		# and shuts on its own.
		if _adj[l.a].any(func(e): return e.key == key):
			key += ":" + by
		var dd := float(l.days) if l.has("days") else snappedf(_dist(l.a, l.b) / float(speeds.get(by, 20.0)), 0.1)
		var tf := _terrain_factor(d, l)
		if tf != 1.0:
			dd = dd * tf
		var ea := { "to": l.b, "days": maxf(0.1, dd), "key": key, "by": by }
		var eb := { "to": l.a, "days": maxf(0.1, dd), "key": key, "by": by }
		for k: String in ["terrain", "climb", "top"]:
			if l.has(k):
				ea[k] = l[k]
				eb[k] = l[k]
		_adj[l.a].append(ea)
		_adj[l.b].append(eb)
		if l.get("closed", false):
			closed[key] = true
	_pack()
	var pc: Dictionary = d.get("paths", {})
	tree_below = int(pc.get("tree_below", 3000))
	var mode := str(pc.get("search", "auto"))
	big = mode == "astar" or (mode == "auto" and places.size() >= tree_below)
	if big:
		paths = LifePaths.new(self, int(pc.get("landmarks", 12)))
	_passes_sig = str(passes)


## How much slower a link is for its terrain (1.0 without data "terrain").
func _terrain_factor(d: Dictionary, l: Dictionary) -> float:
	var tc: Dictionary = d.get("terrain", {})
	if tc.is_empty():
		return 1.0
	var fac: Dictionary = tc.get("factor", {})
	var f := 1.0
	if l.has("terrain"):
		f = float(fac.get(str(l.terrain), 1.0))
	elif tc.get("from_biome", false):
		for e: String in [l.a, l.b]:
			f = maxf(f, float(fac.get(str(places.get(e, {}).get("biome", "")), 1.0)))
	return f * (1.0 + float(l.get("climb", 0.0)) / 100.0 * float(tc.get("climb_per_100m", 0.03)))


## A spot t (0..1) of the way from place a to place b, in the map's "at" units (straight between the two).
func point_between(a: String, b: String, t: float) -> Vector2:
	var pa: Array = places.get(a, {}).get("at", [0, 0])
	var pb: Array = places.get(b, {}).get("at", pa)
	return Vector2(pa[0], pa[1]).lerp(Vector2(pb[0], pb[1]), clampf(t, 0.0, 1.0))


func biome_of(id: String) -> String:
	return str(places.get(id, {}).get("biome", ""))


func _dist(a: String, b: String) -> float:
	var pa: Array = places[a].get("at", [0, 0])
	var pb: Array = places[b].get("at", [0, 0])
	return Vector2(pa[0], pa[1]).distance_to(Vector2(pb[0], pb[1]))


## Links of one kind (e.g. all "sea" links), as [a, b] pairs.
func links_by(kind_name: String) -> Array:
	var out := []
	for a: String in _adj:
		for l: Dictionary in _adj[a]:
			if l.by == kind_name and a < l.to:
				out.append([a, l.to])
	return out


static func link_key(a: String, b: String) -> String:
	return a + "|" + b if a < b else b + "|" + a


func kind_of(id: String) -> String:
	return places.get(id, {}).get("kind", "")


func region_of(id: String) -> String:
	return places.get(id, {}).get("region", "")


## Lets one faction's own groups use shut links of a kind (they march by waystone; trade and reach don't).
func give_pass(kind_name: String, faction: String) -> void:
	if not passes.has(kind_name):
		passes[kind_name] = []
	if not passes[kind_name].has(faction):
		passes[kind_name].append(faction)
		clear_cache()


func _has_pass(who: String) -> bool:
	if who == "" or passes.is_empty():
		return false
	for list: Array in passes.values():
		if list.has(who):
			return true
	return false


func _usable(l: Dictionary, who: String) -> bool:
	return not closed.has(l.key) or (who != "" and passes.get(l.by, []).has(who))


## Can "who" (a faction, or "" for anyone) go straight from a to b now?
func can_pass(a: String, b: String, who := "") -> bool:
	return _adj.get(a, []).any(func(l): return l.to == b and _usable(l, who))


## Opens or shuts every link of one kind (all "waystone" links when the game unlocks magic travel).
func set_kind_open(kind_name: String, open: bool) -> void:
	for a: String in _adj:
		for l: Dictionary in _adj[a]:
			if l.by == kind_name:
				if open:
					closed.erase(l.key)
				else:
					closed[l.key] = true
	clear_cache()


func set_link_open(a: String, b: String, open: bool) -> void:
	if open:
		closed.erase(link_key(a, b))
	else:
		closed[link_key(a, b)] = true
	clear_cache()



# --- Packed graph (docs/22-paths-at-scale.md) ------------------------------------------------------------------------
# The search runs on number arrays, not on one Dictionary per place: place i's half-links are _nb[_off[i] .. _off[i+1]),
# each with its days (_wd), its link (_hl) and that link's kind (_lk_by). _adj stays as it was for the modules that read it.
# The order of half-links is the order of _adj, so ties break exactly as before.
var _ids: PackedStringArray = PackedStringArray()
var _idx: Dictionary = {}
var _off: PackedInt32Array = PackedInt32Array()
var _nb: PackedInt32Array = PackedInt32Array()
var _wd: PackedFloat64Array = PackedFloat64Array()
var _hl: PackedInt32Array = PackedInt32Array()
var _lkeys: PackedStringArray = PackedStringArray()
var _lk_by: PackedInt32Array = PackedInt32Array()
var _kinds: PackedStringArray = PackedStringArray()
var _key_l: Dictionary = {}
## Per link: its two ends (place numbers) and its quickest days.
var _la: PackedInt32Array = PackedInt32Array()
var _lb: PackedInt32Array = PackedInt32Array()
var _lw: PackedFloat64Array = PackedFloat64Array()
## Big maps (places >= tree_below, or data "paths": { "search": "astar" }) route by A* with landmarks (LifePaths) and
## keep only the answers they gave, repaired link by link; small maps keep a route tree per start place.
var big := false
var tree_below := 3000
var paths: LifePaths
var _passes_sig := ""
## Big maps: route answers [from, to, answer] and near answers [answer, {id: true}], kept until a change touches them.
var _rc: Dictionary = {}
var _wc: Dictionary = {}
## Per link: 1 while shut. Mirrors `closed`, synced in clear_cache() (writers change `closed`, then call it).
var _shut: PackedByteArray = PackedByteArray()
## Counters for benches and tests: trees built, cache clears.
var stats := { "trees": 0, "clears": 0 }


func _pack() -> void:
	_ids = PackedStringArray(_adj.keys())
	for i in _ids.size():
		_idx[_ids[i]] = i
	_off.resize(_ids.size() + 1)
	var kind_i := {}
	var h := 0
	_off[0] = 0
	for i in _ids.size():
		for l: Dictionary in _adj[_ids[i]]:
			if not _key_l.has(l.key):
				_key_l[l.key] = _lkeys.size()
				_lkeys.append(l.key)
				if not kind_i.has(l.by):
					kind_i[l.by] = _kinds.size()
					_kinds.append(l.by)
				_lk_by.append(kind_i[l.by])
				_la.append(i)
				_lb.append(-1)
				_lw.append(float(l.days))
			var li0: int = _key_l[l.key]
			if _lb[li0] < 0 and _la[li0] == i:
				_lb[li0] = _idx[l.to]
			_lw[li0] = minf(_lw[li0], float(l.days))
			_nb.append(_idx[l.to])
			_wd.append(float(l.days))
			_hl.append(_key_l[l.key])
			h += 1
		_off[i + 1] = h
	_sync_shut()


func _sync_shut() -> void:
	_shut.resize(_lkeys.size())
	_shut.fill(0)
	for key: String in closed:
		var li: int = _key_l.get(key, -1)
		if li >= 0:
			_shut[li] = 1


## Per link kind: 1 when "who" holds a pass for it (empty when it holds none).
func _pass_mask(who: String) -> PackedByteArray:
	var m := PackedByteArray()
	if who == "":
		return m
	m.resize(_kinds.size())
	for k in _kinds.size():
		if passes.get(_kinds[k], []).has(who):
			m[k] = 1
	return m


func clear_cache() -> void:
	_trees.clear()
	_within.clear()
	_routes.clear()
	stats.clears += 1
	version += 1
	if not big:
		_sync_shut()
		return
	var old := _shut.duplicate()
	_sync_shut()
	paths.links_changed()
	var sig := str(passes)
	if sig != _passes_sig:
		_passes_sig = sig
		_rc.clear()
		_wc.clear()
		return
	var shut_now := PackedInt32Array()
	var opened := PackedInt32Array()
	for li in _shut.size():
		if old[li] != _shut[li]:
			if _shut[li] == 1:
				shut_now.append(li)
			else:
				opened.append(li)
	if shut_now.is_empty() and opened.is_empty():
		return
	_repair(shut_now, opened)


## Big maps: drops only the kept answers a changed link could alter (docs/22). A shut link alters a route only if the
## route uses it, and an opened one only if the landmark bound says a trip through it could be as quick; a near answer
## only if it holds one of the link's ends. Everything else is still exactly what a fresh search would give.
func _repair(shut_now: PackedInt32Array, opened: PackedInt32Array) -> void:
	stats["repairs"] = int(stats.get("repairs", 0)) + 1
	var ends := {}
	for li: int in shut_now:
		ends[_ids[_la[li]]] = true
		ends[_ids[_lb[li]]] = true
	for li: int in opened:
		ends[_ids[_la[li]]] = true
		ends[_ids[_lb[li]]] = true
	for key: String in _wc.keys():
		var ids: Dictionary = _wc[key][1]
		for e: String in ends:
			if ids.has(e):
				_wc.erase(key)
				break
	var dropped := 0
	for key: String in _rc.keys():
		var fi: int = _rc[key][0]
		var ti: int = _rc[key][1]
		var res: Dictionary = _rc[key][2]
		var drop := false
		if res.is_empty():
			drop = not opened.is_empty()
		else:
			var dd: float = res.days
			for li: int in opened:
				var u := _la[li]
				var v := _lb[li]
				var w := _lw[li]
				if paths.bound(fi, u) + w + paths.bound(v, ti) <= dd or paths.bound(fi, v) + w + paths.bound(u, ti) <= dd:
					drop = true
					break
			if not drop and not shut_now.is_empty():
				var st: Array = res.stops
				for li: int in shut_now:
					var a: String = _ids[_la[li]]
					var b: String = _ids[_lb[li]]
					if ends_on_route(st, a, b):
						drop = true
						break
		if drop:
			_rc.erase(key)
			dropped += 1
	stats["dropped"] = int(stats.get("dropped", 0)) + dropped


static func ends_on_route(stops: Array, a: String, b: String) -> bool:
	for i in stops.size() - 1:
		if (stops[i] == a and stops[i + 1] == b) or (stops[i] == b and stops[i + 1] == a):
			return true
	return false


## Days of the quickest link from a to b that "who" may use (any link when none is open, INF when there is none).
func leg_days(a: String, b: String, who := "") -> float:
	var best := INF
	var any := INF
	for l: Dictionary in _adj.get(a, []):
		if l.to == b:
			any = minf(any, l.days)
			if _usable(l, who):
				best = minf(best, l.days)
	return best if best < INF else any


## Travel days on the quickest open route (INF when cut off).
func days(from: String, to: String, who := "") -> float:
	if from == to:
		return 0.0
	var ti: int = _idx.get(to, -1)
	if ti < 0 or not _idx.has(from):
		return INF
	if big:
		var r := route(from, to, who)
		return INF if r.is_empty() else float(r.days)
	return _tree(from, who).d[ti]


## { "days", "stops": [from, ..., to] }, or {} when there is no way.
## "who" (a faction) may also use shut links it holds a pass for.
func route(from: String, to: String, who := "") -> Dictionary:
	if not _has_pass(who):
		who = ""
	var key := from + ">" + to + ">" + who
	if big:
		if not _rc.has(key):
			var fi: int = _idx.get(from, -1)
			var ti: int = _idx.get(to, -1)
			_rc[key] = [fi, ti, {} if fi < 0 or ti < 0 else paths.route(fi, ti, who)]
		return _rc[key][2]
	if not _routes.has(key):
		_routes[key] = _route(from, to, who)
	return _routes[key]


func _route(from: String, to: String, who: String) -> Dictionary:
	var ti: int = _idx.get(to, -1)
	if ti < 0 or not _idx.has(from):
		return {}
	var tree := _tree(from, who)
	var dd: float = tree.d[ti]
	if dd == INF:
		return {}
	var p: PackedInt32Array = tree.p
	var fi: int = _idx[from]
	var stops := [to]
	var c := ti
	while c != fi:
		c = p[c]
		stops.push_front(_ids[c])
	return { "days": dd, "stops": stops }


## Places reachable within max_days, nearest first: [{ "id", "days" }].
func within(from: String, max_days: float, kinds: Array = []) -> Array:
	var key := from + "|" + str(max_days) + ("" if kinds.is_empty() else "|" + str(kinds))
	if big:
		if not _wc.has(key):
			var all := [] if not _idx.has(from) else paths.near(_idx[from], max_days)
			var ids := {}
			for e: Dictionary in all:
				ids[e.id] = true
			var res := all if kinds.is_empty() else all.filter(func(e): return kinds.has(kind_of(e.id)))
			_wc[key] = [res, ids]
		return _wc[key][0]
	if not _within.has(key):
		_within[key] = _within_uncached(from, max_days, kinds)
	return _within[key]


func _within_uncached(from: String, max_days: float, kinds: Array = []) -> Array:
	var out := []
	if not _idx.has(from):
		return out
	var tree := _tree(from)
	var d: PackedFloat64Array = tree.d
	# Visit order = the order places were first reached, as the old Dictionary kept them, so equal days sort the same.
	for i: int in tree.order:
		if d[i] <= max_days and (kinds.is_empty() or kinds.has(kind_of(_ids[i]))):
			out.append({ "id": _ids[i], "days": d[i] })
	out.sort_custom(func(x, y): return x.days < y.days)
	return out


## The quickest-route tree from one place: { "d": days per place (INF = cut off), "p": the place before it, "order": places
## in the order they were first reached }. Cached per start (and per faction holding passes) until a link changes.
func _tree(from: String, who := "") -> Dictionary:
	if not _has_pass(who):
		who = ""
	var tkey := from if who == "" else from + "|" + who
	if _trees.has(tkey):
		return _trees[tkey]
	stats.trees += 1
	var n := _ids.size()
	var fi: int = _idx[from]
	var dist := PackedFloat64Array()
	dist.resize(n)
	dist.fill(INF)
	var prev := PackedInt32Array()
	prev.resize(n)
	prev.fill(-1)
	var seq := PackedInt32Array()
	seq.resize(n)
	seq.fill(-1)
	var done := PackedByteArray()
	done.resize(n)
	var order := PackedInt32Array()
	var pm := _pass_mask(who)
	var has_pm := not pm.is_empty()
	var any_shut := not closed.is_empty()
	dist[fi] = 0.0
	seq[fi] = 0
	order.append(fi)
	# Binary heap on (days, seq): ties go to the place found first, as before.
	var hd := PackedFloat64Array([0.0])
	var hs := PackedInt32Array([0])
	var hn := PackedInt32Array([fi])
	var next_seq := 1
	var size := 1
	while size > 0:
		var cur: int = hn[0]
		var cd: float = hd[0]
		size -= 1
		if size > 0:
			var ld: float = hd[size]
			var ls: int = hs[size]
			var ln: int = hn[size]
			var i := 0
			while true:
				var c := i * 2 + 1
				if c >= size:
					break
				if c + 1 < size and (hd[c + 1] < hd[c] or (hd[c + 1] == hd[c] and hs[c + 1] < hs[c])):
					c += 1
				if not (hd[c] < ld or (hd[c] == ld and hs[c] < ls)):
					break
				hd[i] = hd[c]
				hs[i] = hs[c]
				hn[i] = hn[c]
				i = c
			hd[i] = ld
			hs[i] = ls
			hn[i] = ln
		if done[cur] == 1 or cd != dist[cur]:
			continue
		done[cur] = 1
		for e in range(_off[cur], _off[cur + 1]):
			if any_shut:
				var li: int = _hl[e]
				if _shut[li] == 1 and not (has_pm and pm[_lk_by[li]] == 1):
					continue
			var to: int = _nb[e]
			var d: float = cd + _wd[e]
			if d < dist[to]:
				if seq[to] < 0:
					seq[to] = next_seq
					next_seq += 1
					order.append(to)
				dist[to] = d
				prev[to] = cur
				var sq: int = seq[to]
				var j := size
				if j >= hd.size():
					hd.append(d)
					hs.append(sq)
					hn.append(to)
				size += 1
				while j > 0:
					var up := (j - 1) >> 1
					if not (d < hd[up] or (d == hd[up] and sq < hs[up])):
						break
					hd[j] = hd[up]
					hs[j] = hs[up]
					hn[j] = hn[up]
					j = up
				hd[j] = d
				hs[j] = sq
				hn[j] = to
	_trees[tkey] = { "d": dist, "p": prev, "order": order }
	return _trees[tkey]
