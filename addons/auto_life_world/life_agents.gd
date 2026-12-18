class_name LifeAgents
extends LifeModule
## Named NPCs (the "notable" people; ordinary folk are only numbers in markets and garrisons).
##
## Every agent: { id, name, role, faction, home, at, born, traits {greed, bravery, loyalty, honor, ambition},
##   power, money, fame, state: idle|away|injured|dead, until, memory: [...], opinions: {other: [modifiers]},
##   grudges: {faction: n}, title, heir, reach, min_fee, capacity }
##
## Roles:
##   merchant    buys where a good is cheap, carries it to where it is dear (real cargo, can be robbed).
##               Weighs danger on the road by bravery. Robbed: remembers, holds a grudge, may fund a bounty.
##   mercenary   takes contracts for money (greed), needs a fee.
##   adventurer  takes contracts for fame and grudges as much as money; braver, weaker, may die young.
##   lord        holds a faction title: scales its war aggression (ambition) and answers calls for help (loyalty).
## Opinions are lists of timed modifiers with a reason (so the game can say WHY someone likes or hates someone).
## Motives (wealth, glory, safety, duty, revenge) are worked out each day from traits and circumstances.

## Why the last lord refused (for event text and UI).
var last_reason := ""

## Lookup lists (step 4, scale): people by faction, and the ones who act every day (merchants, hunters). Built once
## a week (sorting tens of thousands of people every day was a cost of its own); in between, add_agent and note()
## keep them up to date when someone is named, changes side or takes a new role. Lists hold people by id, so noting
## someone twice is harmless; readers still check state and faction.
var _idx_day := -1
var _by_faction := {}
var _active := {}
var _hurt := {}
const ACTIVE_ROLES := ["merchant", "mercenary", "adventurer"]


func changed() -> void:
	_idx_day = -1


func loaded() -> void:
	_idx_day = -1
	_bad_key = ""


func _index() -> void:
	var day := int(s.hour) / 24
	if _idx_day >= 0 and day - _idx_day < 7:
		return
	_idx_day = day
	_by_faction = {}
	_active = {}
	_hurt = {}
	for a: Dictionary in s.agents.values():
		var st: String = a.state
		if st == "dead" or st == "faded":
			continue
		note(a)


## Someone was named, changed side or took a new role: put them on today's lists.
func note(a: Dictionary) -> void:
	if _idx_day < 0:
		return
	var f: String = a.get("faction", "")
	if not _by_faction.has(f):
		_by_faction[f] = {}
	_by_faction[f][a.id] = a
	if ACTIVE_ROLES.has(a.role):
		_active[a.id] = a
	elif a.state == "injured":
		_hurt[a.id] = a


## Living people of a faction, sorted by id: the lists are rebuilt once a week and added to in between, so a world
## loaded mid-week holds them in a different order; sorting makes everyone who reads them (posts, ambition, ties) act
## the same in a loaded world as in the running one.
func of_faction(f: String) -> Array:
	_index()
	var out: Array = _by_faction.get(f, {}).values().filter(func(a): return a.faction == f and a.state != "dead" and a.state != "faded")
	out.sort_custom(func(x, y): return str(x.id) < str(y.id))
	return out


func setup() -> void:
	s.agents = {}
	for d: Dictionary in data.get("agents", []):
		add_agent(d)


func add_agent(d: Dictionary) -> Dictionary:
	var a := d.duplicate(true)
	a.merge({ "at": d.get("home", ""), "state": "idle", "until": 0, "memory": [], "opinions": {}, "grudges": {},
		"money": 100.0, "fame": 0.0, "power": 5.0, "traits": {}, "title": "", "heir": "", "idle_days": 0,
		"born": float(data.get("calendar", {}).get("start", [1866])[0]) - 30.0, "deeds": 0 }, false)
	for t: String in ["greed", "bravery", "loyalty", "honor", "ambition"]:
		if not a.traits.has(t):
			a.traits[t] = snappedf(w.rng.randf_range(0.2, 0.8), 0.01)
	a.money = w.to_units(float(a.money))   # given in coins (as data), kept in units
	w.personality.give(a)   # named traits from data "personality" (nothing without it)
	s.agents[a.id] = a
	note(a)
	return a


func agent(id: String) -> Dictionary:
	return s.agents.get(id, {})


func alive(id: String) -> bool:
	return s.agents.has(id) and not s.agents[id].state in ["dead", "faded"]


## Lite (docs/15-lite.md): data "memory" { keep: 30, dates: true } sets how many memories are kept and whether each
## starts with the date. Without it, as always: 30, dated.
func remember(a: Dictionary, text: String) -> void:
	var mc: Dictionary = data.get("memory", {})
	a.memory.append("%s: %s" % [w.date_string(), text] if mc.get("dates", true) else text)
	while a.memory.size() > int(mc.get("keep", 30)):
		a.memory.pop_front()


