class_name LifeDraws
extends LifeModule
## Draws: places and items that pull people to them (research report, AL-17): a shrine pilgrims walk to, a fair that
## brings traders, a ruin adventurers seek, a holy blade whose bearer draws crowds wherever they go. ("Sites" are the
## resource mines in LifeSites; a draw is about people coming, not goods.) Nothing here knows what a draw is: the
## data names the kinds and the words.
##
## How it works (weekly, on day % 7 == 3):
##   pull      strength x fame x season x the host town's timed states x a linked relic's state (0 = no pull)
##   reach     range_days x (fame_reach + fame): the more famous, the further word has gone
##   visitors  each town in reach sends people: its population / 1000 x pull x rate / (1 + days away), weighted by
##             the kind's classes (LifePeople) when the world has them. A hidden place (LifeHidden) pulls only towns
##             within its near_days, at half.
##   at the host town (the draw's place, or the nearest town within host_days): visitors spend coin (treasury), eat
##             goods ("uses"), stir unrest, and a share stays ("settle", into a class of LifePeople).
##   named     idle named people (by role, and by personality trait when LifePersonality is on) in reach may set off
##             to visit; they stay stay_days and go home. A hidden place draws only those who know the way.
##   fame      events at the draw's place of the kinds in fame_from add fame; fame fades a little each week; crossing
##             a fame step makes a "draw_famed" event, so word of mouth (LifeGossip) carries it.
##   items     a draw can be an item (LifeItems): "item" names one, "item_kind" makes every item of that kind a draw.
##             It is where its holder is, so stealing, selling or carrying it moves the crowd ("draw_moved").
##   relics    "relic": a relic's place and state (relic_states multipliers; default destroyed 0) set the pull.
##
## Data "draws": {
##   kinds: { <kind>: { strength: 1.0, range_days: 4, rate: 1.0, classes: { <class>: weight }, roles: { <role>: weight },
##     traits: { <trait>: x }, named: 0.05 (a week, per eligible person), stay_days: 3, spend: 0.5 (coin per visitor),
##     uses: { <good>: per visitor }, unrest: 0.0 (per 100 visitors, at the host), settle: 0.0 (share who stay),
##     settle_class: "", seasons: { <season>: x }, states: { <state>: x }, relic_states: { <state>: x },
##     fame_from: { <event kind>: fame added } } },
##   places: [{ id, kind, place | item | item_kind | relic, fame: 0.3, host, and any kind key to override }],
##   fame: { fade: 0.01 (a week), steps: [0.5, 0.8], reach: 0.5 (fame_reach), max: 1.0 }, host_days: 1.0 }
## API: on(), ids(), place_of(id), host_of(id), pull(id), reach(id), fame(id), add_fame(id, x, why), visitors(id)
##   (last week's), total(id), draws_at(place), draws_near(place, days), drawn_to(agent id) (the draw they are
##   visiting, or ""), visiting(id) (agent ids there now), move(id, place, by) (a place draw moved by the game),
##   set_strength(id, x).
## Events: "draw_famed" { draw, fame }, "draw_moved" { draw, from, to }, "draw_visit" { draw, agent } (when a named
##   person sets off), "draw_crowd" { draw, visitors } (a week with more than crowd_at visitors, default off).
## Signal draw_changed(id, what).

signal draw_changed(id: String, what: String)


func _cfg() -> Dictionary:
	return data.get("draws", {})


func on() -> bool:
	return not _cfg().get("places", []).is_empty()


func _kind(k: String) -> Dictionary:
	return _cfg().get("kinds", {}).get(k, {})


## A key for one draw entry: its own value, then its kind's, then the default.
func _opt(d: Dictionary, key: String, def: Variant) -> Variant:
	if d.has(key):
		return d[key]
	return _kind(str(d.get("kind", ""))).get(key, def)


func setup() -> void:
	if not on():
		return
	s.draws = {}
	s.draw_trips = {}
	for d: Dictionary in _cfg().get("places", []):
		if d.has("item_kind"):
			continue
		_new_state(str(d.id), d)
	if not _fame_from().is_empty() and not w.event_added.is_connected(_on_event):
		w.event_added.connect(_on_event)


func loaded() -> void:
	_entry = {}
	_at_day = -1
	if on() and not _fame_from().is_empty() and not w.event_added.is_connected(_on_event):
		w.event_added.connect(_on_event)


func _new_state(id: String, d: Dictionary) -> Dictionary:
	var st := { "fame": float(_opt(d, "fame", 0.3)), "week": 0.0, "total": 0.0, "at": "", "moved_to": "",
		"strength": -1.0, "step": 0 }
	st.step = _step_of(float(st.fame))
	s.draws[id] = st
	return st


