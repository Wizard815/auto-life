class_name LifeLoot
extends RefCounted
## Loot pools (DG-3, docs/02-data-format.md "Loot pools"): an item pool (bases), a rarity list, a special-effect list and
## gen tables that can nest. A roll goes table -> base -> rarity (by rank) -> a few effects (no repeats), each with a power.
##
## Owned by LifeDungeons (w.dungeons): beat_boss uses it only when the data has "loot"; without it spoils are rolled from
## "spoils" exactly as before. This object keeps no state of its own (rolls use the world's seeded rng; spoils it makes
## are kept in w.s.spoils by LifeDungeons).
##
## Data "loot": {
##   rarities: [{ id, weight, min_rank, by_rank: { rank: weight factor }, effects: [min, max] }]   (low to high)
##   bases:    [{ id, kind, weight, ranks, min_rank, tags: { tag: weight factor } }]             the item pool
##   effects:  [{ id, weight, kinds: [base kinds], min_rarity, power: [min, max] | { rarity: [min, max], default } }]
##   tables:   { id: [{ base: id | table: id, weight }] }                                          gen tables (nest)
##   from:     { <source>: table id | { tags: { tag: table id }, ranks: { rank: table id }, table: default id } } }
## Sources are free words: the engine uses "boss" (beat_boss); a game rolls "chest", "hunt" or its own with roll().
## Ids and numbers only: names, text and what an effect really does are the game's data.

const MAX_DEPTH := 8

var _dm: WeakRef


func _init(dungeons: LifeDungeons) -> void:
	_dm = weakref(dungeons)


var dm: LifeDungeons:
	get:
		return _dm.get_ref()


func cfg() -> Dictionary:
	var l: Variant = dm.data.get("loot", {})
	return l if l is Dictionary else {}


func on() -> bool:
	return not cfg().is_empty()


func _rarity_index(id: String) -> int:
	var list: Array = cfg().get("rarities", [])
	for i in list.size():
		if str(list[i].get("id", "")) == id:
			return i
	return -1


func _base(id: String) -> Dictionary:
	for b: Dictionary in cfg().get("bases", []):
		if str(b.get("id", "")) == id:
			return b
	return {}


## The table a source rolls on, for this rank and these tags: from[source] (a tag match first, in the tags' order, then
## the rank, then its default "table"), else a table named like the source, else "" (the whole base pool).
func table_for(source: String, rank: String, tags: Array) -> String:
	var f: Variant = cfg().get("from", {}).get(source, null)
	if f is String:
		return f
	if f is Dictionary:
		for tag: Variant in tags:
			if f.get("tags", {}).has(str(tag)):
				return str(f.tags[str(tag)])
		if f.get("ranks", {}).has(rank):
			return str(f.ranks[rank])
		return str(f.get("table", ""))
	if cfg().get("tables", {}).has(source):
		return source
	return ""


## A base's weight here (0 when its ranks or min_rank leave it out), times its tag factors.
func _base_weight(b: Dictionary, rank: String, tags: Array, weight: float) -> float:
	if b.is_empty():
		return 0.0
	if b.has("ranks") and not b.ranks.has(rank):
		return 0.0
	if b.has("min_rank") and dm.rank_index(rank) < dm.rank_index(str(b.min_rank)):
		return 0.0
	var tw: Variant = b.get("tags", {})
	if tw is Dictionary:
		for tag: String in tw:
			if tags.has(tag):
				weight *= float(tw[tag])
	return maxf(0.0, weight)


## Can this table give anything at this rank (a loop or a dead end gives nothing)?
func _table_live(id: String, rank: String, tags: Array, path: Array) -> bool:
	if path.has(id) or path.size() >= MAX_DEPTH or not cfg().get("tables", {}).has(id):
		return false
	for e: Dictionary in cfg().tables[id]:
		if _entry_weight(e, rank, tags, path + [id]) > 0.0:
			return true
	return false


func _entry_weight(e: Dictionary, rank: String, tags: Array, path: Array) -> float:
	var weight := float(e.get("weight", 1.0))
	if weight <= 0.0:
		return 0.0
	if e.has("table"):
		return weight if _table_live(str(e.table), rank, tags, path) else 0.0
	return _base_weight(_base(str(e.get("base", ""))), rank, tags, weight)


