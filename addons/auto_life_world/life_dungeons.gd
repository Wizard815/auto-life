class_name LifeDungeons
extends LifeModule
## Dungeons (from the first Auto-Life library, OpenBlood): places with a boss that the game's players fight.
##
##   artificial  hums as its time runs out (warn_fraction), then BREAKS and becomes real if nobody beats its boss.
##               Beaten: it crumbles and is gone.
##   real        its monsters roam the places next to it (factions with "nest" in data, while the boss lives).
##               Beaten: a new boss is born after rebirth_days.
## A faction with "makes_dungeons" opens new artificial ones now and then at its places.
## The game says when a boss is beaten (beat_boss); the world does the rest. Every change is an event (so rumours
## carry it) and the dungeon_changed signal: born, humming, broken, cleared, gone, boss_beaten, reborn.
##
## Data: "dungeons": [{ id, place, type, break_days, rebirth_days, monsters: { faction, size } }]
##       "dungeon_rules": { break_knob, warn_fraction, rebirth_days, crumble_hours }
##       faction "nest": { per_dungeon, wait_hours, kind }
##       faction "makes_dungeons": { every_days, every_knob, first_day, max, places, break_days, rebirth_days, monsters }
##       (break_days / rebirth_days can be a list to pick from: fast, medium, slow)

signal dungeon_changed(id: String, what: String)


func setup() -> void:
	s.dungeons = {}
	for d: Dictionary in data.get("dungeons", []):
		make(d.id, d.place, d.get("type", "artificial"), _pick(d.get("break_days", 30.0)), d.get("monsters", {}), "", false,
			_pick(d.get("rebirth_days", -1.0)))


func _rules() -> Dictionary:
	return data.get("dungeon_rules", {})


func _pick(value: Variant) -> float:
	if value is Array:
		return float(value[w.rng.randi() % value.size()]) if not value.is_empty() else -1.0
	return float(value)


## Opens a dungeon. "life" counts bosses born after the first, so a game can refill loot per boss.
func make(id: String, place: String, type: String, break_days: float, monsters: Dictionary, made_by := "", tell := true, rebirth_days := -1.0) -> Dictionary:
	var days := break_days / maxf(w.knob(_rules().get("break_knob", "")), 0.01)
	var d := { "id": id, "place": place, "type": type, "state": "open", "boss_alive": true, "monsters": monsters,
		"made_by": made_by, "break_at": w.hour + int(days * 24.0),
		"warn_at": w.hour + int(days * 24.0 * float(_rules().get("warn_fraction", 0.7))), "warned": false,
		"gone_at": -1, "reborn_at": -1, "rebirth_days": rebirth_days, "break_days": break_days, "life": 0 }
	s.dungeons[id] = d
	if tell:
		_tell(d, "born", "dungeon_born", "a new dungeon opens near %s" % place)
	return d


func at(place: String) -> Array:
	return s.dungeons.values().filter(func(d): return d.place == place and d.state != "gone")


func dungeon(id: String) -> Dictionary:
	return s.dungeons.get(id, {})


## The game beat a dungeon's boss.
func beat_boss(id: String, by: String) -> void:
	var d: Dictionary = s.dungeons.get(id, {})
	if d.is_empty() or d.state != "open" or not d.boss_alive:
		return
	d.boss_alive = false
	if d.type == "artificial":
		d.state = "crumbling"
		d.gone_at = w.hour + int(_rules().get("crumble_hours", 1))
		_tell(d, "cleared", "dungeon_cleared", "%s beat the boss of the dungeon near %s; it is crumbling" % [by, d.place])
	else:
		var rebirth := float(d.get("rebirth_days", -1.0))
		if rebirth < 0.0:
			rebirth = float(_rules().get("rebirth_days", 5.0))
		d.reborn_at = w.hour + int(rebirth * 24.0)
		_tell(d, "boss_beaten", "boss_beaten", "%s beat the boss of the dungeon near %s" % [by, d.place])
	if s.agents.has(by):
		w.agents.agent(by).fame = float(w.agents.agent(by).fame) + 2.0


func hourly() -> void:
	for d: Dictionary in s.dungeons.values():
		match d.state:
			"open":
				if d.type == "artificial" and d.boss_alive:
					if not d.warned and w.hour >= int(d.warn_at):
						d.warned = true
						_tell(d, "humming", "dungeon_humming", "the dungeon near %s is humming" % d.place)
					if w.hour >= int(d.break_at):
						d.type = "real"
						_tell(d, "broken", "dungeon_break", "the dungeon near %s broke open; it is real now" % d.place)
				elif d.type == "real" and not d.boss_alive and int(d.reborn_at) >= 0 and w.hour >= int(d.reborn_at):
					d.boss_alive = true
					d.reborn_at = -1
					d.life = int(d.life) + 1
					_tell(d, "reborn", "dungeon_reborn", "a new boss was born in the dungeon near %s" % d.place)
			"crumbling":
				if w.hour >= int(d.gone_at):
					d.state = "gone"
					_tell(d, "gone", "dungeon_gone", "the dungeon near %s is gone" % d.place)


func daily() -> void:
	for f: String in data.get("factions", {}):
		var fd: Dictionary = data.factions[f]
		if fd.has("nest"):
			_nest(f, fd.nest)
		if fd.has("makes_dungeons"):
			_maker(f, fd.makes_dungeons)


## Monsters from real dungeons with a living boss roam the places next to them, then go back in.
func _nest(f: String, nest: Dictionary) -> void:
	for d: Dictionary in s.dungeons.values():
		if d.state != "open" or d.type != "real" or not d.boss_alive or d.monsters.get("faction", "") != f:
			continue
		var out: int = s.groups.filter(func(g): return g.faction == f and g.home == d.place).size()
		var near: Array = w.map.within(d.place, w.rule("nest_range", 1.5)).filter(func(n): return n.id != d.place)
		if out >= int(nest.get("per_dungeon", 1)) or near.is_empty():
			continue
		var to: String = near[w.rng.randi() % near.size()].id
		w.factions.send(f, nest.get("kind", "horde"), d.place, to, float(d.monsters.get("size", 4.0)), "roam",
			{ "wait_hours": float(nest.get("wait_hours", 24.0)) })


## Opens a new artificial dungeon every few days at one of its places, up to "max" at once.
func _maker(f: String, m: Dictionary) -> void:
	var k := w.knob(m.get("every_knob", ""))
	if k <= 0.0:
		return
	var every := maxf(1.0, float(m.get("every_days", 10.0)) / k)
	if w.day() < int(m.get("first_day", every)) or (w.day() - int(m.get("first_day", every))) % int(every) != 0:
		return
	var mine: Array = s.dungeons.values().filter(func(d): return d.made_by == f and d.state != "gone")
	if mine.size() >= int(m.get("max", 3)):
		return
	var free: Array = m.get("places", []).filter(func(p): return at(p).is_empty())
	if free.is_empty():
		return
	var place: String = free[w.rng.randi() % free.size()]
	make("%s_%d" % [f, w.hour], place, "artificial", _pick(m.get("break_days", 20.0)), m.get("monsters", {}), f, true,
		_pick(m.get("rebirth_days", -1.0)))


func _tell(d: Dictionary, what: String, kind: String, text: String) -> void:
	w.event(kind, d.place, text, { "dungeon": d.id })
	dungeon_changed.emit(d.id, what)