# --- Which draws there are ----------------------------------------------------------------------

var _entry := {}


## The data entry of a draw (an item-kind draw's id is "<entry id>:<item id>").
func entry(id: String) -> Dictionary:
	if _entry.has(id):
		return _entry[id]
	var base := id.get_slice(":", 0)
	var out := {}
	for d: Dictionary in _cfg().get("places", []):
		if str(d.id) == base:
			out = d
			break
	_entry[id] = out
	return out


## Every draw, sorted: place draws, then one per item of each item_kind entry.
func ids() -> Array:
	var out: Array = []
	if not on():
		return out
	for d: Dictionary in _cfg().get("places", []):
		if d.has("item_kind"):
			var its: Array = []
			for iid: String in s.get("items", {}):
				if str(s.items[iid].kind) == str(d.item_kind):
					its.append(iid)
			its.sort()
			for iid: String in its:
				out.append("%s:%s" % [d.id, iid])
		else:
			out.append(str(d.id))
	return out


func _st(id: String) -> Dictionary:
	if not s.has("draws"):
		s.draws = {}
	if not s.draws.has(id):
		return _new_state(id, entry(id))
	return s.draws[id]


## Where the draw is now: an item's holder, a relic's place, a place the game moved it to, or its data place.
func place_of(id: String) -> String:
	var d := entry(id)
	if d.is_empty():
		return ""
	var iid := ""
	if d.has("item_kind"):
		iid = id.get_slice(":", 1)
	elif d.has("item"):
		iid = str(d.item)
	if iid != "":
		var it: Dictionary = s.get("items", {}).get(iid, {})
		if it.is_empty():
			return ""
		var a: Dictionary = s.agents.get(str(it.owner), {})
		if not a.is_empty() and str(a.get("state", "")) != "dead":
			return str(a.at)
		return str(it.get("place", ""))
	var moved := str(s.get("draws", {}).get(id, {}).get("moved_to", ""))
	if moved != "":
		return moved
	if d.has("relic"):
		return w.relics.place_of(str(d.relic))
	return str(d.get("place", ""))


## The town whose market and treasury the visitors reach: the draw's place if it is a town, else the given host,
## else the nearest town within host_days.
func host_of(id: String) -> String:
	var p := place_of(id)
	if p == "":
		return ""
	if s.settlements.has(p):
		return p
	var d := entry(id)
	if d.has("host"):
		return str(d.host)
	var best := ""
	var best_d := float(_cfg().get("host_days", 1.0))
	var towns: Array = s.settlements.keys()
	towns.sort()
	for t: String in towns:
		var dd := w.map.days(p, t)
		if dd <= best_d:
			best_d = dd
			best = t
	return best


var _at_day := -1
var _at := {}


## Draws at a place today.
func draws_at(place: String) -> Array:
	if _at_day != w.day():
		_at_day = w.day()
		_at = {}
		for id: String in ids():
			var p := place_of(id)
			if not _at.has(p):
				_at[p] = []
			_at[p].append(id)
	return _at.get(place, [])


## Draws whose pull reaches this place (sorted by id).
func draws_near(place: String, days := -1.0) -> Array:
	var out: Array = []
	for id: String in ids():
		var p := place_of(id)
		if p == "":
			continue
		var r := reach(id) if days < 0.0 else days
		if w.map.days(place, p) <= r and pull(id) > 0.0:
			out.append(id)
	return out


# --- Numbers ----------------------------------------------------------------------------------

func fame(id: String) -> float:
	return float(s.get("draws", {}).get(id, {}).get("fame", _opt(entry(id), "fame", 0.3)))


func _fame_cfg() -> Dictionary:
	return _cfg().get("fame", {})


func _step_of(f: float) -> int:
	var n := 0
	for x: Variant in _fame_cfg().get("steps", [0.5, 0.8]):
		if f >= float(x):
			n += 1
	return n


## Raises (or lowers) a draw's fame: a miracle, a great fair, a famous visitor. Crossing a step is news.
func add_fame(id: String, x: float, why := "") -> void:
	var st := _st(id)
	st.fame = clampf(float(st.fame) + x, 0.0, float(_fame_cfg().get("max", 1.0)))
	var step := _step_of(float(st.fame))
	if step > int(st.step):
		w.event("draw_famed", place_of(id), "%s: fame %.2f" % [id, float(st.fame)],
			{ "draw": id, "fame": snappedf(float(st.fame), 0.01), "_because": why if why != "" else "fame" })
		draw_changed.emit(id, "famed")
	st.step = step