static func _pick_weighted(choices: Array, total: float, r: float) -> Variant:
	var roll := r * total
	for c: Array in choices:
		roll -= float(c[1])
		if roll < 0.0:
			return c[0]
	return choices.back()[0]


## Picks a base by walking the tables (a nested table is rolled in turn). {} when nothing fits.
func _pick_base(table: String, rank: String, tags: Array) -> Dictionary:
	var rng := dm.w.rng
	if table == "":
		var choices := []
		var total := 0.0
		for b: Dictionary in cfg().get("bases", []):
			var wt := _base_weight(b, rank, tags, float(b.get("weight", 1.0)))
			if wt > 0.0:
				choices.append([b, wt])
				total += wt
		return {} if total <= 0.0 else _pick_weighted(choices, total, rng.randf())
	var path := []
	var at := table
	while true:
		if path.has(at) or path.size() >= MAX_DEPTH or not cfg().get("tables", {}).has(at):
			return {}
		path.append(at)
		var choices := []
		var total := 0.0
		for e: Dictionary in cfg().tables[at]:
			var wt := _entry_weight(e, rank, tags, path)
			if wt > 0.0:
				choices.append([e, wt])
				total += wt
		if total <= 0.0:
			return {}
		var e: Dictionary = _pick_weighted(choices, total, rng.randf())
		if e.has("table"):
			at = str(e.table)
			continue
		return _base(str(e.get("base", "")))
	return {}


func _pick_rarity(rank: String) -> Dictionary:
	var choices := []
	var total := 0.0
	for r: Dictionary in cfg().get("rarities", []):
		if r.has("min_rank") and dm.rank_index(rank) < dm.rank_index(str(r.min_rank)):
			continue
		var wt := float(r.get("weight", 1.0)) * float(r.get("by_rank", {}).get(rank, 1.0))
		if wt > 0.0:
			choices.append([r, wt])
			total += wt
	return {} if total <= 0.0 else _pick_weighted(choices, total, dm.w.rng.randf())


func _power(e: Dictionary, rarity: String) -> float:
	var p: Variant = e.get("power", [1.0, 1.0])
	if p is Dictionary:
		p = p.get(rarity, p.get("default", [1.0, 1.0]))
	if p is Array and p.size() >= 2:
		return snappedf(dm.w.rng.randf_range(float(p[0]), float(p[1])), 0.01)
	return float(p) if (p is float or p is int) else 1.0


## One roll: { base, kind, rarity, effects: [{ id, power }] }, or {} when nothing fits. Not saved: a plain roll for the
## game (chests, hunts, shops). source_or_table is a "from" source or a table id ("" rolls the whole base pool).
func roll(source_or_table: String, rank: String, tags: Array = []) -> Dictionary:
	if not on():
		return {}
	var table := table_for(source_or_table, rank, tags)
	var b := _pick_base(table, rank, tags)
	if b.is_empty():
		return {}
	var kind := str(b.get("kind", ""))
	var rar := _pick_rarity(rank)
	var rid := str(rar.get("id", ""))
	var ri := _rarity_index(rid)
	var effects := []
	var span: Array = rar.get("effects", [0, 0])
	var count := 0
	if span.size() >= 2:
		count = dm.w.rng.randi_range(int(span[0]), int(span[1]))
	elif span.size() == 1:
		count = int(span[0])
	var pool := []
	for e: Dictionary in cfg().get("effects", []):
		if e.has("kinds") and not e.kinds.has(kind):
			continue
		if e.has("min_rarity") and ri < _rarity_index(str(e.min_rarity)):
			continue
		if float(e.get("weight", 1.0)) > 0.0:
			pool.append(e)
	for i in count:
		if pool.is_empty():
			break
		var choices := []
		var total := 0.0
		for e: Dictionary in pool:
			choices.append([e, float(e.get("weight", 1.0))])
			total += float(e.get("weight", 1.0))
		var e: Dictionary = _pick_weighted(choices, total, dm.w.rng.randf())
		pool.erase(e)
		effects.append({ "id": str(e.get("id", "")), "power": _power(e, rid) })
	return { "base": str(b.get("id", "")), "kind": kind, "rarity": rid, "effects": effects }
