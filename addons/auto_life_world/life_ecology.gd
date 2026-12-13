class_name LifeEcology
extends RefCounted
## Dungeon ecosystems (docs/12-dungeons.md, "Ecosystems"; owner L71-L74): a dungeon is a food chain. Small kinds at the
## bottom, hunters that eat them, a top kind (the boss). Mana is denser deeper down, so the strong live deep. When the
## balance breaks (overhunting, a dead boss, crowding), monsters are pushed up a floor, and what is pushed off floor 1
## leaks out as a group of that species, in its faction.
##
## Owned by LifeDungeons (w.dungeons): it runs only when the data has "species", so a world without it is unchanged (no
## new state, no extra rng draws). All state is in the dungeon's "eco" (in w.s); this object keeps only a cache of which
## regions touch (worked out from the static map data).
##
## Data: "species": { id: { tier, faction, home, spill, mana: [min, max], terrains, eats, breed, hunger, size, harvest } }
##       "dungeon_rules.ecology": { mana: { base, per_floor, by_rank }, terrains: [{ id, weight, min_depth, max_depth, room }],
##         room, full_chain_from, cast, shares, spill, own_faction, start, eat_max, starve, climb, starving_at, boom,
##         prey_over, push, crowd_to_neglect, leak_heads, clear_take, news_days,
##         quiet_when_tamed: false | true | { relic_states, when } (true: rebirth_block's states and when) }
## State per dungeon ("eco"): { cast, top, boomer, floors: [{ terrain, mana, room, cap, heads, crowded, starving, moving }],
##         out, pushed, crowd, hunted, told }

const PREY_BREED := 0.3
const HUNTER_BREED := 0.2
const HUNGER := 0.05
const TINY := 0.01

var _dm: WeakRef
## region -> { neighbour region: true }, from the map's links (static data, so it never changes a result).
var _touch: Dictionary = {}
var _touch_built := false


func _init(dungeons: LifeDungeons) -> void:
	_dm = weakref(dungeons)


var dm: LifeDungeons:
	get:
		return _dm.get_ref()


func rules() -> Dictionary:
	return dm.data.get("dungeon_rules", {}).get("ecology", {})


func species_data() -> Dictionary:
	return dm.data.get("species", {})


func _sp(id: String) -> Dictionary:
	return species_data().get(id, {})


func _tier(id: String) -> int:
	return int(_sp(id).get("tier", 0))


func _hunter(id: String) -> bool:
	return not _sp(id).get("eats", []).is_empty()


# --- Regions (L72) ----------------------------------------------------------------------

## Regions joined to this one by a link on the map.
func neighbours(region: String) -> Dictionary:
	if not _touch_built:
		_touch_built = true
		var map: LifeMap = dm.w.map
		for l: Dictionary in dm.data.get("links", []):
			var ra := map.region_of(str(l.get("a", "")))
			var rb := map.region_of(str(l.get("b", "")))
			if ra == "" or rb == "" or ra == rb:
				continue
			if not _touch.has(ra):
				_touch[ra] = {}
			if not _touch.has(rb):
				_touch[rb] = {}
			_touch[ra][rb] = true
			_touch[rb][ra] = true
	return _touch.get(region, {})


## How likely a species is in a region: 1 at home (or with no home: it lives anywhere), its spill next door, else 0.
func region_weight(id: String, region: String) -> float:
	var sd := _sp(id)
	var home: Variant = sd.get("home", "")
	var homes: Array = home if home is Array else ([] if str(home) == "" else [str(home)])
	if homes.is_empty() or homes.has(region):
		return 1.0
	var next := neighbours(region)
	for h: String in homes:
		if next.has(h):
			return float(sd.get("spill", rules().get("spill", 0.3)))
	return 0.0


# --- Making a dungeon's food chain -----------------------------------------------------------

func _mana(depth: int, rank: String) -> float:
	var m: Dictionary = rules().get("mana", {})
	var by: Dictionary = m.get("by_rank", {})
	return (float(m.get("base", 0.0)) + float(m.get("per_floor", 1.0)) * depth) * float(by.get(rank, 1.0))