func set_strength(id: String, x: float) -> void:
	_st(id).strength = x
	draw_changed.emit(id, "strength")


## How hard it pulls today (0 = not at all).
func pull(id: String) -> float:
	var d := entry(id)
	var p := place_of(id)
	if d.is_empty() or p == "":
		return 0.0
	var st: Dictionary = s.get("draws", {}).get(id, {})
	var v := float(st.get("strength", -1.0))
	if v < 0.0:
		v = float(_opt(d, "strength", 1.0))
	v *= 0.25 + fame(id)
	v *= float(_opt(d, "seasons", {}).get(w.season(), 1.0))
	var host := host_of(id)
	if host != "" and w.states.on():
		for stt: String in _opt(d, "states", {}):
			if w.states.has(host, stt, "active"):
				v *= float(_opt(d, "states", {})[stt])
	if d.has("relic"):
		var rs: Dictionary = _opt(d, "relic_states", { "destroyed": 0.0 })
		v *= float(rs.get(w.relics.state(str(d.relic)), 1.0))
	return maxf(0.0, v)


func reach(id: String) -> float:
	var d := entry(id)
	return float(_opt(d, "range_days", 4.0)) * (float(_fame_cfg().get("reach", 0.5)) + fame(id))


func visitors(id: String) -> float:
	return float(s.get("draws", {}).get(id, {}).get("week", 0.0))


func total(id: String) -> float:
	return float(s.get("draws", {}).get(id, {}).get("total", 0.0))


## The draw a named person is visiting now (on the way or there), or "".
func drawn_to(agent_id: String) -> String:
	return str(s.get("draw_trips", {}).get(agent_id, {}).get("draw", ""))


func visiting(id: String) -> Array:
	var out: Array = []
	for aid: String in s.get("draw_trips", {}):
		if str(s.draw_trips[aid].draw) == id:
			out.append(aid)
	out.sort()
	return out


## The game moves a place draw (a fair moves town, a shrine's relic is carried off). Items move by themselves.
func move(id: String, place: String, by := "") -> void:
	var from := place_of(id)
	_st(id).moved_to = place
	_at_day = -1
	if from != place:
		_tell_moved(id, from, place, by)


func _tell_moved(id: String, from: String, to: String, by: String) -> void:
	w.event("draw_moved", to, "%s: %s -> %s" % [id, from, to], { "draw": id, "from": from, "to": to, "_because": by if by != "" else "moved" })
	draw_changed.emit(id, "moved")


# --- Fame from events ------------------------------------------------------------------------------

func _fame_from() -> Dictionary:
	var out := {}
	for k: String in _cfg().get("kinds", {}):
		out.merge(_kind(k).get("fame_from", {}))
	for d: Dictionary in _cfg().get("places", []):
		out.merge(d.get("fame_from", {}))
	return out


func _on_event(e: Dictionary) -> void:
	var kind := str(e.kind)
	if kind.begins_with("draw_") or not _fame_from().has(kind):
		return
	for id: String in draws_at(str(e.get("place", ""))):
		var add := float(_opt(entry(id), "fame_from", {}).get(kind, 0.0))
		if add != 0.0:
			add_fame(id, add, "on:" + kind)


# --- The week ---------------------------------------------------------------------------------

func daily() -> void:
	if not on():
		return
	_trips()
	if w.day() % 7 != 3:
		return
	var towns: Array = s.settlements.keys()
	towns.sort()
	var fade := float(_fame_cfg().get("fade", 0.01))
	for id: String in ids():
		var st := _st(id)
		var d := entry(id)
		var p := place_of(id)
		# Items: the crowd follows the holder.
		if str(st.at) != "" and p != str(st.at):
			_tell_moved(id, str(st.at), p, "carried")
		st.at = p
		st.fame = maxf(0.0, float(st.fame) - fade)
		st.step = mini(int(st.step), _step_of(float(st.fame)))
		st.week = 0.0
		var pl := pull(id)
		if pl <= 0.0 or p == "":
			continue
		var r := reach(id)
		var hidden := w.hidden.on() and w.hidden.is_hidden(p)
		if hidden:
			r = minf(r, float(w.hidden._opt(p, "near_days", 1.5)))
		var rate := float(_opt(d, "rate", 1.0)) * (0.5 if hidden else 1.0)
		var classes: Dictionary = _opt(d, "classes", {})
		var sum := 0.0
		for t: String in towns:
			var dd := w.map.days(t, p)
			if dd > r:
				continue
			sum += _pop(t) / 1000.0 * pl * rate * _class_share(t, classes) / (1.0 + dd)
		st.week = sum
		st.total = float(st.total) + sum
		_arrive(id, d, sum)
		_named(id, d, p, r, pl, hidden, towns)


