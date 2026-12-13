extends SceneTree
## Loot pools (DG-3, life_loot.gd), conditional harvest (DG-24/25, life_ecology.gd) and species knowledge (DG-19,
## life_species_lore.gd). Run: godot --headless --path . -s tests/test_loot.gd

var failed := 0
var passed := 0


func check(ok: bool, what: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("FAIL: ", what)


func _init() -> void:
	_loot_roll()
	_loot_tables()
	_loot_spoils()
	_loot_off()
	_harvest_needs()
	_lore_basics()
	_lore_research()
	_lore_ask_tell()
	_lore_off()
	_save_load()
	print("%d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


## The test vale with three regions: east (deepcut, old_fort, wilds), vale (the rest) and far (southport). east and far
## both touch vale, never each other.
func _vale(dungeons: Array, extra := {}, species := {}) -> Dictionary:
	var data := LifeWorld.load_json("res://tests/data/fantasy_vale.json")
	for p: Dictionary in data.places:
		p.region = "east" if p.id in ["deepcut", "old_fort", "wilds"] else ("far" if p.id == "southport" else "vale")
	data.factions.beasts = { "kind": "monster", "might": 1.0 }
	data.factions.crawlers = { "kind": "monster", "might": 1.0 }
	data.dungeon_rules = { "ranks": ["F", "E", "D", "C", "B", "A", "S"], "floors": { "F": 1, "C": 3, "S": [10, 12] },
		"speed": { "F": 1.0, "C": 1.5 }, "leak_at": 0.6, "after_break": 0.3, "rebirth_days": 5, "crumble_hours": 1,
		"breaks": [{ "kind": "flood", "weight": 1, "days": 2 }],
		"ecology": { "room": 20, "full_chain_from": "C", "mana": { "base": 0, "per_floor": 1, "by_rank": { "S": 2 } } } }
	data.species = species if not species.is_empty() else _chain()
	data.dungeons = dungeons
	data.merge(extra, true)
	return data


func _chain() -> Dictionary:
	return {
		"small_a": { "name": "PLACEHOLDER small kind", "tier": 0, "faction": "beasts", "home": "east", "mana": [0, 10],
			"harvest": [{ "good": "good_meat", "per_head": 2 }, { "good": "good_mana", "per_head": 1, "needs": ["tool_a", "tool_b"] },
				{ "good": "good_core", "per_head": 0.5, "needs": ["tool_c"] }] },
		"small_b": { "name": "PLACEHOLDER small kind two", "tier": 0, "home": "east", "mana": [0, 10], "harvest": { "good_hide": 1 } },
		"far_kind": { "name": "PLACEHOLDER far kind", "tier": 0, "home": "far", "mana": [0, 10] },
		"top_a": { "name": "PLACEHOLDER top", "tier": 3, "faction": "beasts", "home": "east", "eats": ["small_a"] },
	}


func _loot() -> Dictionary:
	return {
		"rarities": [{ "id": "r0", "weight": 10, "effects": [0, 0] }, { "id": "r1", "weight": 4, "effects": [1, 2] },
			{ "id": "r2", "weight": 1, "min_rank": "C", "by_rank": { "S": 50 }, "effects": [3, 3] }],
		"bases": [{ "id": "b_blade", "kind": "k_weapon", "weight": 3 }, { "id": "b_ring", "kind": "k_charm", "weight": 1, "tags": { "t_vex": 20 } },
			{ "id": "b_crown", "kind": "k_charm", "weight": 1, "min_rank": "B" }, { "id": "b_rock", "kind": "k_junk", "weight": 1, "ranks": ["F"] }],
		"effects": [{ "id": "e_sharp", "weight": 3, "kinds": ["k_weapon"], "power": [1, 3] },
			{ "id": "e_luck", "weight": 1, "power": { "r1": [1, 2], "r2": [5, 9] } },
			{ "id": "e_ward", "weight": 1, "kinds": ["k_charm"] },
			{ "id": "e_curse", "weight": 1, "min_rarity": "r2", "power": [2, 2] },
			{ "id": "e_fast", "weight": 1 }],
		"tables": { "t_chest": [{ "base": "b_blade", "weight": 1 }, { "table": "t_jewels", "weight": 1 }],
			"t_jewels": [{ "base": "b_ring", "weight": 1 }, { "base": "b_crown", "weight": 1 }],
			"t_loop_a": [{ "table": "t_loop_b", "weight": 1 }], "t_loop_b": [{ "table": "t_loop_a", "weight": 1 }],
			"t_safe": [{ "table": "t_loop_a", "weight": 5 }, { "base": "b_blade", "weight": 1 }],
			"t_vexed": [{ "base": "b_ring", "weight": 1 }] },
		"from": { "boss": { "tags": { "t_vex": "t_vexed" }, "ranks": { "F": "t_jewels" }, "table": "" }, "chest": "t_chest" },
	}


## A roll: table -> base -> rarity by rank -> effects with powers, no repeats, filtered by kind and rarity.
func _loot_roll() -> void:
	var w := LifeWorld.new(_vale([], { "loot": _loot() }))
	var count := {}
	var ok_effects := true
	var no_repeat := true
	var r2_low := 0
	for i in 600:
		var rank: String = ["F", "C", "S"][i % 3]
		var r := w.dungeons.roll_loot("", rank)
		count[r.rarity + "@" + rank] = int(count.get(r.rarity + "@" + rank, 0)) + 1
		if r.rarity == "r2" and rank == "F":
			r2_low += 1
		var ids: Array = r.effects.map(func(e): return e.id)
		var span := { "r0": [0, 0], "r1": [1, 2], "r2": [3, 3] }[r.rarity] as Array
		if ids.size() < int(span[0]) or ids.size() > int(span[1]):
			ok_effects = false
		for e: Dictionary in r.effects:
			if ids.count(e.id) > 1:
				no_repeat = false
			if e.id == "e_sharp" and (r.kind != "k_weapon" or float(e.power) < 1.0 or float(e.power) > 3.0):
				ok_effects = false
			if e.id == "e_ward" and r.kind != "k_charm":
				ok_effects = false
			if e.id == "e_curse" and r.rarity != "r2":
				ok_effects = false
			if e.id == "e_luck" and r.rarity == "r2" and (float(e.power) < 5.0 or float(e.power) > 9.0):
				ok_effects = false
		if (r.base == "b_crown" and rank != "S") or (r.base == "b_rock" and rank != "F"):
			ok_effects = false
	check(r2_low == 0, "a rarity's min_rank keeps it off low ranks")
	check(int(count.get("r2@S", 0)) > int(count.get("r2@C", 0)) * 5, "by_rank weights rarity by rank (%s)" % [count])
	check(ok_effects, "effects follow kinds, min_rarity, power by rarity; bases follow ranks and min_rank; count from the rarity")
	check(no_repeat, "no effect twice on one item")
	var vex := 0
	for i in 200:
		if w.dungeons.roll_loot("", "C", ["t_vex"]).base == "b_ring":
			vex += 1
	check(vex > 150, "a base's tag factor weights it (%d of 200)" % vex)


## Gen tables nest; a loop gives nothing and never hangs; "from" picks by tag, then rank, then default.
func _loot_tables() -> void:
	var w := LifeWorld.new(_vale([], { "loot": _loot() }))
	var seen := {}
	for i in 300:
		seen[w.dungeons.roll_loot("chest", "S").base] = true
	check(seen.has("b_blade") and seen.has("b_ring") and seen.has("b_crown") and not seen.has("b_rock"), "a chest table nests a jewel table (%s)" % [seen.keys()])
	var low := {}
	for i in 100:
		low[w.dungeons.roll_loot("t_jewels", "F").base] = true
	check(low.keys() == ["b_ring"], "a table entry out of rank is dropped (%s)" % [low.keys()])
	check(w.dungeons.roll_loot("t_loop_a", "S") == {}, "a table loop gives nothing")
	var safe := true
	for i in 50:
		safe = safe and w.dungeons.roll_loot("t_safe", "S").base == "b_blade"
	check(safe, "a looping sub-table is skipped, the rest still rolls")
	check(w.dungeons.roll_loot("nope", "S").base != "", "an unknown source rolls the whole pool")
	var l := w.dungeons._loot()
	check(l.table_for("boss", "C", ["t_vex"]) == "t_vexed" and l.table_for("boss", "F", []) == "t_jewels" and l.table_for("boss", "C", []) == "" \
		and l.table_for("chest", "F", []) == "t_chest" and l.table_for("t_jewels", "F", []) == "t_jewels", "from: a tag, then the rank, then the default")


## A boss's spoil comes from the loot pools and stays unknown until identify; spoil_from keeps a chest's roll.
func _loot_spoils() -> void:
	var w := LifeWorld.new(_vale([{ "id": "d", "place": "deepcut", "type": "ancient", "rank": "F", "break_days": 900, "tags": ["t_vex"],
		"monsters": { "faction": "beasts", "size": 2 } }], { "loot": _loot() }))
	var sp := w.dungeons.beat_boss("d", "player_1")
	var raw: Dictionary = w.s.spoils[sp.id]
	check(raw.base == "b_ring" and raw.kind == "k_charm" and raw.rarity != "" and raw.effects is Array and raw.has("known_by"),
		"a boss spoil keeps base, rarity and effects (tag table first: %s)" % [raw])
	check(sp.base == "" and sp.rarity == "" and sp.kind == "" and sp.effects == [] and not sp.known, "unknown until identify")
	var shown := w.dungeons.identify(sp.id, "player_1")
	check(shown.base == "b_ring" and shown.rarity == raw.rarity and shown.effects == raw.effects, "identify shows it all")
	check(not w.events_of("dungeon_spoil").is_empty() and w.dungeons.spoils_of("player_1").size() == 1, "the spoil is told and held")
	var c := w.dungeons.spoil_from("chest", "S", [], "player_2", "d")
	check(c.has("id") and c.base == "" and w.s.spoils[c.id].base != "" and w.s.spoils[c.id].dungeon == "d" and w.dungeons.spoils_of("player_2").size() == 1,
		"spoil_from keeps a chest roll as an unknown spoil")
	check(w.dungeons.spoil_from("t_loop_a", "S", [], "player_2") == {}, "nothing rolled: no spoil")


## Without "loot" the old spoils table rolls exactly as before.
func _loot_off() -> void:
	var spoils := [{ "id": "old_a", "kind": "item", "weight": 1 }, { "id": "old_b", "kind": "curse", "weight": 1, "effects": ["x", "y"] }]
	var a := LifeWorld.new(_vale([{ "id": "d", "place": "deepcut", "type": "ancient", "rank": "F", "break_days": 900, "monsters": { "faction": "beasts", "size": 2 } }],
		{ "spoils": spoils }))
	var sp := a.dungeons.identify(a.dungeons.beat_boss("d", "p").id, "p")
	check(not sp.has("base") and not sp.has("rarity") and sp.kind in ["item", "curse"] and sp.effects is Array, "no loot data: old spoil shape (%s)" % [sp])
	check(a.dungeons.roll_loot("chest", "F") == {} and a.dungeons.spoil_from("chest", "F", [], "p") == {} and not a.dungeons.loot_on(), "no loot data: roll_loot gives nothing")
	# Same draws as a world whose data never heard of loot: the rng state matches.
	var b := LifeWorld.new(_vale([{ "id": "d", "place": "deepcut", "type": "ancient", "rank": "F", "break_days": 900, "monsters": { "faction": "beasts", "size": 2 } }],
		{ "spoils": spoils }))
	b.dungeons.identify(b.dungeons.beat_boss("d", "p").id, "p")
	b.dungeons.roll_loot("chest", "F")
	check(a.rng.state == b.rng.state and var_to_bytes(a.to_dict()) == var_to_bytes(b.to_dict()), "no loot data: no extra draws, same state")


## DG-24/25: harvest entries may need a tool; any one listed tool will do. The old dictionary form is unchanged.
func _harvest_needs() -> void:
	var make := func() -> LifeWorld:
		return LifeWorld.new(_vale([{ "id": "d", "place": "deepcut", "type": "ancient", "rank": "F", "break_days": 900, "species": ["small_a", "top_a"],
			"monsters": { "faction": "beasts", "size": 2 } }, { "id": "e", "place": "old_fort", "type": "ancient", "rank": "F", "break_days": 900,
			"species": ["small_b", "top_a"], "monsters": { "faction": "beasts", "size": 2 } }]))
	var w: LifeWorld = make.call()
	check(w.dungeons.hunt("d", 1, "small_a", 2, "p") == { "good_meat": 4.0 }, "no tools: only entries without needs")
	check(w.dungeons.hunt("d", 1, "small_a", 2, "p", ["tool_a"]) == { "good_meat": 4.0, "good_mana": 2.0 }, "one listed tool is enough")
	check(w.dungeons.hunt("d", 1, "small_a", 2, "p", ["tool_b"]) == { "good_meat": 4.0, "good_mana": 2.0 }, "the other listed tool works too")
	check(w.dungeons.hunt("d", 1, "small_a", 2, "p", ["tool_a", "tool_b", "tool_c"]) == { "good_meat": 4.0, "good_mana": 2.0, "good_core": 1.0 },
		"both tools still give it once; each entry checks its own needs")
	var ev: Dictionary = w.events_of("dungeon_hunted").back()
	check(ev.get("with", []) == ["tool_a", "tool_b", "tool_c"] and not w.events_of("dungeon_hunted")[0].has("with"), "the event says what was carried (only when anything was)")
	check(w.dungeons.hunt("e", 1, "small_b", 3, "p", ["tool_a"]) == { "good_hide": 3.0 }, "the old { good: n } form is unchanged")
	check(w.dungeons._eco().harvest_of("small_a", 1, ["tool_c"]) == { "good_meat": 2.0, "good_core": 0.5 }, "harvest_of shows a harvest without hunting")


func _lore() -> Dictionary:
	return { "unknown": "???", "research_chance": 0.0, "research_days": 2.0, "fee": 15.0, "roles": ["merchant"], "clue_bonus": 1.0,
		"needed": 1, "text": { "learned": "PLACEHOLDER %s learns of %s" }, "species": { "small_b": { "needed": 0, "research_chance": 1.0 } } }


## Unknown until learned, even after a kill; clues never reveal alone.
func _lore_basics() -> void:
	var w := LifeWorld.new(_vale([{ "id": "d", "place": "deepcut", "type": "ancient", "rank": "F", "break_days": 900, "species": ["small_a", "top_a"],
		"monsters": { "faction": "beasts", "size": 2 } }], { "species_lore": _lore() }))
	check(w.species_lore.on() and w.s.has("species_lore"), "species_lore is on with its data")
	check(w.species_lore.name_for("p", "small_a") == "???" and not w.species_lore.known("p", "small_a"), "a kind shows as the unknown text")
	w.dungeons.hunt("d", 1, "small_a", 2, "p")
	check(w.species_lore.clues("p", "small_a") == 1 and not w.species_lore.known("p", "small_a") and w.species_lore.name_for("p", "small_a") == "???",
		"a kill is a clue, never the name")
	for i in 50:
		w.species_lore.clue("p", "small_a")
	check(not w.species_lore.known("p", "small_a") and w.species_lore.clues("p", "small_a") == 51, "many clues still never reveal")
	check(is_equal_approx(w.species_lore.chance("q", "small_a"), 0.0) and is_equal_approx(w.species_lore.chance("p", "small_a"), 1.0),
		"clues raise later chances (needed first, then clue_bonus each, capped at 1)")
	check(w.species_lore.learn("p", "small_a", "gm") and w.species_lore.name_for("p", "small_a") == "PLACEHOLDER small kind"
		and w.species_lore.known_kinds("p").small_a.how == "gm", "once known, the data name")
	check(not w.species_lore.learn("p", "small_a", "gm") and w.species_lore.clue("p", "small_a") == 51, "learning twice or a clue after: nothing")


## Research in a town in or next to the home region, with time, fee and a chance.
func _lore_research() -> void:
	var w := LifeWorld.new(_vale([], { "species_lore": _lore() }))
	var learned := []
	w.species_lore.species_learned.connect(func(who, sp, how, by): learned.append([who, sp, how, by]))
	var r := w.species_lore.research("p", "ironford", "small_a")
	check(r.why == "clues" and not r.learned and r.days == 0.0, "too few clues: no research (%s)" % [r])
	w.species_lore.clue("p", "small_a")
	check(w.species_lore.research("p", "deepcut", "small_a").why == "not_town", "only in a town")
	check(w.species_lore.research("p", "southport", "small_a").why == "far", "a town far from the home region knows nothing")
	r = w.species_lore.research("p", "ironford", "small_a")
	check(r.why == "" and r.learned and r.days == 2.0 and r.fee == 15.0 and w.species_lore.known("p", "small_a"), "next to the home region it works (%s)" % [r])
	check(learned == [["p", "small_a", "research", "ironford"]] and not w.events_of("species_learned").is_empty(), "signal and event")
	check(w.species_lore.research("p", "ironford", "small_a").why == "known", "known already")
	var auto := w.species_lore.research("q", "ironford")
	check(auto.species == "small_b" and auto.learned, "no kind named: the one this town can tell of (per-kind keys: %s)" % [auto])
	var none := LifeWorld.new(_vale([], { "species_lore": { "research_chance": 0.0, "clue_bonus": 0.0 } }))
	var tries := 0
	for i in 20:
		if none.species_lore.research("p", "ironford", "small_a").learned:
			tries += 1
	check(tries == 0, "a zero chance never learns")


## Asking a named local of the right role; telling another player.
func _lore_ask_tell() -> void:
	var data := _vale([], { "species_lore": _lore() })
	data.species_lore.roles = ["merchant"]
	data.species_lore.species.small_a = { "ask_chance": 1.0 }
	var w := LifeWorld.new(data)
	check(w.species_lore.ask("p", "trader_0", "small_a").why == "clues", "asking needs the clues too")
	w.species_lore.clue("p", "small_a")
	check(w.species_lore.ask("p", "king", "small_a").why == "no_local", "someone not of the roles doesn't know")
	check(w.species_lore.ask("p", "trader_2", "small_a").why == "no_local", "a merchant from far away doesn't know it")
	check(w.species_lore.ask("p", "trader_2", "far_kind").why == "clues", "but knows the kinds of home")
	var r := w.species_lore.ask("p", "trader_0")
	check(r.species == "small_a" and r.learned and w.species_lore.known_kinds("p").small_a.how == "asked", "a local merchant tells (%s)" % [r])
	check(w.species_lore.ask("x", "trader_0").why == "none", "with nothing to describe, nothing to ask about")
	check(not w.species_lore.tell("x", "q", "small_a"), "who doesn't know can't tell")
	check(w.species_lore.tell("p", "q", "small_a") and w.species_lore.known_kinds("q").small_a.by == "p", "tell passes it on")


## Without "species_lore" nothing changes: no state, every kind is known by its name, nothing to learn.
func _lore_off() -> void:
	var w := LifeWorld.new(_vale([{ "id": "d", "place": "deepcut", "type": "ancient", "rank": "F", "break_days": 900, "species": ["small_a", "top_a"],
		"monsters": { "faction": "beasts", "size": 2 } }]))
	w.dungeons.hunt("d", 1, "small_a", 2, "p")
	w.species_lore.clue("p", "small_a")
	check(not w.species_lore.on() and not w.s.has("species_lore"), "no data: no state")
	check(w.species_lore.name_for("p", "small_a") == "PLACEHOLDER small kind" and w.species_lore.research("p", "ironford").why == "off"
		and w.species_lore.ask("p", "trader_0", "small_a").why == "off" and not w.species_lore.tell("p", "q", "small_a"), "no data: names show, calls do nothing")


## Save then load gives the same future (loot rolls, spoils, harvest and lore all ride the saved state and rng).
func _save_load() -> void:
	var make_data := func() -> Dictionary:
		return _vale([{ "id": "d", "place": "deepcut", "type": "ancient", "rank": "C", "break_days": 6, "rebirth_days": 2, "species": ["small_a", "top_a"],
			"monsters": { "faction": "beasts", "size": 3 } }], { "loot": _loot(), "species_lore": _lore() })
	var a := LifeWorld.new(make_data.call())
	a.dungeons.beat_boss("d", "p")
	a.species_lore.clue("p", "small_a")
	a.advance_days(3)
	var b := LifeWorld.new(make_data.call())
	b.from_bytes(a.to_bytes())
	for wd: LifeWorld in [a, b]:
		for i in 10:
			wd.advance_days(1)
			wd.dungeons.hunt("d", 1, "small_a", 1, "p", ["tool_a"])
			wd.dungeons.spoil_from("chest", "S", [], "p")
			wd.species_lore.research("p", "ironford", "small_a")
			wd.dungeons.roll_loot("boss", "C", ["t_vex"])
	check(var_to_bytes(a.to_dict()) == var_to_bytes(b.to_dict()), "loot, harvest and lore: same future after a save and load")
	check(a.s.spoils.size() > 5 and a.species_lore.clues("p", "small_a") > 1, "the saved world did roll and learn (the test runs them)")
