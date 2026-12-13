class_name LifeHappenings
extends LifeModule
## World happenings (owner, 2026-12-08: "festivals, killings, births, parties, harvests, disasters, accidents, natural
## events, fires... structured and random, and all affect others"). Each happening is data: when it comes, where, and
## what it does. Structured ones come on a date every year (a midsummer festival, a harvest feast); random ones come
## with a chance per town per year (a fire, a flood, plague, an accident, a murder), and some spread to neighbours.
##
## Data "happenings": [{ id, text ("%s" = the town), major,
##   date: "MM-DD" (every year)  or  per_year: chance per town per year (times the town's size with by_size: true),
##   seasons: [..] (only then),
##   where: { min_size, max_size, coast: true, kinds: [place kinds], owner_kinds: [faction kinds], capitals: true },
##   effects: { unrest: +-, happy: { class or "*": +- }, pop: x (all classes), stock: { good or "*": x }, produce: { good: days of its
##              output added }, treasury: +-, guards: x, ruin_days: n, kill: n (named people), kill_chance: each named person,
##              fame: { amount, roles: [..] } (one person there wins renown: a tournament) },
##   spread: { chance, reach (days) } (catches the towns around: fire, plague),
##   requires: { at_war, unrest_above, unrest_below, ruined, besieged, lair_within (days), staple_above (price ratio),
##               has_law, min_size } (all must hold at the town),
##   on: { event: kind, where: { field: value }, chance }   happens when such an event comes (at its place, or for an
##               event with no place, at the seat of its "faction", "a" or "b"; the event's "agent", "winner" or the
##               person "by" whom it was done is the SUBJECT: a warlord slain -> a smith forges a blade for the slayer),
##   subject: { fame, feat, item (an item kind made and given to them), power },
##   then: [{ id, chance, days }] (follow-ups: another happening there, some days later) }]
## Events: kind "happening" with "what" = id. API: happen(id, place) (the game or the script can cause one),
## signal happened(id, place).

signal happened(id: String, place: String)


func _defs() -> Array:
	return data.get("happenings", [])


func setup() -> void:
	s.happened = {}
	s.happen_queue = []
	if not w.event_added.is_connected(_on_event):
		w.event_added.connect(_on_event)


func loaded() -> void:
	if not w.event_added.is_connected(_on_event):
		w.event_added.connect(_on_event)
	_by_event.clear()


## The happenings, sorted once: by the event kind they follow ("on"), and by id. Fixed by the data.
var _by_event := {}
var _by_id := {}


func _index() -> void:
	if not _by_event.is_empty() or _defs().is_empty():
		return
	for h: Dictionary in _defs():
		_by_id[h.id] = _by_id.get(h.id, h)   # the first with an id wins, as before
		var on: Dictionary = h.get("on", {})
		if on.is_empty():
			continue
		var k := str(on.get("event", ""))
		if not _by_event.has(k):
			_by_event[k] = []
		_by_event[k].append(h)
	_by_event[""] = _by_event.get("", [])   # marks the index as built


var _depth := 0


## Happenings that come from what just happened ("on").
func _on_event(e: Dictionary) -> void:
	if _depth > 2 or _defs().is_empty():
		return
	_index()
	for h: Dictionary in _by_event.get(e.kind, []):
		var on: Dictionary = h.get("on", {})
		var ok := true
		for k: String in on.get("where", {}):
			if str(e.get(k, "")) != str(on.where[k]):
				ok = false
				break
		if not ok or w.rng.randf() >= float(on.get("chance", 1.0)):
			continue
		var place: String = e.get("place", "")
		# Events with no place (a war declared, a peace made, a fallen faction): at the seat of the side named.
		if place == "":
			for k in ["faction", "a", "b"]:
				var f: String = str(e.get(k, ""))
				var seat: String = w.factions.fdata(f).get("seat", "")
				if seat != "" and s.settlements.has(seat):
					place = seat
					break
		if not s.settlements.has(place):
			place = _nearest_town(place)
		if place == "" or not _fits(h, place):
			continue
		_depth += 1
		var subject: String = str(e.get("agent", e.get("winner", "")))
		if subject == "" and s.agents.has(str(e.get("by", ""))):
			subject = str(e.by)   # a lair cleared by a hero: they are who it's about
		happen(h.id, place, "", subject, "on:" + str(e.kind))
		_depth -= 1


func _nearest_town(place: String) -> String:
	if place == "":
		return ""
	for near: Dictionary in w.map.within(place, 3.0):
		if s.settlements.has(near.id):
			return near.id
	return ""