func _pop(t: String) -> float:
	if s.has("people") and s.people.has(t):
		return w.people.total(t)
	var sd: Dictionary = data.get("settlements", {}).get(t, {})
	return float(sd.get("pop", float(sd.get("size", 1.0)) * 2000.0))


func _class_share(t: String, classes: Dictionary) -> float:
	if classes.is_empty() or not (s.has("people") and s.people.has(t)):
		return 1.0
	var tot := maxf(1.0, w.people.total(t))
	var v := 0.0
	for c: String in classes:
		v += w.people.count(t, c) / tot * float(classes[c])
	return v


## Visitors reach the host town: coin, food, unrest, a few who stay.
func _arrive(id: String, d: Dictionary, n: float) -> void:
	var host := host_of(id)
	if host == "" or n <= 0.0:
		return
	var st: Dictionary = s.settlements[host]
	w.add_money(st, "treasury", w.to_units(n * float(_opt(d, "spend", 0.5))))
	var uses: Dictionary = _opt(d, "uses", {})
	for g: String in uses:
		w.economy.add_stock(host, g, -n * float(uses[g]))
	var u := float(_opt(d, "unrest", 0.0))
	if u != 0.0:
		st.unrest = clampf(float(st.unrest) + n / 100.0 * u, 0.0, 1.0)
	var settle := float(_opt(d, "settle", 0.0))
	var cls := str(_opt(d, "settle_class", ""))
	if settle > 0.0 and cls != "" and s.has("people") and s.people.has(host) and s.people[host].pop.has(cls):
		s.people[host].pop[cls] = float(s.people[host].pop[cls]) + n * settle
	var crowd := float(_opt(d, "crowd_at", 0.0))
	if crowd > 0.0 and n >= crowd:
		w.event("draw_crowd", place_of(id), "%s: %d visitors" % [id, int(n)], { "draw": id, "visitors": snappedf(n, 0.1), "_because": "crowd" })


## Named people who may set off: idle, at home, of a drawn role, in reach, not already on a trip.
func _named(id: String, d: Dictionary, p: String, r: float, pl: float, hidden: bool, towns: Array) -> void:
	var roles: Dictionary = _opt(d, "roles", {})
	var chance := float(_opt(d, "named", 0.05))
	if roles.is_empty() or chance <= 0.0 or not s.has("notables"):
		return
	var traits: Dictionary = _opt(d, "traits", {})
	for t: String in towns:
		if t == p or w.map.days(t, p) > r:
			continue
		for aid: String in w.people.notables_at(t):
			var a := w.agents.agent(aid)
			if a.is_empty() or str(a.state) != "idle" or str(a.at) != t or s.draw_trips.has(aid) or not roles.has(str(a.role)):
				continue
			if hidden and not w.hidden.knows_way(aid, p):
				continue
			var c := chance * float(roles[str(a.role)]) * minf(2.0, pl)
			if not traits.is_empty() and w.personality.on():
				for tr: String in traits:
					if w.personality.has(a, tr):
						c *= float(traits[tr])
			if w.rng.randf() >= c:
				continue
			w.agents._travel(a, p)
			if str(a.state) != "away":
				continue
			s.draw_trips[aid] = { "draw": id, "to": p, "home": t, "back_day": -1 }
			w.agents.remember(a, "set off to visit " + id)
			w.event("draw_visit", p, "%s sets off for %s" % [aid, id], { "draw": id, "agent": aid, "from": t, "_because": "draw" })


## Trips: arrived people stay stay_days, then go home; a trip ends when they are home again (or dead).
func _trips() -> void:
	if s.get("draw_trips", {}).is_empty():
		return
	var aids: Array = s.draw_trips.keys()
	aids.sort()
	for aid: String in aids:
		var tr: Dictionary = s.draw_trips[aid]
		var a := w.agents.agent(aid)
		if a.is_empty() or str(a.state) == "dead":
			s.draw_trips.erase(aid)
			continue
		if str(a.state) != "idle":
			continue
		if str(a.at) == str(tr.home) and int(tr.back_day) >= 0:
			s.draw_trips.erase(aid)
			continue
		if int(tr.back_day) < 0:
			if str(a.at) != str(tr.to):
				s.draw_trips.erase(aid)   # sent elsewhere, or the road was shut
				continue
			tr.back_day = w.day() + int(_opt(entry(str(tr.draw)), "stay_days", 3))
		elif w.day() >= int(tr.back_day):
			w.agents._travel(a, str(tr.home))
			if str(a.state) != "away":
				s.draw_trips.erase(aid)
