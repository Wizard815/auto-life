class_name LifePaths
extends RefCounted
## Route search for big maps (thousands of places), used by LifeMap when a map is past `paths.tree_below` places
## (docs/22-paths-at-scale.md). Small maps keep LifeMap's cached route trees, which are quickest there.
##
## - Landmarks (ALT): the days from a few far-apart places to every place, worked out once with EVERY link open. Closing a
##   link only makes trips longer, so these stay a true lower bound whatever is shut and whoever holds passes: they never
##   need redoing while the game runs (Goldberg & Harrelson 2005; Delling & Wagner 2007).
## - route: A* with that lower bound. Ties break on (estimate, place number), so the answer depends only on the map as it
##   is now, never on what was asked before: a loaded save routes exactly like the running game.
## - near: the places within some days, by a search that stops at that distance, nearest first (ties by place number).
## - Reachability labels per traveller (who), so asking for a place that can't be reached fails at once instead of
##   searching the whole map.

var m: LifeMap
## Landmark place numbers, and for each one the days to every place (INF where no road joins them even with all open).
var marks: PackedInt32Array = PackedInt32Array()
var _lm: Array[PackedFloat64Array] = []
## who -> PackedInt32Array of component labels; cleared when links change.
var _comp: Dictionary = {}
## Counters for benches: A* searches, places expanded, near searches.
var stats := { "astar": 0, "expanded": 0, "near": 0 }


func _init(map: LifeMap, landmarks := 12) -> void:
	m = map
	_pick_landmarks(landmarks)


# --- Landmarks ---------------------------------------------------------------------------------------------------------

## Far-apart landmarks: start from place 0, then keep taking the place farthest from all landmarks so far (counting
## only places that can be reached). Each place in a separate island gets its own first landmark from that island.
func _pick_landmarks(k: int) -> void:
	var n := m._ids.size()
	if n == 0 or k <= 0:
		return
	var best := PackedFloat64Array()
	best.resize(n)
	best.fill(INF)
	var first := 0
	while marks.size() < k:
		var d := _all_open(first)
		marks.append(first)
		_lm.append(d)
		var far := -1
		var far_d := -1.0
		var island := -1
		for i in n:
			if d[i] < best[i]:
				best[i] = d[i]
			if best[i] == INF:
				if island < 0:
					island = i
			elif best[i] > far_d:
				far_d = best[i]
				far = i
		# An island no landmark reaches yet comes first, so every place gets a bound.
		first = island if island >= 0 else far
		if first < 0 or (island < 0 and far_d <= 0.0):
			break


## Days from one place to all, every link open (Dijkstra on the packed graph).
func _all_open(src: int) -> PackedFloat64Array:
	var n := m._ids.size()
	var dist := PackedFloat64Array()
	dist.resize(n)
	dist.fill(INF)
	dist[src] = 0.0
	var h := _Heap.new()
	h.push(0.0, src)
	while h.size > 0:
		var cd := h.top_key
		var cur := h.pop()
		if cd != dist[cur]:
			continue
		for e in range(m._off[cur], m._off[cur + 1]):
			var to: int = m._nb[e]
			var d: float = cd + m._wd[e]
			if d < dist[to]:
				dist[to] = d
				h.push(d, to)
	return dist


## A lower bound on the days from a to b (place numbers), INF when no road joins them even with all links open.
func bound(a: int, b: int) -> float:
	var hb := 0.0
	for d: PackedFloat64Array in _lm:
		var da: float = d[a]
		var db: float = d[b]
		if da == INF or db == INF:
			if da != db:
				return INF   # one is in this landmark's island and the other isn't: never joined
			continue
		var x := absf(da - db)
		if x > hb:
			hb = x
	return hb


# --- Which links a traveller may use ----------------------------------------------------------------------------------

func _blocked(li: int, pm: PackedByteArray) -> bool:
	return m._shut[li] == 1 and (pm.is_empty() or pm[m._lk_by[li]] == 0)


