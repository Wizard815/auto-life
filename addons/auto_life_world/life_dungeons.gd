class_name LifeDungeons
extends LifeModule
## Dungeons v2 (docs/12-dungeons.md): places with a boss that the game's players fight.
##
##   mana     made by mana pooling at a place. Boss beaten: it crumbles and is gone, and leaves a spoil.
##   ancient  old places, or a mana dungeon that broke. Boss beaten: it never goes; it stands empty until a new boss
##            is born (rebirth_days) or a nearby monster group moves in (move_in_chance), whichever comes first.
## v1 data still loads: "artificial" reads as mana, "real" as ancient.
##
## The boss is the core: a dungeon has a claim { holder, kind, since }, held by its boss (or a group or faction that
## moved in, or whoever the game hands it to with transfer_claim). While a monster holds it, neglect builds hour by
## hour (faster at higher rank). Above leak_at the dungeon hums and a few monsters leak out now and then; at 1.0 it
## breaks (a kind picked from a weighted data list). After a break a mana dungeon is ancient, and neglect starts
## again lower, so it can break again. Players and heroes push neglect down with clear_floor and beat_boss.
## Every beaten boss leaves a spoil (rolled from data by rank and tags), unknown until identify.
## Every change is an event (so rumours carry it) and the dungeon_changed signal: born, humming, leak, broken,
## claimed, claim_moved, boss_beaten, spoil, cleared_floor, crumbling, gone, reborn, moved_in, healing, healed.
## Healing (dungeon_rules.heal): an ancient dungeon near a relic in one of heal.relic_states slowly heals and closes
## (gone) after heal.days, empty_factor times faster with no boss; a relic in heal.stop_states nearby pauses it.
## Tamed regions (owner, 2026-12-10, via the dungeons chat: "once that hearts regions is tamed they will stop spawning.
## Mana dungeons will stop spawns and same with bosses but they can still wander from elsewhere and capture a dungeon and
## cause a dungeon break. so an ancient dungeon needs to still be checked and or sealed after clearing it."): a region is
## tamed when its relics are in the given states (all of them, or any one: "tame_when"); a region with no relic never is.
## A maker with block_by "region" makes nothing in a tamed region; with dungeon_rules.rebirth_block no boss is born again
## in an empty ancient dungeon of a tamed region (it stays empty), but monsters from elsewhere can still move in
## (move_in) and, with dungeon_rules.wander_claims, a walking boss takes over an empty ancient dungeon within walk_range
## (across region borders) before it makes new ground. seal(id, by): a cleared ancient dungeon (open, no boss, no
## holder) is closed for good: sealed, then gone. One left unsealed stays open to wanderers.
## The add-on holds ids and numbers only: names, item text and real effects are the game's data.
##
## Crowding (owner DG-27, 2026-12-12: "if too many are in the area they feed on too much mana so they all break slower; it
## clutters the area/region"): with dungeon_rules.crowding, every bit of neglect a dungeon gains is multiplied by its
## region's factor max(min, 1 / (1 + per * crowd)), crowd = open dungeons in the region over free (recounted each day).
## So a crowded region's dungeons hum and break later. Event dungeons_cluttered when a region first goes over free.
## Data: "dungeons": [{ id, place, type, rank, floors, tags, break_days, rebirth_days, boss_name, monsters: { faction, size } }]
##       "dungeon_rules": { ranks, floors, speed, boss, break_knob, break_days, leak_at (or v1 warn_fraction),
##                          leak_chance, leak_size, leak_max, leak_wait_hours, breaks, after_break, flood_days,
##                          flood_groups, clear_drop, rebirth_days, crumble_hours, move_in_chance, move_in_range,
##                          claim_kinds, heal: { relic_states, range, days, empty_factor, stop_states },
##                          rebirth_block: { relic_states, when: "all" | "any" }, wander_claims: false, walk_range,
##                          start: { count, places, ranks, pick, type, neglect, claimed, break_days, rebirth_days, monsters },
##                          region_pool: { default, by_region, cost: { rank: points } },
##                          crowding: { free, per, min, count: "open" | "pool" } }
##       "spoils": [{ id, kind, weight, ranks, min_rank, tags, effects }]   (or dungeon_rules.spoils)
##       "loot": { rarities, bases, effects, tables, from }   loot pools (life_loot.gd); with it, spoils roll from these
##       faction "nest": { per_dungeon, wait_hours, kind }
##       faction "makes_dungeons": { every_days, every_knob, first_day, max, max_knob, max_range, places, rank, break_days,
##                                  rebirth_days, monsters, block_relic_states, block_range, block_by: "range" | "region",
##                                  tame_when: "all" | "any", region_max, region_max_knob, start_after: "first_tame", tame_states }
##       block_by "share": a region's tame_share cuts the chance (1 - share), none at 1, and the range rule holds too.
## Start dungeons (DG-5) open at day 0 at random free places; a "first_tame" maker waits for the first tamed region.
## A region pool (DG-6) gives each region points; every dungeon not gone holds its rank's cost (pool_left(region)).
##       (break_days / rebirth_days / rank can be a list to pick from)
## Ecosystems (owner L71-L74, LifeEcology in life_ecology.gd): with data "species", every dungeon is a food chain per
## floor (dungeon_rules.ecology). Overcrowding adds to neglect, what is pushed off floor 1 replaces the random leak, a
## flood is made of the crowded kind, hunt() harvests and ecology() shows it. Without "species", nothing changes.

signal dungeon_changed(id: String, what: String, detail: String)

## Claim kinds that may hold a dungeon (owner L40: only monsters). A game widens it with dungeon_rules.claim_kinds,
## e.g. for a monster-type player or NPC.
const MONSTER_CLAIMS := ["boss", "group"]


func setup() -> void:
	s.dungeons = {}
	s.spoils = {}
	for d: Dictionary in data.get("dungeons", []):
		var made := make(d.id, d.place, d.get("type", "mana"), _pick(d.get("break_days", -1.0)), d.get("monsters", {}), "", false,
			_pick(d.get("rebirth_days", -1.0)), str(_pick_any(d.get("rank", ""))), int(d.get("floors", 0)),
			{ "species": d.get("species", []), "room": float(d.get("room", -1.0)) })
		made.tags = d.get("tags", []).duplicate()
		made.boss_name = d.get("boss_name", "")
	if _rules().has("start"):
		_start_dungeons(_rules().start)
	if crowding_on():
		s.dungeon_crowding = { "factor": {}, "cluttered": [] }