static func _mana_gap(m: float, range_: Array) -> float:
	if range_.size() < 2:
		return 0.0
	if m < float(range_[0]):
		return float(range_[0]) - m
	if m > float(range_[1]):
		return m - float(range_[1])
	return 0.0


func _floor_fits(id: String, f: Dictionary) -> bool:
	var sd := _sp(id)
	if _mana_gap(float(f.mana), sd.get("mana", [])) > 0.0:
		return false
	var ts: Array = sd.get("terrains", [])
	return ts.is_empty() or str(f.terrain) == "" or ts.has(f.terrain)


## Builds d.eco. opts: { species: [ids] (a placed dungeon's own cast), room: heads a floor holds }.
func start(d: Dictionary, opts := {}) -> void:
	var r := rules()
	var floors := []
	var room := float(opts.get("room", -1.0))
	if room <= 0.0:
		room = float(r.get("room", 20.0))
	var terrains: Array = r.get("terrains", [])
	for i in maxi(1, int(d.floors)):
		var depth := i + 1
		var t := {}
		if not terrains.is_empty():
			t = _pick_terrain(terrains, depth)
		floors.append({ "terrain": str(t.get("id", "")), "mana": _mana(depth, str(d.rank)), "room": room * float(t.get("room", 1.0)),
			"cap": {}, "heads": {}, "crowded": [], "starving": [], "moving": [] })
	var cast := []
	for id: Variant in opts.get("species", []):
		if species_data().has(str(id)) and not cast.has(str(id)):
			cast.append(str(id))
	if cast.is_empty():
		cast = _pick_cast(d, floors)
	var e := { "cast": cast, "top": "", "boomer": "", "floors": floors, "out": {}, "pushed": {}, "crowd": 0.0, "hunted": {}, "told": {} }
	_sort_cast(e)
	for id: String in e.cast:
		if _tier(id) >= 3:
			e.top = id
			break
	e.boomer = _boomer(e)
	_place(e)
	d.eco = e


func _pick_terrain(list: Array, depth: int) -> Dictionary:
	var ok := list.filter(func(t): return depth >= int(t.get("min_depth", 1)) and depth <= int(t.get("max_depth", 9999)))
	if ok.is_empty():
		return {}
	var total := 0.0
	for t: Dictionary in ok:
		total += float(t.get("weight", 1.0))
	var roll := dm.w.rng.randf() * total
	for t: Dictionary in ok:
		roll -= float(t.get("weight", 1.0))
		if roll < 0.0:
			return t
	return ok.back()


## Small ranks (below full_chain_from) get one small kind and a boss (L74); bigger ones the "cast" counts per tier.
func _pick_cast(d: Dictionary, floors: Array) -> Array:
	var r := rules()
	var counts: Dictionary = r.get("cast", { "0": 2, "1": 1, "2": 1, "3": 1 })
	var from := str(r.get("full_chain_from", "C"))
	if dm.rank_index(str(d.rank)) < dm.rank_index(from):
		counts = { "0": 1, "3": 1 }
	var region := dm.w.map.region_of(str(d.place))
	var own := str(d.get("monsters", {}).get("faction", ""))
	var ids := species_data().keys()
	ids.sort()
	var lo := float(floors[0].mana)
	var hi := float(floors.back().mana)
	var tiers := counts.keys()
	tiers.sort_custom(func(a, b): return int(a) < int(b))
	var cast := []
	for tk: Variant in tiers:
		var tier := int(tk)
		var all := []
		var fit := []
		for id: String in ids:
			if _tier(id) != tier:
				continue
			var wgt := region_weight(id, region)
			if wgt <= 0.0:
				continue
			if own != "" and str(_sp(id).get("faction", "")) == own:
				wgt *= float(r.get("own_faction", 3.0))
			all.append([id, wgt])
			var m: Array = _sp(id).get("mana", [])
			var ts: Array = _sp(id).get("terrains", [])
			var mana_ok := m.size() < 2 or (float(m[0]) <= hi and float(m[1]) >= lo)
			var ground_ok := ts.is_empty() or floors.any(func(f): return str(f.terrain) == "" or ts.has(f.terrain))
			if mana_ok and ground_ok:
				fit.append([id, wgt])
		var pool := fit if not fit.is_empty() else all
		for k in int(counts[tk]):
			if pool.is_empty():
				break
			var total := 0.0
			for c: Array in pool:
				total += float(c[1])
			var roll := dm.w.rng.randf() * total
			var at := pool.size() - 1
			for j in pool.size():
				roll -= float(pool[j][1])
				if roll < 0.0:
					at = j
					break
			cast.append(pool[at][0])
			pool.remove_at(at)
	return cast


