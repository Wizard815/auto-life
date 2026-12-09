class_name SimPlayers
extends RefCounted
## Simulated players for test runs (owner, 2026-12-08: "100 players into the world, random each run for who and what
## factions they join"). Each is a named person marked sim_player, made from the world's seed so a run is repeatable,
## but different every seed:
##   soldiers  join a random kingdom (weighted by its towns) and march with its armies: they can stand out, rise
##             and command;
##   hunters   (adventurers) take contracts against lairs;
##   sell-swords take paid work; traders carry goods.
## Every day, a player in a town meets people there (talk, trade, quests, help) and gives faces names
## (LifeMeetings); soldiers on campaign fight beside their comrades.

var w: LifeWorld
var rng := RandomNumberGenerator.new()
var ids: Array = []
const MIX := [["soldier", 0.45], ["adventurer", 0.3], ["mercenary", 0.15], ["merchant", 0.1]]
const MEET := [["talk", 0.5], ["trade", 0.25], ["quest", 0.15], ["helped", 0.08], ["saved", 0.02]]


func _init(world: LifeWorld, n: int) -> void:
	w = world
	rng.seed = int(w.data.get("seed", 1)) * 7919 + 17
	var kings: Array = w.s.factions.keys().filter(func(f): return w.factions.kind(f) == "kingdom" and w.s.factions[f].alive \
		and not w.factions.settlements_of(f).is_empty())
	kings.sort()
	var towns: Array = w.s.settlements.keys()
	towns.sort()
	var serve := ""
	for c: String in w.data.get("people", {}).get("classes", {}):
		if w.data.people.classes[c].get("serves", false):
			serve = c
			break
	for i in n:
		var role := _pick(MIX)
		var gender := "female" if rng.randf() < 0.5 else "male"
		var nm := w.random_name(gender)
		var d := { "id": "player_%d" % i, "name": nm if nm != "" else "PLACEHOLDER player %d" % i, "gender": gender, "power": rng.randf_range(25.0, 40.0),
			"money": 200.0, "sim_player": true, "traits": { "bravery": snappedf(rng.randf_range(0.4, 1.0), 0.01), "loyalty": snappedf(rng.randf_range(0.2, 0.9), 0.01),
			"ambition": snappedf(rng.randf_range(0.3, 1.0), 0.01), "honor": snappedf(rng.randf_range(0.2, 0.9), 0.01), "greed": snappedf(rng.randf_range(0.1, 0.8), 0.01) } }
		if role == "soldier" and not kings.is_empty():
			var f := _pick_kingdom(kings)
			var mine := w.factions.settlements_of(f)
			d.merge({ "role": "soldier", "faction": f, "home": mine[rng.randi() % mine.size()], "class": serve, "soldier": true })
		else:
			if role == "soldier":
				role = "adventurer"
			d.merge({ "role": role, "faction": "free", "home": towns[rng.randi() % towns.size()] })
			match role:
				"adventurer":
					d.reach = 1.9
				"mercenary":
					d.reach = 2.3
					d.min_fee = 150
				"merchant":
					d.money = 500.0
					d.capacity = 50
					d.reach = 2.8
		var a := w.agents.add_agent(d)
		ids.append(a.id)


func _pick(table: Array) -> String:
	var roll := rng.randf()
	for row: Array in table:
		roll -= float(row[1])
		if roll <= 0.0:
			return row[0]
	return table[-1][0]


func _pick_kingdom(kings: Array) -> String:
	var total := 0.0
	for f: String in kings:
		total += w.factions.settlements_of(f).size()
	var roll := rng.randf() * total
	for f: String in kings:
		roll -= w.factions.settlements_of(f).size()
		if roll <= 0.0:
			return f
	return kings[-1]


## Call once a game day: the players meet people.
func day() -> void:
	for id: String in ids:
		var a := w.agents.agent(id)
		if a.is_empty() or not w.agents.alive(id):
			continue
		if a.state == "idle" and w.s.settlements.has(a.at) and rng.randf() < 0.25:
			w.meetings.meet(id, a.at, _pick(MEET), "%s#%d" % [a.at, rng.randi() % 80])
		elif a.state == "away" and rng.randf() < 0.2:
			for g: Dictionary in w.s.groups:
				if g.get("named", []).has(id) or g.get("commander", "") == id:
					var mates: Array = g.named.filter(func(o): return o != id and w.agents.alive(o))
					if not mates.is_empty():
						w.meetings.meet(id, g.at, "fought_beside", "", mates[rng.randi() % mates.size()])
					break


## How each player ended up.
func summary() -> Array:
	var out := []
	for id: String in ids:
		var a := w.agents.agent(id)
		out.append({ "id": id, "name": a.get("name", id), "role": a.get("role", ""), "faction": a.get("faction", ""), "alive": w.agents.alive(id),
			"fame": snappedf(float(a.get("fame", 0.0)), 0.1), "post": a.get("post", ""), "title": a.get("title", ""),
			"epithets": a.get("epithets", []).map(func(e): return e.text), "feats": a.get("feats", []).size(),
			"named_others": w.events_of("named").filter(func(e): return e.get("by", "") == id).size(), "money": int(a.get("money", 0)),
			"sides": int(a.get("sides", 0)) })
	return out