## Old saves (v1) get the v2 fields.
func loaded() -> void:
	if not s.has("spoils"):
		s.spoils = {}
	if crowding_on() and not s.has("dungeon_crowding"):
		s.dungeon_crowding = { "factor": {}, "cluttered": [] }
	for d: Dictionary in s.dungeons.values():
		if d.has("neglect"):
			continue
		d.type = _kind(d.type)
		d.merge({ "rank": "", "floors": 1, "tags": [], "boss_name": "", "boss": 1.0, "breaks": 0, "flood_until": -1, "flood_groups": 0,
			"ground": [], "floors_cleared": 0, "neglect": 0.0, "heal": 0.0 })
		if d.has("break_at") and int(d.break_at) > w.hour:
			d.neglect = clampf(1.0 - float(int(d.break_at) - w.hour) / (_break_days(d) * 24.0), 0.0, 1.0)
		d.claim = { "holder": _boss_id(d) if d.boss_alive else "", "kind": "boss" if d.boss_alive else "", "since": w.hour }


func _rules() -> Dictionary:
	return data.get("dungeon_rules", {})


func _pick(value: Variant) -> float:
	if value is Array:
		return float(value[w.rng.randi() % value.size()]) if not value.is_empty() else -1.0
	return float(value)


func _pick_any(value: Variant) -> Variant:
	if value is Array:
		return value[w.rng.randi() % value.size()] if not value.is_empty() else ""
	return value


## v1 names read as v2 ones.
static func _kind(type: String) -> String:
	match type:
		"artificial":
			return "mana"
		"real":
			return "ancient"
	return type


# --- Ranks and floors --------------------------------------------------------------

## The rank list, lowest first (dungeon_rules.ranks).
func ranks() -> Array:
	return _rules().get("ranks", [])


func rank_index(rank: String) -> int:
	return ranks().find(rank)


## A per-rank number from dungeon_rules[key] ({ rank: value }), or default.
func _by_rank(key: String, rank: String, default: float) -> float:
	var table: Variant = _rules().get(key, {})
	if table is Dictionary:
		return float(table.get(rank, default))
	return float(table)


## Floors for a rank: dungeon_rules.floors[rank] is a number or [low, high].
func _floors_for(rank: String) -> int:
	var f: Variant = _rules().get("floors", {}).get(rank, 1)
	if f is Array:
		var lo := int(f[0])
		var hi := int(f[f.size() - 1])
		return lo if hi <= lo else lo + w.rng.randi() % (hi - lo + 1)
	return maxi(1, int(f))


func _break_days(d: Dictionary) -> float:
	var days := float(d.get("break_days", -1.0))
	return days if days > 0.0 else float(_rules().get("break_days", 30.0))


func _leak_at() -> float:
	return float(_rules().get("leak_at", _rules().get("warn_fraction", 0.7)))


func _boss_id(d: Dictionary) -> String:
	return "%s_boss_%d" % [d.id, int(d.life)]


# --- Making and reading --------------------------------------------------------------

## Opens a dungeon. "life" counts bosses born after the first, so a game can refill loot per boss.
func make(id: String, place: String, type: String, break_days: float, monsters: Dictionary, made_by := "", tell := true,
		rebirth_days := -1.0, rank := "", floors := 0, eco_opts := {}) -> Dictionary:
	var d := { "id": id, "place": place, "type": _kind(type), "state": "open", "boss_alive": true, "monsters": monsters,
		"made_by": made_by, "rank": rank, "floors": floors if floors > 0 else _floors_for(rank), "tags": [], "boss_name": "",
		"boss": _by_rank("boss", rank, 1.0), "neglect": 0.0, "warned": false, "breaks": 0, "flood_until": -1, "flood_groups": 0,
		"ground": [], "floors_cleared": 0, "heal": 0.0, "gone_at": -1, "reborn_at": -1, "rebirth_days": rebirth_days, "break_days": break_days, "life": 0,
		"claim": {} }
	d.claim = { "holder": _boss_id(d), "kind": "boss", "since": w.hour }
	s.dungeons[id] = d
	if ecology_on():
		_eco().start(d, eco_opts)
	if tell:
		_tell(d, "born", "dungeon_born", "a new dungeon opens near %s" % place)
	return d


# --- Ecosystems (life_ecology.gd) ---------------------------------------------------------

var _ecology: LifeEcology


## True when the data has "species": dungeons are food chains.
func ecology_on() -> bool:
	var sp: Variant = data.get("species", {})
	return sp is Dictionary and not sp.is_empty()


func _eco() -> LifeEcology:
	if _ecology == null:
		_ecology = LifeEcology.new(self)
	return _ecology


## Players hunt heads of a species on a floor (1 = top). Returns the harvest { good: amount } (L73); {} if none taken.
## with: the tools the hunters carry (ids); a harvest entry with "needs" is given only when one of them is here.
func hunt(id: String, floor_no: int, species: String, heads: int, by: String, with: Array = []) -> Dictionary:
	return _eco().hunt(dungeon(id), floor_no, species, heads, by, with) if ecology_on() else {}


## A dungeon's food chain for the game: { cast, top, booming, crowd, waiting, hunted, floors: [{ floor, terrain, mana,
## room, heads, exact, crowded, starving, moving }] }; {} without species data.
func ecology(id: String) -> Dictionary:
	return _eco().picture(dungeon(id)) if ecology_on() else {}


# --- Start dungeons (DG-5) ------------------------------------------------------------

## dungeon_rules.start: { count, places: [place kinds], ranks: [ranks] or { rank: weight }, pick: "random" | "highest",
## type, neglect: [low, high], claimed, break_days, rebirth_days, monsters, tags, species }. At day 0, count dungeons
## open at random free places (never a town, a relic's or a site's place, one per place; only these place kinds when
## given), seeded. A claimed one (share "claimed", default all) holds its boss; the rest are empty ancient ones waiting
## for a boss. Ids start_1, start_2, ... With region_pool each takes its rank's cost; a place whose region can't pay
## for any allowed rank is skipped.
func _start_dungeons(st: Dictionary) -> void:
	var kinds: Array = st.get("places", [])
	var ids: Array = w.map.places.keys()
	ids.sort()
	var cands := []
	for p: String in ids:
		if (kinds.is_empty() or kinds.has(w.map.kind_of(p))) and _open_ground(p) and at(p).is_empty():
			cands.append(p)
	var count := int(st.get("count", 0))
	var made := 0
	while made < count and not cands.is_empty():
		var p: String = cands.pop_at(w.rng.randi() % cands.size())
		var rank := _start_rank(st, w.map.region_of(p))
		if rank.is_empty():
			continue
		var claimed := not st.has("claimed") or w.rng.randf() < float(st.claimed)
		var type := str(_pick_any(st.get("type", "mana"))) if claimed else "ancient"
		made += 1
		var d := make("start_%d" % made, p, type, _pick(st.get("break_days", -1.0)), _pick_any(st.get("monsters", {})).duplicate(), "", false,
			_pick(st.get("rebirth_days", -1.0)), str(rank[0]), 0, { "species": st.get("species", []) })
		d.tags = st.get("tags", []).duplicate()
		var ng: Array = st.get("neglect", [])
		if ng.size() == 2:
			d.neglect = clampf(float(ng[0]) + w.rng.randf() * (float(ng[1]) - float(ng[0])), 0.0, 0.999)
		if not claimed:
			_set_claim(d, "", "")
			_start_rebirth(d)