func _sort_cast(e: Dictionary) -> void:
	var order := {}
	for i in e.cast.size():
		order[e.cast[i]] = i
	e.cast.sort_custom(func(a, b): return _tier(a) < _tier(b) or (_tier(a) == _tier(b) and int(order[a]) < int(order[b])))


## The kind that booms when the boss is gone: what the top eats, else the highest tier below it.
func _boomer(e: Dictionary) -> String:
	var top: String = e.top
	var eats: Array = _sp(top).get("eats", []) if top != "" else []
	var best := ""
	for i in range(e.cast.size() - 1, -1, -1):
		var id: String = e.cast[i]
		if id == top:
			continue
		if eats.has(id):
			return id
		if best == "":
			best = id
	return best


## Puts each species on its floors (by mana and terrain; a hunter where its food lives) and sets each floor's share of
## its room per species (by tier: dungeon_rules.ecology.shares). The top kind is the boss, on the deepest floor.
func _place(e: Dictionary) -> void:
	var floors: Array = e.floors
	var on := {}   # species -> [floor index]
	for id: String in e.cast:
		if id == e.top:
			continue
		var fits := []
		for i in floors.size():
			if _floor_fits(id, floors[i]):
				fits.append(i)
		if _hunter(id):
			var food := []
			for i in floors.size():
				for x: String in _sp(id).eats:
					if on.has(x) and on[x].has(i) and not food.has(i):
						food.append(i)
			var both := fits.filter(func(i): return food.has(i))
			fits = both if not both.is_empty() else (food if not food.is_empty() else fits)
		if fits.is_empty():
			var best := 0
			var gap := INF
			for i in floors.size():
				var g := _mana_gap(float(floors[i].mana), _sp(id).get("mana", []))
				if g < gap:
					gap = g
					best = i
			fits = [best]
		on[id] = fits
	var shares: Dictionary = rules().get("shares", { "0": 4, "1": 2, "2": 1, "3": 1 })
	var start := float(rules().get("start", 1.0))
	for i in floors.size():
		var f: Dictionary = floors[i]
		var here: Array = e.cast.filter(func(id): return on.has(id) and on[id].has(i))
		var sum := 0.0
		for id: String in here:
			sum += float(shares.get(str(mini(_tier(id), 3)), 1.0))
		for id: String in here:
			var c := float(f.room) * float(shares.get(str(mini(_tier(id), 3)), 1.0)) / sum
			f.cap[id] = c
			f.heads[id] = c * start


## A new top kind (a move-in, a walking boss): it holds the dungeon; an old boss-only kind (tier 3) leaves the cast.
func retop(d: Dictionary, id: String) -> void:
	var e: Dictionary = d.eco
	if id == "" or id == e.top:
		return
	if e.top != "" and _tier(e.top) >= 3:
		e.cast.erase(e.top)
	if not e.cast.has(id):
		e.cast.append(id)
	_sort_cast(e)
	e.top = id
	e.boomer = _boomer(e)