func daily() -> void:
	if _defs().is_empty():
		return
	if not s.has("happen_queue"):
		s.happen_queue = []
	# Follow-ups whose day has come.
	var keep := []
	for q: Dictionary in s.happen_queue:
		if int(q.day) <= w.day():
			happen(q.id, q.place, "", q.get("subject", ""), "then")
		else:
			keep.append(q)
	s.happen_queue = keep
	var md := w.date_string().substr(w.date_string().length() - 5)
	var season := w.season()
	var rng := w.rng
	var towns: Array[String] = []
	var sizes: Array[float] = []
	var size_sum := 0.0
	for p: String in s.settlements:
		towns.append(p)
		sizes.append(float(data.settlements[p].get("size", 1.0)))
		size_sum += sizes[-1]
	for h: Dictionary in _defs():
		if h.has("seasons") and not h.seasons.has(season):
			continue
		if h.has("on"):
			continue
		if h.has("date"):
			if h.date != md:
				continue
			for p: String in s.settlements:
				if _fits(h, p):
					happen(h.id, p, "", "", "date")
		elif h.has("per_year"):
			var base := float(h.per_year) / 365.0
			var by_size: bool = h.get("by_size", false)
			var why := ("requires:" + ",".join(h.requires.keys())) if not h.get("requires", {}).is_empty() else "chance"
			# Each town's chance is base (x size). While they add up to under 1, one roll a day picks at most one town,
			# each with exactly its own chance (two towns on one day is all that is given up); else a roll per town.
			var total := base * (size_sum if by_size else float(towns.size()))
			if total < 1.0:
				var u := rng.randf()
				if u >= total:
					continue
				for i in towns.size():
					u -= base * (sizes[i] if by_size else 1.0)
					if u < 0.0:
						if _fits(h, towns[i]):
							happen(h.id, towns[i], "", "", why)
						break
				continue
			for i in towns.size():
				var chance := base * (sizes[i] if by_size else 1.0)
				if rng.randf() < chance and _fits(h, towns[i]):
					happen(h.id, towns[i], "", "", why)


func _def(id: String) -> Dictionary:
	_index()
	return _by_id.get(id, {})


func _fits(h: Dictionary, p: String) -> bool:
	if not _requires(h.get("requires", {}), p):
		return false
	var wh: Dictionary = h.get("where", {})
	if wh.is_empty():
		return true
	var sd: Dictionary = data.settlements[p]
	var size := float(sd.get("size", 1.0))
	if size < float(wh.get("min_size", 0.0)) or size > float(wh.get("max_size", 999.0)):
		return false
	if wh.get("coast", false) and not _coastal(p):
		return false
	if wh.has("kinds") and not wh.kinds.has(w.map.kind_of(p)):
		return false
	var owner := w.factions.owner_of(p)
	if wh.has("owner_kinds") and not wh.owner_kinds.has(w.factions.kind(owner)):
		return false
	if wh.get("capitals", false) and w.factions.fdata(owner).get("seat", "") != p:
		return false
	return true


func _requires(rq: Dictionary, p: String) -> bool:
	if rq.is_empty():
		return true
	var st: Dictionary = s.settlements[p]
	var owner: String = st.owner
	if rq.has("at_war") and w.factions.at_war(owner) != bool(rq.at_war):
		return false
	if rq.has("unrest_above") and float(st.unrest) <= float(rq.unrest_above):
		return false
	if rq.has("unrest_below") and float(st.unrest) >= float(rq.unrest_below):
		return false
	if rq.has("ruined") and w.factions.is_ruined(p) != bool(rq.ruined):
		return false
	if rq.has("besieged") and (st.get("besieged_by", "") != "") != bool(rq.besieged):
		return false
	if rq.has("has_law") and not w.laws.has_law(owner, rq.has_law):
		return false
	if rq.has("state") and not w.states.has(p, str(rq.state), "active"):
		return false   # a timed state of the town (LifeStates), active
	if rq.has("faction_state") and not w.states.has(owner, str(rq.faction_state), "active"):
		return false
	if rq.has("min_size") and float(data.settlements[p].get("size", 1.0)) < float(rq.min_size):
		return false
	if rq.has("lair_within"):
		var found := false
		for near: Dictionary in w.map.within(p, float(rq.lair_within)):
			if s.lairs.has(near.id):
				found = true
				break
		if not found:
			return false
	if rq.has("staple_above"):
		var staple: String = data.get("people", {}).get("staple", "")
		if staple == "" or not w.economy.has_market(p) or w.economy.price(p, staple) / w.economy.base_price(staple) <= float(rq.staple_above):
			return false
	return true


func _coastal(p: String) -> bool:
	for l: Dictionary in w.map._adj.get(p, []):
		if str(l.get("by", "")).begins_with("sea"):
			return true
	return false