## A start dungeon's rank for a region: [rank], or [] when the region's pool can't pay for any allowed one.
func _start_rank(st: Dictionary, region: String) -> Array:
	var allowed: Variant = st.get("ranks", ranks() if not ranks().is_empty() else [""])
	var list: Array = allowed.keys() if allowed is Dictionary else allowed
	if str(st.get("pick", "random")) == "highest":
		return _pool_best(region, list)
	var fits := list.filter(func(r): return pool_fits(region, str(r)))
	if fits.is_empty():
		return []
	if allowed is Dictionary:
		var total := 0.0
		for r: Variant in fits:
			total += float(allowed[r])
		var roll := w.rng.randf() * total
		for r: Variant in fits:
			roll -= float(allowed[r])
			if roll < 0.0:
				return [str(r)]
		return [str(fits.back())]
	return [str(fits[w.rng.randi() % fits.size()])]


# --- Crowding (DG-27) -------------------------------------------------------------------

## True when dungeon_rules.crowding is set.
func crowding_on() -> bool:
	return _rules().has("crowding")


func _crowding() -> Dictionary:
	return _rules().get("crowding", {})


## Every increase of a dungeon's neglect goes through here (the hourly timer, ecology's crowd_to_neglect, ...).
## With crowding: amount times the region's factor from today's count. Without: amount, untouched.
func neglect_gain(d: Dictionary, amount: float) -> float:
	if amount <= 0.0 or not crowding_on():
		return amount
	var region := w.map.region_of(d.place)
	var st: Dictionary = s.get("dungeon_crowding", {})
	var f: Dictionary = st.get("factor", {})
	return amount * (float(f[region]) if f.has(region) else float(region_crowd(region).factor))


## How crowded a region is now: { open, crowd, factor }. open: its open dungeons. crowd: how many over
## crowding.free (count "pool": the region's pool use share over free, in dungeons; see docs/12). factor: what every
## neglect gain there is multiplied by, max(min, 1 / (1 + per * crowd)); 1 without crowding.
func region_crowd(region: String) -> Dictionary:
	var open := 0
	var held := 0
	for d: Dictionary in s.dungeons.values():
		if d.state != "gone" and w.map.region_of(d.place) == region:
			held += 1
			if d.state == "open":
				open += 1
	return _crowd_of(region, open, held)


func _crowd_of(region: String, open: int, held: int) -> Dictionary:
	if not crowding_on():
		return { "open": open, "crowd": 0.0, "factor": 1.0 }
	var c := _crowding()
	var crowd := 0.0
	if str(c.get("count", "open")) == "pool":
		# Pool share over free, turned into dungeons: n held * (1 - free * size / used). With equal costs this is
		# exactly "dungeons held over the number that fills free of the pool".
		var size := pool_size(region)
		var used := pool_used(region) if held > 0 else 0.0
		var free_pts := float(c.get("free", 0.5)) * size
		if not is_inf(size) and size > 0.0 and used > free_pts:
			crowd = float(held) * (1.0 - free_pts / used)
	else:
		crowd = maxf(0.0, float(open) - float(c.get("free", 1)))
	var factor := maxf(float(c.get("min", 0.25)), 1.0 / (1.0 + float(c.get("per", 0.25)) * crowd))
	return { "open": open, "crowd": crowd, "factor": factor }


## Once a day: recount every region with a dungeon (or flagged cluttered), keep today's factors, tell new clutter.
func _crowding_day() -> void:
	var open := {}
	var held := {}
	var at := {}
	for d: Dictionary in s.dungeons.values():
		if d.state == "gone":
			continue
		var r := w.map.region_of(d.place)
		if not at.has(r) or str(d.place) < str(at[r]):
			at[r] = d.place   # the event's place (so its region field is the region)
		held[r] = int(held.get(r, 0)) + 1
		open[r] = int(open.get(r, 0)) + (1 if d.state == "open" else 0)
	var st: Dictionary = s.dungeon_crowding
	var was: Array = st.cluttered
	var regions := held.keys()
	for r: String in was:
		if not regions.has(r):
			regions.append(r)
	regions.sort()
	var factor := {}
	var cluttered := []
	for r: String in regions:
		var rc := _crowd_of(r, int(open.get(r, 0)), int(held.get(r, 0)))
		factor[r] = rc.factor
		if float(rc.crowd) > 0.0:
			cluttered.append(r)
			if not was.has(r):
				w.event("dungeons_cluttered", str(at.get(r, "")), "the dungeons of %s crowd each other and drink the mana thin" % r,
					{ "region": r, "open": rc.open, "crowd": rc.crowd })
	st.factor = factor
	st.cluttered = cluttered


# --- Region rank pool (DG-6) -----------------------------------------------------------

## True when dungeon_rules.region_pool is set.
func pool_on() -> bool:
	return _rules().has("region_pool")


## A region's whole pool: region_pool.by_region[region], else region_pool.default; INF with no pool for it.
func pool_size(region: String) -> float:
	var rp: Dictionary = _rules().get("region_pool", {})
	var by: Dictionary = rp.get("by_region", {})
	if by.has(region):
		return float(by[region])
	return float(rp.default) if rp.has("default") else INF


## What a rank costs: region_pool.cost[rank], else its place in dungeon_rules.ranks counting from 1; "" costs 0.
func rank_cost(rank: String) -> float:
	var cost: Dictionary = _rules().get("region_pool", {}).get("cost", {})
	if cost.has(rank):
		return float(cost[rank])
	return float(rank_index(rank) + 1) if rank != "" else 0.0


