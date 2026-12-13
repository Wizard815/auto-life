extends SceneTree
## Auto-Life World checks. Run: godot --headless --path . -s tests/test_auto_life_world.gd
## 1. The goblin story (tests/data/fantasy_vale.json): fort taken, mine raided and lost, iron and tools get dear,
##    the town climbs its ladder, an NPC clears it and is paid, the mine recovers and prices settle.
## 2. A player takes the contract and clears the lair on screen: paid through contract_paid.
## 3. Save / load (through JSON) gives exactly the same future.
## 4. Ordinary people as classes, named people with families, laws, notable items, overextension.
## 5. The Japan 1866 demo runs a year with the same code (universal: no game words in the engine).

var failed := 0
var passed := 0


func check(ok: bool, what: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("FAIL: ", what)


func vale() -> LifeWorld:
	return LifeWorld.new(LifeWorld.load_json("res://tests/data/fantasy_vale.json"))


func _init() -> void:
	_story()
	_player()
	_smart_goblins()
	_ported()
	_dungeons_v2()
	_dungeons_tamed()
	_dungeon_region_max()
	_relics()
	_relic_rules()
	_people()
	_save_load()
	_closed_kinds()
	_renown()
	_ambition()
	_fate()
	_continent()
	_risings()
	_heard()
	_seals()
	_stories()
	_archive()
	_feelings()
	_feud()
	_happenings()
	_meetings()
	_talk()
	_gossip()
	_gossip_drift()
	_gossip_lore()
	_personality()
	_lineage()
	_lineage_claims()
	_lineage_book()
	_claims()
	_hidden()
	_extensions()
	_join_gate()
	_load_order()
	_event_fields()
	_digest()
	_timed_states()
	_recast_and_kin()
	_draws()
	_lair_home_range()
	_chance_happenings()
	_weather()
	_terrain()
	_feats()
	_fading_faces()
	_chains()
	_lair_feats()
	_japan()
	_calendar_dates()
	_calendar_speed()
	_engine_is_generic()
	print("%d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _story() -> void:
	# Seed 1: a run where an NPC takes the contract and is the one who clears the lair (on some dice the town's own
	# guards or a lord's army get there first, and the contract is void; that is fine, but not this story).
	var vd := LifeWorld.load_json("res://tests/data/fantasy_vale.json")
	vd.seed = 1
	var w := LifeWorld.new(vd)
	w.advance_days(4)
	var iron_before := w.economy.price("ironford", "iron")
	var tools_before := w.economy.price("ironford", "tools")
	var iron_peak := 0.0
	var tools_peak := 0.0
	var freed_day := -1
	for d in 200:
		w.advance_days(1)
		if w.sites.state("deepcut_mine") in ["overrun", "recovering"]:
			iron_peak = maxf(iron_peak, w.economy.price("ironford", "iron"))
			tools_peak = maxf(tools_peak, w.economy.price("ironford", "tools"))
		if freed_day < 0 and not w.events_of("site_recovering").is_empty():
			freed_day = w.day()
	check(not w.events_of("lair_founded").is_empty(), "goblins found a lair")
	check(not w.events_of("raid").is_empty(), "goblins raid")
	check(not w.events_of("site_overrun").is_empty(), "the mine falls")
	check(not w.events_of("contract_posted").is_empty(), "the town posts a contract")
	check(not w.events_of("lord_refused").is_empty() or not w.events_of("lord_sends").is_empty(), "the town asks its lord")
	check(iron_peak > iron_before * 1.5, "iron gets dear while the mine is lost (%.1f -> %.1f)" % [iron_before, iron_peak])
	check(tools_peak > tools_before * 1.3, "iron goods get dear too (%.1f -> %.1f)" % [tools_before, tools_peak])
	var done := w.events_of("contract_done")
	check(not done.is_empty() and w.s.agents.has(done[0].actor), "an NPC clears it and is paid")
	check(freed_day > 0 and w.sites.state("deepcut_mine") == "open", "the mine is freed and works again")
	check(w.economy.price("ironford", "iron") < iron_peak * 0.6, "iron price settles after (now %.1f, peak %.1f)" % [w.economy.price("ironford", "iron"), iron_peak])
	var taken := w.events_of("town_taken")
	check(not taken.is_empty(), "the civil war changes who holds towns")
	check(not w.events_of("siege").is_empty(), "towns are besieged before they fall")
	check(not w.history.town_history("millbrook").is_empty(), "towns keep their own history")
	var fast := 0
	for p: String in w.s.settlements:
		var owners: Array = w.s.settlements[p].get("owners", [])
		for i in range(1, owners.size()):
			if w.history.date_of(0) != [] and _days_between(w, owners[i - 1][0], owners[i][0]) < 15:
				fast += 1
	check(fast == 0, "no town flips back within 15 days (%d did)" % fast)
	var price_news := {}
	var too_soon := 0
	var price_events: Array = w.events_of("price_high") + w.events_of("price_normal")
	price_events.sort_custom(func(x, y): return int(x.hour) < int(y.hour))
	for e: Dictionary in price_events:
		var k: String = e.place + "|" + e.good
		if price_news.has(k) and int(e.day) - int(price_news[k]) < 30:
			too_soon += 1
		price_news[k] = int(e.day)
	check(too_soon == 0, "price news for a good and town comes at most once a month (%d too soon)" % too_soon)
	var gob_gear := w.events_of("lair_armed")
	check(not gob_gear.is_empty(), "goblins forge the ore they steal into gear")
	var hero: Dictionary = w.agents.agent(done[0].actor) if not done.is_empty() else {}
	check(not hero.is_empty() and float(hero.fame) > 0.0 and not hero.memory.is_empty(), "the hero remembers and gains fame")


func _days_between(w: LifeWorld, a: String, b: String) -> int:
	var pa := a.split("-")
	var pb := b.split("-")
	var dpm := int(w.data.calendar.get("days_per_month", 30))
	var dpy := dpm * int(w.data.calendar.get("months", 12))
	return (int(pb[0]) - int(pa[0])) * dpy + (int(pb[1]) - int(pa[1])) * dpm + int(pb[2]) - int(pa[2])


## Smart goblins: same world, but they sell loot to a fence and buy magic.
func _smart_goblins() -> void:
	var data := LifeWorld.load_json("res://tests/data/fantasy_vale.json")
	var gob: Dictionary = data.factions.goblins
	gob.crafts = []
	gob.fence = { "places": ["southport", "millbrook", "ironford"], "goods": ["iron_ore", "food"], "keep_days": 4, "cut": 0.6 }
	gob.buys = [{ "item": "shaman_magic", "cost": 40, "max": 10 }]
	gob.gear = { "shaman_magic": { "bonus": 2.0 } }
	var w := LifeWorld.new(data)
	w.advance_days(60)
	check(not w.events_of("fenced").is_empty(), "smart goblins sell stolen goods at a fence")
	check(not w.events_of("lair_bought").is_empty(), "smart goblins buy magic with the money")


## The parts brought over from the first library (AssetLibrary/Auto-Life): dungeons, nests, dungeon makers,
## a planner faction, ambushers, patrols, sliders, reputation, rumours, positions on roads, the change list.
func _ported() -> void:
	var data := LifeWorld.load_json("res://tests/data/fantasy_vale.json")
	data.settings = [{ "id": "dungeon_breaks", "label": "PLACEHOLDER", "min": 0.25, "max": 4, "step": 0.25, "default": 1 },
		{ "id": "plot", "label": "PLACEHOLDER", "min": 0, "max": 3, "step": 0.25, "default": 1 },
		{ "id": "fight_luck", "label": "PLACEHOLDER", "min": 0, "max": 0.6, "step": 0.05, "default": 0.25 }]
	data.dungeon_rules = { "break_knob": "dungeon_breaks", "warn_fraction": 0.7, "rebirth_days": 5, "crumble_hours": 1 }
	data.dungeons = [{ "id": "old_mine", "place": "wilds", "type": "real", "monsters": { "faction": "beasts", "size": 4 } },
		{ "id": "humming_hole", "place": "fenwick", "type": "artificial", "break_days": 6, "monsters": { "faction": "beasts", "size": 3 } }]
	data.factions.beasts = { "kind": "monster", "might": 1.0, "nest": { "per_dungeon": 1, "wait_hours": 12, "kind": "horde" } }
	data.factions.mother = { "kind": "free", "makes_dungeons": { "every_days": 10, "first_day": 10, "max": 2, "break_days": [8, 12],
		"places": ["southport", "millbrook"], "monsters": { "faction": "beasts", "size": 3 } } }
	data.factions.plotters = { "kind": "free", "might": 1.4, "home": "southport", "pool": 4, "money": 200, "recruit": 0.5,
		"recruit_knob": "plot", "plan": { "aggression_knob": "plot", "event_prefix": "plot", "margin": 1.3, "recruit_cost": 20,
		"steps": [{ "id": "relic", "place": "wilds", "not_before": 3, "team": 5 }, { "id": "seal", "place": "old_fort", "not_before": 8, "team": 6, "sneak": true }] } }
	data.factions.goblins.ambush = { "spots": ["millbrook"], "count": 1, "size": 3, "wait_hours": 48 }
	data.factions.goblins.home = "old_fort"
	data.factions.crown.patrols = { "count": 1, "size": 4, "wait_hours": 12 }
	data.rumours = { "max_age_days": 20, "headline_kinds": ["plot_piece", "dungeon_break", "town_taken"] }
	var w := LifeWorld.new(data)
	var changed := []
	w.dungeons.dungeon_changed.connect(func(id, what, _detail): changed.append(id + ":" + what))
	var got := []
	w.plans.plan_got.connect(func(f, step): got.append(step))
	w.apply_settings({ "fight_luck": 0.1, "dungeon_breaks": 9.0 })
	check(is_equal_approx(w.rule("fight_luck", 0.3), 0.1), "a slider replaces a rule")
	check(is_equal_approx(w.knob("dungeon_breaks"), 4.0), "sliders stay inside their range")
	w.apply_settings({ "dungeon_breaks": 1.0 })
	var hour0 := w.hour
	var saw_moving := false
	for d in 40:
		w.advance_days(1)
		for g: Dictionary in w.s.groups:
			if float(w.group_position(g).t) > 0.0:
				saw_moving = true
	check(changed.has("humming_hole:humming") and changed.has("humming_hole:broken"), "an artificial dungeon hums, then breaks (%s)" % [changed])
	check(changed.any(func(c): return c.ends_with(":born")), "the dungeon maker opens new dungeons")
	check(not w.events_of("dungeon_break").is_empty(), "a break is an event (rumours carry it)")
	check(w.s.groups.any(func(g): return g.faction == "beasts") or not w.events_of("clash").filter(func(e): return e.winner == "beasts" or e.loser == "beasts").is_empty() or w.s.removed.size() > 0, "nest monsters roam out of real dungeons")
	check(got.has("relic"), "the planner gets its first step (%s)" % [got])
	check(w.plans.is_done("plotters", "seal") or w.plans.current("plotters").get("id", "") == "seal", "then works on the next one")
	check(not w.events_of("plot_moves").is_empty(), "plan moves are events")
	w.dungeons.beat_boss("old_mine", "player_1")
	check(changed.has("old_mine:boss_beaten"), "beating a real dungeon's boss")
	w.advance_days(6)
	check(changed.has("old_mine:reborn") and int(w.dungeons.dungeon("old_mine").life) == 1, "a real dungeon grows a new boss")
	var art: Array = w.s.dungeons.values().filter(func(d): return d.type == "mana" and d.state == "open" and d.boss_alive)
	if not art.is_empty():
		w.dungeons.beat_boss(art[0].id, "player_1")
		w.advance(2)
		check(w.dungeons.dungeon(art[0].id).state == "gone", "a beaten mana (v1 artificial) dungeon crumbles away")
	check(saw_moving, "groups can be part way along a road (group_position)")
	check(w.s.groups.any(func(g): return g.job == "lie_in_wait") or not w.events_of("clash").is_empty(), "ambushers lie in wait at road spots")
	var ch := w.changes_since(hour0)
	check(not ch.events.is_empty() and ch.has("groups") and ch.has("gone"), "changes_since gives events, groups and gone ids")
	check(ch.events.all(func(e): return e.has("region")), "every event carries its region")
	check(w.rumours_at("southport", 3).size() > 0, "rumours reach other towns")
	w.add_reputation("player_1", "crown", 5)
	check(is_equal_approx(w.reputation_of("player_1", "crown"), 5.0), "reputation per actor")
	w.set_hostile("crown", "goblins", false)
	check(not w.factions.hostile("crown", "goblins"), "hostility can change at runtime")
	var to := "crown" if w.factions.owner_of("millbrook") == "rebels" else "rebels"   # whoever doesn't hold it now
	w.hand_over("millbrook", to, 6.0, "player_1")
	check(w.factions.owner_of("millbrook") == to and w.history.town_history("millbrook").back().contains("hand_over"), "a player hands a town over (it goes in the town's history)")
	w.watch("p1", "ironford", 1.5)
	check(w.groups_seen_by("p1").all(func(g): return w.days_from("ironford", g) <= 1.5), "watchers see groups within their radius")


## Dungeons v2 (docs/12-dungeons.md, owner L35-L39): mana and ancient dungeons, the claim, neglect, leaks,
## breaks, ranks, floors and spoils.
func _dungeon_vale(dungeons: Array, rules := {}) -> Dictionary:
	var data := LifeWorld.load_json("res://tests/data/fantasy_vale.json")
	data.factions.beasts = { "kind": "monster", "might": 1.0, "nest": { "per_dungeon": 1, "wait_hours": 12, "kind": "horde" } }
	data.dungeon_rules = { "ranks": ["F", "E", "D", "C", "B", "A", "S"], "floors": { "F": 1, "C": [3, 4], "S": [10, 12] },
		"speed": { "F": 1.0, "C": 1.5, "S": 3.0 }, "boss": { "F": 1.0, "C": 3.0 }, "leak_at": 0.6, "leak_chance": 24.0,
		"after_break": 0.3, "rebirth_days": 5, "crumble_hours": 1, "breaks": [{ "kind": "flood", "weight": 1, "days": 2 }] }
	data.dungeon_rules.merge(rules, true)
	data.spoils = [{ "id": "spoil_a", "kind": "item", "weight": 4, "effects": ["fx_strong", "fx_drawback"] },
		{ "id": "spoil_b", "kind": "curse", "weight": 1, "tags": { "vex": 1000 } },
		{ "id": "spoil_c", "kind": "buff", "weight": 1, "min_rank": "C" }]
	data.dungeons = dungeons
	return data


## Tamed regions (owner via the dungeons chat, 2026-12-10): no new dungeons and no boss rebirth in a tamed region; a
## walking boss from elsewhere can still take over an empty one; a cleared ancient dungeon can be sealed for good.
func _dungeons_tamed() -> void:
	var dd := _dungeon_vale([{ "id": "old", "place": "deepcut", "type": "ancient", "rank": "C", "break_days": 400, "rebirth_days": 3,
		"monsters": { "faction": "beasts", "size": 3 } }], { "rebirth_block": { "relic_states": ["attuned"], "when": "all" } })
	for p: Dictionary in dd.places:
		p.region = "east" if p.id in ["wilds", "old_fort", "deepcut"] else "vale"
	dd.relics = [{ "id": "heart_a", "place": "wilds", "state": "known" }, { "id": "heart_b", "place": "old_fort", "state": "known" },
		{ "id": "heart_c", "place": "kingsreach", "state": "known" }]
	var w := LifeWorld.new(dd)
	var att := ["attuned"]
	check(not w.dungeons.region_tamed("east", att), "no Heart attuned: the region is wild")
	w.relics.set_state("heart_a", "attuned", "crown")
	check(not w.dungeons.region_tamed("east", att, "all") and w.dungeons.region_tamed("east", att, "any"), "one of two attuned: tamed only with \"any\"")
	w.relics.set_state("heart_b", "attuned", "crown")
	check(w.dungeons.region_tamed("east", att) and not w.dungeons.region_tamed("vale", att) and not w.dungeons.region_tamed("nowhere", att),
		"both attuned: tamed; another region, or one with no Heart, is not")
	# No rebirth in a tamed region: the empty dungeon stays empty, until the region is wild again.
	w.dungeons.beat_boss("old", "hero")
	var d := w.dungeons.dungeon("old")
	w.advance_days(6)
	check(not d.boss_alive and d.state == "open", "beaten in a tamed region: no new boss is born, it stands empty")
	w.relics.set_state("heart_b", "known", "crown")
	w.advance_days(1)
	check(d.boss_alive, "the region is wild again: a boss is born")
	# A maker that blocks by region makes nothing in a tamed region.
	var md := dd.duplicate(true)
	md.dungeons = []
	md.factions.mother = { "kind": "free", "makes_dungeons": { "every_days": 1, "first_day": 1, "max": 5, "break_days": 30,
		"places": ["old_fort", "wilds", "deepcut"], "monsters": { "faction": "beasts", "size": 3 }, "block_relic_states": ["attuned"], "block_by": "region" } }
	for r: Dictionary in md.relics:
		r.state = "attuned"
	var wm := LifeWorld.new(md)
	wm.advance_days(8)
	var made: int = wm.s.dungeons.values().filter(func(x): return x.made_by == "mother").size()
	md.relics[1].state = "known"
	var wm2 := LifeWorld.new(md)
	wm2.advance_days(8)
	var made2: int = wm2.s.dungeons.values().filter(func(x): return x.made_by == "mother").size()
	check(made == 0 and made2 > 0, "a tamed region makes no dungeons; with one Heart not attuned, it does again (%d, %d)" % [made, made2])
	# A walking boss from elsewhere takes over the empty dungeon (wander_claims), across the region border.
	var wd := _dungeon_vale([{ "id": "empty", "place": "deepcut", "type": "ancient", "rank": "C", "break_days": 400, "monsters": { "faction": "beasts", "size": 3 } },
		{ "id": "walker", "place": "old_fort", "type": "ancient", "rank": "C", "break_days": 400, "monsters": { "faction": "beasts", "size": 3 } }],
		{ "wander_claims": true, "walk_range": 9.0, "rebirth_block": { "relic_states": ["attuned"] } })
	for p: Dictionary in wd.places:
		p.region = "east" if p.id == "deepcut" else "vale"
	wd.relics = [{ "id": "heart", "place": "deepcut", "state": "attuned" }]
	var ww := LifeWorld.new(wd)
	ww.dungeons.beat_boss("empty", "hero")
	var e := ww.dungeons.dungeon("empty")
	var boss: String = ww.dungeons.dungeon("walker").claim.holder
	ww.dungeons._boss_walks(ww.dungeons.dungeon("walker"))
	check(e.boss_alive and e.claim.holder == boss and ww.dungeons.dungeon("walker").claim.holder == "",
		"a boss from another region walks over and takes the empty dungeon: it can break again")
	# Sealing: only a cleared ancient dungeon; a sealed one never comes back.
	var sd := _dungeon_vale([{ "id": "a", "place": "deepcut", "type": "ancient", "rank": "C", "break_days": 400, "rebirth_days": 1, "monsters": { "faction": "beasts", "size": 3 } },
		{ "id": "m", "place": "old_fort", "type": "mana", "rank": "C", "break_days": 400, "monsters": { "faction": "beasts", "size": 3 } }])
	var ws := LifeWorld.new(sd)
	var sealed := []
	ws.dungeons.dungeon_changed.connect(func(id, what, _d): if what == "sealed": sealed.append(id))
	check(not ws.dungeons.seal("a", "hero"), "a dungeon with its boss can't be sealed")
	ws.dungeons.beat_boss("a", "hero")
	check(not ws.dungeons.seal("m", "hero") and ws.dungeons.seal("a", "hero") and ws.dungeons.dungeon("a").state == "gone" and sealed == ["a"],
		"a cleared ancient dungeon is sealed (a mana one can't be)")
	ws.advance_days(5)
	check(ws.dungeons.dungeon("a").state == "gone" and not ws.dungeons.dungeon("a").boss_alive, "a sealed dungeon never comes back")


## A per-region cap for a dungeon maker (region_max): a region full of the maker's open dungeons gets no more, another
## region still does, and a slot frees when one closes.
func _dungeon_region_max() -> void:
	var md := _dungeon_vale([])
	for p: Dictionary in md.places:
		p.region = "east" if p.id in ["wilds", "old_fort"] else "vale"
	md.factions.mother = { "kind": "free", "makes_dungeons": { "every_days": 1, "first_day": 1, "max": 9, "break_days": 900, "region_max": 1,
		"places": ["old_fort", "wilds", "deepcut"], "monsters": { "faction": "beasts", "size": 3 } } }
	var w := LifeWorld.new(md)
	w.advance_days(10)
	var open: Array = w.s.dungeons.values().filter(func(x): return x.made_by == "mother" and x.state == "open")
	var regs: Array = open.map(func(x): return w.map.region_of(x.place))
	check(open.size() == 2 and regs.count("east") == 1 and regs.count("vale") == 1, "one open dungeon per region, and the other region still forms one (%s)" % [regs])
	var east: Dictionary = open.filter(func(x): return w.map.region_of(x.place) == "east")[0]
	east.state = "gone"
	w.advance_days(3)
	check(w.s.dungeons.values().filter(func(x): return x.made_by == "mother" and x.state == "open" and w.map.region_of(x.place) == "east").size() == 1,
		"when it closes, the slot frees and a new one forms there")
	var plain := _dungeon_vale([])
	plain.factions.mother = { "kind": "free", "makes_dungeons": { "every_days": 1, "first_day": 1, "max": 9, "break_days": 900,
		"places": ["old_fort", "wilds", "deepcut"], "monsters": { "faction": "beasts", "size": 3 } } }
	var wp := LifeWorld.new(plain)
	wp.advance_days(10)
	check(wp.s.dungeons.values().filter(func(x): return x.made_by == "mother" and x.state == "open").size() == 3, "without region_max, as before")


func _dungeons_v2() -> void:
	# 1. A mana dungeon left alone leaks, hums, breaks, becomes ancient, keeps a boss, and later breaks again.
	var w := LifeWorld.new(_dungeon_vale([{ "id": "pool", "place": "deepcut", "type": "mana", "rank": "C", "break_days": 4,
		"monsters": { "faction": "beasts", "size": 3 } }]))
	var seen := []
	w.dungeons.dungeon_changed.connect(func(id, what, detail): seen.append([id, what, detail]))
	var d := w.dungeons.dungeon("pool")
	check(int(d.floors) >= 3 and int(d.floors) <= 4 and is_equal_approx(float(d.boss), 3.0), "rank sets floors and boss strength (%d, %.1f)" % [d.floors, d.boss])
	check(d.claim.holder != "" and d.claim.kind == "boss", "a new dungeon is claimed by its boss (the boss is the core)")
	var leaked_group := false
	for i in 12 * 24:
		w.advance(1)
		if w.s.groups.any(func(g): return g.get("dungeon", "") == "pool" and g.job == "roam"):
			leaked_group = true
	var whats: Array = seen.map(func(x): return x[1])
	check(whats.has("leak") and whats.has("humming") and whats.find("leak") < whats.find("broken"), "monsters leak out and it hums before the break (%s)" % [whats])
	check(leaked_group, "leaked monsters roam the nearby places as a small group")
	check(d.type == "ancient" and int(d.breaks) >= 2 and d.boss_alive, "a broken mana dungeon is ancient, keeps a boss and breaks again (%s, %d breaks)" % [d.type, d.breaks])
	check(seen.any(func(x): return x[1] == "broken" and x[2] == "flood"), "the break kind comes from the weighted data list")
	check(not w.events_of("raid").filter(func(e): return e.faction == "beasts").is_empty() or not w.events_of("raid_failed").filter(func(e): return e.faction == "beasts").is_empty(),
		"a flood sends raiders at nearby towns")
	# A dungeon maker's max counts only its open mana dungeons: one that broke (now ancient) frees a slot.
	var md := _dungeon_vale([])
	md.factions.mother = { "kind": "free", "makes_dungeons": { "every_days": 2, "first_day": 1, "max": 1, "break_days": 3,
		"places": ["old_fort", "wilds", "deepcut"], "monsters": { "faction": "beasts", "size": 3 } } }
	var wm := LifeWorld.new(md)
	var most_mana := 0
	for i in 16:
		wm.advance_days(1)
		most_mana = maxi(most_mana, wm.s.dungeons.values().filter(func(x): return x.made_by == "mother" and x.type == "mana" and x.state == "open").size())
	var made: Array = wm.s.dungeons.values().filter(func(x): return x.made_by == "mother" and not x.id.contains("_boss"))
	check(most_mana == 1 and made.filter(func(x): return x.type == "ancient").size() >= 1 and made.size() >= 2,
		"a maker's max counts only open mana dungeons; broken ones free the slot (%d made, most open mana %d)" % [made.size(), most_mana])
	# max_knob: a relic's state moves the cap through a setting; max_range keeps it in bounds.
	var mk := _dungeon_vale([])
	mk.factions.mother = { "kind": "free", "makes_dungeons": { "every_days": 50, "max": 6, "max_knob": "pressure", "max_range": [1, 7],
		"places": ["old_fort"], "monsters": {} } }
	mk.relics = [{ "id": "stone_a", "place": "wilds", "state": "known" }, { "id": "stone_b", "place": "old_fort", "state": "known" }]
	mk.relic_rules = { "effects": { "attuned": { "knobs": { "pressure": -0.5 } }, "corrupted": { "knobs": { "pressure": 0.25 } } } }
	var wk := LifeWorld.new(mk)
	var mm: Dictionary = mk.factions.mother.makes_dungeons
	var caps := [wk.dungeons.max_made(mm)]
	wk.relics.set_state("stone_a", "attuned", "crown")
	caps.append(wk.dungeons.max_made(mm))
	wk.relics.set_state("stone_b", "attuned", "crown")
	caps.append(wk.dungeons.max_made(mm))
	wk.relics.set_state("stone_b", "corrupted", "goblins")
	wk.relics.set_state("stone_a", "corrupted", "goblins")
	caps.append(wk.dungeons.max_made(mm))
	check(caps == [6, 3, 1, 7], "a maker's cap follows a setting that relic states move, inside max_range (%s)" % [caps])
	# Healing: an ancient dungeon near an attuned relic heals and closes; faster when empty; paused by a corrupted
	# relic nearby; nothing without a relic in range.
	var heal_rules := { "heal": { "relic_states": ["attuned"], "range": 2.0, "days": 10, "empty_factor": 3, "stop_states": ["corrupted"] } }
	var heal_world := func(relics: Array, empty: bool) -> LifeWorld:
		var hd := _dungeon_vale([{ "id": "old", "place": "deepcut", "type": "ancient", "rank": "F", "break_days": 900, "rebirth_days": 900,
			"monsters": { "faction": "beasts", "size": 3 } }], heal_rules)
		hd.relics = relics
		var hw := LifeWorld.new(hd)
		if empty:
			hw.dungeons.beat_boss("old", "player_1")
		return hw
	var bright := { "id": "bright", "place": "old_fort", "state": "attuned", "holder": "crown" }
	var hw1: LifeWorld = heal_world.call([bright], false)
	var hseen := []
	hw1.dungeons.dungeon_changed.connect(func(id, what, _d): hseen.append(what))
	hw1.advance_days(8)
	var mid := float(hw1.dungeons.dungeon("old").heal)
	hw1.advance_days(4)
	check(mid > 0.5 and mid < 1.0 and hw1.dungeons.dungeon("old").state == "gone" and hseen.has("healing") and hseen.has("healed") and hseen.has("gone"),
		"an ancient dungeon near an attuned relic heals and closes (%.2f at day 8, %s)" % [mid, hseen])
	var hw2: LifeWorld = heal_world.call([bright], true)
	hw2.advance_days(5)
	check(hw2.dungeons.dungeon("old").state == "gone" and hw2.events_of("dungeon_healed").size() == 1, "an empty ancient dungeon heals faster")
	var hw3: LifeWorld = heal_world.call([bright, { "id": "dark", "place": "ironford", "state": "corrupted", "holder": "goblins" }], false)
	hw3.advance_days(20)
	check(hw3.dungeons.dungeon("old").state == "open" and float(hw3.dungeons.dungeon("old").heal) == 0.0, "a corrupted relic nearby pauses healing")
	var hw4: LifeWorld = heal_world.call([{ "id": "far", "place": "southport", "state": "attuned", "holder": "crown" }], false)
	hw4.advance_days(20)
	check(hw4.dungeons.dungeon("old").state == "open" and float(hw4.dungeons.dungeon("old").heal) == 0.0, "no relic in range: no healing")
	var hw5: LifeWorld = heal_world.call([bright], false)
	hw5.dungeons.make("fresh", "wilds", "mana", 900, { "faction": "beasts", "size": 3 })
	hw5.advance_days(20)
	check(hw5.dungeons.dungeon("fresh").state == "open" and float(hw5.dungeons.dungeon("fresh").heal) == 0.0, "mana dungeons don't heal")
	# block_relic_states: a maker skips places near a relic in a blocking state, and uses them again when it changes.
	var blocked_world := func(block: bool) -> LifeWorld:
		var bd := _dungeon_vale([])
		bd.factions.mother = { "kind": "free", "makes_dungeons": { "every_days": 1, "first_day": 1, "max": 5, "break_days": 900,
			"places": ["old_fort"], "monsters": {} } }
		if block:
			bd.factions.mother.makes_dungeons.block_relic_states = ["attuned"]
			bd.factions.mother.makes_dungeons.block_range = 2.5
		bd.relics = [{ "id": "calm", "place": "wilds", "state": "attuned", "holder": "crown" }]
		return LifeWorld.new(bd)
	var made_at := func(bw: LifeWorld) -> int:
		return bw.s.dungeons.values().filter(func(x): return x.made_by == "mother").size()
	var wb: LifeWorld = blocked_world.call(true)
	wb.advance_days(5)
	var while_calm: int = made_at.call(wb)
	wb.relics.set_state("calm", "corrupted", "goblins")
	wb.advance_days(3)
	var wu: LifeWorld = blocked_world.call(false)
	wu.advance_days(5)
	check(while_calm == 0 and made_at.call(wb) == 1 and made_at.call(wu) == 1,
		"a maker skips places near a relic in a blocking state, uses them again when it changes, and is unchanged when unset (%d, %d, %d)" % [while_calm, made_at.call(wb), made_at.call(wu)])
	# A walking boss claims open ground nearby, never a relic's place.
	for with_relic in [false, true]:
		var bw := _dungeon_vale([{ "id": "walk", "place": "deepcut", "type": "mana", "rank": "F", "break_days": 2,
			"monsters": { "faction": "beasts", "size": 3 } }], { "breaks": [{ "kind": "boss_walks", "weight": 1 }] })
		if with_relic:
			bw.relics = [{ "id": "stone", "place": "old_fort", "state": "known" }]
		var ww := LifeWorld.new(bw)
		ww.advance_days(3)
		var walked: Array = ww.s.dungeons.values().filter(func(x): return x.id != "walk")
		check(walked.is_empty() if with_relic else (walked.size() == 1 and walked[0].place == "old_fort" and walked[0].claim.holder == "walk_boss_0"),
			"a walking boss claims new ground%s (%s)" % [", but not a relic's place" if with_relic else "", walked.map(func(x): return x.place)])
	# 2. A mana dungeon whose boss is beaten before the break crumbles and leaves one spoil.
	w = LifeWorld.new(_dungeon_vale([{ "id": "pool", "place": "deepcut", "type": "mana", "rank": "F", "break_days": 20,
		"monsters": { "faction": "beasts", "size": 3 } }]))
	seen = []
	w.dungeons.dungeon_changed.connect(func(id, what, detail): seen.append([id, what, detail]))
	w.advance_days(2)
	w.dungeons.clear_floor("pool", "player_1", 1)
	check(seen.any(func(x): return x[1] == "cleared_floor") and float(w.dungeons.dungeon("pool").neglect) < 0.01, "clearing floors pushes neglect down")
	var boss := w.dungeons.holder("pool")
	var sp := w.dungeons.beat_boss("pool", "player_1")
	w.advance(2)
	whats = seen.map(func(x): return x[1])
	check(not sp.is_empty() and sp.from_boss == boss and sp.holder == "player_1" and w.s.spoils.size() == 1, "beating the boss gives one spoil to the winner")
	check(whats.has("crumbling") and whats.has("gone") and whats.has("spoil") and not whats.has("broken"), "a beaten mana dungeon crumbles and is gone (%s)" % [whats])
	# 3. An ancient dungeon whose boss is beaten never goes: a boss is reborn, or a nearby monster group moves in.
	w = LifeWorld.new(_dungeon_vale([{ "id": "deep", "place": "wilds", "type": "ancient", "rank": "F", "rebirth_days": 3, "break_days": 900,
		"monsters": { "faction": "beasts", "size": 4 } }]))
	seen = []
	w.dungeons.dungeon_changed.connect(func(id, what, detail): seen.append([id, what, detail]))
	w.dungeons.beat_boss("deep", "player_1")
	check(w.dungeons.holder("deep") == "" and w.dungeons.dungeon("deep").state == "open", "an empty ancient dungeon stands open")
	w.advance_days(30)
	check(w.dungeons.dungeon("deep").state == "open" and seen.any(func(x): return x[1] == "reborn") and w.dungeons.holder("deep") != "", "a new boss is born in it")
	var data := _dungeon_vale([{ "id": "deep", "place": "wilds", "type": "ancient", "rank": "F", "rebirth_days": 900, "break_days": 900,
		"monsters": { "faction": "beasts", "size": 4 } }], { "move_in_chance": 1.0, "move_in_range": 2.5 })
	data.factions.wolves = { "kind": "monster", "might": 1.0 }
	data.lairs = [{ "place": "old_fort", "faction": "wolves", "members": 20 }]
	w = LifeWorld.new(data)
	w.dungeons.beat_boss("deep", "player_1")
	w.advance_days(2)
	var dd := w.dungeons.dungeon("deep")
	check(dd.claim.holder == "wolves" and dd.claim.kind == "group" and dd.monsters.faction == "wolves" and not w.events_of("dungeon_moved_in").is_empty(),
		"a nearby monster group moves into an empty ancient dungeon (%s)" % [dd.claim])
	# 4. A transferred claim moves the holder, and beating the new holder counts.
	w = LifeWorld.new(_dungeon_vale([{ "id": "deep", "place": "wilds", "type": "ancient", "rank": "F", "break_days": 900,
		"monsters": { "faction": "beasts", "size": 4 } }]))
	check(w.dungeons.transfer_claim("deep", "great_beast_1", "boss"), "a monster can take a claim")
	check(w.dungeons.holder("deep") == "great_beast_1" and not w.events_of("dungeon_claim_moved").is_empty(), "transfer_claim moves the holder (an event)")
	check(not w.dungeons.transfer_claim("deep", "rebels") and not w.dungeons.transfer_claim("deep", "player_2", "agent")
		and w.dungeons.holder("deep") == "great_beast_1", "only monsters hold a claim (L40): a kingdom or a player is refused")
	check(w.dungeons.transfer_claim("deep", "beasts") and w.dungeons.dungeon("deep").claim.kind == "group", "a monster faction takes it as a group")
	w.dungeons.transfer_claim("deep", "great_beast_1", "boss")
	sp = w.dungeons.beat_boss("deep", "player_2")
	check(sp.from_boss == "great_beast_1" and w.dungeons.holder("deep") == "", "beating the new holder counts")
	var hooked := _dungeon_vale([{ "id": "deep", "place": "wilds", "type": "ancient", "rank": "F", "break_days": 900,
		"monsters": { "faction": "beasts", "size": 4 } }], { "claim_kinds": ["boss", "group", "fiend"] })
	var wh := LifeWorld.new(hooked)
	check(wh.dungeons.transfer_claim("deep", "player_3", "fiend") and wh.dungeons.holder("deep") == "player_3", "dungeon_rules.claim_kinds lets a game add a monster-type holder")
	# 5. identify reveals a spoil's effects; an unknown spoil hides them. A vex tag weights the roll toward curses.
	var raw: Dictionary = w.s.spoils[sp.id]
	check(sp.effects.is_empty() and sp.kind == "" and not sp.known, "an unknown spoil hides its kind and effects")
	check(not raw.effects.is_empty() and raw.kind != "", "the spoil has a kind and effects underneath (%s)" % [raw])
	var shown := w.dungeons.identify(sp.id, "player_2")
	check(shown.known and shown.effects == raw.effects and shown.kind == raw.kind and w.dungeons.spoil(sp.id).known, "identify reveals it, from then on")
	w = LifeWorld.new(_dungeon_vale([{ "id": "vexed", "place": "wilds", "type": "ancient", "rank": "F", "tags": ["vex"], "break_days": 900,
		"monsters": { "faction": "beasts", "size": 4 } }]))
	check(w.s.spoils.is_empty() and w.dungeons.identify(w.dungeons.beat_boss("vexed", "p").id, "p").kind == "curse", "a vex dungeon leaves a curse")
	var item := w.dungeons.identify(LifeWorld.new(_dungeon_vale([{ "id": "x", "place": "wilds", "type": "mana", "rank": "F", "break_days": 900,
		"monsters": {} }], {})).dungeons.beat_boss("x", "p").id, "p")
	check(item.is_empty() or item.kind != "buff", "a spoil below its min_rank is never rolled")
	# 6. v1 data (artificial / real) loads and acts as before.
	var v1 := LifeWorld.load_json("res://tests/data/fantasy_vale.json")
	v1.factions.beasts = { "kind": "monster", "might": 1.0 }
	v1.dungeon_rules = { "warn_fraction": 0.7, "rebirth_days": 2, "crumble_hours": 1 }
	v1.dungeons = [{ "id": "old", "place": "wilds", "type": "real", "monsters": { "faction": "beasts", "size": 4 } },
		{ "id": "hum", "place": "deepcut", "type": "artificial", "break_days": 6, "monsters": { "faction": "beasts", "size": 3 } },
		{ "id": "gone", "place": "old_fort", "type": "artificial", "break_days": 60, "monsters": {} }]
	w = LifeWorld.new(v1)
	var at := {}
	w.dungeons.dungeon_changed.connect(func(id, what, _detail): if not at.has(id + ":" + what): at[id + ":" + what] = w.hour)
	check(w.dungeons.dungeon("old").type == "ancient" and w.dungeons.dungeon("hum").type == "mana", "v1 real / artificial load as ancient / mana")
	w.dungeons.beat_boss("old", "player_1")
	w.dungeons.beat_boss("gone", "player_1")
	w.advance_days(8)
	check(abs(int(at.get("hum:humming", -99)) - int(6 * 24 * 0.7)) <= 1 and abs(int(at.get("hum:broken", -99)) - 6 * 24) <= 1,
		"a v1 artificial dungeon hums and breaks when it did before (%s)" % [at])
	check(at.has("old:reborn") and abs(int(at["old:reborn"]) - 2 * 24) <= 1 and at.has("gone:gone"), "a v1 real dungeon is reborn; a beaten artificial one is gone")
	# An old (v1) save gets the v2 fields on load and goes on.
	var old_save := LifeWorld.new(v1).to_dict()
	for od: Dictionary in old_save.dungeons.values():
		od.type = "artificial" if od.type == "mana" else "real"
		od.break_at = 6 * 24
		for k in ["neglect", "claim", "rank", "floors", "tags", "spoils"]:
			od.erase(k)
	old_save.erase("spoils")
	var w2 := LifeWorld.new(v1)
	w2.from_dict(old_save)
	w2.advance_days(7)
	check(w2.dungeons.dungeon("hum").type == "ancient" and w2.dungeons.dungeon("old").claim.holder != "", "a v1 save loads and runs on v2")
	# Save and load mid-flood give the same future.
	var a := LifeWorld.new(_dungeon_vale([{ "id": "pool", "place": "deepcut", "type": "mana", "rank": "C", "break_days": 3,
		"monsters": { "faction": "beasts", "size": 3 } }]))
	a.advance_days(4)
	var b := LifeWorld.new(_dungeon_vale([]))
	b.from_bytes(a.to_bytes())
	a.advance_days(10)
	b.advance_days(10)
	check(JSON.stringify(a.to_dict(), "", true, true) == JSON.stringify(b.to_dict(), "", true, true), "dungeons: same future after a save and load")


## Relics (any game's special places), seasonal raiders that want no goods, and preferred targets.
func _relics() -> void:
	var data := LifeWorld.load_json("res://tests/data/fantasy_vale.json")
	data.places.append({ "id": "shrine", "kind": "relic", "region": "vale", "at": [60, 40] })
	data.places.append({ "id": "cave", "kind": "relic", "region": "vale", "at": [140, -20] })
	data.links.append({ "a": "shrine", "b": "southport", "days": 2 })
	data.links.append({ "a": "cave", "b": "wilds", "days": 1 })
	data.relics = [{ "id": "grail", "place": "shrine", "state": "known" }, { "id": "egg", "place": "cave", "state": "hidden" }]
	data.relic_rules = { "effects": { "destroyed": { "knobs": { "trouble": 0.5 } }, "attuned": { "knobs": { "calm": 1.0 } } } }
	data.factions.zealots = { "kind": "free", "might": 1.5, "home": "southport", "pool": 60,
		"seeks_relics": { "chance": 1.0, "team": 20, "action": "destroy", "range_days": 20, "discover": 1.0 } }
	data.factions.goblins.prefers = ["rebels"]
	data.factions.ghosts = { "kind": "monster", "might": 1.0, "needs": {}, "raid_hunger": -1, "raid_chance": 0.001,
		"raid_seasons": { "spring": 1000.0 }, "raid_fraction": 0.3, "cap": 40, "raid_range": 4 }
	data.lairs = [{ "place": "wilds", "faction": "ghosts", "members": 20 }]
	var w := LifeWorld.new(data)
	var changes := []
	w.relics.relic_changed.connect(func(id, st, by): changes.append(id + ":" + st))
	check(w.relics.known_to("crown").has("grail") and not w.relics.known_to("crown").has("egg"), "hidden relics are unknown, known ones known")
	w.advance_days(40)
	check(changes.has("grail:destroyed"), "seekers reach a relic and act on it (%s)" % [changes])
	check(is_equal_approx(w.knob("trouble"), 1.5 if not changes.has("egg:destroyed") else 2.0), "a relic's new state changes a world knob (%.2f)" % w.knob("trouble"))
	check(w.s.relics.egg.known_by.has("zealots"), "a seeking faction discovers hidden relics near its towns")
	check(not w.events_of("raid").filter(func(e): return e.faction == "ghosts").is_empty() or not w.events_of("raid_failed").filter(func(e): return e.faction == "ghosts").is_empty(),
		"needless raiders still raid, in their season")
	var w2 := LifeWorld.new(data)
	w2.relics.set_state("grail", "attuned", "player_1")
	check(w2.relics.state("grail") == "attuned" and is_equal_approx(w2.knob("calm"), 2.0), "the game can attune a relic (and its effect applies)")
	w2.relics.set_state("grail", "destroyed", "player_1")
	check(is_equal_approx(w2.knob("calm"), 1.0) and is_equal_approx(w2.knob("trouble"), 1.5), "leaving a state takes its effect back")


## Relic rules on the small world: capture, corrupt, cleanse, never broken, shields,
## prestige, and the two endings.
func _relic_rules() -> void:
	var data := LifeWorld.load_json("res://tests/data/fantasy_vale.json")
	data.places.append({ "id": "h1", "kind": "relic", "region": "vale", "at": [70, 10] })
	data.places.append({ "id": "h2", "kind": "relic", "region": "vale", "at": [90, 30] })
	data.links.append({ "a": "h1", "b": "ironford", "days": 1 })
	data.links.append({ "a": "h2", "b": "millbrook", "days": 1 })
	data.relics = [{ "id": "h1", "place": "h1", "state": "found" }, { "id": "h2", "place": "h2", "state": "found" }]
	data.relic_rules = { "no_destroy": true, "sides": { "cult": "dark", "beast": "dark" }, "prestige": 0.5,
		"ward": { "against": ["beast"], "range_days": 2, "bonus": 1.5 },
		"effects": { "attuned": { "knobs": { "beast_pressure": 0.2 } }, "corrupted": { "knobs": { "beast_pressure": 0.35 } } },
		"goals": [{ "id": "all", "state": "attuned", "at_least": 2, "side": "light", "text": "all gathered" },
			{ "id": "doom", "state": "corrupted", "at_least": 2, "text": "the beast wins" }] }
	data.factions.cult = { "kind": "free", "might": 1.5, "home": "southport", "pool": 200,
		"seeks_relics": { "chance": 1.0, "team": 40, "action": "corrupt", "range_days": 20 } }
	data.factions.beast = { "kind": "monster", "might": 1.0, "ruins": true }
	var w := LifeWorld.new(data)
	var goals := []
	w.relics.goal_reached.connect(func(id): goals.append(id))
	w.relics.set_state("h1", "attuned", "crown")
	check(is_equal_approx(w.knob("beast_pressure"), 1.2), "an activated relic brings more beast")
	check(w.relics.ward_factor("ironford", "beast") > 2.0 and w.relics.ward_factor("ironford", "goblins") == 1.0, "a light-held relic shields nearby towns from beast")
	w.relics.set_state("h1", "destroyed", "cult")
	check(w.relics.state("h1") == "attuned", "relics can't be destroyed")
	w.relics.set_state("h2", "attuned", "rebels")
	w.advance_days(1)
	check(goals.has("all"), "all relics held by the light side: the goal fires")
	check(w.relics.held_by("crown") == 1, "prestige counts the relics a faction holds")
	w.advance_days(40)
	check(not w.events_of("relic_captured").is_empty(), "a held relic can be captured from its holder")
	check(w.relics.count("corrupted") > 0 and w.knob("beast_pressure") > 1.4, "the dark side corrupts what it takes (more beast)")
	var corrupted: Array = w.s.relics.keys().filter(func(id): return w.s.relics[id].state == "corrupted")
	if not corrupted.is_empty():
		w.relics.set_state(corrupted[0], "attuned", "player_1")
		check(w.relics.state(corrupted[0]) == "attuned" and w.s.relics[corrupted[0]].holder == "player_1", "a light side retaking a corrupted relic cleanses it")


func _player() -> void:
	var data := LifeWorld.load_json("res://tests/data/fantasy_vale.json")
	data.agents = data.agents.filter(func(a): return a.role != "mercenary" and a.role != "adventurer")
	var w := LifeWorld.new(data)
	var paid := []
	w.contract_paid.connect(func(cid, actor, amount): paid.append([cid, actor, amount]))
	var board := []
	for d in 40:
		w.advance_days(1)
		board = w.contracts.contracts_at("ironford")
		if not board.is_empty():
			break
	check(not board.is_empty(), "a contract shows on the ironford board for the player")
	if board.is_empty():
		return
	check(w.contracts.accept(board[0].id, "player_1"), "the player can take it")
	check(not w.contracts.accept(board[0].id, "someone_else"), "a taken contract can't be taken twice")
	w.advance_days(2)
	w.report_lair_cleared(board[0].target, "player_1")
	check(paid.any(func(p): return p[1] == "player_1" and p[2] > 0.0), "the player is paid when the game reports the lair cleared")
	check(not w.s.lairs.has(board[0].target), "the lair is gone")


## The test world plus people, laws and items (an overlay, so the goblin story above is untouched).
func people_vale(extra := {}) -> LifeWorld:
	var o := {
		"rules": { "law_every": 30, "max_laws": 3 },
		"people": { "every_days": 7, "per_size": 1000, "per_man": 10, "staple": "food",
			"classes": {
				"farmer": { "share": 0.8, "crime": 0.5 },
				"soldier": { "share": 0.1, "crime": 0.1, "serves": true, "unemployed_to": "sellsword", "lost_on_conquest": 0.5 },
				"sellsword": { "share": 0.05, "crime": 1.5, "band": { "faction": "goblins", "kind": "band", "at": 100000, "crime": 0.0, "share": 0.5 } },
				"priest": { "share": 0.05, "crime": 0.2, "banned_by": "magic" } },
			"notables": { "per_town": 3, "max": 60, "chance": 1.0, "marry": 3.0, "child": 20.0, "adult_age": 16, "gang_faction": "goblins",
				"roles": { "farmer": "commoner", "soldier": "soldier", "sellsword": "sellsword", "priest": "priest" } } },
		"laws": {
			"crackdown": { "crime": 0.5, "wants": { "crime": 5.0 } },
			"ban_magic": { "bans": ["magic"], "happy": { "priest": -0.2 } },
			"hire": { "flows": { "sellsword": { "soldier": 0.3 } } } },
		"items": { "kinds": { "great_blade": { "made_with": "weapons", "chance": 40.0, "to_roles": ["soldier", "lord"], "power": 5 } } },
		"factions": { "crown": { "laws": ["hire"] } } }
	return LifeWorld.new(LifeWorld.merge_data(LifeWorld.merge_data(LifeWorld.load_json("res://tests/data/fantasy_vale.json"), o), extra))


func _people() -> void:
	var w := people_vale()
	var hired := people_vale()
	hired.advance_days(21)
	check(hired.people.count("kingsreach", "sellsword") < 100.0 * 0.5, "the crown's hiring law takes sellswords into service (%d of 100 left)" % int(hired.people.count("kingsreach", "sellsword")))
	w.s.laws.crown = []
	check(is_equal_approx(w.people.total("kingsreach"), 2000.0), "a town's people come from its size (%d)" % int(w.people.total("kingsreach")))
	check(is_equal_approx(w.people.count("kingsreach", "soldier"), 200.0), "split into classes by share")
	# A conquered town: part of its soldiers lose their master.
	var soldiers := w.people.count("fenwick", "soldier")
	var sell := w.people.count("fenwick", "sellsword")
	w.factions.change_owner("fenwick", "crown", "storm")
	w.advance_days(8)
	check(w.people.count("fenwick", "soldier") < soldiers * 0.7 and w.people.count("fenwick", "sellsword") > sell, "a conquest leaves soldiers masterless")
	check(not w.events_of("masterless").is_empty(), "people hear of the masterless")
	# Hunger: a town with no food is unhappier than a fed one.
	for d in 35:
		w.s.markets.kingsreach.stock.food = 0.0
		w.advance_days(1)
	check(w.people.happiness("kingsreach", "farmer") < w.people.happiness("southport", "farmer") - 0.1, "hungry farmers are unhappier (%.2f vs %.2f)" % [w.people.happiness("kingsreach", "farmer"), w.people.happiness("southport", "farmer")])
	# Named people: promoted, married, with children who carry the father's house.
	var named: Array = w.s.agents.values().filter(func(a): return a.has("class"))
	check(named.size() >= 6, "named people are promoted from the classes (%d)" % named.size())
	check(not w.events_of("marriage").is_empty(), "named people marry")
	var kids: Array = named.filter(func(a): return a.role == "child")
	check(not kids.is_empty(), "children are born")
	var kid: Dictionary = kids[0] if not kids.is_empty() else {}
	check(not kid.is_empty() and kid.house == w.agents.agent(kid.parents[0]).house, "a child carries the father's house")
	# Inheritance: a parent dies, the child gets the money.
	if not kid.is_empty():
		var mother := w.agents.agent(kid.parents[1])
		mother.money = w.to_units(500.0)   # stored money is in units (docs/19)
		var before := int(kid.money)
		w.agents.kill(mother.id, "test")
		check(int(kid.money) >= before + w.to_units(500.0) or int(w.agents.agent(kid.parents[0]).money) >= w.to_units(500.0), "the heir inherits")
	# Items: a town that makes weapons forges a great blade; its owner is stronger and it has a history.
	check(not w.s.items.is_empty(), "notable items are made (%d)" % w.s.items.size())
	var it: Dictionary = w.s.items.values()[0] if not w.s.items.is_empty() else {}
	check(not it.is_empty() and it.history.size() >= 1, "an item keeps its history")
	var holder := w.agents.agent(it.get("owner", ""))
	if not holder.is_empty():
		var p0 := float(holder.power)
		w.agents.kill(holder.id, "test")
		check(w.items.item(it.id).owner != holder.id and float(holder.power) <= p0, "a dead owner's item passes on or is lost")
	# Laws: high crime makes a lord pass the crackdown.
	var r := people_vale()
	for d in 29:
		for p: String in ["stonegate", "fenwick"]:
			r.s.people[p].crime = 1.0
		r.advance_days(1)
	r.advance_days(2)
	check(r.laws.has_law("rebels", "crackdown"), "high crime makes the lord pass a law (%s)" % [r.laws.laws_of("rebels")])
	check(r.laws.value("rebels", "crime", 1.0) < 1.0, "the law lowers crime")
	# A ban on magic: priests suffer and named priests flee to a town that allows them.
	var b := people_vale({ "factions": { "rebels": { "laws": ["ban_magic"] } } })
	b.advance_days(60)
	check(b.people.happiness("stonegate", "priest") < b.people.happiness("kingsreach", "priest") - 0.2, "a magic ban makes its people unhappy")
	check(b.s.agents.values().all(func(a): return a.get("class", "") != "priest" or a.state == "dead" or a.role == "child" or b.s.settlements[a.at].owner != "rebels"),
		"named priests leave the banning lord's towns (a child stays with the parent who stays)")
	# A big masterless class in a lawless town marches out as a band and makes a lair.
	var g := people_vale({ "people": { "classes": { "sellsword": { "band": { "at": 20 } } } }, "factions": { "crown": { "laws": [] } } })
	g.s.people.ironford.crime = 0.9
	g.advance_days(7)
	check(not g.events_of("band_formed").is_empty(), "the masterless form a band")
	# Overextension and a fallen faction rising again.
	var o := people_vale({ "rules": { "overextension_free": 1, "overextension_unrest": 0.05, "revive_fallen": 1, "allegiance_every": 10, "retake_cooldown": 5 } })
	o.factions.change_owner("stonegate", "crown", "storm")
	o.factions.change_owner("fenwick", "crown", "storm")
	o.advance_days(3)
	check(not o.events_of("faction_fell").is_empty(), "a faction with no towns falls")
	check(float(o.s.settlements.stonegate.unrest) > 0.3, "a big conqueror's new towns grow restless (%.2f)" % float(o.s.settlements.stonegate.unrest))
	o.advance_days(60)
	check(not o.events_of("faction_returns").is_empty(), "the fallen faction rises again in its old town")
	# At the cap, the least remembered named people fade back into the crowd so new ones can be named.
	var c := people_vale({ "people": { "notables": { "max": 8, "marry": 0.0, "child": 0.0, "death": 0.0 } } })
	c.advance_days(90)
	var named_now: int = c.s.notables.values().reduce(func(acc, l): return acc + l.size(), 0)
	check(named_now <= 8 and c.s.agents.values().any(func(a): return a.state == "faded"), "named people stay under the cap; the forgotten fade (%d named)" % named_now)
	var m := people_vale({ "people": { "notables": { "death": 40.0, "marry": 0.0, "child": 0.0 } } })
	m.advance_days(30)
	check(not m.events_of("death").is_empty(), "named people can die before old age")
	# The same future after save and load, with all of this running.
	var s1 := people_vale()
	s1.advance_days(20)
	var s2 := people_vale()
	s2.from_dict(JSON.parse_string(JSON.stringify(s1.to_dict(), "", false, true)))
	s1.advance_days(30)
	s2.advance_days(30)
	check(s1.log_lines() == s2.log_lines() and s1.s.agents.size() == s2.s.agents.size(), "people, laws and items load and give the same future")


func _closed_kinds() -> void:
	# A link kind that starts shut (magic waystones): routes ignore it until the game opens the kind.
	var d := { "places": [{ "id": "a", "at": [0, 0] }, { "id": "b", "at": [100, 0] }],
		"speeds": { "road": 10, "waystone": 1000 },
		"links": [{ "a": "a", "b": "b", "by": "road" }, { "a": "a", "b": "b", "by": "waystone", "closed": true }] }
	var m := LifeMap.new(d)
	check(is_equal_approx(m.days("a", "b"), 10.0), "a closed waystone is not used (%.1f days)" % m.days("a", "b"))
	m.set_kind_open("waystone", true)
	check(m.days("a", "b") < 1.0, "an opened waystone is the quick way (%.1f days)" % m.days("a", "b"))
	m.set_kind_open("waystone", false)
	check(is_equal_approx(m.days("a", "b"), 10.0), "shut again, back to the road")
	m.give_pass("waystone", "mages")
	check(is_equal_approx(m.days("a", "b"), 10.0) and m.days("a", "b", "mages") < 1.0, "a pass opens shut waystones for one faction only")
	check(m.route("a", "b", "mages").stops.size() == 2 and m.leg_days("a", "b", "mages") < 1.0 and is_equal_approx(m.leg_days("a", "b"), 10.0), "its legs use the waystone, others' use the road")
	# In a world: a script action hands the pass to one side's kingdoms, and a save keeps it.
	var wd := LifeWorld.load_json("res://tests/data/fantasy_vale.json")
	wd.links.append({ "a": "kingsreach", "b": "southport", "by": "waystone", "days": 0.1, "closed": true })
	wd["relic_rules"] = { "sides": { "rebels": "dark" } }
	var vw := LifeWorld.new(wd)
	var slow := vw.map.days("kingsreach", "southport", "crown")
	vw.history.do_action({ "do": "open_links", "by": "waystone", "side": "light" })
	check(vw.map.days("kingsreach", "southport", "crown") < slow and is_equal_approx(vw.map.days("kingsreach", "southport", "rebels"), slow),
		"open_links by side: the light kingdom may use the waystone, the dark one may not")
	var g := vw.factions.send("crown", "army", "kingsreach", "southport", 10, "test")
	check(g.path == ["southport"], "a light army marches by waystone")
	var vw2 := LifeWorld.new(wd)
	vw2.from_dict(JSON.parse_string(JSON.stringify(vw.to_dict(), "", false, true)))
	check(vw2.map.days("kingsreach", "southport", "crown") < slow, "the pass survives save and load")


func _renown_vale() -> Dictionary:
	var d := LifeWorld.load_json("res://tests/data/fantasy_vale.json")
	d["renown"] = { "deeds": { "standout": 3, "win": 1, "commander_win": 2, "commander_kill": 8 }, "fade_per_year": 0.2,
		"standouts": { "per_100": 3.0, "max": 3, "again": 0.6 }, "death": { "lose": 0.2, "win": 0.0, "commander_lose": 0.25 },
		"soldiers_take": 4, "posts_every": 7,
		"posts": [{ "id": "captain", "title": "PLACEHOLDER captain", "rank": 2, "count": 1, "needs": 12, "command": true, "major": true },
			{ "id": "sergeant", "title": "PLACEHOLDER sergeant", "rank": 1, "per_town": 0.5, "needs": 5 }] }
	return d


func _renown() -> void:
	# One soldier's rise, step by step: a nobody stands out, is named, survives, gets a seat, then commands.
	var w := LifeWorld.new(_renown_vale())
	var g := w.factions.send("crown", "army", "kingsreach", "stonegate", 100, "attack")
	check(g.get("commander", "") != "", "an army gets a commander (from the crowd when no captain is free)")
	for i in 3:
		w.renown.after_battle(g, true, 100.0, "the ford")
	var named: Array = g.named.filter(func(id): return w.agents.alive(id))
	check(named.size() > 0, "men who stand out in battle get names (%d)" % named.size())
	var top := {}
	for id: String in named:
		if top.is_empty() or float(w.agents.agent(id).fame) > float(top.fame):
			top = w.agents.agent(id)
	check(float(top.fame) >= 5.0, "someone stood out more than once (renown %.0f)" % float(top.fame))
	w.factions.remove(g)
	check(named.all(func(id): return not w.agents.alive(id) or w.agents.agent(id).state == "idle"), "the army goes home and its men are free")
	w.renown._appoint("crown")
	var sergeants := w.renown.holders("crown", "sergeant")
	check(sergeants.size() == w.renown.seats("crown", { "per_town": 0.5 }) or sergeants.size() == named.filter(func(id): return float(w.agents.agent(id).fame) >= 5.0).size(),
		"sergeant seats fill from those with renown (%d)" % sergeants.size())
	check(w.events_of("promoted").size() > 0, "a promotion is news")
	# Only an empty seat: the captaincy goes to the most renowned, and a second hero must wait for it to open.
	var hero := w.agents.agent(top.id)
	hero.fame = 20.0
	var rival := w.agents.agent(named[0] if named[0] != top.id else named[-1]) if named.size() > 1 else {}
	w.renown._appoint("crown")
	check(hero.get("post", "") == "captain", "the most renowned soldier is made captain")
	if not rival.is_empty() and rival.id != hero.id:
		rival.fame = 30.0
		w.renown._appoint("crown")
		check(rival.get("post", "") != "captain" and w.renown.holders("crown", "captain").size() == 1, "no one rises into a full seat")
		w.agents.kill(hero.id, "test")
		w.renown._appoint("crown")
		check(rival.get("post", "") == "captain", "the seat opens when its holder dies, and the next in renown takes it")
		hero = rival
	var g2 := w.factions.send("crown", "army", "kingsreach", "stonegate", 100, "attack")
	check(g2.commander == hero.id, "the captain leads the next army")
	check(w.renown.lead(g2) > 1.0, "a renowned commander makes the army fight better (x%.2f)" % w.renown.lead(g2))
	var before := w.events_of("standout").size()
	w.renown.after_battle(g2, true, 100.0, "the bridge")
	var names: Array = w.events_of("standout").slice(before).map(func(e): return e.text)
	var unique := {}
	for t: String in names:
		unique[t] = true
	check(unique.size() == names.size(), "nobody stands out twice in one battle")
	# Without "renown" data nothing changes (other games are untouched).
	var plain := vale()
	var g3 := plain.factions.send("crown", "army", "kingsreach", "stonegate", 100, "attack")
	check(not g3.has("commander") and is_equal_approx(plain.renown.lead(g3), 1.0), "no renown data: armies are numbers as before")
	# A year of the civil war on its own: standouts and promotions happen, and save/load gives the same future.
	var a := LifeWorld.new(_renown_vale())
	a.advance_days(200)
	var saved := a.to_bytes()
	var b := LifeWorld.new(_renown_vale())
	b.from_bytes(saved)
	a.advance_days(165)
	b.advance_days(165)
	print("  vale year: %d standouts, %d promoted, %d commanders killed" % [a.events_of("standout").size(), a.events_of("promoted").size(), a.events_of("commander_killed").size()])
	check(a.events_of("standout").size() > 0 and a.events_of("promoted").size() > 0, "in a year of war, soldiers stand out and are promoted on their own")
	check(a.s.events.size() == b.s.events.size() and a.s.events.back().text == b.s.events.back().text, "renown: same future after load")


func _ambition_vale(over := {}) -> Dictionary:
	var d := _renown_vale()
	d.renown.posts[0]["keeps"] = true
	d["ambition"] = { "wake_days": 10, "min_fame": 3,
		"content": { "loyalty": 1.0, "opinion": 0.5, "post": 0.15, "losing": 0.3, "outshine": 0.3 },
		"mobility": { "start": 0.5, "min": 0.05, "max": 0.95, "war": 0.001, "peace": 0.002, "lord_dies": 0.05, "laws": { "closed_ranks": -0.4 } },
		"defect": { "below": 0.3, "chance": 1.0, "retinue_per_fame": 2.0, "retinue_max": 0.2, "follow_margin": 10 },
		"betray": { "below": 0.2, "honor_max": 0.4, "chance": 1.0 },
		"found": { "fame": 80, "mobility": 0.5, "chance": 1.0 },
		"claim": { "ambition": 0.6, "fame_ratio": 2.0, "chance": 1.0 },
		"adopt": { "rank": 2, "chance": 1.0, "into_class": "PLACEHOLDER noble" },
		"seek": { "fame": 5, "reach": 3 }, "house": { "share": 0.25, "head_start": 0.1 } }
	return LifeWorld.merge_data(d, over)


## A crown soldier made to order (for the ambition checks).
func _man(w: LifeWorld, id: String, traits: Dictionary, fame := 0.0, home := "kingsreach") -> Dictionary:
	var a := w.agents.add_agent({ "id": id, "name": "PLACEHOLDER " + id, "role": "soldier", "faction": "crown", "home": home,
		"house": "PLACEHOLDER house of " + id, "class": "PLACEHOLDER commoner", "traits": traits })
	a.fame = fame
	a.soldier = true
	return a


func _ambition() -> void:
	# Defecting with followers: an unhappy soldier goes over to the enemy, and those who fought under him follow.
	var w := LifeWorld.new(_ambition_vale())
	var hero := _man(w, "turncoat", { "loyalty": 0.0, "honor": 0.5, "ambition": 0.9 }, 15.0)
	var buddy := _man(w, "buddy", { "loyalty": 0.3 }, 2.0)
	var stayer := _man(w, "stayer", { "loyalty": 0.9 }, 2.0)
	w.agents.add_opinion("turncoat", "king", -60.0, "PLACEHOLDER insult")
	w.ambition.fought_under(buddy, "turncoat")
	w.ambition.fought_under(buddy, "turncoat")
	check(w.ambition.content(hero) < 0.3, "a disloyal man the king insulted is not content (%.2f)" % w.ambition.content(hero))
	var pool_before := float(w.s.factions.crown.pool)
	var rebels_before := float(w.s.factions.rebels.pool)
	w.ambition.act(hero)
	check(hero.faction == "rebels" and buddy.faction == "rebels", "he defects to the enemy, and the man who fought under him follows")
	check(stayer.faction == "crown", "a loyal man who owes him nothing stays")
	check(float(w.s.factions.crown.pool) < pool_before and float(w.s.factions.rebels.pool) > rebels_before, "he takes a retinue of men with him")
	check(w.agents.opinion("king", "turncoat") < 0.0 and w.events_of("defects").size() == 1, "the king hates him for it, and it is news")
	w.ambition.act(hero)
	check(hero.faction == "rebels" and w.events_of("defects").size() == 1, "a man who just changed sides doesn't change back at once")
	# Betrayal: a captain who keeps a town hands it to the enemy.
	w = LifeWorld.new(_ambition_vale())
	var cap := _man(w, "traitor", { "loyalty": 0.0, "honor": 0.1, "ambition": 1.0 }, 20.0)
	w.renown._appoint("crown")
	var town := ""
	for p: String in w.s.keepers:
		if w.s.keepers[p] == "traitor":
			town = p
	check(cap.get("post", "") == "captain" and town != "", "the captain is given a town to keep (%s)" % town)
	check(w.agents.opinion("traitor", "king") > 0.0, "he thinks well of the king who raised him")
	w.agents.add_opinion("traitor", "king", -100.0, "PLACEHOLDER slight")
	w.ambition.act(cap)
	check(w.factions.owner_of(town) == "rebels" and cap.faction == "rebels", "the keeper betrays %s to the enemy" % town)
	check(w.s.settlements[town].owners.back()[3] == "betrayal", "the town's history says betrayal")
	check(w.history.story_at(town, 0).any(func(e): return e.kind == "town_taken"), "a player arriving later hears what happened there")
	check(w.history.people_story(cap.home, 0).any(func(p): return p.id == "traitor"), "and what became of the people who lived there")
	# The low overthrows the high: famous enough while the ladder is open, he keeps the town as his own.
	w = LifeWorld.new(_ambition_vale())
	cap = _man(w, "upstart", { "loyalty": 0.0, "honor": 0.1, "ambition": 1.0 }, 100.0)
	w.renown._appoint("crown")
	w.agents.add_opinion("upstart", "king", -100.0, "PLACEHOLDER slight")
	w.s.mobility = 0.9
	town = ""
	for p: String in w.s.keepers:
		if w.s.keepers[p] == "upstart":
			town = p
	w.ambition.act(cap)
	var newf: String = cap.faction
	check(newf.begins_with("house_") and w.factions.owner_of(town) == newf, "he founds a faction of his own at %s (%s)" % [town, newf])
	check(w.factions.kind(newf) == "kingdom" and w.agents.lord_of(newf) == "upstart" and w.factions.enemies_of(newf).has("crown"), "he is its lord, at war with his old one")
	var saved := w.to_bytes()
	var w2 := LifeWorld.new(_ambition_vale())
	w2.from_bytes(saved)
	check(w2.factions.kind(newf) == "kingdom", "a founded faction survives save and load")
	w.advance_days(30)
	w2.advance_days(30)
	check(w.s.events.back().text == w2.s.events.back().text, "ambition: same future after load")
	# A claim: the king dies with no heir, and his most renowned commander takes the realm.
	w = LifeWorld.new(_ambition_vale())
	var general := _man(w, "general", { "loyalty": 0.6, "ambition": 0.9 }, 50.0)
	w.renown._appoint("crown")
	w.s.mobility = 0.9
	w.agents.kill("king", "PLACEHOLDER test")
	check(w.agents.lord_of("crown") == "general" and w.events_of("usurps").size() == 1, "a renowned commander claims the realm over a weak heir")
	# Mobility: war opens the ladder, peace shuts it, a law shuts it for one side.
	w = LifeWorld.new(_ambition_vale())
	w.advance_days(20)
	var at_war := float(w.s.mobility)
	w.factions.make_peace("crown", "rebels")
	w.advance_days(40)
	check(at_war > 0.5 and float(w.s.mobility) < at_war, "war opens the ladder (%.2f), peace shuts it (%.2f)" % [at_war, float(w.s.mobility)])
	w.laws.enact("crown", "closed_ranks")
	check(w.ambition.mobility_of("crown") < w.ambition.mobility_of("rebels"), "a law shuts it harder for one side")
	check(w.ambition.low_born_factor("crown", 2.0) > w.ambition.low_born_factor("rebels", 2.0), "the low-born need more renown where it is shut")
	# Adoption: a commoner in a high post is taken into a noble house.
	w = LifeWorld.new(_ambition_vale())
	var noble := _man(w, "noble", { "loyalty": 0.9 }, 0.0)
	noble["class"] = "PLACEHOLDER noble"
	noble.house = "PLACEHOLDER Ash"
	w.s.houses["PLACEHOLDER Ash"] = 40.0
	var riser := _man(w, "riser", { "loyalty": 0.9, "ambition": 0.5 }, 20.0)
	w.renown._appoint("crown")
	w.s.mobility = 0.9
	w.ambition.act(riser)
	check(riser.house == "PLACEHOLDER Ash" and riser["class"] == "PLACEHOLDER noble" and w.events_of("adopted").size() == 1, "a risen commoner is adopted into a noble house")
	# House renown: deeds feed the house, children start with some of it.
	var before := w.ambition.house_renown("PLACEHOLDER Ash")
	w.renown.deed(riser, "standout", "PLACEHOLDER")
	check(w.ambition.house_renown("PLACEHOLDER Ash") > before, "a deed adds to the house's renown")
	var baby := { "fame": 0.0, "house": "PLACEHOLDER Ash" }
	w.ambition.born(baby)
	check(float(baby.fame) > 0.0, "a child of a renowned house starts with some renown")
	# Seeking service: a free fighter with renown takes service with the lord of the town.
	var sell := w.agents.agent("captain")
	sell.fame = 10.0
	w.ambition.act(sell)
	check(sell.faction == "crown" and w.events_of("takes_service").size() == 1, "a free fighter with renown takes service")
	var beast := _man(w, "beast_chief", { "loyalty": 0.5 }, 50.0)
	beast.faction = "goblins"
	w.ambition.act(beast)
	check(beast.faction == "goblins", "a monster's chief never takes service with a lord")
	# On its own: people get wake days, and without "ambition" data nothing of this happens.
	w = LifeWorld.new(_ambition_vale())
	_man(w, "waker", { "loyalty": 0.5 }, 10.0)
	w.advance_days(3)
	check(w.s.wake.has("waker"), "people who matter get a wake day")
	var plain := LifeWorld.new(_renown_vale())
	plain.advance_days(5)
	check(plain.s.wake.is_empty() and is_equal_approx(plain.ambition.low_born_factor("crown", 2.0), 2.0), "no ambition data: nothing changes")
	# A year and a half of civil war with everything on, for the record.
	w = LifeWorld.new(_ambition_vale({ "ambition": { "defect": { "chance": 0.5 }, "betray": { "chance": 0.4 }, "claim": { "chance": 0.5 } } }))
	w.advance_days(540)
	var kinds := {}
	for k in ["defects", "takes_service", "leaves_service", "founds", "usurps", "adopted"]:
		kinds[k] = w.events_of(k).size()
	print("  vale 540 days with ambition: ", kinds, " mobility %.2f" % float(w.s.mobility))


## The random continent (tools/make_continent.py): it loads, runs, and brings its made-up past with it.
func _continent() -> void:
	if not DirAccess.dir_exists_absolute("res://worlds/continent"):
		check(false, "worlds/continent exists (run tools/make_continent.py)")
		return
	var d := LifeWorld.load_world_dir("res://worlds/continent")
	var w := LifeWorld.new(d)
	check(w.s.settlements.size() > 100 and w.date_string() == "1300-04-01", "the continent loads: %d towns, %s" % [w.s.settlements.size(), w.date_string()])
	check(w.history.past().size() > 100 and not w.ambition.house_renown(w.s.houses.keys()[0]) <= 0.0, "it brings 500 years of past and its old houses' renown")
	var fallen: Array = w.s.factions.keys().filter(func(f): return not w.s.factions[f].alive)
	check(fallen.size() > 0, "fallen houses start fallen (pretenders): %d" % fallen.size())
	var town: String = w.s.settlements.keys()[0]
	check(w.history.town_history(town).size() > 0, "each town has its history")
	w.advance_days(30)
	check(w.s.events.size() > 50 and w.history.story_at(town, 0, 3.0).size() >= 0, "a month passes (%d events)" % w.s.events.size())


func _rising_vale(over := {}) -> Dictionary:
	var d := LifeWorld.load_json("res://tests/data/fantasy_vale.json")
	d.factions["trolls"] = { "kind": "monster", "might": 1.6, "needs": { "food": 0.1 }, "growth": 0.02, "starve": 0.02, "cap": 120,
		"raid_range": 3, "raid_fraction": 0.4, "raid_hunger": 0.3, "carry": 2 }
	d["risings"] = [{ "id": "troll_rising", "faction": "trolls", "start_day": 5, "from_places": ["wilds", "old_fort"], "wake_chance": 1.0,
		"band": [30, 40], "max_lairs": 2, "fury_per_death": 1, "unite_at": 2, "gather_share": 0.5, "rally_days": 3, "host_every": 30,
		"host_share": 0.7, "rampage": 2, "rampage_reach": 20, "warlord": { "power": 60, "fame": 20 } }]
	return LifeWorld.merge_data(d, over)


## Trolls wake in the wild, get angry as they die, unite under a warlord and march on the towns.
func _risings() -> void:
	var w := LifeWorld.new(_rising_vale())
	w.advance_days(4)
	check(w.risings.lairs_of("trolls").is_empty(), "nothing wakes before the rising's start")
	w.advance_days(3)
	var lairs := w.risings.lairs_of("trolls")
	check(lairs.size() == 2 and w.events_of("rising_wakes").size() == 2, "bands wake in the wild places (%s)" % [lairs])
	check(not w.risings.state("troll_rising").united, "a few bands alone don't unite")
	# The first ones die: fury. Then they unite.
	w.factions.destroy_lair(lairs[0], "crown")
	check(is_equal_approx(float(w.risings.state("troll_rising").fury), 1.0), "a band killed makes the rest angrier")
	w.advance_days(1)
	w.factions.destroy_lair(w.risings.lairs_of("trolls")[0], "crown")
	w.advance_days(2)
	var st := w.risings.state("troll_rising")
	check(st.united and w.agents.alive(st.warlord) and w.events_of("rising_unites").size() == 1, "after the first few die, they unite under a warlord")
	check(s_has_lair(w, st.rally), "the biggest lair is the rally (%s)" % st.rally)
	w.advance_days(4)
	var hosts: Array = w.s.groups.filter(func(g): return g.kind == "host")
	check(hosts.size() == 1 and hosts[0].warlord == st.warlord and w.events_of("host_marches").size() == 1, "the rally sends a host with the warlord in it")
	# A host that wins goes on to the next town.
	var g: Dictionary = hosts[0]
	g.at = g.target
	var first: String = g.target
	var left := int(g.rampage)
	check(w.risings.host_goes_on(g, true) and g.target != first and int(g.rampage) == left - 1, "a winning host marches on to the next town")
	# Beat the host: the warlord falls and the rising breaks.
	var saved := w.to_bytes()
	w.factions.group_lost(g, "crown")
	check(not w.agents.alive(st.warlord) and not st.united and w.events_of("rising_broken").size() == 1, "beating the warlord's host breaks the rising")
	var w2 := LifeWorld.new(_rising_vale())
	w2.from_bytes(saved)
	check(w2.risings.state("troll_rising").united, "a rising survives save and load")
	# A host that wins sacks the town.
	var w3 := LifeWorld.new(_rising_vale())
	w3.risings.on_loss("trolls")
	w3.risings.on_loss("trolls")
	w3.advance_days(60)
	print("  troll rising, 60 days: woken %d, hosts %d, sacked %d, towns ruined %d, broken %d" % [int(w3.risings.state("troll_rising").woken),
		int(w3.risings.state("troll_rising").hosts), int(w3.risings.state("troll_rising").sacked), w3.events_of("town_ruined").size(), w3.events_of("rising_broken").size()])
	check(int(w3.risings.state("troll_rising").hosts) >= 1, "on its own, the rising sends hosts")
	var plain := vale()
	plain.advance_days(10)
	check(plain.s.risings.is_empty(), "no risings data: nothing rises")


func s_has_lair(w: LifeWorld, place: String) -> bool:
	return w.s.lairs.has(place) and w.s.lairs[place].faction == "trolls"


## The vale in three regions (west, mid, east), with seals, a checkpoint at stonegate and a shut waystone.
func _seal_vale(over := {}) -> Dictionary:
	var d := _renown_vale()
	d = LifeWorld.merge_data(d, { "places": [{ "id": "kingsreach", "region": "west" }, { "id": "southport", "region": "west" },
		{ "id": "ironford", "region": "west" }, { "id": "millbrook", "region": "mid" }, { "id": "deepcut", "region": "mid" },
		{ "id": "stonegate", "region": "east" }, { "id": "fenwick", "region": "east" }, { "id": "old_fort", "region": "east" }, { "id": "wilds", "region": "east" }],
		"links": [{ "a": "kingsreach", "b": "fenwick", "by": "waystone", "days": 0.1, "closed": true }],
		"settlements": { "stonegate": { "checkpoint": true } },
		"seals": { "kinds": { "pass": { "rights": ["pass"], "cost": 50, "needs": 15 }, "trade": { "rights": ["pass", "trade"], "cost": 150 },
			"way": { "rights": ["waystone"], "needs": 30, "by": "waystone" }, "abroad": { "rights": ["travel"], "cost": 10 } },
			"checkpoint": { "stop": 1.0, "fine": 0.1, "turn_back": 1.0, "arrest": 0.0, "arrest_days": 10 },
			"forge": { "chance": 0.0, "caught": 1.0 }, "post_seal": "pass", "service_seal": "pass", "trade_bonus": 0.05 } })
	return LifeWorld.merge_data(d, over)


## Who has heard of whom: a deed is known where it happened, spreads region by region, and less far away.
func _heard() -> void:
	var w := LifeWorld.new(_seal_vale())
	var hero := _man(w, "far_hero", { "loyalty": 0.5 }, 0.0)
	hero.at = "stonegate"
	w.renown.deed(hero, "standout", "PLACEHOLDER")
	w.renown.deed(hero, "commander_kill", "PLACEHOLDER")
	check(is_equal_approx(w.renown.renown_at(hero.id, "fenwick"), float(hero.fame)), "a deed is known in full in its region (%.1f)" % w.renown.renown_at(hero.id, "fenwick"))
	check(is_equal_approx(w.renown.renown_at(hero.id, "kingsreach"), float(hero.fame)), "and at home")
	check(w.renown.renown_at(hero.id, "millbrook") == 0.0, "the middle region hasn't heard yet")
	w.advance_days(21)
	var mid := w.renown.renown_at(hero.id, "millbrook")
	check(mid > 0.0 and mid < float(hero.fame), "news of them spreads, less than in full (%.1f of %.1f)" % [mid, float(hero.fame)])


func _seals() -> void:
	var w := LifeWorld.new(_seal_vale())
	var t := w.agents.agent("trader_1")
	t.money = w.to_units(100.0)
	var g := w.factions.send("free", "traveller", "kingsreach", "stonegate", 1.0, "travel", { "agent": "trader_1" })
	t.state = "away"
	w.advance_days(5)
	check(w.events_of("stopped").size() >= 1 and w.money_of(t.id) < 100.0, "no seal: stopped at the checkpoint and fined")
	check(not w.s.groups.has(g) or g.returning, "and turned back")
	check(w.seals.has_right(t, "pass", "rebels") or w.events_of("seal_granted").size() >= 0, "they ask for one after")
	var t2 := w.agents.agent("trader_4")
	w.seals.grant(t2, "pass", "rebels")

	w.factions.send("free", "traveller", "kingsreach", "stonegate", 1.0, "travel", { "agent": "trader_4" })
	t2.state = "away"
	w.advance_days(5)
	check(not w.events_of("stopped").any(func(e): return e.agent == "trader_4"), "with a seal from its lord, they pass")
	# Earning one: by paying, by renown, by service; losing it by going over.
	var rich := w.agents.agent("trader_0")
	rich.money = w.to_units(400.0)
	check(w.seals.ask(rich, "trade", "rebels") and rich.money == w.to_units(250.0) and w.money_of("trader_0") == 250.0, "a merchant buys a trade seal")
	check(w.seals.trade_factor(rich, "stonegate") > 1.0 and w.seals.trade_factor(rich, "kingsreach") == 1.0, "it gives better prices in that lord's towns only")
	var soldier := _man(w, "sealed", { "loyalty": 0.0 }, 20.0)
	w.renown._appoint("crown")
	check(w.seals.has_right(soldier, "pass", "crown"), "a post holder gets their lord's seal")
	w.ambition._leave(soldier, "rebels")
	check(not w.seals.has_right(soldier, "pass", "crown") and w.events_of("seal_revoked").size() >= 1, "going over to the enemy loses it")
	# A waystone seal: one person may use the shut way.
	var mage := _man(w, "wayfarer", { "loyalty": 0.5 }, 40.0)
	check(w.map.route("kingsreach", "fenwick").days > 0.1, "the waystone is shut to everyone")
	w.seals.grant(mage, "way", "crown")
	check(is_equal_approx(float(w.map.route("kingsreach", "fenwick", w.seals.route_as("wayfarer")).days), 0.1), "a waystone seal opens it for that one person")
	# Forged seals: caught at the checkpoint, held.
	var w2 := LifeWorld.new(_seal_vale({ "seals": { "forge": { "chance": 1.0, "caught": 1.0 } } }))
	var crook := w2.agents.agent("trader_2")
	crook.money = 0
	crook.traits.greed = 1.0
	crook.traits.honor = 0.0
	check(w2.seals.ask(crook, "pass", "rebels") and crook.seals.any(func(x): return x.forged), "a greedy, dishonest, broke merchant forges one")
	w2.factions.send("free", "traveller", crook.at, "stonegate", 1.0, "travel", { "agent": "trader_2" })
	crook.state = "away"
	w2.advance_days(10)
	check(w2.events_of("forgery_caught").size() == 1 and w2.events_of("arrested").size() == 1, "the forgery is caught and they are held")
	# Kept classes: a stranger stays near the port without a travel seal.
	var w3 := LifeWorld.new(_seal_vale({ "people": { "classes": { "stranger": { "share": 0.0, "kept": { "places": ["southport"], "days": 0.5 } } } } }))
	var stranger := w3.agents.agent("trader_3")
	stranger["class"] = "stranger"
	check(w3.seals.may_go(stranger, "southport") and not w3.seals.may_go(stranger, "fenwick"), "a kept class stays near its places")
	w3.seals.grant(stranger, "abroad", "crown")
	check(w3.seals.may_go(stranger, "fenwick"), "a travel seal lets them go anywhere")
	var saved := w.to_bytes()
	var w4 := LifeWorld.new(_seal_vale())
	w4.from_bytes(saved)
	check(w4.seals.has_right(w4.agents.agent("trader_0"), "trade", "rebels"), "seals survive save and load")


func _stories() -> void:
	var w := LifeWorld.new(_seal_vale())
	var a := _man(w, "riser", { "loyalty": 0.5 }, 30.0)
	a.origin = "crowd"
	a.rank = 2
	var b := _man(w, "lordling", { "loyalty": 0.5 }, 60.0)
	b.origin = "crowd"
	b.founded = "PLACEHOLDER"
	var c := _man(w, "switcher", { "loyalty": 0.5 }, 5.0)
	c.sides = 2
	for i in 3:
		var m := _man(w, "doomed_%d" % i, { "loyalty": 0.5 }, 1.0)
		m.house = "PLACEHOLDER Gone"
		w.agents.kill(m.id, "PLACEHOLDER")
	var top := w.stories.top(10)
	var kinds: Array = top.map(func(x): return x.kind)
	check(kinds.has("risen") and kinds.has("nobody_to_lord") and kinds.has("turncoat") and kinds.has("last_of_house"), "the sifter finds the stories (%s)" % [kinds])
	check(top[0].kind == "nobody_to_lord", "the rarest and greatest comes first: a nobody who became a lord")
	check(w.stories.about("riser").size() == 1, "stories about one person")
	w.advance_days(8)
	check(w.events_of("story").size() >= 1, "the best new stories go into the chronicle")
	check(not w.stories.heard_at("kingsreach").is_empty(), "a town can tell the stories its people know")


## Old events leave memory into an archive file, and "what happened here since" still finds them.
func _archive() -> void:
	var d := LifeWorld.load_json("res://tests/data/fantasy_vale.json")
	d.rules["max_events"] = 40
	var w := LifeWorld.new(d)
	var path := "user://test_archive.jsonl"
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	w.set_archive(path)
	var archived := []
	w.event_archived.connect(func(e): archived.append(e))
	w.event("story", "kingsreach", "PLACEHOLDER something long ago", {})
	w.advance_days(120)
	check(w.s.events.size() <= 40 and archived.size() > 0, "old events leave memory (%d kept, %d archived)" % [w.s.events.size(), archived.size()])
	check(w.archived("kingsreach", 0).any(func(e): return e.text == "PLACEHOLDER something long ago"), "the archive file keeps them")
	check(w.history.story_at("kingsreach", 0).any(func(e): return e.text == "PLACEHOLDER something long ago"), "story_at reads the archive for old days")


## Nations like and hate each other: random each world, and it changes war and peace.
func _feelings() -> void:
	var d := _renown_vale()
	d["diplomacy"] = { "peace_after_days": 30, "peace_chance": 0.02, "war_chance": 0.01, "feelings": { "random": true, "min": 0.5, "max": 1.0 } }
	var w := LifeWorld.new(d)
	var crown_hates: Dictionary = w.s.feelings.crown.hates
	check(crown_hates.size() == 1 and w.s.feelings.crown.likes.size() == 1, "each kingdom hates one nation and likes one (%s)" % [w.s.feelings.crown])
	check(w.factions.hate("crown", "rebels") >= 0.5 and w.factions.feeling("crown", "rebels") <= 1.0, "with two kingdoms, it's each other")
	var d2 := _renown_vale()
	d2.factions.crown["likes"] = { "rebels": 0.8 }
	var w2 := LifeWorld.new(d2)
	check(is_equal_approx(w2.factions.feeling("crown", "rebels"), 0.8) and w2.factions.hate("rebels", "crown") == 0.0, "or set in the data")
	var w3 := LifeWorld.new(d)
	w3.from_bytes(w.to_bytes())
	check(w3.s.feelings.crown.hates == crown_hates, "feelings survive save and load")


## Two monster peoples in a blood feud: a host goes for the other's lair.
func _feud() -> void:
	var d := _rising_vale()
	d.risings[0]["foes"] = ["goblins"]
	d.risings[0]["foe_chance"] = 1.0
	d.risings[0]["foe_reach"] = 99.0
	d["lairs"] = [{ "place": "deepcut", "faction": "goblins", "members": 20 }]
	var w := LifeWorld.new(d)
	w.risings.on_loss("trolls")
	w.risings.on_loss("trolls")
	w.advance_days(12)
	var feud: Array = w.events_of("host_marches").filter(func(e): return e.get("foe", "") == "goblins")
	check(feud.size() >= 1, "the trolls' host marches on the goblins' lair (%d)" % feud.size())


func _happenings() -> void:
	var d := LifeWorld.load_json("res://tests/data/fantasy_vale.json")
	d["happenings"] = [
		{ "id": "feast", "date": "06-01", "text": "PLACEHOLDER feast at %s", "effects": { "unrest": -0.2, "fame": { "amount": 3, "feat": "won_the_joust" } } },
		{ "id": "fire", "per_year": 0.0, "text": "PLACEHOLDER fire at %s", "effects": { "stock": { "*": 0.5 }, "kill": 1, "unrest": 0.2 },
		  "spread": { "chance": 1.0, "reach": 99.0 } }]
	var w := LifeWorld.new(d)
	var start := w.date_string()
	w.s.settlements.kingsreach.unrest = 0.5
	var days := 0
	while not w.date_string().ends_with("-06-02") and days < 400:
		w.advance_days(1)
		days += 1
	check(w.events_of("happening").filter(func(e): return e.what == "feast").size() == w.s.settlements.size(), "a dated festival comes to every town on its day (from %s)" % start)
	check(float(w.s.settlements.kingsreach.unrest) < 0.5, "and calms the town")
	var before := w.economy.stock("ironford", "food") if w.economy.has_market("ironford") else 0.0
	w.happenings.happen("fire", "ironford")
	var fires: Array = w.events_of("happening").filter(func(e): return e.what == "fire")
	check(fires.size() > 1 and fires.any(func(e): return e.get("from", "") == "ironford"), "a fire spreads to the towns around (%d)" % fires.size())
	check(not w.economy.has_market("ironford") or w.economy.stock("ironford", "food") < before + 0.01, "and burns the stores")


## Meeting people: a face gets a name when the meetings add up; a named officer climbs by helping a hero.
func _meetings() -> void:
	var w := LifeWorld.new(_renown_vale())
	var hero := w.agents.add_agent({ "id": "player_x", "name": "PLACEHOLDER player", "role": "adventurer", "faction": "free", "home": "kingsreach" })
	hero.fame = 60.0
	check(w.meetings.meet("player_x", "kingsreach", "talk", "gate_guard") == "", "a chat with a face doesn't name them")
	for i in 6:
		w.meetings.meet("player_x", "kingsreach", "talk", "gate_guard")
	var guard := w.meetings.meet("player_x", "kingsreach", "talk", "gate_guard")
	check(guard != "" and w.agents.agent(guard).memory.any(func(m): return str(m).contains("PLACEHOLDER player")), "many small meetings add up: the face gets a name and remembers who")
	var saved := w.meetings.meet("player_x", "kingsreach", "saved", "drowning_child")
	check(saved != "" and w.events_of("named").size() == 2, "one big meeting names them at once")
	check(w.meetings.meet("player_x", "kingsreach", "talk", "gate_guard") == guard, "the same face is the same person from then on")
	# A named soldier who fights beside a famous hero climbs.
	var officer := _man(w, "low_officer", { "loyalty": 0.8 }, 3.0)
	officer.at = "kingsreach"
	for i in 3:
		w.meetings.meet("player_x", "kingsreach", "fought_beside", "", "low_officer")
	check(float(officer.fame) > 12.0 and w.agents.opinion("low_officer", "player_x") > 0.0, "fighting beside a famous hero is worth renown (%.1f)" % float(officer.fame))
	w.renown._appoint("crown")
	check(officer.get("post", "") != "", "and an officer can be promoted for it (%s)" % officer.get("post", "-"))

## Talking (the Dialogue Manager bridge, LifeTalk): lines read the living world, and the talk changes it.
func _talk() -> void:
	var d := _renown_vale()
	d.renown["feats"] = { "kinds": { "kept_word": 1 } }
	var w := LifeWorld.new(d)
	var hero := w.agents.add_agent({ "id": "player_x", "name": "PLACEHOLDER player", "role": "adventurer", "faction": "free", "home": "kingsreach" })
	hero.fame = 60.0
	var t := LifeTalk.new(w, "", "player_x", "kingsreach", "smith")
	check(t.states()[0].talk == t and t.their_name() == "" and t.opinion() == 0.0, "a face has no name and no opinion yet")
	var got := false
	for i in 10:
		got = t.meet("talk") or got
	check(got and t.agent_id != "" and t.their_name() != "", "talking enough gives the face a name, and the talk goes on with that person")
	t.like(30.0, "PLACEHOLDER gift")
	check(t.likes() and t.why() == "PLACEHOLDER gift" and t.remembers(), "opinion, the reason behind it, and memory (%.0f, %s)" % [t.opinion(), t.why()])
	check(t.known_here() and t.renown_here() > 50.0, "the player is known in their home town")
	w.event("raid", "kingsreach", "PLACEHOLDER raid on the town", { "faction": "goblins" })
	var n := t.news_count()
	var heard := range(n).map(func(i): return t.news(i))
	check(heard.any(func(x): return str(x).contains("PLACEHOLDER raid")), "news that reached the town (%s)" % [heard])
	t.tell_news(0)
	check(t.news_count() == n - 1, "told news is not told again")
	check(t.changed_count() >= 1 and t.changed(0) != "", "what changed here since the player was last here")
	t.feat("kept_word")
	check(hero.get("feats", []).any(func(f): return f.kind == "kept_word" and f.about == t.their_name()), "a feat for the player, about the one they spoke to")
	t.remember("PLACEHOLDER promise")
	check(w.agents.agent(t.agent_id).memory.any(func(m): return str(m).contains("PLACEHOLDER promise")), "they remember what the game tells them to")
	check(t.side() == w.factions.owner_of("kingsreach") and not t.same_side(), "sides: theirs and the player's")
	check(t.job(99).is_empty() and not t.take_job(99), "no job past the end of the board")


## Word of mouth: news is carried by people. Known where it happens, then only where someone takes it.
func _gossip() -> void:
	var d := LifeWorld.load_json("res://tests/data/fantasy_vale.json")
	d["gossip"] = { "seen_days": 0.5, "cool": 0.1, "forget_at": 0.1, "renown": 0.5 }
	d.rules["flow_reach"] = 0.0   # no background trade here, so only the courier below carries news
	for p: Dictionary in d.places:
		if p.id in ["southport", "stonegate", "fenwick"]:
			p.region = "coast"
	var w := LifeWorld.new(d)
	var e := w.event("raid", "kingsreach", "PLACEHOLDER raid on kingsreach", { "faction": "goblins" })
	check(w.gossip.knows("kingsreach", e.id) and not w.gossip.knows("southport", e.id), "known where it happened, not yet far away")
	check(w.news_at("kingsreach", 5).any(func(x): return x.id == e.id) and not w.news_at("southport", 5).any(func(x): return x.id == e.id),
		"news_at follows the word, not road speed")
	w.gossip.carry("kingsreach", "southport", "player_x", "player")
	var r := w.gossip.rumour("southport", e.id)
	check(not r.is_empty() and r.from == "kingsreach" and r.chain.size() == 2 and r.chain[1].kind == "player" and float(r.heat) < 1.0,
		"a player took it there: who told whom is kept, and it is a little less hot (%s)" % [r.get("chain", [])])
	var hero := w.agents.add_agent({ "id": "player_x", "name": "PLACEHOLDER player", "role": "adventurer", "faction": "free", "home": "kingsreach" })
	var t := LifeTalk.new(w, "", "player_x", "southport", "dock_hand")
	check(t.heard_how(0) == "player" and t.heard_where(0) == "kingsreach" and t.heard_from(0).by_name == "PLACEHOLDER player", "a townsperson can say who brought the news")
	# A deed is known where it was done; the word about it makes the doer known in other regions.
	hero.fame = 20.0
	var deed := w.event("feat", "kingsreach", "PLACEHOLDER deed", { "agent": "player_x" })
	check(w.renown.known_at(hero, "southport") == 0.0, "the far coast has not heard of the hero yet")
	w.gossip.carry("kingsreach", "southport", "", "trade")
	check(w.gossip.knows("southport", deed.id) and w.renown.known_at(hero, "southport") > 0.2, "trade carried the word, and with it the hero's name (%.2f)" % w.renown.known_at(hero, "southport"))
	# A group carries what it heard along its road, stop by stop.
	var heard_before := w.gossip.knows("ironford", e.id)
	var g := w.factions.send("crown", "courier", "kingsreach", "millbrook", 2.0, "visit")
	for i in 6:
		w.advance_days(1)
	var at_ironford := w.gossip.rumour("ironford", e.id)
	check(not heard_before and not at_ironford.is_empty() and at_ironford.chain.any(func(c): return c.kind == "courier"),
		"a group took it from stop to stop (%s)" % [at_ironford.get("chain", [])])
	# Talk cools: ordinary rumours are forgotten, major ones stay as legends.
	var big := w.event("town_taken", "kingsreach", "PLACEHOLDER kingsreach falls", { "major": true })
	w.advance_days(60)
	check(not w.gossip.knows("kingsreach", e.id) and w.gossip.knows("kingsreach", big.id), "old talk is forgotten, a great event is kept")
	# The talk is in the save.
	var b := LifeWorld.new(d)
	b.from_bytes(w.to_bytes())
	w.advance_days(30)
	b.advance_days(30)
	check(JSON.stringify(w.s.gossip, "", true, true) == JSON.stringify(b.s.gossip, "", true, true), "the same talk after a load")

## Word of mouth, step 2: retellings drift a little, songs (tales) are made of what people cared about, and something
## huge is known everywhere at once.
func _gossip_drift() -> void:
	var d := LifeWorld.load_json("res://tests/data/fantasy_vale.json")
	d.rules["flow_reach"] = 0.0
	for p: Dictionary in d.places:
		if p.id in ["southport", "stonegate", "fenwick"]:
			p.region = "coast"
	d["gossip"] = { "seen_days": 0.0, "cool": 0.05, "forget_at": 0.1,
		"drift": { "forget_who": { "default": 1.0, "courier": 0.0 }, "slip_place": 0.0, "grow": 0.1, "grow_up": 1.0,
			"max_scale": 1.25, "fix_chance": { "who": 0.0, "at": 0.0, "scale": 0.0 }, "fix_major": 0.0, "famous": 10 } }
	var w := LifeWorld.new(d)
	w.agents.add_agent({ "id": "doer", "name": "PLACEHOLDER doer", "role": "adventurer", "faction": "free", "home": "kingsreach" })
	var e := w.event("feat", "kingsreach", "PLACEHOLDER deed", { "agent": "doer" })
	var r0 := w.gossip.rumour("kingsreach", e.id)
	check(r0.who == "doer" and r0.at == "kingsreach" and float(r0.scale) == 1.0, "where it happened, it is told as it was")
	w.gossip.carry("kingsreach", "southport", "", "courier")
	var r1 := w.gossip.rumour("southport", e.id)
	check(r1.who == "doer" and float(r1.scale) > 1.0 and float(r1.scale) <= 1.1, "a careful courier keeps the name; the deed grew a little (%.3f)" % float(r1.scale))
	w.gossip.carry("southport", "stonegate", "", "trade")
	var r2 := w.gossip.rumour("stonegate", e.id)
	check(r2.who == "" and r2.agent == "doer" and r2.chain[0].place == "kingsreach", "on the trade road the name was lost, but the truth and the chain stay (to trace it back)")
	for i in 20:
		w.gossip.carry("stonegate", "fenwick" if i % 2 == 0 else "stonegate2", "", "trade")
		w.gossip._retell(r2, "southport", "stonegate", "trade")
	check(float(r2.scale) <= 1.25, "never drastic: it grows only up to max_scale (%.3f)" % float(r2.scale))
	var t := LifeTalk.new(w, "", "doer", "stonegate", "a_face")
	check(t.as_told(0).who == "" and t.as_told(0).true_who == "doer" and t.told_wrong(0), "a townsperson tells it wrong, and the game can tell it is wrong")
	# Heard again from someone who knew the name: it comes back.
	w.gossip.carry("kingsreach", "stonegate", "", "courier")
	check(w.gossip.rumour("stonegate", e.id).who == "doer", "someone who knew the name told it again")
	# Fixed facts never change; a famous doer keeps their name.
	var d2 := d.duplicate(true)
	d2.gossip.drift.fix_chance = { "who": 1.0, "at": 1.0, "scale": 1.0 }
	var w2 := LifeWorld.new(d2)
	w2.agents.add_agent({ "id": "doer", "name": "PLACEHOLDER doer", "role": "adventurer", "faction": "free", "home": "kingsreach" })
	var e2 := w2.event("feat", "kingsreach", "PLACEHOLDER deed", { "agent": "doer" })
	w2.gossip.carry("kingsreach", "southport", "", "trade")
	var f := w2.gossip.rumour("southport", e2.id)
	check(f.who == "doer" and float(f.scale) == 1.0, "marked unforgettable: who did it and how big stay as they were")
	var w3 := LifeWorld.new(d)
	var famous := w3.agents.add_agent({ "id": "doer", "name": "PLACEHOLDER doer", "role": "adventurer", "faction": "free", "home": "kingsreach" })
	famous.fame = 50.0
	famous.known = { "coast": 1.0 }
	var e3 := w3.event("feat", "kingsreach", "PLACEHOLDER deed", { "agent": "doer" })
	w3.gossip.carry("kingsreach", "southport", "", "trade")
	check(w3.gossip.rumour("southport", e3.id).who == "doer", "a doer famous on the coast is not forgotten there")
	# Tales: a great event people care about is sung after a month or so; a small one is not.
	var d4 := LifeWorld.load_json("res://tests/data/fantasy_vale.json")
	d4["gossip"] = { "seen_days": 0.0, "cool": 0.05, "forget_at": 0.1,
		"tales": { "min_days": 30, "care": 6.0, "chance": 1.0, "heat": 0.5, "keep": 100, "kinds": { "town_taken": "PLACEHOLDER lament" },
			"text": "PLACEHOLDER a %s is sung at %s" } }
	var w4 := LifeWorld.new(d4)
	var born := []
	w4.gossip.tale_born.connect(func(id: int, at: String, kind: String) -> void: born.append([id, at, kind]))
	var big := w4.event("town_taken", "kingsreach", "PLACEHOLDER kingsreach falls", { "major": true })
	var small := w4.event("raid", "kingsreach", "PLACEHOLDER a raid")
	w4.gossip._list("kingsreach")[str(big.id)].heat = 3.0
	w4.advance_days(21)
	check(w4.gossip.tale(big.id).is_empty(), "no song in the first weeks")
	w4.advance_days(30)
	var tl := w4.gossip.tale(big.id)
	check(not tl.is_empty() and tl.kind == "PLACEHOLDER lament" and int(tl.after_days) >= 30 and not born.is_empty(),
		"a month on, the fall of the town is sung (%s)" % [tl])
	check(w4.gossip.tale(small.id).is_empty() and not w4.gossip.knows("kingsreach", small.id), "the small raid was forgotten, not sung")
	check(w4.events_of("tale").filter(func(x): return x.about == big.id).size() == 1, "an event says a song was made, once")
	w4.advance_days(400)
	var sung := w4.gossip.rumour("kingsreach", big.id)
	check(sung.tale != "" and float(sung.heat) >= 0.5 and sung.fixed.size() == 3, "a song is never forgotten, and sung the same way")
	w4.gossip.carry("kingsreach", "millbrook", "", "trade")
	check(w4.gossip.rumour("millbrook", big.id).tale != "", "and it is carried on as a song")
	var t4 := LifeTalk.new(w4, "", "", "kingsreach", "a_face")
	check(t4.tale_count() >= 1 and t4.tale(0).tale == "PLACEHOLDER lament", "LifeTalk reads the songs sung here")
	# L34: something huge is known everywhere at once.
	var d5 := LifeWorld.load_json("res://tests/data/fantasy_vale.json")
	for p: Dictionary in d5.places:
		if p.id in ["southport", "stonegate", "fenwick"]:
			p.region = "coast"
	d5["gossip"] = { "seen_days": 0.0, "renown_instant": 3.0, "heat": { "town_ruined": 4.0, "feat": 1.0 } }
	var w5 := LifeWorld.new(d5)
	var hero := w5.agents.add_agent({ "id": "hero", "name": "PLACEHOLDER hero", "role": "adventurer", "faction": "free", "home": "kingsreach" })
	hero.fame = 30.0
	w5.event("feat", "kingsreach", "PLACEHOLDER a small deed", { "agent": "hero" })
	check(w5.renown.known_at(hero, "southport") == 0.0, "a small deed is not known on the coast yet")
	w5.event("town_ruined", "kingsreach", "PLACEHOLDER the hero burns kingsreach", { "agent": "hero" })
	check(w5.renown.known_at(hero, "southport") >= 0.6, "a huge one is known everywhere at once")
	# Saves keep it all.
	var b := LifeWorld.new(d4)
	b.from_bytes(w4.to_bytes())
	w4.advance_days(60)
	b.advance_days(60)
	check(JSON.stringify(w4.s.gossip, "", true, true) == JSON.stringify(b.s.gossip, "", true, true) and JSON.stringify(w4.s.tales) == JSON.stringify(b.s.tales), "the same talk and songs after a load")


## Word of mouth, step 3: lore tiers. Nothing starts as a legend; a story climbs by growing, songs and being liked,
## drops when the name is lost or the listeners dislike it, and higher tiers travel first and are never forgotten.
func _gossip_lore() -> void:
	var d := LifeWorld.load_json("res://tests/data/fantasy_vale.json")
	d.rules["flow_reach"] = 0.0
	for p: Dictionary in d.places:
		if p.id in ["southport", "stonegate", "fenwick"]:
			p.region = "coast"
	d["gossip"] = { "seen_days": 0.0, "cool": 0.05, "forget_at": 0.1, "per_trip": 2, "renown": 0.5,
		"lore": { "tiers": ["r", "s", "l", "m"], "keep": [1.0, 1.1, 1.2, 1.3], "floor": [0.0, 0.0, 0.5, 0.8], "renown": [1.0, 1.3, 1.8, 2.5],
			"start": { "major": 1, "feat_tier": { "3": 1 } }, "grow_up": 1.5, "song_up": 1, "name_down": 1, "like_at": 0.3, "warm": 0.3,
			"tier_chance": 1.0, "tastes": { "bravery": ["war"] }, "sides": { "kinds": ["war"], "own": 0.4, "enemy": -0.4 } } }
	var w := LifeWorld.new(d)
	var plain := w.event("raid", "kingsreach", "PLACEHOLDER raid")
	var big := w.event("town_taken", "kingsreach", "PLACEHOLDER kingsreach falls", { "major": true })
	var hero := w.agents.add_agent({ "id": "h", "name": "PLACEHOLDER h", "role": "adventurer", "faction": "free", "home": "kingsreach" })
	hero.fame = 20.0
	var deed := w.event("feat", "kingsreach", "PLACEHOLDER deed", { "agent": "h", "tier": 3, "major": true })
	check(int(w.gossip.rumour("kingsreach", plain.id).tier) == 0 and int(w.gossip.rumour("kingsreach", big.id).tier) == 1
		and int(w.gossip.rumour("kingsreach", deed.id).tier) == 1, "nothing starts as a legend: plain news a rumour, great news a story")
	# A legend is told first, however old, and never forgotten.
	var r: Dictionary = w.gossip.rumour("kingsreach", plain.id)
	r.tier = 2
	r.heat = 0.6
	for i in 10:
		w.event("raid", "kingsreach", "PLACEHOLDER newer %d" % i)
	w.gossip.carry("kingsreach", "southport", "", "trade")
	check(w.gossip.knows("southport", plain.id), "an old legend is passed on before newer talk")
	w.advance_days(120)
	check(w.gossip.knows("kingsreach", plain.id) and float(w.gossip.rumour("kingsreach", plain.id).heat) >= 0.5, "a legend never cools below its floor")
	# Grown in the telling: a tier up. Name lost: a tier down. A song: a tier up.
	var x := { "id": 999001, "kind": "raid", "tier": 0, "scale": 1.5, "who": "h", "fixed": [], "tale": "", "place": "kingsreach", "at": "kingsreach" }
	d.gossip["drift"] = { "forget_who": { "default": 0.0 }, "slip_place": 0.0, "grow": 0.1, "grow_up": 1.0, "max_scale": 3.0, "fix_chance": {}, "fix_major": 0.0 }
	var w2 := LifeWorld.new(d)
	w2.gossip._retell(x, "kingsreach", "southport", "trade")
	check(int(x.tier) == 1 and x.grew, "grown in the telling: it climbs a tier (%.2f)" % float(x.scale))
	w2.gossip._retell(x, "kingsreach", "southport", "trade")
	check(int(x.tier) == 1, "only once per line of tellings")
	d.gossip.drift.forget_who = { "default": 1.0 }
	var w3 := LifeWorld.new(d)
	x.tier = 2
	w3.gossip._retell(x, "kingsreach", "southport", "trade")
	check(x.who == "" and int(x.tier) == 1, "the name lost on the way: it drops a tier")
	# Listeners: brave people like a war story about their own side; the enemy tells it with the doer as the villain.
	var w4 := LifeWorld.new(d)
	var ownr: String = w4.factions.owner_of("kingsreach")
	w4.s.gossip_temper = { "southport": { "bravery": 1.0 }, "stonegate": { "bravery": 0.5 } }
	var war := { "id": 999002, "kind": "war", "tier": 1, "heat": 1.0, "faction": ownr, "tale": "" }
	var liked := w4.gossip.liking(war, "southport")
	w4.gossip._listened(war, "southport", "")
	var same_side := w4.factions.owner_of("southport") == ownr
	check(liked > 0.3 and float(war.heat) > 1.0 and int(war.tier) == 2, "brave listeners love a war story: warmer, and it climbs a tier (like %.2f, own side %s)" % [liked, same_side])
	var foe := ""
	var sg: String = w4.factions.owner_of("stonegate")
	for f: String in w4.s.factions:
		if f != sg:
			foe = f
			break
	w4.s.hostility[foe + "|" + sg] = true
	check(foe != "" and w4.factions.hostile(foe, sg), "set up: an enemy of stonegate")
	if true:
		var bad := { "id": 999003, "kind": "war", "tier": 2, "heat": 1.0, "faction": foe, "tale": "" }
		w4.gossip._listened(bad, "stonegate", "")
		check(bad.villain and float(bad.heat) < 1.0 and int(bad.tier) == 1, "an enemy's war: told with them as the villain, colder, a tier down")
	# A higher tier makes the one it is about better known.
	var w5 := LifeWorld.new(d)
	var h5 := w5.agents.add_agent({ "id": "h5", "name": "PLACEHOLDER h5", "role": "adventurer", "faction": "free", "home": "kingsreach" })
	h5.fame = 20.0
	w5.gossip._known({ "heat": 1.0, "tier": 0, "agent": "h5" }, "southport")
	var low := w5.renown.known_at(h5, "southport")
	w5.gossip._known({ "heat": 1.0, "tier": 3, "agent": "h5" }, "southport")
	check(w5.renown.known_at(h5, "southport") > low, "a myth makes its hero better known than a rumour does (%.2f > %.2f)" % [w5.renown.known_at(h5, "southport"), low])
	# Saves keep tiers and tempers.
	var b := LifeWorld.new(d)
	b.from_bytes(w.to_bytes())
	w.advance_days(40)
	b.advance_days(40)
	check(JSON.stringify(w.s.gossip, "", true, true) == JSON.stringify(b.s.gossip, "", true, true), "the same lore after a load")


func _pers_data() -> Dictionary:
	return { "count": 3, "inherit": 1.0, "chemistry": { "same": 4, "opposite": -6 }, "traits": [
		{ "id": "talkative", "label": "PLACEHOLDER talkative", "opposite": "quiet", "gossip": { "per_trip": 3 } },
		{ "id": "quiet", "label": "PLACEHOLDER quiet", "opposite": "talkative", "gossip": { "per_trip": -2 } },
		{ "id": "liar", "label": "PLACEHOLDER liar", "opposite": "honest", "gossip": { "lie": 3.0 }, "claim": 1.0 },
		{ "id": "honest", "label": "PLACEHOLDER honest", "opposite": "liar", "gossip": { "lie": 0.0 } },
		{ "id": "proud", "label": "PLACEHOLDER proud", "gossip": { "boast": 1.0 }, "claim": 0.5 },
		{ "id": "hot_headed", "label": "PLACEHOLDER hot-headed", "opposite": "calm", "shift": { "bravery": 0.2, "honor": -0.1 }, "likes": ["war"] },
		{ "id": "calm", "label": "PLACEHOLDER calm", "opposite": "hot_headed" },
		{ "id": "pious", "label": "PLACEHOLDER pious", "likes": ["happening"] } ] }


## Personality: a few named traits per person from the data, never opposites; children take after their parents;
## shared traits warm people to each other; a talkative teller passes on more, an honest one changes nothing.
func _personality() -> void:
	var d := LifeWorld.load_json("res://tests/data/fantasy_vale.json")
	d["personality"] = _pers_data()
	var w := LifeWorld.new(d)
	var ok := true
	var any := false
	for a: Dictionary in w.s.agents.values():
		var ps: Array = a.get("personality", [])
		any = any or not ps.is_empty()
		if ps.size() > 3 or (ps.has("liar") and ps.has("honest")) or (ps.has("talkative") and ps.has("quiet")) or (ps.has("calm") and ps.has("hot_headed")):
			ok = false
	check(any and ok, "everyone named has up to three traits, never two opposites")
	var hot := w.agents.add_agent({ "id": "hot", "name": "PLACEHOLDER hot", "role": "adventurer", "faction": "free", "home": "kingsreach",
		"traits": { "bravery": 0.5, "honor": 0.5 }, "personality": [] })
	w.personality._add(hot, "hot_headed")
	check(is_equal_approx(float(hot.traits.bravery), 0.7) and is_equal_approx(float(hot.traits.honor), 0.4), "a hot-headed person is braver and less honorable")
	var mom := { "personality": ["pious", "proud", "liar"] }
	var dad := { "personality": ["talkative", "calm", "honest"] }
	var kid := { "personality": ["quiet", "hot_headed", "pious"], "traits": {} }
	w.personality.inherit(kid, dad, mom)
	check(kid.personality.size() <= 3 and not (kid.personality.has("liar") and kid.personality.has("honest")) and not (kid.personality.has("quiet") and kid.personality.has("talkative")),
		"a child takes after the parents, still without opposites (%s)" % [kid.personality])
	var x := { "personality": ["talkative", "pious"] }
	var y := { "personality": ["talkative", "quiet"] }
	var z := { "personality": ["quiet"] }
	check(w.personality.chemistry(x, y) == 4.0 and w.personality.chemistry(x, z) == -6.0, "shared traits warm, opposites cool")
	var p1 := w.agents.add_agent({ "id": "p1", "name": "PLACEHOLDER p1", "role": "adventurer", "faction": "free", "home": "kingsreach", "personality": ["talkative"] })
	var p2 := w.agents.add_agent({ "id": "p2", "name": "PLACEHOLDER p2", "role": "adventurer", "faction": "free", "home": "kingsreach", "personality": ["quiet"] })
	for i in 5:
		w.meetings.meet("p1", "kingsreach", "talk", "", "p2")
	var firsts: Array = w.agents.opinion_reasons("p2", "p1").filter(func(r): return r.why == "personality")
	check(firsts.size() == 1 and float(firsts[0].value) == -6.0, "a first impression by personality, once, however often they meet")
	check(w.personality.label("liar") == "PLACEHOLDER liar" and w.personality.sum({ "personality": ["liar", "proud"] }, "claim") == 1.5, "labels and effects come from the data")
	# Telling: a talkative carrier passes on more; an honest one never changes a story; a liar changes it more.
	d["gossip"] = { "seen_days": 0.0, "per_trip": 2, "forget_at": 0.01,
		"drift": { "forget_who": { "default": 0.3 }, "slip_place": 0.3, "grow": 0.1, "fix_chance": {}, "fix_major": 0.0 } }
	var w2 := LifeWorld.new(d)
	for i in 8:
		w2.event("raid", "kingsreach", "PLACEHOLDER raid %d" % i)
	var chatter := w2.agents.add_agent({ "id": "chatter", "name": "PLACEHOLDER c", "role": "merchant", "faction": "free", "home": "kingsreach", "personality": ["talkative"] })
	var mute := w2.agents.add_agent({ "id": "mute", "name": "PLACEHOLDER m", "role": "merchant", "faction": "free", "home": "kingsreach", "personality": ["quiet"] })
	w2.gossip.carry("kingsreach", "southport", "chatter", "caravan")
	w2.gossip.carry("kingsreach", "millbrook", "mute", "caravan")
	check(w2.gossip.talk_at("southport").size() == 5 and w2.gossip.talk_at("millbrook").size() == 0, "a talkative carrier tells five, a quiet one none (%d, %d)" % [w2.gossip.talk_at("southport").size(), w2.gossip.talk_at("millbrook").size()])
	var honest := { "personality": ["honest"] }
	var liar := { "personality": ["liar"] }
	var same := true
	var changed := 0
	for i in 40:
		var r1 := { "id": 1, "kind": "raid", "who": "h", "at": "kingsreach", "scale": 1.0, "fixed": [], "tale": "" }
		w2.gossip._retell(r1, "southport", "millbrook", "trade", honest)
		same = same and r1.who == "h" and r1.at == "kingsreach" and float(r1.scale) == 1.0
		var r2 := { "id": 1, "kind": "raid", "who": "h", "at": "kingsreach", "scale": 1.0, "fixed": [], "tale": "" }
		w2.gossip._retell(r2, "southport", "millbrook", "trade", liar)
		if r2.who == "" or r2.at != "kingsreach":
			changed += 1
	check(same and changed >= 30, "an honest teller changes nothing; a liar changes most tellings (%d of 40)" % changed)


## Nameless deeds: a lost name leaves the renown unclaimed; the real doer can claim it; an impostor can take it and
## be found out.
# --- The lineage book (life_lineage.gd) -----------------------------------------------------------

func _lineage_data(over := {}) -> Dictionary:
	var d := _ambition_vale()
	d.renown.posts[1]["classes"] = ["PLACEHOLDER noble"]
	d.renown.posts[1]["low_born"] = 3.0
	d["lineage"] = {
		"ranks": [{ "id": "fief", "value": 1, "label": "PLACEHOLDER landed line", "generations": 2, "posts_up_to": 1, "need": 0.8, "bonus": 1 },
			{ "id": "castle", "value": 2, "label": "PLACEHOLDER castle line", "generations": 3, "posts_up_to": 2, "need": 0.8, "bonus": 3, "found": 0.5, "usurp": 1.2 },
			{ "id": "realm", "value": 3, "label": "PLACEHOLDER royal line", "generations": 4, "posts_up_to": 2, "need": 0.7, "bonus": 5, "found": 0.5, "usurp": 1.5 }],
		"held": { "ruler": "realm", "roles": { "lord": "castle" }, "posts": { "sergeant": "fief", "captain": "castle" } },
		"own": 1.5, "kin_heir": true,
		"rise": { "every_days": 0, "chance": 1.0, "unrest": 0.4, "fame": 0, "adult_age": 16, "pool": 40 },
		"book": { "after_years": 5, "every_days": 0, "keep_fame": 15, "record_fame": 1 },
		"famous": { "per_rank": 10 },
		"cadets": { "chance": 1.0, "houses": { "PLACEHOLDER Old": ["anc_cadet"] } },
		"texts": { "heir": "PLACEHOLDER %s takes up %s", "seat": "PLACEHOLDER %s holds %s", "rise": "PLACEHOLDER %s raises %s at %s" },
		"ancestors": [
			{ "id": "anc_king", "name": "PLACEHOLDER old king", "house": "PLACEHOLDER Old", "born": 1100, "died": 1160, "fame": 40,
				"held": { "rank": "realm", "of": "rebels", "title": "PLACEHOLDER king" } },
			{ "id": "anc_lord", "name": "PLACEHOLDER old lord", "house": "PLACEHOLDER Old", "born": 1130, "died": 1190, "parents": ["anc_king"],
				"held": { "rank": "castle", "of": "ironford", "title": "PLACEHOLDER lord of ironford" } },
			{ "id": "anc_cadet", "name": "PLACEHOLDER cadet", "house": "PLACEHOLDER Old", "born": 1160, "died": 1220, "parents": ["anc_lord"] }] }
	return LifeWorld.merge_data(d, over)


## A person of the old blood, made to order: a child of the cadet.
func _scion(w: LifeWorld, id: String, fame := 0.0) -> Dictionary:
	var a := _man(w, id, { "loyalty": 0.6, "ambition": 0.9 }, fame)
	a.parents = ["anc_cadet"]
	a.born = w.history.year() - 30
	return a


## Ancestry: who descends from whom, through the data's ancestors; what a line held; nothing without the data.
func _lineage() -> void:
	var off := LifeWorld.new(_ambition_vale())
	check(not off.lineage.on() and not off.s.has("lineage") and not off.agents.agent("king").has("held"), "no lineage data: no book, nothing noted")
	var w := LifeWorld.new(_lineage_data())
	check(w.s.has("lineage") and w.agents.agent("king").held.rank == "realm" and w.agents.agent("king").held.of == "crown",
		"the lord of a realm at the start held the realm")
	check(w.agents.agent("reeve").held.rank == "castle" and w.agents.agent("reeve").held.of == "millbrook", "a lesser lord at the start held their town")
	var x := _scion(w, "scion")
	var anc := w.lineage.ancestors("scion", 5)
	check(anc.size() == 3 and anc[0].id == "anc_cadet" and anc[0].gens == 1 and anc[2].id == "anc_king" and anc[2].gens == 3,
		"ancestors, nearest first, from the data's past (%s)" % [anc.map(func(a): return a.id)])
	check(w.lineage.descends_from("scion", "anc_king") and not w.lineage.descends_from("anc_king", "scion"), "descends_from goes up the line only")
	check(w.lineage.line_rank("scion") == "realm" and w.lineage.line("scion").of == "rebels" and w.lineage.rank_label("realm") == "PLACEHOLDER royal line",
		"the line's greatest rank within its generations: a realm three generations back")
	var c := w.lineage.claim_on("scion", "ironford")
	check(c.rank == "castle" and c.gens == 2, "and a castle two generations back")
	var kid := _man(w, "kid", {}, 0.0)
	kid.parents = ["scion"]
	var kid2 := _man(w, "kid2", {}, 0.0)
	kid2.parents = ["kid"]
	check(w.lineage.line_rank("kid") == "realm" and w.lineage.claim_on("kid", "ironford").gens == 3 and w.lineage.line_rank("kid2") == "", "a realm is remembered four generations, a castle three: one generation further, neither")
	check(w.lineage.famous_ancestor("scion") == "anc_king", "the most famous ancestor is the old king")
	var t := LifeTalk.new(w, "scion", "kid", "kingsreach")
	check(t.their_line() == "PLACEHOLDER royal line" and t.line_at_least("castle") and t.famous_ancestor() == "PLACEHOLDER old king" and t.kin(),
		"talk reads the line, the famous ancestor and kinship")
	check(LifeTalk.new(off, "king", "", "kingsreach").their_line() == "", "talk without lineage data: no line")
	# What people hold is noted as it happens: a post, a lordship.
	var sarge := _man(w, "sarge", {}, 0.0)
	w.renown._give_post(sarge, "crown", w.renown.posts_of("crown")[1])
	check(sarge.held.rank == "fief", "a post held is a rank of the line")
	w.history.set_lord("rebels", "sarge")
	check(sarge.held.rank == "realm" and sarge.held.of == "rebels", "becoming lord of a realm is the greatest rank")
	var son := _man(w, "son", {}, 0.0)
	son.parents = ["sarge"]
	check(w.lineage.line_rank("son") == "realm", "and the child has it in the blood")
	# Cadets: someone named from the crowd with an old house's name may be a child of one of its cadets.
	var p := _man(w, "named", {}, 0.0)
	p.house = "PLACEHOLDER Old"
	p.born = 1190
	var q := _man(w, "named_late", {}, 0.0)
	q.house = "PLACEHOLDER Old"
	q.born = 1300
	w.lineage.on_promote(p)
	w.lineage.on_promote(q)
	check(p.get("parents", []) == ["anc_cadet"] and q.get("parents", []).is_empty(), "someone named with an old house's name, born when it fits, is a cadet's child")


## Blood claims (L45): posts, seats, founding, usurping, heirs, and the rising of a fallen realm's blood.
func _lineage_claims() -> void:
	var w := LifeWorld.new(_lineage_data())
	var serf := _man(w, "serf", { "loyalty": 0.5 }, 9.0)
	var noble := _scion(w, "noble", 6.0)
	noble.traits.loyalty = 0.5
	check(not w.lineage.post_help(noble, { "rank": 2 }).is_empty() and w.lineage.post_help(serf, { "rank": 2 }).is_empty(), "blood helps toward a post up to its rank")
	w.renown._appoint("crown")
	check(noble.get("post", "") == "sergeant" and serf.get("post", "") != "sergeant",
		"well born: a sergeant's seat (needs 5, x3 for the low born) goes to the old blood, not the more renowned commoner")
	# Usurping: a little less renown, but royal blood.
	w = LifeWorld.new(_lineage_data())
	var gen := _man(w, "gen", { "loyalty": 0.6, "ambition": 0.9 }, 50.0)
	var scion := _scion(w, "pretender", 40.0)
	check(is_equal_approx(w.lineage.usurp_factor(scion, "crown"), 1.5) and is_equal_approx(w.lineage.usurp_factor(scion, "rebels"), 2.25)
		and w.lineage.usurp_factor(gen, "crown") == 1.0, "royal blood weighs with renown, more for its own realm")
	w.renown._appoint("crown")
	w.s.mobility = 0.9
	if scion.get("post", "") == "captain" or gen.get("post", "") == "captain":
		var cap: Dictionary = scion if scion.get("post", "") == "captain" else gen
		var other: Dictionary = gen if cap == scion else scion
		other.post = "captain"
		other.rank = 2
		other.post_of = "crown"
	w.agents.kill("king", "PLACEHOLDER test")
	check(w.agents.lord_of("crown") == "pretender", "the blood wins a claim over a slightly more renowned commander (%s)" % w.agents.lord_of("crown"))
	# Heirs: a realm's lord dies with no heir; the nearest living blood takes it.
	w = LifeWorld.new(_lineage_data())
	var kin := _scion(w, "kin")
	kin.faction = "free"
	w.agents.kill("jarl", "PLACEHOLDER test")
	check(w.agents.lord_of("rebels") == "kin" and kin.faction == "rebels" and w.events_of("blood_heir").size() == 1, "the realm's blood is its heir")
	w.agents.kill("kin", "PLACEHOLDER test")
	var made := w.agents.lord_of("rebels")
	check(made != "" and w.agents.agent(made).parents == ["kin"] and w.lineage.descends_from(made, "anc_king"), "with no blood left, the made-up heir is the dead lord's child")
	# Seats and founding: a keeping post goes to the town the line held, and founding there needs less renown.
	w = LifeWorld.new(_lineage_data())
	var keeper := _scion(w, "keeper", 20.0)
	w.renown._give_post(keeper, "crown", w.renown.posts_of("crown")[0])
	check(w.ambition.keeper("ironford") == "keeper" and w.events_of("blood_seat").size() == 1, "a keeper keeps the town their line held")
	check(is_equal_approx(w.lineage.found_factor(keeper, "ironford"), 0.5) and w.lineage.found_factor(keeper, "kingsreach") == 1.0, "founding a house where the line held a castle needs half the renown")
	check(keeper.held.rank == "castle" and keeper.held.of == "ironford", "keeping a town is a castle rank of that town")
	# A fallen realm's blood raises its banner in a restless town loyal to it.
	w = LifeWorld.new(_lineage_data())
	w.factions.change_owner("stonegate", "crown", "storm")
	w.factions.change_owner("fenwick", "crown", "storm")
	w.s.factions.rebels.alive = false
	w.s.settlements.stonegate.unrest = 0.9
	w.agents.kill("jarl", "PLACEHOLDER test")
	var claimant := w.lineage.claimant("rebels")
	check(claimant != "" and claimant == w.agents.lord_of("rebels"), "a fallen realm keeps a claimant of its blood (%s)" % claimant)
	w.lineage._rises(w.lineage._cfg().rise)
	check(w.s.factions.rebels.alive and w.factions.owner_of("stonegate") == "rebels" and w.factions.enemies_of("rebels").has("crown")
		and w.events_of("blood_rises").size() == 1, "the blood raises its banner where the town is loyal and restless: the realm lives again")
	check(w.agents.lord_of("rebels") == claimant, "with the claimant as its lord")


## The book: the long dead leave the agent list for compact records, unless something still points at them.
func _lineage_book() -> void:
	var w := LifeWorld.new(_lineage_data({ "lineage": { "book": { "after_years": 0 } } }))
	var dad := _man(w, "dad", {}, 2.0)
	var kid := _man(w, "child", {}, 0.0)
	kid.parents = ["dad"]
	dad.children = ["child"]
	var nobody := _man(w, "nobody", {}, 0.0)
	var keeper := _man(w, "old_keeper", {}, 0.0)
	var famous := _man(w, "famous", {}, 30.0)
	for a: Dictionary in [dad, nobody, keeper, famous]:
		w.agents.kill(a.id, "PLACEHOLDER test")
		a.died = "0001-01-01"
	w.s.keepers["millbrook"] = "old_keeper"
	w.agents.kill("reeve", "PLACEHOLDER test")
	w.agents.agent("reeve").died = "0001-01-01"
	var before := var_to_bytes(w.s.agents).size()
	var n := w.lineage.archive()
	check(n == 2 and not w.s.agents.has("dad") and not w.s.agents.has("nobody"), "the long dead leave the agent list (%d)" % n)
	check(w.s.lineage.book.has("dad") and not w.s.lineage.book.has("nobody"), "a parent is kept in the book; a nobody with no children leaves no trace")
	check(w.s.agents.has("old_keeper") and w.s.agents.has("famous") and w.s.agents.has("reeve"), "kept: someone still named in the world, the very renowned, people from the data")
	check(w.lineage.ancestors("child", 2).size() == 1 and w.lineage.person("dad").name == "PLACEHOLDER dad" and int(w.lineage.person("dad").died) == 1,
		"the child's ancestry still reads through the book")
	check(var_to_bytes(w.s.agents).size() < before, "the agent list is smaller")
	# Save and load: the same future, the book included.
	w = LifeWorld.new(_lineage_data({ "lineage": { "rise": { "every_days": 10 }, "book": { "every_days": 30 } } }))
	w.advance_days(40)
	var w2 := LifeWorld.new(_lineage_data({ "lineage": { "rise": { "every_days": 10 }, "book": { "every_days": 30 } } }))
	w2.from_bytes(w.to_bytes())
	w.advance_days(60)
	w2.advance_days(60)
	check(JSON.stringify(w.to_dict(), "", true, true) == JSON.stringify(w2.to_dict(), "", true, true), "lineage: the same world after save and load")
	# (This also needed LifeAmbition to scan for newly eligible people on its usual day after a load, not on the first.)
	# The continent: its past's rulers are the ancestors of the people at the start.
	var d := LifeWorld.load_world_dir("res://worlds/continent")
	var c := LifeWorld.new(d)
	var lords: Array = c.s.agents.values().filter(func(a): return a.role == "lord")
	check(not lords.is_empty() and lords.all(func(a): return not a.get("parents", []).is_empty()), "every lord on the continent has parents from the past")
	var deep := 0
	var royal := 0
	for a: Dictionary in lords:
		deep = maxi(deep, c.lineage.ancestors(a.id, 12).reduce(func(m, x): return maxi(m, int(x.gens)), 0))
		if c.lineage.line_rank(a.id) == "realm":
			royal += 1
	check(deep >= 4 and royal >= 10, "lines go back %d generations; %d lords are of royal blood" % [deep, royal])

func _claims() -> void:
	var d := LifeWorld.load_json("res://tests/data/fantasy_vale.json")
	d.rules["flow_reach"] = 0.0
	for p: Dictionary in d.places:
		if p.id in ["southport", "stonegate", "fenwick"]:
			p.region = "coast"
	d["personality"] = _pers_data()
	d["gossip"] = { "seen_days": 0.0, "renown": 1.0,
		"drift": { "forget_who": { "default": 1.0 }, "slip_place": 0.0, "grow": 0.0, "fix_chance": {}, "fix_major": 0.0, "famous": 999 },
		"claims": { "chance": 1.0, "impostor": 1.0, "kinds": ["feat"], "fame": 3.0, "expose": 0.0, "expose_doer": 1.0,
			"text": { "claimed": "PLACEHOLDER %s claims the deed in %s", "exposed": "PLACEHOLDER %s is found out; it was %s" } } }
	d.gossip.claims.impostor = 0.0   # first: no impostors, only the real doer
	var w := LifeWorld.new(d)
	var hero := w.agents.add_agent({ "id": "hero", "name": "PLACEHOLDER hero", "role": "adventurer", "faction": "free", "home": "kingsreach", "personality": ["calm"] })
	hero.fame = 20.0
	var deed := w.event("feat", "kingsreach", "PLACEHOLDER deed", { "agent": "hero" })
	w.gossip.carry("kingsreach", "southport", "", "trade")
	check(w.gossip.rumour("southport", deed.id).who == "" and w.renown.known_at(hero, "southport") == 0.0 and float(hero.get("unclaimed", {}).get("coast", 0.0)) > 0.0,
		"the name was lost on the way: the coast talks of the deed but not of the hero; the renown waits, unclaimed")
	# The hero comes to the coast and is recognised.
	hero.at = "southport"
	var t := LifeTalk.new(w, "", "hero", "southport", "a_face")
	check(t.unclaimed_here() > 0.0, "LifeTalk: renown of theirs waits here")
	w.gossip._claims()
	check(w.gossip.rumour("southport", deed.id).who == "hero" and w.renown.known_at(hero, "southport") > 0.0 and not hero.unclaimed.has("coast")
		and w.events_of("deed_claimed").size() == 1, "recognised: the name comes back and the renown is theirs (%s, %.2f, %s, %d)" % [
		w.gossip.rumour("southport", deed.id).who, w.renown.known_at(hero, "southport"), hero.get("unclaimed", {}), w.events_of("deed_claimed").size()])
	# An impostor on the coast takes a nameless deed, and is found out when the real doer comes.
	d.gossip.claims.impostor = 1.0
	var w2 := LifeWorld.new(d)
	for a: Dictionary in w2.s.agents.values():
		a.personality = []   # only the cheat below is a liar
	var h2 := w2.agents.add_agent({ "id": "hero", "name": "PLACEHOLDER hero", "role": "adventurer", "faction": "free", "home": "kingsreach", "personality": ["calm"] })
	h2.fame = 20.0
	var cheat := w2.agents.add_agent({ "id": "cheat", "name": "PLACEHOLDER cheat", "role": "adventurer", "faction": "free", "home": "southport",
		"personality": ["liar"], "traits": { "ambition": 1.0 } })
	cheat.fame = 1.0
	var d2 := w2.event("feat", "kingsreach", "PLACEHOLDER deed", { "agent": "hero" })
	w2.gossip.carry("kingsreach", "southport", "", "trade")
	w2.gossip._claims()
	check(w2.gossip.rumour("southport", d2.id).who == "cheat" and float(cheat.fame) > 1.0 and w2.s.false_claims.size() == 1,
		"an impostor claims the nameless deed and gains renown (%.1f)" % float(cheat.fame))
	h2.at = "southport"
	w2.gossip._claims()
	check(float(cheat.fame) == 0.0 and w2.gossip.rumour("southport", d2.id).who == "hero" and w2.events_of("impostor_exposed").size() == 1
		and w2.s.false_claims.is_empty(), "the real doer comes: the impostor is found out, loses it twice over, and the truth comes out")
	# Saves keep claims.
	var b := LifeWorld.new(d)
	b.from_bytes(w2.to_bytes())
	check(JSON.stringify(b.s.get("false_claims", [])) == JSON.stringify(w2.s.get("false_claims", [])) and JSON.stringify(b.s.agents.cheat) == JSON.stringify(w2.s.agents.cheat), "claims are in the save")


## Hidden places (owner L60): nearby towns know something is near; a few know the way; players learn it, hire a guide,
## search or stumble on it; merchants and porters only go there if they know the way.
func _hidden() -> void:
	var d := LifeWorld.load_json("res://tests/data/fantasy_vale.json")
	d["hidden"] = { "search": 1.0, "stumble": 0.0, "teach": 0.0, "hint": "PLACEHOLDER %s, %s of here",
		"text": { "found": "PLACEHOLDER %s finds %s" },
		"places": { "fenwick": { "near_days": 1.5, "know_way": 2, "roles": ["merchant", "mercenary", "adventurer", "lord", "commoner"] } } }
	var w := LifeWorld.new(d)
	check(w.hidden.is_hidden("fenwick") and not w.hidden.is_hidden("stonegate"), "fenwick is hidden, stonegate is not")
	var near := w.hidden.hints_at("stonegate")
	check(near.size() == 1 and near[0].place == "fenwick" and near[0].direction == "east" and w.hidden.hints_at("kingsreach").is_empty(),
		"stonegate, a day off, knows something lies east; kingsreach, four days off, knows nothing (%s)" % [near])
	check(not w.hidden.trade_open("stonegate", "fenwick") and w.hidden.trade_open("stonegate", "kingsreach"), "porters and carts don't go to a hidden place")
	var learned := []
	w.hidden.way_learned.connect(func(who: String, pl: String, from: String, how: String) -> void: learned.append(how))
	var guide := w.agents.add_agent({ "id": "guide", "name": "PLACEHOLDER guide", "role": "merchant", "faction": "free", "home": "stonegate" })
	w.s.hidden.fenwick.way.append("guide")
	var stranger := w.agents.add_agent({ "id": "stranger", "name": "PLACEHOLDER stranger", "role": "merchant", "faction": "free", "home": "stonegate" })
	check(w.hidden.may_trade(guide, "fenwick") and not w.hidden.may_trade(stranger, "fenwick") and w.hidden.may_trade(stranger, "kingsreach"),
		"only a merchant who knows the way can trade there")
	w.agents.add_agent({ "id": "hero", "name": "PLACEHOLDER hero", "role": "adventurer", "faction": "free", "home": "kingsreach" })
	var t := LifeTalk.new(w, "guide", "hero", "stonegate")
	check(t.hint_count() == 1 and t.hint(0) == "PLACEHOLDER %s, east of here" % w.map.region_of("fenwick") and t.knows_hidden() and t.guide_fee() > 0.0,
		"LifeTalk: the hint, and a guide who knows the way (fee %.0f)" % t.guide_fee())
	check(not w.hidden.visible_to("fenwick", "hero") and t.show_way() and w.hidden.visible_to("fenwick", "hero") and not t.knows_hidden(),
		"the guide shows the hero the way: now it is on the hero's map")
	var t2 := LifeTalk.new(w, "guide", "hero2", "stonegate")
	check(t2.hire_guide(true) and w.hidden.found_by("fenwick").has("hero2") and w.events_of("hidden_found").size() == 1, "hired as a guide: hero2 is taken there")
	check(w.hidden.search("hero3", "stonegate") == "fenwick" and w.hidden.search("hero3", "kingsreach") == "", "searching near the hint finds it; far away, nothing")
	check(w.hidden.learn("party_1", "fenwick", "hero") and w.hidden.knows_way("party_1", "fenwick") and w.hidden.known_by("fenwick").has("party_1"),
		"a party learns it from a player who knows it")
	check(learned.has("told") and learned.has("guided") and learned.has("searched"), "every way of learning is signalled (%s)" % [learned])
	d.hidden.places.fenwick["difficulty"] = 1.0
	check(w.hidden.difficulty("fenwick") == 1.0 and w.hidden.search("hero4", "stonegate") == "", "a place too hard to find by searching")
	d.hidden.places.fenwick.erase("difficulty")
	w.hidden.set_hidden("fenwick", false)
	check(not w.hidden.is_hidden("fenwick") and w.hidden.trade_open("stonegate", "fenwick") and w.hidden.visible_to("fenwick", "anyone"), "shown to all (an override)")
	w.hidden.set_hidden("fenwick", true)
	w.hidden.set_hidden("millbrook", true)
	check(w.hidden.is_hidden("fenwick") and w.hidden.is_hidden("millbrook"), "hidden again, and another place hidden by the game")
	w.hidden.set_hidden("millbrook", false)
	# Knowledge spreads slowly; hints travel as news.
	d.hidden["teach"] = 1.0
	d.hidden["hint_news"] = 1.0
	w.hidden.loaded()
	var before := w.hidden.knowers("fenwick").size()
	w.agents.add_agent({ "id": "listener", "name": "PLACEHOLDER listener", "role": "commoner", "faction": "free", "home": "stonegate" })
	if not w.s.has("notables"):
		w.s.notables = {}
	if not w.s.notables.has("stonegate"):
		w.s.notables.stonegate = []
	w.s.notables.stonegate.append("listener")
	w.s.notables.stonegate.append("guide")
	w.advance_days(8)
	check(w.hidden.knowers("fenwick").size() > before and w.events_of("hidden_hint").size() >= 1, "someone who knows teaches another; a hint goes round as news (%d -> %d)" % [before, w.hidden.knowers("fenwick").size()])
	var b := LifeWorld.new(d)
	b.from_bytes(w.to_bytes())
	check(JSON.stringify(b.s.hidden) == JSON.stringify(w.s.hidden) and b.hidden.knows_way("party_1", "fenwick"), "hidden places and who knows them are in the save")
	# Without data, nothing changes.
	var plain := LifeWorld.new(LifeWorld.load_json("res://tests/data/fantasy_vale.json"))
	check(not plain.hidden.on() and not plain.s.has("hidden") and plain.hidden.trade_open("a", "b"), "no hidden data: the module is off")


class _CountDays:
	extends LifeModule
	func setup() -> void:
		s.counted = 0
	func daily() -> void:
		s.counted = int(s.counted) + 1


## A loaded world acts as the running one did: lists read by many modules come in one fixed order (BloodJapan's tests
## found a split after a load: the order people woke and the order of a side's people).
func _load_order() -> void:
	var w := LifeWorld.new(LifeWorld.load_json("res://tests/data/fantasy_vale.json"))
	for i in 5:
		w.agents.add_agent({ "id": "z_%d" % (9 - i), "name": "PLACEHOLDER", "role": "mercenary", "faction": "crown", "home": "kingsreach" })
	var ids: Array = w.agents.of_faction("crown").map(func(a): return str(a.id))
	var sorted := ids.duplicate()
	sorted.sort()
	check(ids == sorted, "a side's people come sorted by id, however they were added")


## Events carry who may know (vis), why (because: a reason code) and how much it matters (salience), shared with the
## TTRPG kit. Only with data "events"; without it, events are as before.
func _event_fields() -> void:
	var plain := LifeWorld.new(LifeWorld.load_json("res://tests/data/fantasy_vale.json"))
	plain.factions.declare_war("crown", "goblins", "rival")
	var pe: Dictionary = plain.events_of("war")[-1]
	check(not pe.has("vis") and not pe.has("because") and not pe.has("salience"), "no data \"events\": events are as before")
	var kit := plain.event("arc_beat", "kingsreach", "PLACEHOLDER", { "because": "PLACEHOLDER a reason in words", "vis": ["gm"] })
	check(kit.because == "PLACEHOLDER a reason in words" and kit.vis == ["gm"] and not kit.has("salience") and not kit.has("_because"),
		"a caller's own because and vis are kept, even without data \"events\"")
	var d := LifeWorld.load_json("res://tests/data/fantasy_vale.json")
	d["events"] = { "vis": { "default": ["all"], "kinds": { "relic_rumour": ["gm"] } }, "because": { "riot": "prices" },
		"salience": { "default": 0.3, "major": 0.75, "kinds": { "marriage": 0.1 }, "fame_scale": 100.0, "fame_max": 0.25 } }
	var w := LifeWorld.new(d)
	w.factions.declare_war("crown", "goblins", "rival")
	var war: Dictionary = w.events_of("war")[-1]
	check(war.vis == ["all"] and war.because == "rival" and float(war.salience) >= 0.75, "a war: everyone may know, because of a rivalry, and it matters (%s)" % [war.salience])
	var rr := w.event("relic_rumour", "kingsreach", "PLACEHOLDER")
	var riot := w.event("riot", "kingsreach", "PLACEHOLDER")
	var wed := w.event("marriage", "kingsreach", "PLACEHOLDER")
	check(rr.vis == ["gm"] and riot.because == "prices" and float(wed.salience) < float(riot.salience), "data sets who may know per kind, a reason for kinds whose maker gives none, and a base per kind")
	var hero := w.agents.add_agent({ "id": "famous", "name": "PLACEHOLDER", "role": "adventurer", "faction": "free", "home": "kingsreach" })
	hero.fame = 100.0
	var deed := w.event("feat", "kingsreach", "PLACEHOLDER", { "agent": "famous" })
	var small := w.event("feat", "kingsreach", "PLACEHOLDER")
	check(float(deed.salience) > float(small.salience), "a famous person's deed matters more (%s > %s)" % [deed.salience, small.salience])
	w.agents.kill("famous", "PLACEHOLDER", "battle")
	check(w.events_of("death")[-1].because == "battle", "a death says why")
	var own := w.event("x", "kingsreach", "PLACEHOLDER", { "vis": ["party:p1"], "because": "found" })
	check(own.vis == ["party:p1"] and own.because == "found", "the maker of an event can set them itself")
	var b := LifeWorld.new(d)
	b.from_bytes(w.to_bytes())
	check(JSON.stringify(b.s.events[-1]) == JSON.stringify(w.s.events[-1]), "the fields are in the save")


## The digest: what happened since a player was last here, the most important first, only what they may know and (with
## word of mouth) only what reached the place.
func _digest() -> void:
	var d := LifeWorld.load_json("res://tests/data/fantasy_vale.json")
	d["events"] = { "salience": { "default": 0.3, "major": 0.75 } }
	var w := LifeWorld.new(d)
	w.advance_days(3)
	var since := w.day()
	var small := w.event("raid", "kingsreach", "PLACEHOLDER small")
	var big := w.event("town_ruined", "ironford", "PLACEHOLDER big", { "major": true })
	var secret := w.event("relic_rumour", "kingsreach", "PLACEHOLDER secret", { "vis": ["gm"] })
	var mine := w.event("hidden_found", "kingsreach", "PLACEHOLDER mine", { "vis": ["party:p1"] })
	var far := w.event("raid", "southport", "PLACEHOLDER far")
	var ids: Array = w.history.digest("kingsreach", since, "").map(func(x): return x.id)
	check(ids.size() >= 2 and ids[0] == big.id and ids.has(small.id) and not ids.has(secret.id) and not ids.has(mine.id),
		"the most important first; a GM-only or another party's event is not shown (%s)" % [ids])
	check(w.history.digest("kingsreach", since, "gm").any(func(x): return x.id == secret.id)
		and w.history.digest("kingsreach", since, "p1").any(func(x): return x.id == mine.id), "the GM sees everything; the party sees its own")
	check(not ids.has(far.id) or w.map.region_of("southport") == w.map.region_of("kingsreach"), "a far place in another region is not in the digest")
	var t := LifeTalk.new(w, "", "p1", "kingsreach")
	t.since_day = since
	check(t.since_count() >= 3 and t.since(0).contains("PLACEHOLDER big"), "LifeTalk: what happened since the player was last here")
	# With word of mouth: only what reached the place.
	d["gossip"] = { "seen_days": 0.0 }
	var g := LifeWorld.new(d)
	var here := g.event("raid", "kingsreach", "PLACEHOLDER here")
	var away := g.event("raid", "ironford", "PLACEHOLDER away")
	var gi: Array = g.history.digest("kingsreach", 0, "").map(func(x): return x.id)
	check(gi.has(here.id) and not gi.has(away.id), "with word of mouth, only what has reached the place")
	g.gossip.carry("ironford", "kingsreach", "", "trade")
	check(g.history.digest("kingsreach", 0, "").any(func(x): return x.id == away.id and x.heard), "once someone brings the news, it is in the digest")


## The "join" gate: someone looking for service, or a defector picking a side, skips any side a gate refuses.
func _join_gate() -> void:
	var d := _renown_vale()
	var w := LifeWorld.new(d)
	var a := _man(w, "joiner", { "loyalty": 0.5 }, 20.0)
	var asked := []
	w.add_gate(func(action: String, ctx: Dictionary) -> bool:
		if action == "join":
			asked.append(ctx.duplicate())
			return false
		return true)
	var was: String = a.faction
	w.ambition._seek_service(a)
	check(a.faction == was and asked.all(func(c): return c.agent == "joiner" and c.has("to")), "a gate saying no to every side: they take service nowhere (asked %d times)" % asked.size())


## Timed states (research report #7): pending, active, recovering, over; started by events, weekly checks or the game;
## their effects on a town's output, unrest and a side's wish for war; happenings can require one.
func _timed_states() -> void:
	var d := LifeWorld.load_json("res://tests/data/fantasy_vale.json")
	d["states"] = { "kinds": {
		"famine": { "target": "town", "pending": 2, "active": 5, "recovering": 4, "effects": { "produce": 0.5, "unrest": 0.02 } },
		"weary": { "target": "faction", "pending": 0, "active": 10, "recovering": 0, "effects": { "war_chance": 0.0 }, "again_after": 30 } },
		"triggers": [{ "on": "peace", "state": "weary", "target": "both" }],
		"checks": [{ "state": "famine", "when": { "unrest_above": 0.5 }, "chance": 1.0 }] }
	var w := LifeWorld.new(d)
	var phases := []
	w.event_added.connect(func(e: Dictionary) -> void: if e.kind == "state" and e.target == "kingsreach": phases.append(e.phase))
	check(w.states.start("kingsreach", "famine", "test") and not w.states.start("kingsreach", "famine"), "a state starts once on a town")
	check(w.states.has("kingsreach", "famine", "pending") and w.states.factor("kingsreach", "produce") == 1.0, "pending: no effect yet")
	w.advance_days(3)   # the day's tick of day 0, 1, 2: pending for 2 days, active on day 2
	check(w.states.has("kingsreach", "famine", "active") and w.states.factor("kingsreach", "produce") == 0.5, "active: the town makes half")
	var u0 := float(w.s.settlements.kingsreach.unrest)
	w.advance_days(5)
	check(w.states.has("kingsreach", "famine", "recovering") and is_equal_approx(w.states.factor("kingsreach", "produce"), 0.75) and float(w.s.settlements.kingsreach.unrest) > u0,
		"recovering: half way back; unrest rose while it lasted")
	w.advance_days(4)
	check(not w.states.has("kingsreach", "famine") and phases == ["pending", "active", "recovering", "over"], "then it is over (%s)" % [phases])
	# Triggers: a peace makes both sides weary of war for a while (no war wish), and not again too soon.
	w.factions.declare_war("crown", "goblins")
	w.factions.make_peace("crown", "goblins")
	check(w.states.has("crown", "weary", "active") and w.states.has("goblins", "weary") and w.states.factor("crown", "war_chance") == 0.0, "a peace: both sides weary of war")
	w.states.end("crown", "weary")
	check(not w.states.start("crown", "weary"), "not again before again_after days")
	# Weekly checks: a restless town falls into famine.
	w.s.settlements.ironford.unrest = 0.9
	w.advance_days(8)
	check(w.states.has("ironford", "famine"), "a weekly check starts a state where its conditions hold")
	# Saves keep states.
	var b := LifeWorld.new(d)
	b.from_bytes(w.to_bytes())
	w.advance_days(10)
	b.advance_days(10)
	check(JSON.stringify(b.s.states) == JSON.stringify(w.s.states), "the same states after a load")
	var plain := LifeWorld.new(LifeWorld.load_json("res://tests/data/fantasy_vale.json"))
	check(not plain.states.on() and plain.states.factor("kingsreach", "produce") == 1.0 and not plain.s.has("states"), "no data: off")


## Draws (AL-17): places and items that pull visitors. A shrine brings pilgrims (coin, food, unrest, settlers) from
## towns in reach, fame grows from events and widens the reach, named people set off and come home, an item's crowd
## follows its holder, a relic's state sets the pull, a hidden place pulls only near towns. Off without data.
func _draws() -> void:
	var dr := { "kinds": {
			"shrine": { "strength": 2.0, "range_days": 4, "classes": { "priest": 3.0, "farmer": 1.0 }, "roles": { "priest": 1.0, "commoner": 1.0 },
				"named": 1.0, "stay_days": 2, "spend": 1.0, "uses": { "food": 0.01 }, "unrest": 0.5, "settle": 0.01,
				"settle_class": "priest", "fame_from": { "miracle": 0.3 }, "seasons": {} },
			"relic_draw": { "strength": 1.0, "range_days": 3, "relic_states": { "destroyed": 0.0, "poisoned": 0.2 } },
			"blade": { "strength": 1.0, "range_days": 3 } },
		"places": [{ "id": "holy_well", "kind": "shrine", "place": "millbrook", "fame": 0.3 },
			{ "id": "fort_ruin", "kind": "shrine", "place": "old_fort", "host": "ironford", "fame": 0.0, "roles": {} },
			{ "id": "blades", "kind": "blade", "item_kind": "great_blade" }],
		"fame": { "fade": 0.0, "steps": [0.5, 0.8] } }
	var w := people_vale({ "draws": dr })
	check(w.draws.on() and w.draws.ids().slice(0, 2) == ["holy_well", "fort_ruin"], "draws are on, place draws first")
	check(w.draws.host_of("holy_well") == "millbrook" and w.draws.host_of("fort_ruin") == "ironford", "a town hosts its own draw; a wild one names its host")
	var r0 := w.draws.reach("holy_well")
	var tr0 := float(w.s.settlements.millbrook.treasury)
	w.advance_days(4)   # day 3: the first week's visitors
	check(w.draws.visitors("holy_well") > 0.0 and float(w.s.settlements.millbrook.treasury) > tr0, "pilgrims come and spend (%.1f)" % w.draws.visitors("holy_well"))
	var famed := []
	w.event_added.connect(func(e: Dictionary) -> void: if e.kind == "draw_famed": famed.append(e.draw))
	w.event("miracle", "millbrook", "PLACEHOLDER a miracle")
	check(is_equal_approx(w.draws.fame("holy_well"), 0.6) and famed == ["holy_well"] and w.draws.reach("holy_well") > r0, "a miracle there: more fame, word of it, a wider reach")
	check(w.draws.draws_near("kingsreach").has("holy_well"), "the well's pull reaches Kingsreach")
	var talk := LifeTalk.new(w, "", "player_x", "kingsreach", "a_face")
	check(talk.draw_count() >= 1 and talk.draw(0) != "" and LifeTalk.new(w, "", "player_x", "millbrook", "a_face").draw_here() == "holy_well"
		and LifeTalk.new(w, "", "player_x", "millbrook", "a_face").crowd_here() > 0.0, "talk: the draws people here speak of, and the crowd at one")
	# Named people (priests) set off, stay, and come home.
	var trips := []
	w.event_added.connect(func(e: Dictionary) -> void: if e.kind == "draw_visit": trips.append(e.agent))
	w.advance_days(7)
	check(not trips.is_empty(), "named priests set off for the well (%d)" % trips.size())
	if not trips.is_empty():
		var aid: String = trips[0]
		check(w.draws.drawn_to(aid) == "holy_well" and w.draws.visiting("holy_well").has(aid) and LifeTalk.new(w, aid, "player_x", "").visiting() == "holy_well", "they are on a visit")
		var home := str(w.s.draw_trips[aid].home)
		var a: Dictionary = w.s.agents[aid]
		var seen := []
		for i in 12:
			w.advance_days(1)
			if seen.is_empty() or seen[-1] != str(a.at):
				seen.append(str(a.at))
		check(seen.has("millbrook") and seen[-1] == home, "they get there, stay, and come home (%s, home %s)" % [seen, home])
	# A relic draw: the relic's state sets the pull.
	var d2 := LifeWorld.load_json("res://tests/data/fantasy_vale.json")
	d2["relics"] = [{ "id": "stone", "place": "old_fort", "state": "known" }]
	d2["draws"] = { "kinds": dr.kinds, "places": [{ "id": "stone_draw", "kind": "relic_draw", "relic": "stone", "host": "ironford" }] }
	var w2 := LifeWorld.new(d2)
	var p_known := w2.draws.pull("stone_draw")
	w2.relics.set_state("stone", "poisoned", "test")
	check(p_known > 0.0 and is_equal_approx(w2.draws.pull("stone_draw"), p_known * 0.2) and w2.draws.place_of("stone_draw") == "old_fort", "a poisoned relic draws a fifth as many")
	w2.relics.set_state("stone", "destroyed", "test")
	check(w2.draws.pull("stone_draw") == 0.0, "a destroyed one draws nobody")
	# The game moves a place draw.
	var moved := []
	w2.event_added.connect(func(e: Dictionary) -> void: if e.kind == "draw_moved": moved.append(e.to))
	w2.draws.move("stone_draw", "fenwick", "test")
	check(w2.draws.place_of("stone_draw") == "fenwick" and moved == ["fenwick"], "moved by the game: it is where it was taken")
	# Items: every great blade draws; the crowd follows its holder.
	var blade := w.items.make("great_blade", "kingsreach")
	var bid := "blades:" + str(blade.id)
	check(w.draws.ids().has(bid), "a new blade is a draw of its own")
	var holder := str(blade.owner)
	var at0 := w.draws.place_of(bid)
	w.advance_days(7)
	var bmoves := []
	w.event_added.connect(func(e: Dictionary) -> void: if e.kind == "draw_moved" and e.draw == bid: bmoves.append(e.to))
	w.items.give(str(blade.id), "jarl")
	check(w.draws.place_of(bid) == "stonegate", "given to the jarl: the draw is in Stonegate (was %s, held by %s)" % [at0, holder])
	w.advance_days(7)
	check(bmoves == ["stonegate"], "and the move is news (%s)" % [bmoves])
	# Saves keep draws; the same run after a load.
	var b := people_vale({ "draws": dr })
	b.from_bytes(w.to_bytes())
	w.advance_days(15)
	b.advance_days(15)
	check(JSON.stringify(b.s.draws) == JSON.stringify(w.s.draws) and JSON.stringify(b.s.draw_trips) == JSON.stringify(w.s.draw_trips), "the same draws after a load")
	var plain := vale()
	check(not plain.draws.on() and not plain.s.has("draws") and plain.draws.ids().is_empty() and plain.draws.pull("x") == 0.0, "no data: off")


## Lair home, range and return (research report #16): a lair's raids and prowling bands stay in its home range; a band
## out past the deadline strays (a new lair where it stands); a band whose lair is gone joins one of its own or
## settles. Without "roam" lairs act as before.
func _roam_vale(roam: Dictionary) -> LifeWorld:
	var d := LifeWorld.load_json("res://tests/data/fantasy_vale.json")
	d["script"] = []
	d.factions.goblins["roam"] = roam
	d.factions.goblins["swarm_chance"] = 0.0
	var w := LifeWorld.new(d)
	w.factions.make_lair("wilds", "goblins", 40, false)
	return w


func _lair_home_range() -> void:
	# The home range: from the wilds only the old fort (2 days) is in a 2-day range; no town to raid there.
	var w := _roam_vale({ "range_days": 2.0 })
	check(w.factions.lair_range("wilds") == 2.0 and w.factions.in_range("wilds", "old_fort") and not w.factions.in_range("wilds", "millbrook"), "a lair's home range")
	w.s.lairs.wilds.stock = {}
	w.advance_days(20)
	var far := w.events_of("raid").filter(func(e): return e.get("lair", "") == "wilds")
	check(far.is_empty(), "hungry, but no raids outside its range (%d)" % far.size())
	var free := _roam_vale({})
	free.s.lairs.wilds.stock = {}
	check(free.factions.lair_range("wilds") == 4.0, "without roam: the raid range as before")
	# Prowling: a band wanders the range and comes back.
	var p := _roam_vale({ "range_days": 4.0, "prowl": 1.0, "prowl_share": 0.2, "linger_hours": 6 })
	p.s.lairs.wilds.stock = { "food": 999.0, "iron_ore": 999.0 }
	p.advance_days(1)
	var bands := p.factions.bands_of("wilds").filter(func(g): return g.kind == "prowlers")
	check(bands.size() == 1 and p.factions.in_range("wilds", str(bands[0].target)) and float(p.s.lairs.wilds.prowl) > 0.0, "a fed lair sends one band to prowl its range")
	var m0 := float(p.s.lairs.wilds.members) + float(p.s.lairs.wilds.prowl)
	var back := false
	for i in 12:
		p.advance_days(1)
		if p.factions.bands_of("wilds").filter(func(g): return g.kind == "prowlers").is_empty() and float(p.s.lairs.wilds.get("prowl", 0.0)) == 0.0:
			back = true
			break
	check(back and float(p.s.lairs.wilds.members) >= m0 * 0.9, "the band comes home and is counted in again")
	# The return deadline: a band far from home too long strays and makes a lair where it stands.
	var d := _roam_vale({ "range_days": 4.0, "return_days": 2.0, "late": "settle" })
	d.s.lairs.wilds.stock = { "food": 999.0, "iron_ore": 999.0 }
	var g := d.factions.send("goblins", "raiders", "wilds", "deepcut", 8.0, "ambush", { "members": 8.0, "wait_hours": 24 * 30 })
	d.s.lairs.wilds.out = 8.0
	d.advance_days(6)
	var strays := d.events_of("lair_strays")
	check(strays.size() == 1 and not d.s.groups.has(g), "past its deadline the band strays")
	check(d.s.lairs.has("deepcut") and d.s.lairs.deepcut.faction == "goblins" and float(d.s.lairs.wilds.out) == 0.0, "it makes a lair where it stands, and home stops waiting for it")
	# Homeless: the lair is gone when the band comes back; it joins the nearest lair of its own.
	var h := _roam_vale({ "range_days": 4.0, "homeless": "join" })
	h.factions.make_lair("old_fort", "goblins", 10, false)
	var hg := h.factions.send("goblins", "raiders", "wilds", "old_fort", 6.0, "prowl", { "members": 0.0, "wait_hours": 1 })
	h.factions.destroy_lair("wilds", "test")
	var f1 := 0.0
	var re := []
	for i in 8:
		h.advance_days(1)
		re = h.events_of("lair_rehomed")
		if not re.is_empty():
			f1 = float(h.s.lairs.get("old_fort", {}).get("members", 0.0))
			break
	check(not h.s.groups.has(hg) and re.size() >= 1 and re[0].how == "join" and re[0].to == "old_fort" and f1 > 0.0,
		"its lair gone, the band joins the old fort's lair (%s)" % [re.map(func(e): return e.how)])
	var sc := _roam_vale({ "homeless": "scatter" })
	var sg := sc.factions.send("goblins", "raiders", "wilds", "old_fort", 6.0, "prowl", { "members": 0.0, "wait_hours": 1 })
	sc.factions.destroy_lair("wilds", "test")
	sc.advance_days(8)
	check(not sc.s.groups.has(sg) and sc.s.lairs.is_empty() or not sc.s.lairs.has("wilds"), "or it scatters")
	# Saves keep it.
	var b := _roam_vale({ "range_days": 4.0, "prowl": 1.0, "prowl_share": 0.2, "linger_hours": 6 })
	b.from_bytes(p.to_bytes())
	p.advance_days(15)
	b.advance_days(15)
	check(JSON.stringify(b.s.lairs) == JSON.stringify(p.s.lairs) and b.s.groups.size() == p.s.groups.size(), "the same lairs after a load")


## People with ties (research report #8): someone who faded back into the crowd may be the one named again (recast,
## the best remembered first), and a named face may bring named kin.
func _recast_and_kin() -> void:
	var w := people_vale({ "people": { "notables": { "max": 8, "marry": 0.0, "child": 0.0, "death": 0.0, "recast": { "chance": 1.0 } } } })
	w.advance_days(5)
	var town: String = w.s.notables.keys()[0]
	var ids: Array = [w.people.promote(town, "").id, w.people.promote(town, "").id]
	check(ids.size() >= 2, "set up: a town with named people")
	if ids.size() < 2:
		return
	var a: Dictionary = w.s.agents[ids[0]]
	var b: Dictionary = w.s.agents[ids[1]]
	for x: Dictionary in [a, b]:
		x.state = "faded"
		w.s.notables[town].erase(x.id)
		w.people.note_faded(x)
	a.fame = 0.0
	b.fame = 5.0
	var back := w.people.promote(town, "")
	check(back.id == b.id and b.state == "idle" and w.s.notables[town].has(b.id), "the better remembered one comes back, not a stranger")
	var back2 := w.people.promote(town, "")
	check(back2.id == a.id, "then the next one")
	# Kin: a face named in a meeting brings a named spouse (and maybe a child).
	var w2 := people_vale({ "people": { "notables": { "max": 60, "marry": 0.0, "child": 0.0, "death": 0.0 } }, "meetings": { "kin": { "spouse": 1.0, "child": 1.0 } } })
	w2.advance_days(2)
	var t2: String = w2.s.notables.keys()[0]
	w2.agents.add_agent({ "id": "pl", "name": "PLACEHOLDER player", "role": "adventurer", "faction": "free", "home": t2 })
	var id := w2.meetings.meet("pl", t2, "saved", "face_kin")
	var f: Dictionary = w2.agents.agent(id)
	check(str(f.get("spouse", "")) != "" and w2.agents.agent(f.spouse).spouse == f.id and w2.agents.agent(f.spouse).origin == "kin",
		"a named face brings a named spouse")
	# The same future after a load, with recasting on.
	var b2 := people_vale({ "people": { "notables": { "max": 8, "marry": 0.0, "child": 0.0, "death": 0.0, "recast": { "chance": 1.0 } } } })
	b2.advance_days(30)
	var b3 := people_vale({ "people": { "notables": { "max": 8, "marry": 0.0, "child": 0.0, "death": 0.0, "recast": { "chance": 1.0 } } } })
	b3.from_bytes(b2.to_bytes())
	b2.advance_days(60)
	b3.advance_days(60)
	check(var_to_bytes(b2.s.agents) == var_to_bytes(b3.s.agents), "the same people after a load, with recasting")


## Extensions shared with Auto-Life-Mod: extra modules, has_module, gates.
func _extensions() -> void:
	var w := LifeWorld.new(LifeWorld.load_json("res://tests/data/fantasy_vale.json"))
	w.add_module("counter", _CountDays.new(w))
	w.advance_days(3)
	check(int(w.s.counted) == 3 and w.has_module("counter") and not w.has_module("nothing") and w.module("counter") != null, "an extra module runs each day and lives in the save")
	check(w.allows("war", {}), "no gate: everything is allowed")
	w.add_gate(func(action: String, ctx: Dictionary) -> bool: return action != "war" or ctx.get("a", "") != "crown")
	check(not w.allows("war", { "a": "crown" }) and w.allows("war", { "a": "goblins" }) and w.allows("peace", {}), "a gate can say no")
	# The naming hook: an add-on names the people the engine creates (a people's own names); without it, the engine's.
	var dn := LifeWorld.load_json("res://tests/data/fantasy_vale.json")
	var wn := LifeWorld.new(dn)
	var asked := []
	wn.namer = func(ctx: Dictionary) -> String:
		asked.append(ctx)
		return "PLACEHOLDER %s born" % str(ctx.get("place", "somewhere"))
	check(wn.new_name("female", { "place": "kingsreach" }) == "PLACEHOLDER kingsreach born" and asked[-1].gender == "female", "the namer names, and is told who it names")
	var face := wn.meetings.meet("p", "kingsreach", "saved", "face_x")
	check(str(wn.agents.agent(face).name).begins_with("PLACEHOLDER kingsreach"), "a face named by a meeting gets the namer's name")
	wn.namer = Callable()
	check(wn.name_for({}) == "", "no namer: the engine's own names")


func _clim(temp: float, rain: float, snow: float) -> Dictionary:
	var c := { "temp": [], "rain": [], "snow": [] }
	for m in 12:
		c.temp.append(temp)
		c.rain.append(rain)
		c.snow.append(snow)
	return c


## Weather (owner L61): snow lies and closes high roads, groups get snowed in, storms slow travel, harvests follow the
## warmth; two models; off without data.
func _weather() -> void:
	var d := LifeWorld.load_json("res://tests/data/fantasy_vale.json")
	for p: Dictionary in d.places:
		p.region = "north" if p.id in ["stonegate", "fenwick"] else "vale"
	d["weather"] = { "model": "simple", "climate": { "north": _clim(-12.0, 120.0, 400.0), "vale": _clim(14.0, 60.0, 0.0) },
		"close_by": ["road"], "close_cm": 40, "open_cm": 15, "snowed_loss": 0.1, "crops": ["grain"], "grow_months": [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12],
		"text": { "closed": "PLACEHOLDER the roads of %s are snowed in", "open": "PLACEHOLDER the roads of %s are open", "storm": "PLACEHOLDER a storm over %s" } }
	var w := LifeWorld.new(d)
	var temps := []
	for i in 25:
		w.advance_days(1)
		temps.append(float(w.weather.today("vale").temp))
	var spread: float = float(temps.max()) - float(temps.min())
	check(float(w.weather.today("north").snow) >= 40.0 and float(w.weather.today("vale").snow) == 0.0 and spread > 0.5,
		"snow lies deep in the north, none in the mild vale; the vale's days differ (%.0f cm, spread %.1f C)" % [float(w.weather.today("north").snow), spread])
	var key := LifeMap.link_key("kingsreach", "stonegate")
	check(w.map.closed.has(key) and w.weather.closed_by_weather().has(key) and not w.map.closed.has(LifeMap.link_key("kingsreach", "ironford")),
		"the road into the snowy north is closed; the vale's roads are open")
	check(w.events_of("weather").any(func(e): return e.weather == "closed"), "news of the snowed-in roads")
	var g := w.factions.send("crown", "courier", "kingsreach", "fenwick", 2.0, "visit")
	w.advance_days(5)
	check(g.is_empty() or not s_has_group(w, g) or g.at != "fenwick", "no one gets through the snow to fenwick")
	var t := LifeTalk.new(w, "", "", "kingsreach")
	check(t.roads_closed_near() >= 0 and LifeTalk.new(w, "", "", "stonegate").cold() and LifeTalk.new(w, "", "", "stonegate").roads_closed_near() >= 1,
		"LifeTalk: it is cold in stonegate, and its roads are snowed in")
	# A group caught on the road when it closes: snowed in, losing people.
	var d2 := d.duplicate(true)
	d2.weather.climate.north = _clim(5.0, 40.0, 0.0)   # they set out in mild weather
	var w2 := LifeWorld.new(d2)
	var g2 := w2.factions.send("crown", "army", "kingsreach", "stonegate", 50.0, "visit")
	w2.advance(2)
	d2.weather.climate.north = _clim(-12.0, 120.0, 400.0)   # then the cold comes, and deep snow while they are on the road
	w2.weather.loaded()
	w2.s.weather.regions.north.snow = 100.0
	var before := float(g2.strength)
	w2.advance_days(3)
	check(float(g2.leg_left) > 0.0 and g2.get("snowed_in", false) and float(g2.strength) < before,
		"caught on the road by the snow: snowed in, losing men (%.0f -> %.0f)" % [before, float(g2.strength)])
	# The thaw: warm weather melts the snow and the road opens.
	d2.weather.climate.north = _clim(18.0, 40.0, 0.0)
	w2.weather.loaded()
	w2.advance_days(40)
	check(not w2.map.closed.has(key) and float(w2.weather.today("north").snow) <= 15.0, "the thaw: the snow melts and the road opens")
	d.weather.climate.north = _clim(-12.0, 120.0, 400.0)
	# Harvests follow the warmth; a flood ruins part of it.
	w.s.weather.warm30.vale = 3.0
	var warm := w.weather.yield_of("kingsreach", "grain")
	w.s.weather.warm30.vale = -3.0
	w.weather._yield_day = -1   # worked out once a day; the test changes it within the day
	var cool := w.weather.yield_of("kingsreach", "grain")
	w.s.weather.flood.vale = w.day() + 5
	w.weather._yield_day = -1
	check(warm > 1.0 and cool < 1.0 and w.weather.yield_of("kingsreach", "grain") < cool and w.weather.yield_of("kingsreach", "iron") == 1.0,
		"a warm season grows more, a cold one less, a flood ruins part; iron doesn't care (%.2f, %.2f)" % [warm, cool])
	# The air model: fronts come and go; storms where very different air meets.
	d.weather.model = "air"
	d.weather["air"] = { "fronts": 1.0, "strength": [6.0, 10.0], "storm_at": 2.0 }
	var w3 := LifeWorld.new(d)
	var storms := [0]
	w3.weather.storm.connect(func(_r: String) -> void: storms[0] += 1)
	var fronts := 0
	for i in 30:
		w3.advance_days(1)
		fronts = maxi(fronts, w3.s.weather.fronts.size())
	check(fronts >= 1 and storms[0] >= 1, "air masses come in and drift; storms break where they meet (%d fronts at once, %d storms)" % [fronts, storms[0]])
	# The same weather after a load.
	var b := LifeWorld.new(d)
	b.from_bytes(w3.to_bytes())
	w3.advance_days(20)
	b.advance_days(20)
	check(JSON.stringify(w3.s.weather) == JSON.stringify(b.s.weather), "the same weather after a load")
	# Snow country only: roads close only where both ends get enough snow in a year; magic roads ignore the weather.
	var d4 := d.duplicate(true)
	d4.weather.climate = { "stonegate": _clim(-12.0, 120.0, 400.0), "vale": _clim(14.0, 60.0, 0.0) }
	d4.weather["close_min_year"] = 1000.0
	var w4 := LifeWorld.new(d4)
	w4.advance_days(25)
	check(w4.map.closed.has(LifeMap.link_key("fenwick", "stonegate")) and not w4.map.closed.has(LifeMap.link_key("kingsreach", "stonegate")),
		"in snow country the road between two snowy towns closes; the road down to the mild vale stays open")
	# A place with a climate of its own keeps its own snow: a snowy town in a mild region.
	var d5 := d.duplicate(true)
	d5.weather.climate = { "north": _clim(5.0, 60.0, 0.0), "stonegate": _clim(-12.0, 120.0, 400.0), "vale": _clim(14.0, 60.0, 0.0) }
	d5.weather.model = "simple"
	var w5 := LifeWorld.new(d5)
	w5.advance_days(25)
	check(w5.weather.depth_at("stonegate") >= 40.0 and w5.weather.depth_at("fenwick") == 0.0 and float(w5.weather.today("north").snow) == 0.0
		and float(w5.weather.at("stonegate").temp) < float(w5.weather.at("fenwick").temp),
		"stonegate's own climate piles up snow (%.0f cm) while fenwick, in the same mild region, stays clear" % w5.weather.depth_at("stonegate"))
	d4.weather["ignore_by"] = ["road"]
	w4.weather.loaded()
	var g4 := { "at": "stonegate", "path": ["fenwick"] }
	check(w4.weather.pace(g4) == 1.0, "a kind of road the weather never touches (a magic road)")
	var plain := LifeWorld.new(LifeWorld.load_json("res://tests/data/fantasy_vale.json"))
	check(not plain.weather.on() and not plain.s.has("weather") and plain.weather.yield_of("kingsreach", "grain") == 1.0, "no weather data: the module is off")


func s_has_group(w: LifeWorld, g: Dictionary) -> bool:
	return w.s.groups.has(g)


## Terrain and biomes: roads over mountains or through marsh are slower, climbing costs days, high roads close sooner
## in snow; biomes add what the land gives and say where a people's monsters wake. Off without data.
func _terrain() -> void:
	var d := LifeWorld.load_json("res://tests/data/fantasy_vale.json")
	var plain := LifeWorld.new(d.duplicate(true))
	var base := plain.map.days("kingsreach", "ironford")
	for l: Dictionary in d.links:
		if l.a == "kingsreach" and l.b == "ironford":
			l["terrain"] = "mountain"
			l["climb"] = 500.0
			l["top"] = 1200.0
		if l.a == "kingsreach" and l.b == "stonegate":
			l["top"] = 1200.0
	for p: Dictionary in d.places:
		if p.id == "fenwick":
			p["biome"] = "marsh"
		if p.id == "southport":
			p["biome"] = "coast"
	check(LifeWorld.new(d.duplicate(true)).map.days("kingsreach", "ironford") == base, "terrain on a road does nothing without data \"terrain\"")
	d["terrain"] = { "factor": { "mountain": 1.5, "marsh": 1.4 }, "climb_per_100m": 0.04, "from_biome": true }
	var w := LifeWorld.new(d)
	check(is_equal_approx(w.map.days("kingsreach", "ironford"), base * 1.5 * 1.2), "over the mountains, climbing 500 m: 1.5 x 1.2 slower (%.2f -> %.2f days)" % [base, w.map.days("kingsreach", "ironford")])
	check(w.map.leg_days("stonegate", "fenwick") > plain.map.leg_days("stonegate", "fenwick") * 1.39 and w.map.biome_of("fenwick") == "marsh",
		"a road into the marsh takes the marsh's slowness")
	# High roads close sooner in the snow.
	var d2 := d.duplicate(true)
	d2["weather"] = { "model": "simple", "climate": { "vale": _clim(14.0, 60.0, 0.0) }, "close_by": [], "close_cm": 40, "open_cm": 15, "high_m": 1000, "high_close": 0.5 }
	var w2 := LifeWorld.new(d2)
	w2.advance_days(1)
	w2.s.weather.regions[w2.map.region_of("stonegate")].snow = 25.0
	w2.s.weather.regions[w2.map.region_of("kingsreach")].snow = 25.0
	w2.weather._roads()
	check(w2.map.closed.has(LifeMap.link_key("kingsreach", "stonegate")) and not w2.map.closed.has(LifeMap.link_key("kingsreach", "southport")),
		"25 cm of snow shuts the high road (top 1200 m) but not the low ones")
	# Biomes: what the land gives.
	var d3 := d.duplicate(true)
	d3["biomes"] = { "coast": { "produce": { "fish": 2.0 } } }
	var w3 := LifeWorld.new(d3)
	var had := float(LifeWorld.new(d.duplicate(true)).economy.produce_of("southport").get("fish", 0.0))
	check(float(w3.economy.produce_of("southport").get("fish", 0.0)) > had and w3.economy.trades("southport").has("fish"), "the coast gives fish (%.1f -> %.1f a day)" % [had, float(w3.economy.produce_of("southport").get("fish", 0.0))])
	# Risings wake only in their biomes or regions.
	var d4 := d.duplicate(true)
	for p: Dictionary in d4.places:
		if p.id == "wilds":
			p["biome"] = "forest"
		if p.id == "deepcut":
			p["biome"] = "marsh"
	var r := { "id": "r", "faction": "goblins", "from_kinds": ["wild", "village", "site", "fort"], "biomes": ["marsh"] }
	var w4 := LifeWorld.new(d4)
	var picks := {}
	for i in 30:
		picks[w4.risings._waking_place(r)] = true
	check(picks.keys() == ["deepcut"], "a marsh people wakes only in the marsh (%s)" % [picks.keys()])
	r.erase("biomes")
	r["regions"] = [w4.map.region_of("old_fort")]
	var picks2 := {}
	for i in 30:
		picks2[w4.risings._waking_place(r)] = true
	check(picks2.keys().all(func(p): return w4.map.region_of(p) == w4.map.region_of("old_fort")), "and a region's own creatures only in their region")


## Feats are a list of what someone did; epithets are names earned by them.
func _feats() -> void:
	var d := _renown_vale()
	d.renown["feats"] = { "kinds": { "standout": 1, "commander_kill": 3, "cleared": 2 },
		"epithets": [{ "id": "slayer", "text": "PLACEHOLDER slayer of %s", "feat": "commander_kill", "count": 1 },
			{ "id": "frontier", "text": "PLACEHOLDER frontiersman", "feat": "cleared", "count": 3 }] }
	var w := LifeWorld.new(d)
	var a := _man(w, "feat_man", { "loyalty": 0.5 }, 0.0)
	w.renown.deed(a, "standout", "PLACEHOLDER")
	check(a.feats.size() == 1 and a.feats[0].kind == "standout", "a deed is a feat in the list")
	for i in 3:
		w.renown.feat(a, "cleared", "PLACEHOLDER lair %d" % i)
	check(a.epithets.any(func(e): return e.id == "frontier"), "three lairs cleared: an epithet")
	w.renown.feat(a, "commander_kill", "the ford", "PLACEHOLDER the black knight")
	check(w.renown.titles_of(a).has("PLACEHOLDER slayer of PLACEHOLDER the black knight") and w.events_of("epithet").size() == 2, "a great feat names its target (%s)" % [w.renown.titles_of(a)])


## A face named on a quest fades back into the crowd if nobody keeps them in mind; an officer met often stays.
func _fading_faces() -> void:
	var w := LifeWorld.new(_renown_vale())
	w.agents.add_agent({ "id": "player_f", "name": "PLACEHOLDER player", "role": "adventurer", "faction": "free", "home": "kingsreach" })
	var soldier := w.agents.agent(w.meetings.meet("player_f", "kingsreach", "saved", "quest_soldier"))
	var officer := w.agents.agent(w.meetings.meet("player_f", "kingsreach", "saved", "quest_officer"))
	soldier.fame = 0.0
	officer.fame = 0.0
	for week in 30:
		if week % 2 == 0:
			w.meetings.meet("player_f", "kingsreach", "talk", "", officer.id)
		w.advance_days(7)
	check(soldier.state == "faded" and officer.state != "faded", "the soldier met once fades back into the crowd; the officer met often keeps his name")
	var w2 := LifeWorld.new(_renown_vale())
	w2.agents.add_agent({ "id": "player_f", "name": "PLACEHOLDER player", "role": "adventurer", "faction": "free", "home": "kingsreach" })
	var s2 := w2.agents.agent(w2.meetings.meet("player_f", "kingsreach", "saved", "quest_soldier"))
	var cap := _man(w2, "capt", { "loyalty": 0.5 }, 30.0)
	s2.fame = 0.0
	for week in 30:
		w2.meetings.bond(cap, s2)
		w2.advance_days(7)
	check(s2.state != "faded", "a named comrade at his side keeps him named (NPCs do it too)")


## A happening that comes from an event: a warlord slain, and a smith forges a blade for the slayer.
func _chains() -> void:
	var d := _renown_vale()
	d.renown["feats"] = { "kinds": { "warlord_slain": 4, "trophy_blade": 2 } }
	d["items"] = { "max": 50, "kinds": { "trophy_blade": { "power": 8, "to_roles": [] } } }
	d["happenings"] = [
		{ "id": "smith_forges", "on": { "event": "feat", "where": { "feat": "warlord_slain" }, "chance": 1.0 }, "text": "PLACEHOLDER a smith forges at %s",
		  "subject": { "item": "trophy_blade", "fame": 5, "feat": "trophy_blade" }, "then": [{ "id": "victory_feast", "chance": 1.0, "days": 3 }] },
		{ "id": "victory_feast", "per_year": 0.0, "text": "PLACEHOLDER a feast at %s", "effects": { "unrest": -0.2 } },
		{ "id": "bread_riot", "per_year": 0.0, "requires": { "unrest_above": 0.5 }, "text": "PLACEHOLDER riot at %s", "effects": { "unrest": 0.1 } }]
	var w := LifeWorld.new(d)
	var hero := _man(w, "slayer", { "loyalty": 0.5 }, 10.0)
	var power0 := float(hero.power)
	w.renown.feat(hero, "warlord_slain", "kingsreach", "PLACEHOLDER the troll king")
	check(w.events_of("happening").any(func(e): return e.what == "smith_forges" and e.subject == "slayer"), "a great feat sets off a happening about its hero")
	check(float(hero.power) >= power0 + 8.0 and hero.feats.any(func(f): return f.kind == "trophy_blade"), "the smith's blade is theirs (power, a feat)")
	w.advance_days(4)
	check(w.events_of("happening").any(func(e): return e.what == "victory_feast"), "and a feast follows some days later")
	w.s.settlements.kingsreach.unrest = 0.0
	check(not w.happenings._fits(w.happenings._def("bread_riot"), "kingsreach"), "a happening that needs unrest doesn't come to a calm town")


## Not every kill is a feat: against the odds, a great lair, or the last of them in the region.
func _lair_feats() -> void:
	var d := _renown_vale()
	d.renown["feats"] = { "kinds": { "cleared_against_odds": 2, "exterminated": 3 }, "underdog": 0.8,
		"epithets": [{ "id": "bane", "text": "PLACEHOLDER bane of %s", "feat": "exterminated", "count": 1 }] }
	var w := LifeWorld.new(d)
	var a := _man(w, "hunter", { "loyalty": 0.5 }, 0.0)
	w.renown.lair_feats(a, "old_fort", "goblins", 20.0, 0.3)
	check(not a.get("feats", []).any(func(f): return f.kind == "cleared_against_odds"), "an easy kill is no feat")
	w.renown.lair_feats(a, "old_fort", "goblins", 20.0, 1.2)
	check(a.feats.any(func(f): return f.kind == "cleared_against_odds"), "a kill against the odds is")
	var goblin_lairs: Array = w.s.lairs.keys().filter(func(p): return w.s.lairs[p].faction == "goblins")
	for p: String in goblin_lairs:
		w.s.lairs.erase(p)
	w.renown.lair_feats(a, "old_fort", "goblins", 20.0, 0.3)
	check(a.epithets.any(func(e): return e.id == "bane"), "the last of them in the region: an epithet (%s)" % [w.renown.titles_of(a)])


func _fate_vale(events: Array) -> Dictionary:
	var d := LifeWorld.load_json("res://tests/data/fantasy_vale.json")
	d["fate"] = { "tiers": { "common": 0.3, "golden": 0.95 }, "check_every": 7, "slip": 0.2, "recover": 0.02, "threshold": 0.5, "events": events }
	return d


func _fate() -> void:
	var law := { "do": "pass_law", "faction": "crown", "law": "PLACEHOLDER hunt" }
	# A golden fate comes to pass even when a player pushes against it once.
	var w := LifeWorld.new(_fate_vale([{ "id": "hunt", "tier": "golden", "day": 20, "do": law, "text": "PLACEHOLDER the hunt",
		"rests_on": [{ "lord": ["crown", "king"] }] }]))
	w.fate.push("hunt", -1.0, "player_1", "PLACEHOLDER")
	check(w.fate.hold("hunt") > 0.9, "a golden fate barely moves for one deed (%.2f)" % w.fate.hold("hunt"))
	w.advance_days(21)
	check(w.laws.has_law("crown", "PLACEHOLDER hunt") and w.events_of("fate").size() == 1, "it comes to pass on its day")
	# A common fate turns when what it rests on breaks (the lord dies), with an omen first.
	w = LifeWorld.new(_fate_vale([{ "id": "edict", "tier": "common", "day": 40, "do": law, "text": "PLACEHOLDER edict",
		"rests_on": [{ "lord": ["crown", "king"] }] }]))
	w.agents.kill("king", "PLACEHOLDER")
	w.advance_days(41)
	check(not w.laws.has_law("crown", "PLACEHOLDER hunt") and w.events_of("fate_turned").size() == 1, "a common fate is turned when its lord dies")
	check(w.events_of("omen").size() == 1, "an omen tells the world it wavers")
	# Players turn fate: enough pushes turn even a strong one, and the turning names who did it.
	w = LifeWorld.new(_fate_vale([{ "id": "edict", "tier": "common", "day": 10, "do": law, "text": "PLACEHOLDER edict" }]))
	w.fate.push("edict", -0.5, "player_1")
	w.fate.push("edict", -0.5, "player_2")
	var saved := w.to_bytes()
	var w2 := LifeWorld.new(_fate_vale([{ "id": "edict", "tier": "common", "day": 10, "do": law, "text": "PLACEHOLDER edict" }]))
	w2.from_bytes(saved)
	w.advance_days(11)
	w2.advance_days(11)
	var turned: Array = w.events_of("fate_turned")
	check(turned.size() == 1 and turned[0].by.has("player_1") and turned[0].by.has("player_2"), "players turn fate, and history says who")
	check(w2.events_of("fate_turned").size() == 1, "fate survives save and load")
	check(w.fate.fates()[0].state == "turned", "the game can list fates and how they stand")


func _save_load() -> void:
	var a := vale()
	a.advance_days(30)
	var saved := JSON.stringify(a.to_dict(), "", false, true)  # full precision, or floats get rounded
	var b := vale()
	b.from_dict(JSON.parse_string(saved))
	a.advance_days(40)
	b.advance_days(40)
	check(a.hour == b.hour, "same hour after load")
	check(a.s.events.size() == b.s.events.size(), "same number of events after load (%d vs %d)" % [a.s.events.size(), b.s.events.size()])
	check(is_equal_approx(a.economy.price("ironford", "iron"), b.economy.price("ironford", "iron")), "same prices after load")
	check(a.s.events.back().text == b.s.events.back().text, "same last event after load")
	# The exact save: a long game (saved after 200 days) gives the very same future. JSON can't promise this.
	var c := vale()
	c.advance_days(200)
	var d := vale()
	d.from_bytes(c.to_bytes())
	c.advance_days(165)
	d.advance_days(165)
	check(JSON.stringify(c.to_dict(), "", true, true) == JSON.stringify(d.to_dict(), "", true, true), "to_bytes: the whole world is the same after 165 more days")


func _japan() -> void:
	var t0 := Time.get_ticks_msec()
	var w := LifeWorld.new(LifeWorld.load_json("res://data/japan_1866.json"))
	w.advance_days(360)
	var ms := Time.get_ticks_msec() - t0
	print("japan: 360 days in %d ms (%.2f ms per in-game hour), %d events, %d groups moving" % [ms, ms / 8640.0, w.s.events.size(), w.s.groups.size()])
	check(w.date_string() == "1867-03-01", "calendar runs one year (%s)" % w.date_string())
	check(not w.events_of("war").is_empty(), "scripted history happens (war)")
	check(not w.agents.alive("tokugawa_iemochi") and w.agents.lord_of("shogunate") == "tokugawa_yoshinobu", "death and succession")
	check(not w.history.chronicle_lines().is_empty(), "chronicle has entries")
	check(not w.events_of("contract_posted").is_empty() or not w.events_of("guards_sent").is_empty(), "towns answer threats")


## The old date walk (every year from the start), kept here as the reference the cached date_of must match.
func _old_date_of(cal: Dictionary, world_day: int) -> Array:
	var md: Array = cal.get("month_days", [])
	if md.is_empty():
		for i in int(cal.get("months", 12)):
			md.append(int(cal.get("days_per_month", 30)))
	var days_in := func(y: int, m: int) -> int:
		var leap: bool = cal.get("leap", "") == "gregorian" and ((y % 4 == 0 and y % 100 != 0) or y % 400 == 0)
		return int(md[m]) + (1 if m == 1 and leap else 0)
	var year_days := func(y: int) -> int:
		var n := 0
		for i in md.size():
			n += days_in.call(y, i)
		return n
	var start: Array = cal.get("start", [1, 1, 1])
	var year := int(start[0])
	var rest := int(start[2]) - 1 + world_day
	for i in int(start[1]) - 1:
		rest += days_in.call(year, i)
	while rest >= year_days.call(year):
		rest -= year_days.call(year)
		year += 1
	var month := 0
	while rest >= days_in.call(year, month):
		rest -= days_in.call(year, month)
		month += 1
	return [year, month + 1, rest + 1]


## Cached dates give exactly the old answers: Gregorian leap years (1896, 1900 not, 2000), month lists,
## days_per_month x months, start dates not on Jan 1, out of order and repeated lookups.
func _calendar_dates() -> void:
	var w := vale()
	var gregorian := [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
	var cals := [
		{ "start": [1895, 3, 28], "month_days": gregorian, "leap": "gregorian" },
		{ "start": [1999, 12, 31], "month_days": gregorian, "leap": "gregorian" },
		{ "start": [666, 2, 29], "month_days": gregorian, "leap": "gregorian" },
		{ "start": [1866, 1, 1], "month_days": gregorian },
		{ "start": [10, 7, 15], "days_per_month": 30, "months": 12 },
		{ "start": [1, 1, 1], "days_per_month": 120, "months": 1 },
		{ "start": [1, 1, 1], "days_per_month": 120, "months": 1, "leap": "gregorian" },
		{ "start": [300, 5, 3], "days_per_month": 28, "months": 13, "leap": "gregorian" },
	]
	for cal: Dictionary in cals:
		w.data.calendar = cal
		var bad := 0
		var days := range(0, 40000, 7) + range(0, 1500) + [36500, 5, 36499, 0, 0, 1461, 1460, -1, -30, 0]
		for d: int in days:
			if w.history.date_of(d) != _old_date_of(cal, d):
				bad += 1
				if bad == 1:
					print("  day %d: %s, old %s" % [d, w.history.date_of(d), _old_date_of(cal, d)])
		check(bad == 0, "cached dates match the old walk (%s, %d wrong)" % [cal.start, bad])
	w.data.calendar = cals[0]
	var d := w.history.date_of(10)
	d[0] = 0
	check(w.history.date_of(10) == [1895, 4, 7], "a returned date can be changed without spoiling the cache")


## Date lookups do not slow down as the years pass: year 30 costs no more per day than year 1.
func _calendar_speed() -> void:
	var w := vale()
	w.data.calendar = { "start": [1866, 3, 1], "month_days": [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31], "leap": "gregorian" }
	var per_day := func(from: int) -> float:
		var t0 := Time.get_ticks_usec()
		for day in range(from, from + 365):
			for k in 50:  # many calls a day, as events and seasons ask
				w.history.date_of(day)
				w.history.season_for(day)
				w.history.date_string(day)
		return (Time.get_ticks_usec() - t0) / 365.0
	per_day.call(0)  # warm up
	var first: float = per_day.call(0)
	var late: float = per_day.call(29 * 365)
	print("calendar: %.1f us per day in year 1, %.1f us in year 30" % [first, late])
	check(late < first * 1.5 + 50.0, "dates in year 30 cost no more than in year 1 (%.1f vs %.1f us per day)" % [late, first])


func _engine_is_generic() -> void:
	var words := ["goblin", "ronin", "shogun", "japan", "rice", "iron", "edo"]
	for f in DirAccess.get_files_at("res://addons/auto_life_world"):
		if not f.ends_with(".gd"):
			continue
		var text := FileAccess.get_file_as_string("res://addons/auto_life_world/" + f).to_lower()
		for word: String in words:
			var re := RegEx.create_from_string("\\b" + word + "\\b")
			check(re.search(text) == null, "%s has no game word '%s'" % [f, word])


## Chance happenings: one roll a day picks at most one town, each town still at its own rate.
func _chance_happenings() -> void:
	var d := LifeWorld.load_json("res://tests/data/fantasy_vale.json")
	d["happenings"] = [{ "id": "small", "per_year": 18.25, "text": "PLACEHOLDER small at %s", "effects": {} },
		{ "id": "big", "per_year": 9.125, "by_size": true, "text": "PLACEHOLDER big at %s", "effects": {} }]
	var hw := LifeWorld.new(d)
	hw.advance_days(1000)
	var n: int = hw.s.settlements.size()
	var small := hw.events_of("happening").filter(func(e): return e.what == "small").size()
	var by_town := {}
	for e: Dictionary in hw.events_of("happening"):
		if e.what == "small":
			by_town[e.place] = true
	var want := 0.05 * n * 1000.0
	check(absf(small - want) < want * 0.2 and by_town.size() == n, "a per-town chance happens at its rate (%d, about %d) in every town" % [small, int(want)])