## A monster faction moved in: its own species (the highest tier one) becomes the top kind, if it has one.
func moved_in(d: Dictionary, faction: String) -> void:
	var ids := species_data().keys()
	ids.sort()
	var best := ""
	for id: String in ids:
		if str(_sp(id).get("faction", "")) == faction and (best == "" or _tier(id) > _tier(best)):
			best = id
	if best != "":
		retop(d, best)


# --- The daily tick ---------------------------------------------------------------------------

## One day of the food chain. Per floor: hunters eat (the boss first, on the deepest floor), starving hunters shrink
## and some climb; everyone fed grows toward its share of the room; with no boss the kind below it booms toward
## room x boom; prey past its share only where something on the floor eats it (none while quiet_when_tamed holds: see _quiet). A floor over its room pushes the surplus of those over their share up one floor; off floor 1 it
## leaks out. Overcrowding adds to neglect (L71).
func tick(d: Dictionary) -> void:
	var e: Dictionary = d.eco
	var r := rules()
	var floors: Array = e.floors
	var n := floors.size()
	var boss: bool = d.boss_alive
	var top: String = e.top
	var boomer: String = "" if boss or _quiet(d) else str(e.boomer)
	var eat_max := float(r.get("eat_max", 0.1))
	var starve := float(r.get("starve", 0.3))
	var climb := float(r.get("climb", 0.5))
	var boom := float(r.get("boom", 1.5))
	var prey_over := float(r.get("prey_over", 1.0))
	var starving_at := float(r.get("starving_at", 0.5))
	var push := float(r.get("push", 1.0))
	var quiet := int(r.get("news_days", 7))
	var cast: Array = e.cast
	var all_sp := species_data()
	var up := []
	for i in n:
		up.append({})
	var out_today := {}
	var pushed := {}
	var crowd := 0.0
	for i in n:
		var f: Dictionary = floors[i]
		var h: Dictionary = f.heads
		var cap: Dictionary = f.cap
		var room := float(f.room)
		var fed := {}
		var moved := {}
		var starving := []
		var crowded := []
		# Who is eaten on this floor (DG-30): prey grows past its share (prey_over) only where something eats it; on a
		# floor with no hunter of it, it settles at its share, so a healthy small dungeon isn't crowded for ever.
		var hunted := {}
		# Eating: the top tier first.
		for k in range(cast.size() - 1, -1, -1):
			var id: String = cast[k]
			var is_top := id == top
			var cnt := 1.0 if is_top else float(h.get(id, 0.0))
			if (is_top and (not boss or i != n - 1)) or cnt <= 0.0:
				continue
			var sd: Dictionary = all_sp.get(id, {})
			var eats: Array = sd.get("eats", [])
			var want := float(sd.get("hunger", HUNGER)) * cnt
			if eats.is_empty() or want <= 0.0:
				continue
			var food := 0.0
			for x: String in eats:
				food += float(h.get(x, 0.0))
				hunted[x] = true
			var eaten := minf(want, food * eat_max * (boom if id == boomer else 1.0))
			if eaten > 0.0:
				for x: String in eats:
					if h.has(x):
						h[x] = float(h[x]) * maxf(0.0, 1.0 - eaten / food)
			if is_top:
				continue
			var got := eaten / want
			fed[id] = got
			if got < 1.0 - 1e-6:
				var lost := starve * (1.0 - got) * cnt
				h[id] = cnt - lost
				_move(i, id, lost * climb, up, out_today, moved, pushed)
				if got < starving_at:
					starving.append(id)
		# Growing.
		for id: String in cast:
			if id == top or not h.has(id):
				continue
			var cnt := float(h[id])
			var sd: Dictionary = all_sp.get(id, {})
			var hunter: bool = not sd.get("eats", []).is_empty()
			var booms := id == boomer
			var got := float(fed.get(id, 1.0))
			if cnt <= 0.0 or (hunter and got < 1.0 - 1e-6 and not booms):
				continue
			var target := room * boom if booms else float(cap.get(id, 0.0)) * (prey_over if not hunter and hunted.has(id) else 1.0)
			var rate := float(sd.get("breed", HUNTER_BREED if hunter else PREY_BREED)) * (minf(1.0, got) if booms else 1.0)
			if target > cnt:
				h[id] = cnt + rate * cnt * (1.0 - cnt / target)
		# Crowding: a floor over its room pushes up the surplus of those over their share.
		var total := 0.0
		for id: String in h:
			total += float(h[id])
		# Crowding that speeds a break (L71) counts past room; while the boss lives, past room x prey_over: a healthy
		# chain always overshoots a little and passes it up, which is not crowding (DG-30).
		var crowd_at := room * (maxf(1.0, prey_over) if boss else 1.0)
		if total > crowd_at:
			crowd += (total - crowd_at) / room
		if total > room:
			var over_by := {}
			var sum := 0.0
			for id: String in cast:
				var x := float(h.get(id, 0.0)) - float(cap.get(id, 0.0))
				if x > 0.0:
					over_by[id] = x
					sum += x
			if sum > 0.0:
				var share := minf(1.0, (total - room) / sum) * push
				for id: String in over_by:
					var m := float(over_by[id]) * share
					h[id] = float(h[id]) - m
					_move(i, id, m, up, out_today, moved, pushed)
					crowded.append(id)
		for id: String in h.keys():
			if float(h[id]) < TINY:
				h.erase(id)
		var moving := []
		for id: String in moved:
			if float(moved[id]) >= 0.5:
				moving.append(id)
		_news(d, i, "crowded", crowded, f.crowded, "the %s crowd floor %d of the dungeon near %s", quiet)
		_news(d, i, "starving", starving, f.starving, "the %s on floor %d of the dungeon near %s are starving", quiet)
		_news(d, i, "moved_up", moving, f.moving, "the %s climb up from floor %d of the dungeon near %s", quiet)
		f.crowded = crowded
		f.starving = starving
		f.moving = moving
	for i in n:
		var h: Dictionary = floors[i].heads
		for id: String in up[i]:
			h[id] = float(h.get(id, 0.0)) + float(up[i][id])
	for id: String in out_today:
		e.out[id] = float(e.out.get(id, 0.0)) + float(out_today[id])
	e.pushed = pushed
	e.crowd = crowd
	if crowd > 0.0:
		d.neglect = minf(1.0, float(d.neglect) + dm.neglect_gain(d, float(r.get("crowd_to_neglect", 0.25)) * crowd))
	_leaks(d)