## Points the region's dungeons hold now: every dungeon there that isn't gone (start, made, placed or the game's own).
func pool_used(region: String) -> float:
	var used := 0.0
	for d: Dictionary in s.dungeons.values():
		if d.state != "gone" and w.map.region_of(d.place) == region:
			used += rank_cost(str(d.rank))
	return used


## Points left in a region's pool (INF with no pool; below 0 when placed data holds more than the pool).
func pool_left(region: String) -> float:
	var size := pool_size(region)
	return size if is_inf(size) else size - pool_used(region)


## True when a dungeon of this rank fits what is left in the region's pool (always without region_pool).
func pool_fits(region: String, rank: String) -> bool:
	return not pool_on() or pool_left(region) >= rank_cost(rank)


## The highest of these ranks that fits the region's pool: [rank], or [] when none does.
func _pool_best(region: String, allowed: Array) -> Array:
	var best := []
	for r: Variant in allowed:
		if pool_fits(region, str(r)) and (best.is_empty() or rank_index(str(r)) > rank_index(str(best[0]))):
			best = [str(r)]
	return best


func at(place: String) -> Array:
	return s.dungeons.values().filter(func(d): return d.place == place and d.state != "gone")


func dungeon(id: String) -> Dictionary:
	return s.dungeons.get(id, {})


## Who holds a dungeon's claim ("" = empty).
func holder(id: String) -> String:
	return str(dungeon(id).get("claim", {}).get("holder", ""))


# --- The claim ------------------------------------------------------------------------

## Kinds that may hold a claim: dungeon_rules.claim_kinds, default boss and group (monsters only, L40).
func claim_kinds() -> Array:
	return _rules().get("claim_kinds", MONSTER_CLAIMS)


## Hands a dungeon's claim on. kind is a free word; left "" it is "group" for a monster faction, "faction" for
## another faction, "agent" for an agent id, else "boss". Only kinds in claim_kinds() may hold one (L40: monsters;
## a game adds its own kind for a monster-type player or NPC). to "" leaves it empty. Returns false when refused.
func transfer_claim(id: String, to: String, kind := "") -> bool:
	var d: Dictionary = s.dungeons.get(id, {})
	if d.is_empty() or d.state != "open":
		return false
	var was: String = d.claim.holder
	if kind == "":
		if s.factions.has(to):
			kind = "group" if data.get("factions", {}).get(to, {}).get("kind", "") == "monster" else "faction"
		else:
			kind = "agent" if s.agents.has(to) else "boss"
	if to != "" and not claim_kinds().has(kind):
		return false
	_set_claim(d, to, kind if to != "" else "")
	if to == "":
		_start_rebirth(d)
	_tell(d, "claim_moved", "dungeon_claim_moved", "the dungeon near %s passes from %s to %s" % [d.place, was, to], to,
		{ "from": was, "to": to })
	return true


func _set_claim(d: Dictionary, to: String, kind: String) -> void:
	d.claim = { "holder": to, "kind": kind, "since": w.hour }
	d.boss_alive = to != ""
	if to != "":
		d.reborn_at = -1


# --- What players and heroes do ------------------------------------------------------

## Players or heroes cleared some floors: neglect drops by clear_drop for all floors, in proportion.
func clear_floor(id: String, by: String, floors := 1) -> void:
	var d: Dictionary = s.dungeons.get(id, {})
	if d.is_empty() or d.state != "open" or floors <= 0:
		return
	var drop := float(_rules().get("clear_drop", 0.5)) * float(floors) / float(maxi(1, int(d.floors)))
	d.neglect = maxf(0.0, float(d.neglect) - drop)
	d.floors_cleared = int(d.floors_cleared) + floors
	if d.has("eco"):
		_eco().cleared(d, floors)
	_tell(d, "cleared_floor", "dungeon_floor_cleared", "%s cleared %d floor(s) of the dungeon near %s" % [by, floors, d.place], by, { "by": by })


## The game beat a dungeon's boss (its current claim holder). Returns the spoil given to by ({} if none).
func beat_boss(id: String, by: String) -> Dictionary:
	var d: Dictionary = s.dungeons.get(id, {})
	if d.is_empty() or d.state != "open" or not d.boss_alive:
		return {}
	var boss: String = d.claim.holder
	_set_claim(d, "", "")
	d.neglect = 0.0
	d.flood_until = -1
	_tell(d, "boss_beaten", "boss_beaten", "%s beat the boss of the dungeon near %s" % [by, d.place], by, { "by": by, "boss": boss })
	var sp := _make_spoil(d, boss, by)
	if d.type == "mana":
		d.state = "crumbling"
		d.gone_at = w.hour + int(_rules().get("crumble_hours", 1))
		_tell(d, "crumbling", "dungeon_crumbling", "the dungeon near %s is crumbling" % d.place)
	else:
		_start_rebirth(d)
	if s.agents.has(by):
		w.agents.agent(by).fame = float(w.agents.agent(by).fame) + 2.0
	return sp


func _start_rebirth(d: Dictionary) -> void:
	if d.type != "ancient":
		return
	var rebirth := float(d.get("rebirth_days", -1.0))
	if rebirth < 0.0:
		rebirth = float(_rules().get("rebirth_days", 5.0))
	d.reborn_at = w.hour + int(rebirth * 24.0)


# --- Spoils ---------------------------------------------------------------------------

func _spoil_table() -> Array:
	return data.get("spoils", _rules().get("spoils", []))


## Rolls one spoil by rank and tags: { id, from_boss, dungeon, rank, kind, effects, known, holder, known_by }.
## With data "loot" it is rolled from the loot pools (source "boss") and also keeps base and rarity, and its effects are
## [{ id, power }]; without it, from "spoils" as before.
func _make_spoil(d: Dictionary, boss: String, by: String) -> Dictionary:
	if _loot().on():
		var sp := _store_spoil(_loot().roll("boss", str(d.rank), d.get("tags", [])), str(d.rank), by, d.id, boss)
		_tell(d, "spoil", "dungeon_spoil", "%s took something from the boss of the dungeon near %s" % [by, d.place], sp.id,
			{ "by": by, "spoil": sp.id })
		return spoil(sp.id)
	var ri := rank_index(d.rank)
	var choices := []
	var total := 0.0
	for e: Dictionary in _spoil_table():
		if e.has("ranks") and not e.ranks.has(d.rank):
			continue
		if e.has("min_rank") and ri < rank_index(e.min_rank):
			continue
		var weight := float(e.get("weight", 1.0))
		for tag: String in e.get("tags", {}):
			if d.tags.has(tag):
				weight *= float(e.tags[tag])
		if weight > 0.0:
			choices.append([e, weight])
			total += weight
	var kind := ""
	var effects := []
	if total > 0.0:
		var roll := w.rng.randf() * total
		var pick: Dictionary = choices.back()[0]
		for c: Array in choices:
			roll -= float(c[1])
			if roll < 0.0:
				pick = c[0]
				break
		kind = pick.get("kind", "")
		effects = pick.get("effects", [pick.get("id", "")]).duplicate()
	var sp := { "id": "spoil_%d" % w.new_id(), "from_boss": boss, "dungeon": d.id, "rank": d.rank, "kind": kind,
		"effects": effects, "known": false, "holder": by, "known_by": [] }
	s.spoils[sp.id] = sp
	_tell(d, "spoil", "dungeon_spoil", "%s took something from the boss of the dungeon near %s" % [by, d.place], sp.id,
		{ "by": by, "spoil": sp.id })
	return spoil(sp.id)