## Makes a happening happen at a place now (its effects, its news, and maybe its spread).
func happen(id: String, place: String, spread_from := "", subject := "", because := "") -> void:
	var h := _def(id)
	if h.is_empty() or not s.settlements.has(place):
		return
	var key := "%s|%s" % [id, place]
	if int(s.happened.get(key, -999)) == w.day():
		return
	if not w.allows("happening", { "id": id, "place": place, "tags": h.get("tags", []) }):
		return
	s.happened[key] = w.day()
	var fx: Dictionary = h.get("effects", {})
	var st: Dictionary = s.settlements[place]
	var killed := []
	if fx.has("unrest"):
		st.unrest = clampf(float(st.unrest) + float(fx.unrest), 0.0, 1.0)
	if fx.has("treasury"):
		st.treasury = maxi(0, int(st.treasury) + w.to_units(float(fx.treasury)))
	if fx.has("guards"):
		st.guards = float(st.guards) * float(fx.guards)
	var pp: Dictionary = s.get("people", {}).get(place, {})
	if not pp.is_empty():
		for c: String in pp.pop:
			if fx.has("pop"):
				pp.pop[c] = float(pp.pop[c]) * float(fx.pop)
			var hd: Dictionary = fx.get("happy", {})
			var dh := float(hd.get(c, hd.get("*", 0.0)))
			if dh != 0.0:
				pp.happy[c] = clampf(float(pp.happy[c]) + dh, 0.0, 1.0)
	if s.markets.has(place):
		var m: Dictionary = s.markets[place]
		var sx: Dictionary = fx.get("stock", {})
		for g: String in m.stock:
			var k := float(sx.get(g, sx.get("*", 1.0)))
			if k != 1.0:
				m.stock[g] = float(m.stock[g]) * k
		var md: Dictionary = data.markets.get(place, {})
		for g: String in fx.get("produce", {}):
			w.economy.add_stock(place, g, float(md.get("produce", {}).get(g, 0.0)) * float(fx.produce[g]))
	if fx.has("ruin_days") and not w.factions.is_ruined(place):
		w.factions.ruin(place, h.get("text", id) % place if str(h.get("text", "")).contains("%s") else id)
	# People: deaths and a winner.
	var here: Array = s.get("notables", {}).get(place, []).filter(func(pid): return w.agents.alive(pid) and w.agents.agent(pid).role != "lord")
	if int(fx.get("kill", 0)) > 0 and not here.is_empty():
		for i in mini(int(fx.kill), here.size()):
			var victim: String = here[w.rng.randi() % here.size()]
			if w.agents.alive(victim):
				w.agents.kill(victim, "%s at %s" % [id, place], "happening:" + id)
				if not w.agents.alive(victim):
					killed.append(victim)
	if float(fx.get("kill_chance", 0.0)) > 0.0:
		for pid: String in here:
			if w.agents.alive(pid) and w.rng.randf() < float(fx.kill_chance):
				w.agents.kill(pid, "%s at %s" % [id, place], "happening:" + id)
				if not w.agents.alive(pid):
					killed.append(pid)
	var winner := ""
	if fx.has("fame"):
		var fm: Dictionary = fx.fame
		var roles: Array = fm.get("roles", [])
		var pool: Array = s.agents.values().filter(func(a): return a.get("at", "") == place and a.state == "idle" and (roles.is_empty() or roles.has(a.role)))
		if not pool.is_empty():
			var a: Dictionary = pool[w.rng.randi() % pool.size()]
			a.fame = float(a.fame) + float(fm.get("amount", 2.0))
			w.agents.remember(a, "won at the %s in %s" % [id, place])
			w.renown.feat(a, str(fm.get("feat", "won_" + id)), place, id)
			w.renown.heard_at(a, place)
			winner = a.id
	# The person it is about (the slayer the smith forges for, the hero the town feasts).
	var sub: Dictionary = h.get("subject", {})
	var who := w.agents.agent(subject)
	if not sub.is_empty() and not who.is_empty() and w.agents.alive(subject):
		if sub.has("fame"):
			who.fame = float(who.fame) + float(sub.fame)
			w.renown.heard_at(who, place)
		if sub.has("power"):
			who.power = float(who.power) + float(sub.power)
		if sub.has("item") and w.data.get("items", {}).get("kinds", {}).has(sub.item):
			var it := w.items.make(sub.item, place)
			w.items.give(it.id, subject)
		if sub.has("feat"):
			w.renown.feat(who, sub.feat, place, id)
		w.agents.remember(who, "%s at %s" % [id, place])
	var text: String = h.get("text", "%s: " + id)
	w.event("happening", place, text % place if text.contains("%s") else text, { "what": id, "killed": killed, "winner": winner,
		"from": spread_from, "subject": subject, "major": h.get("major", false), "_because": because })
	for t: Dictionary in h.get("then", []):
		if w.rng.randf() < float(t.get("chance", 1.0)):
			s.happen_queue.append({ "day": w.day() + int(t.get("days", 1)), "id": t.id, "place": place, "subject": subject })
	happened.emit(id, place)
	# Spread to the towns around (a fire, a plague).
	var sp: Dictionary = h.get("spread", {})
	if not sp.is_empty():
		for near: Dictionary in w.map.within(place, float(sp.get("reach", 0.5))):
			if near.id != place and s.settlements.has(near.id) and w.rng.randf() < float(sp.get("chance", 0.2)):
				happen(id, near.id, place, "", "spread")
