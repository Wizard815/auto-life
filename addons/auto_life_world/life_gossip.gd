class_name LifeGossip
extends LifeModule
## Word of mouth (owner, 2026-12-09: "is that info moving somewhere? talked to who? did a merchant hear something so
## the rumour can leave town, or the rumour never leaves the town so it doesn't spread").
##
## With data "gossip", news is carried by people instead of reaching every place at road speed on its own:
##   - What happens is known where it happens, and in places within "seen_days" (smoke on the horizon).
##   - Each place keeps its own talk: a short list of rumours, each with a heat that cools every day. Cold ones are
##     forgotten; major events (the chronicle's) are kept as legends.
##   - A rumour leaves a place only with someone going somewhere: groups (armies, caravans, bands, couriers: any
##     group kind, at each stop on their road), the background trade between markets (porters, carts, boats),
##     people moving house, and players (the game calls carry()). Each carries the newest rumours still worth telling (heat over pass_at) of the place it
##     came from, as they were when it left. A town nobody visits hears nothing; a besieged one only what the
##     besiegers bring; a busy road spreads news fast.
##   - Each rumour keeps who told whom: its chain of carriers and places (talk.heard_from() in LifeTalk).
##   - A rumour about someone (the event's "agent" or "by") makes them known in that region (LifeRenown.known):
##     renown travels with the word.
## Without "gossip" in the data, LifeWorld.news_at works as before (road speed).
##
## Data "gossip": { seen_days: 0.3, cool: 0.05 (share a day, applied weekly), forget_at: 0.1, pass_at: 0.25, keep: 30, legends: 15,
##   per_trip: 6, trade_every: 3 (days between tellings on one trade road), heat: { default: 1.0, major: 3.0, <event kind>: n }, quiet: [event kinds nobody talks about],
##   carry: { default: 0.75, trade: 0.6, moved: 0.8, player: 0.9, <group kind>: n } (heat kept on a trip),
##   renown: 0.5 (how well a rumour at full heat makes its subject known), chain: 6 (links kept) }
## API: on(), knows(place, event_id), talk_at(place) -> [rumour], carry(from, to, by, kind), rumour(place, event_id).
## A rumour: { id, hour, day, date, place, region, kind, text, faction, agent, by, major, heat, heard_day, from,
##   chain: [{ place, kind, by, day }] } (the first link is where it happened).

const KEEP_KEYS := ["id", "hour", "day", "date", "place", "region", "kind", "text", "faction", "agent", "by", "major", "what"]


func _cfg() -> Dictionary:
	return data.get("gossip", {})


func on() -> bool:
	return data.has("gossip")


func setup() -> void:
	if not s.has("gossip"):
		s.gossip = {}   # an event in an earlier module's setup may have made it already


func loaded() -> void:
	if not s.has("gossip"):
		s.gossip = {}
	_c.clear()


var _c := {}


## The settings, read once (they are looked up hundreds of times a day).
func _f(key: String, def: float) -> float:
	if not _c.has(key):
		_c[key] = float(_cfg().get(key, def))
	return _c[key]


func _list(place: String) -> Dictionary:
	if not s.has("gossip"):
		s.gossip = {}
	if not s.gossip.has(place):
		s.gossip[place] = {}
	return s.gossip[place]


## Something happened: known where it happened, and around it.
func happened(e: Dictionary) -> void:
	if not on() or str(e.get("place", "")) == "" or _cfg().get("quiet", []).has(e.kind):
		return
	var hc: Dictionary = _cfg().get("heat", {})
	var heat := float(hc.get(e.kind, hc.get("major", 3.0) if e.get("major", false) else hc.get("default", 1.0)))
	if heat <= 0.0:
		return
	var r := {}
	for k: String in KEEP_KEYS:
		if e.has(k):
			r[k] = e[k]
	r.heat = heat
	r.heard_day = w.day()
	r.from = ""
	r.chain = [{ "place": e.place, "kind": "saw", "by": "", "day": w.day() }]
	_add(e.place, r)
	var seen := _f("seen_days", 0.3)
	if seen > 0.0:
		for n: Dictionary in w.map.within(e.place, seen):
			if n.id != e.place:
				var near := r.duplicate(true)
				near.heat = heat * 0.7
				near.from = e.place
				_add(n.id, near)


func _add(place: String, r: Dictionary) -> void:
	var talk := _list(place)
	var key := str(r.id)
	if talk.has(key):
		var had: Dictionary = talk[key]
		# Heard again from someone else: the talk warms up.
		had.heat = maxf(float(had.heat), float(r.heat))
		return
	talk[key] = r
	_known(r, place)
	_trim(talk)


## The people a rumour is about are now known in this region.
func _known(r: Dictionary, place: String) -> void:
	var strength := minf(1.0, float(r.heat) * _f("renown", 0.5))
	if strength <= 0.0:
		return
	var reg := w.map.region_of(place)
	if reg == "":
		return
	for k: String in ["agent", "by"]:
		var id := str(r.get(k, ""))
		if id == "" or not s.agents.has(id):
			continue
		var a: Dictionary = s.agents[id]
		if float(a.get("fame", 0.0)) < 1.0:
			continue
		if not a.has("known"):
			a.known = {}
		a.known[reg] = maxf(float(a.known.get(reg, 0.0)), strength)