## Component label per place for this traveller, as the links are now.
func comps(who: String) -> PackedInt32Array:
	if _comp.has(who):
		return _comp[who]
	var n := m._ids.size()
	var lab := PackedInt32Array()
	lab.resize(n)
	lab.fill(-1)
	var pm := m._pass_mask(who)
	var stack := PackedInt32Array()
	var c := 0
	for s in n:
		if lab[s] >= 0:
			continue
		lab[s] = c
		stack.append(s)
		while not stack.is_empty():
			var cur: int = stack[stack.size() - 1]
			stack.resize(stack.size() - 1)
			for e in range(m._off[cur], m._off[cur + 1]):
				var to: int = m._nb[e]
				if lab[to] < 0 and not _blocked(m._hl[e], pm):
					lab[to] = c
					stack.append(to)
		c += 1
	_comp[who] = lab
	return lab


func links_changed() -> void:
	_comp.clear()


# --- Searches ----------------------------------------------------------------------------------------------------------

## The quickest route from s to t (place numbers): { "days", "stops": [ids] }, or {} when there is none.
func route(s: int, t: int, who: String) -> Dictionary:
	if s == t:
		return { "days": 0.0, "stops": [m._ids[s]] }
	var lab := comps(who)
	if lab[s] != lab[t]:
		return {}
	stats.astar += 1
	var pm := m._pass_mask(who)
	var g := {}   # place -> days so far (only places touched; a big map is mostly untouched)
	var prev := {}
	var shut := {}
	g[s] = 0.0
	var h := _Heap.new()
	h.push(bound(s, t), s)
	while h.size > 0:
		var cur := h.pop()
		if shut.has(cur):
			continue
		shut[cur] = true
		stats.expanded += 1
		if cur == t:
			break
		var gc: float = g[cur]
		for e in range(m._off[cur], m._off[cur + 1]):
			if _blocked(m._hl[e], pm):
				continue
			var to: int = m._nb[e]
			var nd: float = gc + m._wd[e]
			if nd < float(g.get(to, INF)):
				g[to] = nd
				prev[to] = cur
				shut.erase(to)   # a rounding slip in the bound could reach a place again more cheaply
				h.push(nd + bound(to, t), to)
	if not g.has(t):
		return {}
	var stops := [m._ids[t]]
	var c := t
	while c != s:
		c = prev[c]
		stops.push_front(m._ids[c])
	return { "days": g[t], "stops": stops }


## Places within max_days of s, nearest first (ties by place number): [{ "id", "days" }]. Searches no farther.
func near(s: int, max_days: float, who := "") -> Array:
	stats.near += 1
	var pm := m._pass_mask(who)
	var dist := { s: 0.0 }
	var out := []
	var h := _Heap.new()
	h.push(0.0, s)
	var done := {}
	while h.size > 0:
		var cd := h.top_key
		var cur := h.pop()
		if done.has(cur) or cd != float(dist[cur]):
			continue
		if cd > max_days:
			break
		done[cur] = true
		out.append({ "id": m._ids[cur], "days": cd })
		for e in range(m._off[cur], m._off[cur + 1]):
			if _blocked(m._hl[e], pm):
				continue
			var to: int = m._nb[e]
			var d: float = cd + m._wd[e]
			if d <= max_days and d < float(dist.get(to, INF)):
				dist[to] = d
				h.push(d, to)
	return out


## A binary heap of (key, place), smallest first; equal keys come out by smaller place number.
class _Heap:
	var k := PackedFloat64Array()
	var v := PackedInt32Array()
	var size := 0
	var top_key: float:
		get:
			return k[0]

	func push(key: float, val: int) -> void:
		var j := size
		if j >= k.size():
			k.append(key)
			v.append(val)
		size += 1
		while j > 0:
			var up := (j - 1) >> 1
			if not (key < k[up] or (key == k[up] and val < v[up])):
				break
			k[j] = k[up]
			v[j] = v[up]
			j = up
		k[j] = key
		v[j] = val

	func pop() -> int:
		var top: int = v[0]
		size -= 1
		if size > 0:
			var lk: float = k[size]
			var lv: int = v[size]
			var i := 0
			while true:
				var c := i * 2 + 1
				if c >= size:
					break
				if c + 1 < size and (k[c + 1] < k[c] or (k[c + 1] == k[c] and v[c + 1] < v[c])):
					c += 1
				if not (k[c] < lk or (k[c] == lk and v[c] < lv)):
					break
				k[i] = k[c]
				v[i] = v[c]
				i = c
			k[i] = lk
			v[i] = lv
		return top