## A spoil as its holder sees it: kind and effects (and a loot spoil's base and rarity) only once known.
func spoil(id: String) -> Dictionary:
	var sp: Dictionary = s.spoils.get(id, {})
	var out := sp.duplicate(true)
	if not sp.is_empty() and not sp.known:
		out.kind = ""
		out.effects = []
		if sp.has("base"):
			out.base = ""
			out.rarity = ""
	return out


# --- Loot pools (life_loot.gd) ----------------------------------------------------------

var _loot_helper: LifeLoot


func _loot() -> LifeLoot:
	if _loot_helper == null:
		_loot_helper = LifeLoot.new(self)
	return _loot_helper


## True when the data has "loot".
func loot_on() -> bool:
	return _loot().on()


## A plain roll from the loot pools for the game (a chest, a hunt, a shop): { base, kind, rarity, effects: [{ id, power }] }
## or {} (no "loot" data, or nothing fits). source_or_table: a "from" source ("boss", "chest", "hunt", ...) or a table
## id; "" rolls the whole base pool. Nothing is saved; use spoil_from to keep it as an unknown spoil.
func roll_loot(source_or_table: String, rank: String, tags: Array = []) -> Dictionary:
	return _loot().roll(source_or_table, rank, tags)


## Rolls loot and keeps it as a spoil held by holder, unknown until identify (as a boss's spoil). Returns it as the
## holder sees it; {} when nothing was rolled. No event: the game tells its own chests.
func spoil_from(source_or_table: String, rank: String, tags: Array, holder: String, dungeon_id := "") -> Dictionary:
	var r := _loot().roll(source_or_table, rank, tags)
	if r.is_empty():
		return {}
	return spoil(_store_spoil(r, rank, holder, dungeon_id, "").id)


func _store_spoil(r: Dictionary, rank: String, by: String, dungeon_id: String, boss: String) -> Dictionary:
	var sp := { "id": "spoil_%d" % w.new_id(), "from_boss": boss, "dungeon": dungeon_id, "rank": rank,
		"kind": str(r.get("kind", "")), "base": str(r.get("base", "")), "rarity": str(r.get("rarity", "")),
		"effects": r.get("effects", []).duplicate(true), "known": false, "holder": by, "known_by": [] }
	s.spoils[sp.id] = sp
	return sp


func spoils_of(holder_id: String) -> Array:
	return s.spoils.values().filter(func(sp): return sp.holder == holder_id).map(func(sp): return spoil(sp.id))


## A reveal (a game's detect-magic): the spoil's kind and effects are known from now on. Returns what it shows.
func identify(id: String, by: String) -> Dictionary:
	var sp: Dictionary = s.spoils.get(id, {})
	if sp.is_empty():
		return {}
	sp.known = true
	if not sp.known_by.has(by):
		sp.known_by.append(by)
	return spoil(id)


## The game hands a spoil to someone else (trade, theft, a gift).
func give_spoil(id: String, to: String) -> void:
	if s.spoils.has(id):
		s.spoils[id].holder = to


# --- The clock ------------------------------------------------------------------------

func hourly() -> void:
	var knob := w.knob(_rules().get("break_knob", ""))
	for d: Dictionary in s.dungeons.values():
		match d.state:
			"open":
				if d.boss_alive and claim_kinds().has(d.claim.kind):
					_neglect(d, knob)
				elif not d.boss_alive and d.type == "ancient" and int(d.reborn_at) >= 0 and w.hour >= int(d.reborn_at) \
						and not _rebirth_blocked(d):
					d.life = int(d.life) + 1
					_set_claim(d, _boss_id(d), "boss")
					_tell(d, "reborn", "dungeon_reborn", "a new boss was born in the dungeon near %s" % d.place, d.claim.holder)
				if int(d.flood_until) >= 0 and w.hour >= int(d.flood_until):
					d.flood_until = -1
			"crumbling":
				if w.hour >= int(d.gone_at):
					d.state = "gone"
					_tell(d, "gone", "dungeon_gone", "the dungeon near %s is gone" % d.place)


func _neglect(d: Dictionary, knob: float) -> void:
	d.neglect = float(d.neglect) + neglect_gain(d, _by_rank("speed", d.rank, 1.0) * knob / (_break_days(d) * 24.0))
	if float(d.neglect) < _leak_at():
		return
	if not d.warned:
		d.warned = true
		_tell(d, "humming", "dungeon_humming", "the dungeon near %s is humming" % d.place)
	if float(d.neglect) >= 1.0:
		_break(d)
	elif not d.has("eco") and w.rng.randf() < float(_rules().get("leak_chance", 0.5)) / 24.0:
		_leak(d)   # with an ecosystem, leaks come from crowding instead (LifeEcology)


## A few monsters get out early (mana overflow) and roam the places nearby.
func _leak(d: Dictionary) -> void:
	var f: String = d.monsters.get("faction", "")
	if f == "" or not s.factions.has(f):
		return
	var out: int = s.groups.filter(func(g): return g.get("dungeon", "") == d.id and g.job == "roam").size()
	var near := _near(d)
	if out >= int(_rules().get("leak_max", 2)) or near.is_empty():
		return
	var size := _pick(_rules().get("leak_size", [1, 2, 3]))
	var to: String = near[w.rng.randi() % near.size()]
	var g := w.factions.send(f, _group_kind(f), d.place, to, size, "roam",
		{ "wait_hours": float(_rules().get("leak_wait_hours", 24.0)), "dungeon": d.id })
	if not g.is_empty():
		_tell(d, "leak", "dungeon_leak", "monsters leak out of the dungeon near %s toward %s" % [d.place, to], to, { "to": to })