# --- Opinions (timed reasons) ------------------------------------------------------

## hours >= 0 (Lite, docs/15-lite.md): the reason lasts that many hours, not days. With data "opinions"
## { repeat: "stack" | "refresh" | "add", cap } a repeated reason refreshes or adds up instead of stacking, and no
## reason goes past +-cap (LifeReactions.put_reason). Without both, as always: a new entry for every reason.
func add_opinion(of: String, about: String, value: float, why: String, days := 365, hours := -1) -> void:
	if not s.agents.has(of):
		return
	var ops: Dictionary = s.agents[of].opinions
	if not ops.has(about):
		ops[about] = []
	if hours >= 0 or data.has("opinions"):
		LifeReactions.put_reason(ops[about], value, why, w.hour, hours if hours >= 0 else days * 24 + 24 - w.hour % 24, data.get("opinions", {}))
		return
	ops[about].append({ "value": value, "why": why, "until": w.day() + days })


## A reason is in force while its day ("until") has not passed, and, for a reason timed by the hour (Lite), its hour.
func opinion(of: String, about: String) -> float:
	var total := 0.0
	var today := w.day()
	for m: Dictionary in s.agents.get(of, {}).get("opinions", {}).get(about, []):
		if int(m.until) >= today and (not m.has("until_h") or int(m.until_h) > w.hour):
			total += float(m.value)
	return total


## [{ "value", "why" }] still active: what the game shows when a player asks "why does he hate me?".
func opinion_reasons(of: String, about: String) -> Array:
	var today := w.day()
	return s.agents.get(of, {}).get("opinions", {}).get(about, []).filter(func(m): return int(m.until) >= today and (not m.has("until_h") or int(m.until_h) > w.hour))


func motives(id: String) -> Dictionary:
	var a := agent(id)
	var t: Dictionary = a.traits
	var danger := 0.0
	for e: Dictionary in w.news_at(a.at, 7):
		if e.kind in ["raid", "clash", "town_taken"]:
			danger += 0.15
	var revenge := 0.0
	for f: String in a.grudges:
		revenge = maxf(revenge, float(a.grudges[f]))
	return { "wealth": float(t.greed) * (1.0 - clampf(w.coins(a.money) / 2000.0, 0.0, 1.0)),
		"glory": float(t.bravery) * float(t.ambition), "safety": (1.0 - float(t.bravery)) * minf(1.0, danger),
		"duty": float(t.loyalty) * (1.0 if a.title != "" or a.role == "lord" else 0.5), "revenge": minf(1.0, revenge * 0.3) }


# --- The day ----------------------------------------------------------------------

func daily() -> void:
	_index()
	# Hurt or held people of other roles get back up (the active ones do below).
	for a: Dictionary in _hurt.values():
		if a.state == "injured" and w.day() >= int(a.until):
			a.state = "idle"
	for a: Dictionary in _active.values():
		if not ACTIVE_ROLES.has(a.role):
			continue
		match a.state:
			"dead", "away", "faded":
				continue
			"injured":
				if w.day() >= int(a.until):
					a.state = "idle"
				continue
		match a.role:
			"merchant":
				_merchant(a)
			"mercenary", "adventurer":
				_hunter(a)


