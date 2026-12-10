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


func clear_cache() -> void:
	_trees.clear()
	_within.clear()
	_routes.clear()
	version += 1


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
	return float(_tree(from, who).dist.get(to, INF))


## { "days", "stops": [from, ..., to] }, or {} when there is no way.
## "who" (a faction) may also use shut links it holds a pass for.
func route(from: String, to: String, who := "") -> Dictionary:
	if not _has_pass(who):
		who = ""
	var key := from + ">" + to + ">" + who
	if not _routes.has(key):
		_routes[key] = _route(from, to, who)
	return _routes[key]


func _route(from: String, to: String, who: String) -> Dictionary:
	var tree := _tree(from, who)
	if not tree.dist.has(to):
		return {}
	var stops := [to]
	while stops[0] != from:
		stops.push_front(tree.prev[stops[0]])
	return { "days": tree.dist[to], "stops": stops }


## Places reachable within max_days, nearest first: [{ "id", "days" }].
func within(from: String, max_days: float, kinds: Array = []) -> Array:
	var key := from + "|" + str(max_days) + ("" if kinds.is_empty() else "|" + str(kinds))
	if not _within.has(key):
		_within[key] = _within_uncached(from, max_days, kinds)
	return _within[key]


func _within_uncached(from: String, max_days: float, kinds: Array = []) -> Array:
	var out := []
	var tree := _tree(from)
	for id: String in tree.dist:
		if tree.dist[id] <= max_days and (kinds.is_empty() or kinds.has(kind_of(id))):
			out.append({ "id": id, "days": tree.dist[id] })
	out.sort_custom(func(x, y): return x.days < y.days)
	return out


func _tree(from: String, who := "") -> Dictionary:
	if not _has_pass(who):
		who = ""
	var tkey := from if who == "" else from + "|" + who
	if _trees.has(tkey):
		return _trees[tkey]
	# Dijkstra with a binary heap (written out inline: calls are dear in GDScript). Ties go to the place found first
	# (its "seq"), exactly as the plain scan this replaced did, so routes are the same as before, only found faster.
	var dist := { from: 0.0 }
	var prev := {}
	var seq := { from: 0 }
	var done := {}
	var hd: Array[float] = [0.0]
	var hs: Array[int] = [0]
	var hid: Array[String] = [from]
	var next_seq := 1
	while not hd.is_empty():
		var cur: String = hid[0]
		var cd: float = hd[0]
		# Pop the top: move the last entry up top and sift it down.
		var last := hd.size() - 1
		var ld := hd[last]
		var ls := hs[last]
		var lid := hid[last]
		hd.resize(last)
		hs.resize(last)
		hid.resize(last)
		if last > 0:
			var i := 0
			while true:
				var c := i * 2 + 1
				if c >= last:
					break
				if c + 1 < last and (hd[c + 1] < hd[c] or (hd[c + 1] == hd[c] and hs[c + 1] < hs[c])):
					c += 1
				if not (hd[c] < ld or (hd[c] == ld and hs[c] < ls)):
					break
				hd[i] = hd[c]
				hs[i] = hs[c]
				hid[i] = hid[c]
				i = c
			hd[i] = ld
			hs[i] = ls
			hid[i] = lid
		if done.has(cur) or cd != float(dist[cur]):
			continue
		done[cur] = true
		for l: Dictionary in _adj.get(cur, []):
			if not closed.is_empty() and closed.has(l.key) and not (who != "" and passes.get(l.by, []).has(who)):
				continue   # _usable(), inline
			var to: String = l.to
			var d: float = cd + l.days
			if d < float(dist.get(to, INF)):
				if not seq.has(to):
					seq[to] = next_seq
					next_seq += 1
				dist[to] = d
				prev[to] = cur
				# Push and sift up.
				var sq: int = seq[to]
				var j := hd.size()
				hd.append(d)
				hs.append(sq)
				hid.append(to)
				while j > 0:
					var up := (j - 1) >> 1
					if not (d < hd[up] or (d == hd[up] and sq < hs[up])):
						break
					hd[j] = hd[up]
					hs[j] = hs[up]
					hid[j] = hid[up]
					j = up
				hd[j] = d
				hs[j] = sq
				hid[j] = to
	_trees[tkey] = { "dist": dist, "prev": prev }
	return _trees[tkey]