func _group_kind(f: String) -> String:
	return str(data.get("factions", {}).get(f, {}).get("nest", {}).get("kind", "monsters"))


func _near(d: Dictionary) -> Array:
	return w.map.within(d.place, w.rule("nest_range", 1.5)).map(func(n): return n.id).filter(func(id): return id != d.place)


## It breaks loose: a kind from the weighted dungeon_rules.breaks list. A mana dungeon is ancient afterwards.
## flood, spread and boss_walks are built in; any other kind is only told (the game does the rest).
func _break(d: Dictionary) -> void:
	var list: Array = _rules().get("breaks", [{ "kind": "flood", "weight": 1 }])
	var total := 0.0
	for b: Dictionary in list:
		total += float(b.get("weight", 1.0))
	var pick: Dictionary = list.back() if not list.is_empty() else { "kind": "flood" }
	var roll := w.rng.randf() * total
	for b: Dictionary in list:
		roll -= float(b.get("weight", 1.0))
		if roll < 0.0:
			pick = b
			break
	var kind: String = pick.get("kind", "flood")
	var was: String = d.type
	d.type = "ancient"
	d.breaks = int(d.breaks) + 1
	d.warned = false
	d.neglect = float(_rules().get("after_break", 0.3))
	_tell(d, "broken", "dungeon_break", "the dungeon near %s broke loose (%s)%s" % [d.place, kind, "; it is ancient now" if was == "mana" else ""],
		kind, { "break": kind, "was": was })
	match kind:
		"flood":
			d.flood_until = w.hour + int(float(pick.get("days", _rules().get("flood_days", 10))) * 24.0)
			d.flood_groups = int(pick.get("groups", _rules().get("flood_groups", 2)))
			for i in int(d.flood_groups):
				_flood_group(d)
		"spread":
			_spread(d)
		"boss_walks":
			_boss_walks(d)


## Flood: raiders pour out at nearby towns, and more follow each day, until one is beaten or flood_days pass.
func _flood_group(d: Dictionary) -> void:
	var f: String = d.monsters.get("faction", "")
	if f == "" or not s.factions.has(f):
		return
	var towns := w.map.within(d.place, w.rule("flood_range", 3.0)).map(func(n): return n.id).filter(func(id): return s.settlements.has(id))
	if towns.is_empty():
		return
	var to: String = towns[w.rng.randi() % towns.size()]
	var extra := { "dungeon": d.id, "flood": true }
	if d.has("eco"):
		# A flood is made of whatever is crowded: that species, in its faction when it has one.
		var sp := _eco().flood_species(d)
		if sp != "":
			extra.species = sp
			var sf := str(data.species.get(sp, {}).get("faction", ""))
			if sf != "" and s.factions.has(sf):
				f = sf
	w.factions.send(f, _group_kind(f), d.place, to, float(d.monsters.get("size", 4.0)), "raid", extra)


## Spread: the dungeon's ground grows over a nearby place that isn't a town (a lair of its monsters there).
func _spread(d: Dictionary) -> void:
	var free := _near(d).filter(func(id): return _open_ground(id) and not s.lairs.has(id) and not d.ground.has(id))
	if free.is_empty():
		return
	var to: String = free[w.rng.randi() % free.size()]
	d.ground.append(to)
	var f: String = d.monsters.get("faction", "")
	if f != "" and s.factions.has(f):
		w.factions.make_lair(to, f, float(d.monsters.get("size", 4.0)), false)
	w.event("dungeon_spread", d.place, "the ground of the dungeon near %s spreads to %s" % [d.place, to], { "dungeon": d.id, "to": to })


## Boss walks: the boss leaves to claim new ground (an ancient dungeon at a free place nearby); this one stands empty.
func _boss_walks(d: Dictionary) -> void:
	var boss: String = d.claim.holder
	var free := _near(d).filter(func(id): return _open_ground(id) and at(id).is_empty())
	_set_claim(d, "", "")
	_start_rebirth(d)
	# With wander_claims: an empty ancient dungeon in reach (any region, tamed or not) is taken over first.
	if _rules().get("wander_claims", false):
		var reach := float(_rules().get("walk_range", float(_rules().get("move_in_range", 2.0)) * 2.0))
		var empty := []
		for n: Dictionary in w.map.within(d.place, reach):
			for e: Dictionary in at(n.id):
				if e.id != d.id and e.type == "ancient" and e.state == "open" and not e.boss_alive and str(e.claim.holder) == "":
					empty.append(e)
		if not empty.is_empty():
			var e: Dictionary = empty[w.rng.randi() % empty.size()]
			e.monsters = d.monsters.duplicate()
			e.reborn_at = -1
			_set_claim(e, boss, "boss")
			if e.has("eco") and d.has("eco"):
				_eco().retop(e, d.eco.top)
			_tell(e, "claimed", "dungeon_claimed", "the boss of the dungeon near %s takes over the empty dungeon near %s" % [d.place, e.place], boss,
				{ "from_dungeon": d.id })
			return
	if pool_on():
		free = free.filter(func(p): return pool_fits(w.map.region_of(p), str(d.rank)))
	if free.is_empty():
		return
	var to: String = free[w.rng.randi() % free.size()]
	var nd := make("%s_%d" % [d.id, w.hour], to, "ancient", float(d.break_days), d.monsters.duplicate(), d.made_by, false,
		float(d.rebirth_days), d.rank, 0, { "species": d.eco.cast.duplicate() } if d.has("eco") else {})
	nd.tags = d.tags.duplicate()
	nd.boss_name = d.boss_name
	_set_claim(nd, boss, "boss")
	_tell(nd, "claimed", "dungeon_claimed", "the boss of the dungeon near %s claims new ground at %s" % [d.place, to], boss,
		{ "from_dungeon": d.id })


## A place a dungeon can spread to or a walking boss can claim: not a town, and not a relic's or a site's place.
func _open_ground(place: String) -> bool:
	if s.settlements.has(place) or not w.sites.sites_at(place).is_empty():
		return false
	for r: Dictionary in data.get("relics", []):
		if r.get("place", "") == place:
			return false
	return true


## Called by LifeFactions when a group out of a dungeon is lost: a beaten flood group ends the flood.
func group_lost(g: Dictionary) -> void:
	var d: Dictionary = s.dungeons.get(g.get("dungeon", ""), {})
	if not d.is_empty() and g.get("flood", false):
		d.flood_until = -1