func _trim(talk: Dictionary) -> void:
	var keep := int(_f("keep", 30))
	var legends := int(_f("legends", 15))
	if talk.size() <= keep + legends + 8:
		return   # trimmed in batches of a few, not on every new rumour
	# Keep the hottest ordinary rumours and the newest legends.
	var plain := []
	var great := []
	for k: String in talk:
		var r: Dictionary = talk[k]
		(great if r.get("major", false) else plain).append([-float(r.heat), int(r.id), k])
	plain.sort()
	great.sort_custom(func(a, b): return int(a[1]) > int(b[1]))
	for x: Array in plain.slice(keep):
		talk.erase(x[2])
	for x: Array in great.slice(legends):
		talk.erase(x[2])


## Someone goes from one place to another and tells what they heard there (as it was when they left).
## kind: a group kind ("caravan", "army"...), "trade", "moved", "player", or the game's own. by: who (an id), or "".
func carry(from: String, to: String, by := "", kind := "traveller", left_day := -1) -> void:
	if not on() or from == to or not s.get("gossip", {}).has(from):
		return
	var cc: Dictionary = _cfg().get("carry", {})
	var keep := float(cc.get(kind, cc.get("default", 0.75)))
	var pass_at := _f("pass_at", 0.25)
	var talk: Array = s.gossip[from].values()   # in the order the place heard them
	var links := int(_f("chain", 6))
	var dest := _list(to)
	var n := int(_f("per_trip", 6))
	# What a traveller passes on is the newest talk: look no further back than a few trips' worth.
	for i in range(talk.size() - 1, maxi(-1, talk.size() - 1 - n * 3), -1):
		if n <= 0:
			break
		var r: Dictionary = talk[i]
		if float(r.heat) < pass_at or (left_day >= 0 and int(r.heard_day) > left_day):
			continue
		n -= 1
		var key := str(r.id)
		if dest.has(key):
			# They knew it already: the talk there warms up, nothing new to learn.
			dest[key].heat = maxf(float(dest[key].heat), float(r.heat) * keep)
			continue
		var told := r.duplicate()   # shallow: chain links are never changed once made, so they can be shared
		told.chain = (r.chain as Array).duplicate()
		told.heat = float(r.heat) * keep
		told.heard_day = w.day()
		told.from = from
		told.chain.append({ "place": to, "kind": kind, "by": by, "day": w.day() })
		while told.chain.size() > links:
			told.chain.remove_at(1)   # keep where it happened, drop the oldest tellers after it
		_add(to, told)


## A group stepped from one stop to the next (LifeFactions).
func group_moved(g: Dictionary, from: String, to: String) -> void:
	if on():
		carry(from, to, str(g.get("agent", "")) if str(g.get("agent", "")) != "" else str(g.id), str(g.kind))


## Background trade arrived (LifeEconomy). The carters on a road tell what they heard once every "trade_every"
## days (3), however many loads they bring.
func traded(from: String, to: String, left_day: int) -> void:
	if not on():
		return
	if not s.has("gossip_trade"):
		s.gossip_trade = {}
	var key := from + "|" + to
	if w.day() - int(s.gossip_trade.get(key, -999)) < int(_f("trade_every", 3)):
		return
	s.gossip_trade[key] = w.day()
	carry(from, to, "", "trade", left_day)


func daily() -> void:
	if not on():
		return
	if w.day() % 7 != 3:
		return
	var cool := pow(1.0 - _f("cool", 0.05), 7.0)   # cooled once a week: cheaper, the same over a month
	var forget := _f("forget_at", 0.1)
	for place: String in s.get("gossip", {}):
		var talk: Dictionary = s.gossip[place]
		for k: String in talk.keys():
			var r: Dictionary = talk[k]
			r.heat = float(r.heat) * cool
			if float(r.heat) < forget and not r.get("major", false):
				talk.erase(k)


# --- Reading ----------------------------------------------------------------------------

func knows(place: String, event_id: int) -> bool:
	return s.get("gossip", {}).get(place, {}).has(str(event_id))


func rumour(place: String, event_id: int) -> Dictionary:
	return s.get("gossip", {}).get(place, {}).get(str(event_id), {})


## What people here talk about, newest first.
func talk_at(place: String) -> Array:
	var out: Array = s.get("gossip", {}).get(place, {}).values()
	out.sort_custom(func(a, b): return int(a.hour) > int(b.hour))
	return out


## The rumours that reached a place, as news (LifeWorld.news_at with gossip on): oldest first, within max age.
func news_at(place: String, max_age_days: float) -> Array:
	var out := []
	for r: Dictionary in s.get("gossip", {}).get(place, {}).values():
		if (int(s.hour) - int(r.hour)) / 24.0 <= max_age_days:
			out.append(r)
	out.sort_custom(func(a, b): return int(a.hour) < int(b.hour))
	return out