func _move(i: int, id: String, x: float, up: Array, out_today: Dictionary, moved: Dictionary, pushed: Dictionary) -> void:
	if x <= 0.0:
		return
	moved[id] = float(moved.get(id, 0.0)) + x
	pushed[id] = float(pushed.get(id, 0.0)) + x
	if i == 0:
		out_today[id] = float(out_today.get(id, 0.0)) + x
	else:
		up[i - 1][id] = float(up[i - 1].get(id, 0.0)) + x


## Tells each species that newly joins a floor's list (crowded, starving, moved_up): an event and the signal, at most
## once per news_days for the same floor, list and species (so a kind on the edge doesn't flood the news).
func _news(d: Dictionary, i: int, what: String, now: Array, before: Array, text: String, quiet: int) -> void:
	for id: String in now:
		if before.has(id):
			continue
		var key := "%s:%d:%s" % [what, i + 1, id]
		var told: Dictionary = d.eco.told
		if told.has(key) and dm.w.day() - int(told[key]) < quiet:
			continue
		told[key] = dm.w.day()
		dm._tell(d, what, "dungeon_" + what, text % [id, i + 1, d.place], id, { "floor": i + 1, "species": id })


## What was pushed off floor 1 leaves as a roaming group of that species, in its faction (else the dungeon's), once
## there is at least leak_heads of it. With leak_max groups already out (or no place near), it stays on floor 1 as far
## as the floor holds (room x prey_over) and the rest scatters.
func _leaks(d: Dictionary) -> void:
	var e: Dictionary = d.eco
	if e.out.is_empty():
		return
	var at_least := float(rules().get("leak_heads", 3.0))
	for id: String in e.cast.duplicate():
		if not e.out.has(id) or float(e.out[id]) < at_least:
			continue
		var heads := float(e.out[id])
		e.out.erase(id)
		if not _leak_species(d, id, heads):
			# It can't leave (leak_max groups out, or nowhere near): it goes back on floor 1 only as far as the floor
			# holds (room x prey_over); the rest scatters in the dark (DG-30: a blocked leak used to pile up on floor 1,
			# crowding it ever more and breaking the dungeon every few days).
			var f0: Dictionary = e.floors[0]
			var h: Dictionary = f0.heads
			var total := 0.0
			for k: String in h:
				total += float(h[k])
			var fits := maxf(0.0, float(f0.room) * maxf(1.0, float(rules().get("prey_over", 1.0))) - total)
			var back := minf(heads, fits)
			if back > TINY:
				h[id] = float(h.get(id, 0.0)) + back
	for id: String in e.out.keys():
		if not e.cast.has(id):
			e.out.erase(id)