func daily() -> void:
	if crowding_on():
		_crowding_day()
	var eco_on := ecology_on()
	for d: Dictionary in s.dungeons.values():
		if d.state != "open":
			continue
		if eco_on:
			if not d.has("eco"):
				_eco().start(d)   # an old save, or species added later
			_eco().tick(d)
		if int(d.flood_until) >= 0:
			var out: int = s.groups.filter(func(g): return g.get("dungeon", "") == d.id and g.get("flood", false)).size()
			if out < int(d.flood_groups):
				_flood_group(d)
		if not d.boss_alive and d.type == "ancient":
			_move_in(d)
		if d.type == "ancient":
			_heal(d)
	for f: String in data.get("factions", {}):
		var fd: Dictionary = data.factions[f]
		if fd.has("nest"):
			_nest(f, fd.nest)
		if fd.has("makes_dungeons"):
			_maker(f, fd.makes_dungeons)


## Healing: relics in heal.relic_states within heal.range days (default rules.nest_range) heal an ancient dungeon a
## little each day (1 / heal.days, times heal.empty_factor with no boss); one in heal.stop_states in range pauses it.
## At 1 it closes for good: healed, then gone.
func _heal(d: Dictionary) -> void:
	var h: Dictionary = _rules().get("heal", {})
	if h.is_empty() or s.relics.is_empty():
		return
	var reach := float(h.get("range", w.rule("nest_range", 1.5)))
	var near := false
	for id: String in s.relics:
		var st: String = s.relics[id].state
		var heals: bool = h.get("relic_states", []).has(st)
		var stops: bool = h.get("stop_states", []).has(st)
		if not heals and not stops:
			continue
		if w.map.days(w.relics.place_of(id), d.place) > reach:
			continue
		if stops:
			return
		near = true
	if not near:
		return
	var step := (float(h.get("empty_factor", 1.0)) if not d.boss_alive else 1.0) / maxf(float(h.get("days", 180.0)), 0.01)
	if float(d.heal) <= 0.0:
		_tell(d, "healing", "dungeon_healing", "the dungeon near %s begins to heal" % d.place)
	d.heal = minf(1.0, float(d.heal) + step)
	if float(d.heal) >= 1.0:
		d.state = "gone"
		_set_claim(d, "", "")
		d.reborn_at = -1
		d.flood_until = -1
		_tell(d, "healed", "dungeon_healed", "the dungeon near %s has healed and closed" % d.place)
		_tell(d, "gone", "dungeon_gone", "the dungeon near %s is gone" % d.place)


## An empty ancient dungeon: a group from a nearby monster lair may move in and claim it.
func _move_in(d: Dictionary) -> void:
	if float(_rules().get("move_in_chance", 0.0)) <= 0.0 or w.rng.randf() >= float(_rules().move_in_chance):
		return
	var near := w.map.within(d.place, float(_rules().get("move_in_range", 2.0))).map(func(n): return n.id)
	var lairs := near.filter(func(p): return _monster_lair(p))
	if lairs.is_empty():
		return
	var lp: String = lairs[w.rng.randi() % lairs.size()]
	var l: Dictionary = s.lairs[lp]
	var size := minf(float(l.members) * 0.5, float(d.monsters.get("size", 4.0)))
	l.members = float(l.members) - size
	d.monsters = { "faction": l.faction, "size": size }
	_set_claim(d, l.faction, "group")
	if d.has("eco"):
		_eco().moved_in(d, l.faction)
	_tell(d, "moved_in", "dungeon_moved_in", "%s from %s move into the empty dungeon near %s" % [l.faction, lp, d.place], l.faction,
		{ "faction": l.faction, "from": lp })


func _monster_lair(place: String) -> bool:
	return s.lairs.has(place) and float(s.lairs[place].members) >= 2.0 \
		and data.get("factions", {}).get(s.lairs[place].faction, {}).get("kind", "") == "monster"


## Monsters from ancient dungeons with a living boss roam the places next to them, then go back in.
func _nest(f: String, nest: Dictionary) -> void:
	for d: Dictionary in s.dungeons.values():
		if d.state != "open" or d.type != "ancient" or not d.boss_alive or d.monsters.get("faction", "") != f:
			continue
		var out: int = s.groups.filter(func(g): return g.faction == f and g.home == d.place and not g.has("dungeon")).size()
		var near: Array = w.map.within(d.place, w.rule("nest_range", 1.5)).filter(func(n): return n.id != d.place)
		if out >= int(nest.get("per_dungeon", 1)) or near.is_empty():
			continue
		var to: String = near[w.rng.randi() % near.size()].id
		w.factions.send(f, nest.get("kind", "horde"), d.place, to, float(d.monsters.get("size", 4.0)), "roam",
			{ "wait_hours": float(nest.get("wait_hours", 24.0)) })


## A region is tamed when its relics are in these states: "all" of them (default) or "any" one. No relic: never tamed.
func region_tamed(region: String, states: Array, when := "all") -> bool:
	var c := _tame_count(region, states)
	if c.x == 0:
		return false
	return c.y > 0 if when == "any" else c.y == c.x


## How tamed a region is (DG-13): its relics in these states / all its relics (0, 0.5, 1 ...); 0 with no relic.
func tame_share(region: String, states: Array) -> float:
	var c := _tame_count(region, states)
	return float(c.y) / float(c.x) if c.x > 0 else 0.0


## (relics in the region, those of them in the states); (0, 0) for no region or no states.
func _tame_count(region: String, states: Array) -> Vector2i:
	if region == "" or states.is_empty():
		return Vector2i.ZERO
	var n := 0
	var tamed := 0
	for id: String in s.relics:
		if w.map.region_of(w.relics.place_of(id)) != region:
			continue
		n += 1
		if states.has(s.relics[id].state):
			tamed += 1
	return Vector2i(n, tamed)


## True when any region is tamed (all its relics in these states).
func any_tamed(states: Array) -> bool:
	var regions := []
	for id: String in s.relics:
		var r := w.map.region_of(w.relics.place_of(id))
		if r != "" and not regions.has(r):
			regions.append(r)
	regions.sort()
	for r: String in regions:
		if region_tamed(r, states):
			return true
	return false


## A maker with start_after "first_tame" (DG-5) waits until any region is tamed (relics in tame_states, else its
## block_relic_states, else rebirth_block's states). Once open it stays open: the day is kept in s.maker_open[faction].
## Returns that day, or -1 while it waits.
func maker_opened(f: String) -> int:
	if s.has("maker_open") and s.maker_open.has(f):
		return int(s.maker_open[f])
	return -1


