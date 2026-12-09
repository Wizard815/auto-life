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
##   spread: { chance, reach (days) } (catches the towns around: fire, plague) }]
## Events: kind "happening" with "what" = id. API: happen(id, place) (the game or the script can cause one),
## signal happened(id, place).

signal happened(id: String, place: String)


func _defs() -> Array:
	return data.get("happenings", [])


func setup() -> void:
	s.happened = {}


func daily() -> void:
	if _defs().is_empty():
		return
	var md := w.date_string().substr(w.date_string().length() - 5)
	var season := w.season()
	for h: Dictionary in _defs():
		if h.has("seasons") and not h.seasons.has(season):
			continue
		if h.has("date"):
			if h.date != md:
				continue
			for p: String in s.settlements:
				if _fits(h, p):
					happen(h.id, p)
		elif h.has("per_year"):
			var base := float(h.per_year) / 365.0
			for p: String in s.settlements:
				var chance := base * (float(data.settlements[p].get("size", 1.0)) if h.get("by_size", false) else 1.0)
				if w.rng.randf() < chance and _fits(h, p):
					happen(h.id, p)


func _def(id: String) -> Dictionary:
	for h: Dictionary in _defs():
		if h.id == id:
			return h
	return {}


func _fits(h: Dictionary, p: String) -> bool:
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


func _coastal(p: String) -> bool:
	for l: Dictionary in w.map._adj.get(p, []):
		if str(l.get("by", "")).begins_with("sea"):
			return true
	return false


## Makes a happening happen at a place now (its effects, its news, and maybe its spread).
func happen(id: String, place: String, spread_from := "") -> void:
	var h := _def(id)
	if h.is_empty() or not s.settlements.has(place):
		return
	var key := "%s|%s" % [id, place]
	if int(s.happened.get(key, -999)) == w.day():
		return
	s.happened[key] = w.day()
	var fx: Dictionary = h.get("effects", {})
	var st: Dictionary = s.settlements[place]
	var killed := []
	if fx.has("unrest"):
		st.unrest = clampf(float(st.unrest) + float(fx.unrest), 0.0, 1.0)
	if fx.has("treasury"):
		st.treasury = maxf(0.0, float(st.treasury) + float(fx.treasury))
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
				w.agents.kill(victim, "%s at %s" % [id, place])
				killed.append(victim)
	if float(fx.get("kill_chance", 0.0)) > 0.0:
		for pid: String in here:
			if w.agents.alive(pid) and w.rng.randf() < float(fx.kill_chance):
				w.agents.kill(pid, "%s at %s" % [id, place])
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
	var text: String = h.get("text", "%s: " + id)
	w.event("happening", place, text % place if text.contains("%s") else text, { "what": id, "killed": killed, "winner": winner,
		"from": spread_from, "major": h.get("major", false) })
	happened.emit(id, place)
	# Spread to the towns around (a fire, a plague).
	var sp: Dictionary = h.get("spread", {})
	if not sp.is_empty():
		for near: Dictionary in w.map.within(place, float(sp.get("reach", 0.5))):
			if near.id != place and s.settlements.has(near.id) and w.rng.randf() < float(sp.get("chance", 0.2)):
				happen(id, near.id, place)