func _leak_species(d: Dictionary, id: String, heads: float) -> bool:
	var s: Dictionary = dm.s
	var f := str(_sp(id).get("faction", ""))
	if f == "" or not s.factions.has(f):
		f = str(d.monsters.get("faction", ""))
	if f == "" or not s.factions.has(f):
		dm._tell(d, "leak", "dungeon_leak", "%s scatter out of the dungeon near %s" % [id, d.place], "", { "species": id, "heads": heads })
		return true
	var out: int = s.groups.filter(func(g): return g.get("dungeon", "") == d.id and g.job == "roam").size()
	var near := dm._near(d)
	if out >= int(dm._rules().get("leak_max", 2)) or near.is_empty():
		return false
	var to: String = near[dm.w.rng.randi() % near.size()]
	var g := dm.w.factions.send(f, dm._group_kind(f), d.place, to, heads * float(_sp(id).get("size", 1.0)), "roam",
		{ "wait_hours": float(dm._rules().get("leak_wait_hours", 24.0)), "dungeon": d.id, "species": id })
	if g.is_empty():
		return false
	dm._tell(d, "leak", "dungeon_leak", "%s leak out of the dungeon near %s toward %s" % [id, d.place, to], to,
		{ "to": to, "species": id, "heads": heads })
	return true


## The species a flood is made of: the one pushed most today, else the booming one, else "" (the dungeon's monsters).
func flood_species(d: Dictionary) -> String:
	var e: Dictionary = d.eco
	var best := ""
	for id: String in e.cast:
		if float(e.pushed.get(id, 0.0)) > float(e.pushed.get(best, 0.0)):
			best = id
	if best == "" and not d.boss_alive:
		best = str(e.boomer)
	return best


# --- What players do ---------------------------------------------------------------------------

## Players take heads of a species off a floor (1 = the top floor). Returns the harvest { good: amount } from the
## species' data, times the heads taken (L73). The top kind is the boss: use beat_boss.
## A harvest is { good: amount per head } or a list [{ good, per_head, needs: [tool ids] }] (DG-24/25): an entry with
## "needs" is given only when "with" (what the hunters carry) holds at least one of those tools (any one will do, so a
## good taken "with a crystal, a spell, or both" lists both); an entry without "needs" is always given.
func hunt(d: Dictionary, floor_no: int, id: String, heads: int, by: String, with: Array = []) -> Dictionary:
	if d.is_empty() or d.state != "open" or not d.has("eco") or heads <= 0 or id == "" or id == d.eco.top:
		return {}
	var floors: Array = d.eco.floors
	if floor_no < 1 or floor_no > floors.size():
		return {}
	var h: Dictionary = floors[floor_no - 1].heads
	var have := float(h.get(id, 0.0))
	var taken := mini(heads, int(floor(have + 1e-6)))
	if taken <= 0:
		return {}
	h[id] = have - float(taken)
	if float(h[id]) < TINY:
		h.erase(id)
	d.eco.hunted[id] = int(d.eco.hunted.get(id, 0)) + taken
	var harvest := harvest_of(id, taken, with)
	dm._tell(d, "hunted", "dungeon_hunted", "%s hunted %d %s on floor %d of the dungeon near %s" % [by, taken, id, floor_no, d.place], id,
		{ "by": by, "floor": floor_no, "species": id, "heads": taken, "harvest": harvest } if with.is_empty() else
		{ "by": by, "floor": floor_no, "species": id, "heads": taken, "harvest": harvest, "with": with.duplicate() })
	# Species knowledge (life_species_lore.gd): a kill is a clue to what it was, never the name itself.
	if dm.w.species_lore.on():
		dm.w.species_lore.clue(by, id, 1)
	return harvest