func _maker_gate(f: String, m: Dictionary) -> int:
	var day := maker_opened(f)
	if day >= 0:
		return day
	var states: Array = m.get("tame_states", m.get("block_relic_states", _rules().get("rebirth_block", {}).get("relic_states", [])))
	if not any_tamed(states):
		return -1
	if not s.has("maker_open"):
		s.maker_open = {}
	s.maker_open[f] = w.day()
	_tell_world("dungeon_makers_open", "with a region tamed, new dungeons can form again", { "faction": f })
	return w.day()


## No boss is born again while the dungeon's region is tamed (dungeon_rules.rebirth_block).
func _rebirth_blocked(d: Dictionary) -> bool:
	var rb: Dictionary = _rules().get("rebirth_block", {})
	return not rb.is_empty() and region_tamed(w.map.region_of(d.place), rb.get("relic_states", []), str(rb.get("when", "all")))


## Seals a cleared ancient dungeon for good (open, no boss, no one holding it): sealed, then gone. Who may seal is the
## game's to decide. Returns false when it can't be sealed.
func seal(id: String, by := "") -> bool:
	var d: Dictionary = s.dungeons.get(id, {})
	if d.is_empty() or d.type != "ancient" or d.state != "open" or d.boss_alive or str(d.claim.get("holder", "")) != "":
		return false
	d.state = "gone"
	d.reborn_at = -1
	d.flood_until = -1
	d.sealed_by = by
	_tell(d, "sealed", "dungeon_sealed", "the dungeon near %s is sealed" % d.place, by, { "by": by })
	_tell(d, "gone", "dungeon_gone", "the dungeon near %s is gone" % d.place)
	return true


## True when a relic in one of these states is within reach days of the place.
func relic_near(place: String, states: Array, reach: float) -> bool:
	for id: String in s.relics:
		if states.has(s.relics[id].state) and w.map.days(w.relics.place_of(id), place) <= reach:
			return true
	return false


## A maker's cap: "max" scaled by the "max_knob" setting (a relic state can move it, like every_knob), rounded, then
## kept inside "max_range" [low, high] when given.
func max_made(m: Dictionary) -> int:
	var cap := roundi(float(m.get("max", 3)) * w.knob(m.get("max_knob", "")))
	var limits: Array = m.get("max_range", [])
	if limits.size() == 2:
		cap = clampi(cap, int(limits[0]), int(limits[1]))
	return cap


## Opens a new mana dungeon every few days at one of its places, up to "max" open mana ones at once. One that broke
## (now ancient) no longer counts, so new ones keep forming (owner, 2026-12-09).
## start_after "first_tame": nothing (and no knob) counts until the gate opens; the first one comes every_days later.
## block_by "share" (DG-13): a fully tamed region gets none, a partly tamed one (tame_share) gets one only with chance
## 1 - share, and never within block_range of a relic in block_relic_states (both rules at once).
## With region_pool (DG-6): the highest of its ranks that fits what is left in the place's region; regions that can't
## pay for any are skipped.
func _maker(f: String, m: Dictionary) -> void:
	var opened := -1
	if str(m.get("start_after", "")) == "first_tame":
		opened = _maker_gate(f, m)
		if opened < 0:
			return
	var k := w.knob(m.get("every_knob", ""))
	if k <= 0.0:
		return
	var every := maxf(1.0, float(m.get("every_days", 10.0)) / k)
	var first := int(m.get("first_day", every))
	if opened >= 0:
		first = maxi(first, opened + int(every))
	if w.day() < first or (w.day() - first) % int(every) != 0:
		return
	var mine: Array = s.dungeons.values().filter(func(d): return d.made_by == f and d.state == "open" and d.type == "mana")
	if mine.size() >= max_made(m):
		return
	var block: Array = m.get("block_relic_states", [])
	var block_range := float(m.get("block_range", _rules().get("heal", {}).get("range", w.rule("nest_range", 1.5))))
	var block_by := str(m.get("block_by", "range"))
	var by_region := block_by == "region"
	var by_share := block_by == "share"
	var when := str(m.get("tame_when", "all"))
	var free: Array = m.get("places", []).filter(func(p): return at(p).is_empty() and not (not block.is_empty() and \
		(region_tamed(w.map.region_of(p), block, when) if by_region else \
		((tame_share(w.map.region_of(p), block) >= 1.0 or relic_near(p, block, block_range)) if by_share else relic_near(p, block, block_range)))))
	# A cap per region (region_max, scaled by region_max_knob): a region already holding that many open dungeons this
	# maker made (mana or ancient) gets no more, so a region that stays wild doesn't fill up.
	if m.has("region_max"):
		var cap := roundi(float(m.region_max) * w.knob(m.get("region_max_knob", "")))
		var per := {}
		for d: Dictionary in s.dungeons.values():
			if d.made_by == f and d.state == "open":
				var r := w.map.region_of(d.place)
				per[r] = int(per.get(r, 0)) + 1
		free = free.filter(func(p): return int(per.get(w.map.region_of(p), 0)) < cap)
	var allowed: Array = m.rank if m.get("rank", "") is Array else [m.get("rank", "")]
	if pool_on():
		free = free.filter(func(p): return not _pool_best(w.map.region_of(p), allowed).is_empty())
	if free.is_empty():
		return
	var place: String = free[w.rng.randi() % free.size()]
	if by_share and not block.is_empty():
		var share := tame_share(w.map.region_of(place), block)
		if share > 0.0 and w.rng.randf() >= 1.0 - share:
			return
	var break_days := _pick(m.get("break_days", 20.0))
	var rebirth_days := _pick(m.get("rebirth_days", -1.0))
	var rank := str(_pool_best(w.map.region_of(place), allowed)[0]) if pool_on() else str(_pick_any(m.get("rank", "")))
	make("%s_%d" % [f, w.hour], place, "mana", break_days, m.get("monsters", {}), f, true, rebirth_days, rank, 0,
		{ "species": m.get("species", []) })


func _tell_world(kind: String, text: String, extra: Dictionary) -> void:
	w.event(kind, "", text, extra)


func _tell(d: Dictionary, what: String, kind: String, text: String, detail := "", extra := {}) -> void:
	var x := { "dungeon": d.id }
	x.merge(extra)
	w.event(kind, d.place, text, x)
	dungeon_changed.emit(d.id, what, detail)