func _merchant(a: Dictionary) -> void:
	var here: String = a.at
	if not w.economy.has_market(here):
		_travel(a, a.home)
		return
	# Robbed merchants with money pay toward a bounty on the ones who robbed them.
	for f: String in a.grudges:
		if float(a.grudges[f]) >= 1.0 and w.coins(a.money) > 300.0 and w.contracts.add_bounty(a, f, LifeWorld.share_units(int(a.money), 0.1)):
			a.grudges[f] = float(a.grudges[f]) - 1.0
	var best := {}
	var best_profit := float(a.get("min_profit", 20.0))
	var cost_day := w.rule("transport_per_day", 0.25)
	var bravery := float(a.traits.bravery)
	var bad := _bad_places(here)
	var danger := {}
	var sells: Dictionary = w.economy.snap_spare.get(here, {})
	var prices: Dictionary = s.markets[here].price
	var cap := float(a.get("capacity", 30))
	var dests := w.map.within(here, float(a.get("reach", 10.0)))
	var rooms: Dictionary = w.economy.snap_room
	var may := {}   # may_go per place, asked once (it only reads the world)
	# Only the places in reach that would take anything at all (most places in reach are not markets).
	var buyers := []
	if not sells.is_empty():
		for near: Dictionary in dests:
			if near.id != here and not rooms.get(near.id, {}).is_empty() and w.hidden.may_trade(a, near.id):
				buyers.append(near)   # a hidden place only for those who know the way
	for g: String in sells:
		var buy := float(prices[g])
		var can := minf(float(sells[g]), minf(cap, w.coins(a.money) / maxf(0.01, buy)))
		if can < 2.0:
			continue
		for near: Dictionary in buyers:
			var dst: String = near.id
			var takes: Dictionary = rooms[dst]
			if not takes.has(g):
				continue
			if not may.has(dst):
				may[dst] = w.seals.may_go(a, dst)
			if not may[dst]:
				continue
			var qty := minf(can, float(takes[g]))
			if qty < 2.0:
				continue
			var unit := float(s.markets[dst].price[g]) * 0.95 - buy - cost_day * float(near.days)
			if unit * qty <= best_profit:
				continue
			if not danger.has(dst):
				danger[dst] = _road_danger(here, dst, bad)
			var profit := unit * qty * (1.0 - float(danger[dst]) * (1.0 - bravery))
			if profit > best_profit:
				best_profit = profit
				best = { "good": g, "qty": qty, "to": dst, "buy": buy }
	if best.is_empty():
		a.idle_days = int(a.idle_days) + 1
		if int(a.idle_days) > 4 and here != a.home:
			_travel(a, a.home)
		return
	a.idle_days = 0
	w.economy.add_stock(here, best.good, -float(best.qty))
	w.economy.snap_spare[here][best.good] = float(w.economy.snap_spare[here][best.good]) - float(best.qty)
	w.economy.snap_room[best.to][best.good] = float(w.economy.snap_room[best.to][best.good]) - float(best.qty)
	var cost := w.to_units(float(best.qty) * float(best.buy))
	w.add_money(a, "money", -cost)   # bought from the market (not a holder)
	var m: Dictionary = s.markets[best.to]
	m.incoming[best.good] = float(m.incoming.get(best.good, 0.0)) + float(best.qty)
	var g := w.factions.send(a.get("faction", "free"), "caravan", here, best.to, float(a.get("guards", 3.0)), "trade",
		{ "agent": a.id, "cargo": { best.good: best.qty }, "paid": cost })
	if not g.is_empty():
		a.state = "away"


## Places with bad news (raids, fights) heard at this place this week: place -> count.
var _bad_cache := {}
var _bad_key := ""


func _bad_places(at: String) -> Dictionary:
	# The same answer while no event has happened, the hour is the same and no road opened or shut.
	var key := "%d|%d|%d" % [int(s.next_event), int(s.hour), w.map.version]
	if key != _bad_key:
		_bad_key = key
		_bad_cache.clear()
	if _bad_cache.has(at):
		return _bad_cache[at]
	var bad := {}
	_bad_cache[at] = bad
	for e: Dictionary in w.news_at(at, 7):
		if e.kind in ["raid", "clash"]:
			bad[e.place] = int(bad.get(e.place, 0)) + 1
	return bad


## 0..1: how much bad news about the stops on this road the merchant has heard this week.
func _road_danger(from: String, to: String, bad: Dictionary) -> float:
	if bad.is_empty():
		return 0.0
	var n := 0
	for stop: String in w.map.route(from, to).get("stops", []):
		n += int(bad.get(stop, 0))
	return minf(0.9, n * 0.25)


func _hunter(a: Dictionary) -> void:
	var c := w.contracts.best_for(a)
	if c.is_empty():
		a.idle_days = int(a.idle_days) + 1
		if int(a.idle_days) > 10 and a.at != a.home:
			_travel(a, a.home)
		return
	if not w.contracts.accept(c.id, a.id):
		return
	a.idle_days = 0
	var g := w.factions.send(a.get("faction", "free"), a.role, a.at, c.target, float(a.power), "clear",
		{ "agent": a.id, "contract": c.id })
	if g.is_empty():
		w.contracts.abandon(c.id)
		return
	a.state = "away"
	remember(a, "took the job against %s at %s for %d" % [c.faction, c.target, int(c.reward)])


func _travel(a: Dictionary, to: String) -> void:
	if a.at == to or to == "" or (to != a.home and not w.seals.may_go(a, to)):
		return
	var g := w.factions.send(a.get("faction", "free"), "traveller", a.at, to, float(a.get("guards", 1.0)), "travel", { "agent": a.id })
	if not g.is_empty():
		a.state = "away"


# --- Called by groups ---------------------------------------------------------------

func arrived(g: Dictionary) -> void:
	var a := agent(g.agent)
	w.factions.remove(g)
	if a.is_empty() or a.state == "dead":
		return
	a.at = g.at
	a.state = "idle"
	if g.job == "trade":
		for good: String in g.cargo:
			var qty := float(g.cargo[good])
			var m: Dictionary = s.markets.get(g.at, {})
			if m.is_empty():
				continue
			m.incoming[good] = maxf(0.0, float(m.incoming.get(good, 0.0)) - qty)
			var got := w.to_units(qty * w.economy.price(g.at, good) * 0.95 * w.seals.trade_factor(a, g.at))
			w.economy.add_stock(g.at, good, qty)
			w.add_money(a, "money", got)
			if got - int(g.get("paid", 0)) > 0:
				a.fame = float(a.fame) + 0.1
	elif g.job == "return" and g.get("contract", "") != "":
		a.power = maxf(float(a.power), float(g.strength))