## What heads of a species give with these tools: { good: amount }.
func harvest_of(id: String, heads: int, with: Array = []) -> Dictionary:
	var harvest := {}
	var table: Variant = _sp(id).get("harvest", {})
	if table is Dictionary:
		for good: String in table:
			harvest[good] = float(table[good]) * heads
	elif table is Array:
		for e: Variant in table:
			if not e is Dictionary or str(e.get("good", "")) == "":
				continue
			var needs: Array = e.get("needs", [])
			if not needs.is_empty() and not needs.any(func(t): return with.has(t)):
				continue
			var good := str(e.good)
			harvest[good] = float(harvest.get(good, 0.0)) + float(e.get("per_head", 1.0)) * heads
	return harvest


## clear_floor takes clear_take of every kind off the floors cleared (from the top down).
func cleared(d: Dictionary, count: int) -> void:
	var take := float(rules().get("clear_take", 0.5))
	var floors: Array = d.eco.floors
	for i in mini(count, floors.size()):
		var h: Dictionary = floors[i].heads
		for id: String in h.keys():
			h[id] = float(h[id]) * (1.0 - take)
			if float(h[id]) < TINY:
				h.erase(id)


## A bossless dungeon in a tamed region doesn't boom (dungeon_rules.ecology.quiet_when_tamed, owner DG-21: "stay quiet
## when tamed"). Checked every day, so the boom comes back when the region is wild again. Off by default.
func _quiet(d: Dictionary) -> bool:
	var q: Variant = rules().get("quiet_when_tamed", false)
	if not (q is Dictionary) and not bool(q):
		return false
	var rb: Dictionary = dm.data.get("dungeon_rules", {}).get("rebirth_block", {})
	var qd: Dictionary = q if q is Dictionary else {}
	var states: Array = qd.get("relic_states", rb.get("relic_states", []))
	var when := str(qd.get("when", rb.get("when", "all")))
	return dm.region_tamed(dm.w.map.region_of(str(d.place)), states, when)


## The game's picture of a dungeon: per floor its terrain, mana, room, heads per species (rounded; the top kind is the
## boss, one head on the deepest floor while it lives), and which species are crowded, starving or moving up.
func picture(d: Dictionary) -> Dictionary:
	if not d.has("eco"):
		return {}
	var e: Dictionary = d.eco
	var floors := []
	for i in e.floors.size():
		var f: Dictionary = e.floors[i]
		var heads := {}
		for id: String in e.cast:
			if f.heads.has(id) and roundi(float(f.heads[id])) > 0:
				heads[id] = roundi(float(f.heads[id]))
		if e.top != "" and d.boss_alive and i == e.floors.size() - 1:
			heads[e.top] = 1
		floors.append({ "floor": i + 1, "terrain": f.terrain, "mana": f.mana, "room": f.room, "heads": heads,
			"exact": f.heads.duplicate(), "crowded": f.crowded.duplicate(), "starving": f.starving.duplicate(), "moving": f.moving.duplicate() })
	return { "cast": e.cast.duplicate(), "top": e.top, "booming": e.boomer if not d.boss_alive and not _quiet(d) else "", "crowd": e.crowd,
		"waiting": e.out.duplicate(), "hunted": e.hunted.duplicate(), "floors": floors }