func caravan_lost(g: Dictionary, by: String) -> void:
	var a := agent(g.agent)
	for good: String in g.cargo:
		var m: Dictionary = s.markets.get(g.target, {})
		if not m.is_empty():
			m.incoming[good] = maxf(0.0, float(m.incoming.get(good, 0.0)) - float(g.cargo[good]))
	if a.is_empty():
		return
	var f := by if s.factions.has(by) else agent(by).get("faction", by)
	a.grudges[f] = float(a.grudges.get(f, 0.0)) + 1.0
	remember(a, "robbed by %s near %s" % [f, g.at])
	a.at = g.at
	a.state = "idle"
	_travel(a, a.home)


func group_lost(g: Dictionary, by: String) -> void:
	var a := agent(g.agent)
	if a.is_empty() or g.kind == "caravan":
		return
	if w.rng.randf() < w.rule("hero_death_chance", 0.35) * (1.0 - float(a.traits.get("honor", 0.5)) * 0.3):
		w.items.loot(a.id, by)
		kill(a.id, "fell at %s fighting %s" % [g.at, by])
	else:
		a.state = "injured"
		a.until = w.day() + 20
		note(a)
		a.at = g.at
		a.power = float(a.power) * 0.8
		remember(a, "beaten at %s by %s" % [g.at, by])
		var f: String = by if s.factions.has(by) else ""
		if f != "":
			a.grudges[f] = float(a.grudges.get(f, 0.0)) + 2.0


## A contract paid this agent: amount in units (already taken from the town's treasury).
func paid(id: String, amount: int, c: Dictionary) -> void:
	var a := agent(id)
	w.add_money(a, "money", amount)
	a.fame = float(a.fame) + w.rule("contract_fame", 0.5) + float(c.needs) / w.rule("contract_fame_per", 40.0)
	a.deeds = int(a.deeds) + 1
	a.power = float(a.power) * 1.05
	remember(a, "cleared %s for %s, paid %d" % [c.target, c.town, int(w.coins(amount))])
	w.seals.on_service(a, w.factions.owner_of(c.town))

	var lord := lord_of(w.factions.owner_of(c.town))
	if lord != "":
		add_opinion(lord, id, 10.0, "cleared %s" % c.target, 720)
	for m: String in c.get("bounty_from", []):
		add_opinion(m, id, 15.0, "avenged me at %s" % c.target, 1800)


func kill(id: String, why: String, because := "") -> void:
	var a := agent(id)
	if a.is_empty() or a.state == "dead":
		return
	if not w.allows("death", { "agent": id, "why": why }):
		return
	a.state = "dead"
	a.died = w.date_string()
	remember(a, why)
	w.event("death", a.at, "%s dies: %s" % [a.get("name", id), why], { "agent": id, "major": a.role == "lord" or float(a.fame) > 3.0, "_because": because })
	w.history.on_death(a)
	w.people.on_death(a)


# --- Lords ------------------------------------------------------------------------

func lord_of(f: String) -> String:
	var id: String = w.factions.fdata(f).get("lord", "")
	if s.has("lords") and s.lords.has(f):
		id = s.lords[f]
	return id if alive(id) else ""


## Scales a faction's war aggression: ambitious lords attack more, cautious ones less.
func lord_aggression(f: String) -> float:
	var lord := lord_of(f)
	if lord == "":
		return 0.7
	return 0.5 + float(s.agents[lord].traits.ambition)


## A town asks for an army. Returns { "from", "men" } or {} (last_reason says why).
func lord_answers_call(lord: String, f: String, need: float, town := "") -> Dictionary:
	var loyalty := 0.5 if lord == "" else float(s.agents[lord].traits.loyalty)
	var men := float(s.factions.get(f, {}).get("pool", 0.0)) * 0.5
	if men * w.factions.might(f) < need:
		last_reason = "not enough men"
		return {}
	if w.factions.at_war(f) and w.rng.randf() > loyalty * 0.4:
		last_reason = "the war comes first"
		return {}
	if w.rng.randf() > 0.3 + loyalty:
		last_reason = "not worth it"
		return {}
	# Sent from the lord's town nearest the trouble.
	var from := ""
	for mine: String in w.factions.settlements_of(f):
		if from == "" or w.map.days(mine, town) < w.map.days(from, town):
			from = mine
	if from == "":
		last_reason = "no towns"
		return {}
	return { "from": from, "men": men }
