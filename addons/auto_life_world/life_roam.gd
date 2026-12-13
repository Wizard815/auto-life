class_name LifeRoam
extends LifeModule
## A lair's home, range and return, untraceable sightings, and heralds (research report #16, after Rain World's dens
## and Project Zomboid's heard-of hordes). Owned by LifeFactions (w.factions.roam); keeps no state of its own: what it
## needs rides on the lairs and groups in w.s. Everything here is off without its data, and then nothing changes (no
## new keys, no random draws).
##
## A lair faction's "roam" (all optional):
##   range_days    the lair's home range: raids and prowls go no further (default raid_range; never more than it)
##   site_weights  { <key>: weight, default: 1.0 }: how much the faction likes a place. With it, raid targets are
##                 scored x weight and drawn at random by score, and prowl stops are drawn by weight (0 = never).
##                 Keys a place matches: its kind, biome, region, tags, the kinds and terrains of its links (road, sea,
##                 river, forest...), "market", "site" (it has sites) and the goods its sites make; several add up,
##                 none = "default".
##   pick          "weighted" (default with site_weights) or "best" (the top score; the default without site_weights)
##   prowl         chance a day that a fed lair (hunger <= 0.8, 4+ members, no band prowling) sends one band to
##                 wander its range (default 0). The band (kind "prowlers", job "prowl", prowl_share of the members,
##                 default 0.15) goes to a place there that is not a town (of prowl_kinds, default any), waits
##                 linger_hours (12), goes on for stops places in all (1), picks up finds { good: per head per stop }
##                 at each, and comes home. On the way it meets, and fights, hostile groups on the roads (traders,
##                 travellers, players' parties). The lair counts it in "prowl".
##   turn_days     a soft deadline: a raid or prowl band out this long turns home at its next stop; with no way home
##                 (a closed road) it waits where it is and tries again each hour (default 0: none)
##   return_days   the hard deadline: a band out longer than this (raid, prowl, swarm, lying in wait) strays
##                 (lair_strays) and its lair stops waiting for it (default 0: none; turn_days x 2 with turn_days)
##   late          what a band past return_days does: "settle" (default; a new lair where it stands, or joins its own
##                 faction's lair there) or "scatter" (it is gone)
##   settle_kinds  place kinds a band may make a new lair at (default any place that is not a town)
##   homeless      a band whose lair was destroyed while it was out, when it gets back: "join" (default; the nearest
##                 lair of its own in range takes it in, else it settles), "settle" or "scatter"
##   sight         { reach_days 1.0, every_hours 24, chance 1.0, text: { seen, struck } }: a band of the lair seen at a
##                 stop with a town or market within reach_days (at most once per every_hours), or striking (a raid),
##                 is a "sighting" event at the place it stands. It names the area and the kind, never the lair.
## A band beaten in a fight no longer counts as out (without roam, a lair whose raiders are beaten waits for them for
## ever and never raids again; with roam it is fixed).
##
## Data "heralds": [{ on: event kind or [kinds], major: true (only major ones), min_salience, factions: [...],
##   reach_days (5), max_towns (10), key (a text key for the game), text ("heralds cry: %s", %s = the event's text),
##   days_before (risings only: cry this many days before the rising's start; text_before "%s ... %d") }]
##
## API (also on w.factions): lair_range(place), in_range(lair, place), bands_of(lair); w.factions.roam.weight(f, place).
## Events: lair_strays { lair, band }, lair_rehomed { lair, to, how }, sighting { faction, what (group kind), how ("seen"
##   | "struck"), near (town), count } (never a "lair" or "home" key), herald { about (event id), on (event kind), key,
##   faction } at each town in reach.

## Data-derived caches (not state): factions with a sight block; whether any faction has a hard deadline.
var sighted := {}
var _deadline_any := -1


func _init(world: LifeWorld) -> void:
	super(world)
	for f: String in data.get("factions", {}):
		if data.factions[f].get("roam", {}).has("sight"):
			sighted[f] = true


func ro(f: String) -> Dictionary:
	return w.factions.fdata(f).get("roam", {})


func on(f: String) -> bool:
	return w.factions.fdata(f).has("roam")


func _home_ok(g: Dictionary) -> bool:
	return s.lairs.has(g.home) and s.lairs[g.home].faction == g.faction


# --- Home and range --------------------------------------------------------------------------

## How far a lair's home range goes, in days.
func lair_range(place: String) -> float:
	var l: Dictionary = s.lairs.get(place, {})
	if l.is_empty():
		return 0.0
	var fd: Dictionary = w.factions.fdata(l.faction)
	var r := float(fd.get("raid_range", 4.0))
	var rc: Dictionary = fd.get("roam", {})
	return minf(r, float(rc.range_days)) if rc.has("range_days") else r


func in_range(lair: String, place: String) -> bool:
	return s.lairs.has(lair) and w.map.days(lair, place) <= lair_range(lair)


## The bands of a lair that are out (raiders, prowlers, swarms).
func bands_of(lair: String) -> Array:
	var out: Array = []
	for g: Dictionary in s.groups:
		if g.home == lair and w.factions.lairfolk(g.faction):
			out.append(g)
	return out


## True when raids are drawn by weight/score instead of always the best (site_weights or pick in the data).
func weighs(f: String) -> bool:
	var rc := ro(f)
	return rc.has("site_weights") or rc.has("pick")


## How much a lair faction likes a place (its roam.site_weights; 1.0 without).
func weight(f: String, place: String) -> float:
	var sw: Dictionary = ro(f).get("site_weights", {})
	if sw.is_empty():
		return 1.0
	var keys := {}
	keys[w.map.kind_of(place)] = true
	keys[w.map.biome_of(place)] = true
	keys[w.map.region_of(place)] = true
	for t: Variant in w.map.places.get(place, {}).get("tags", []):
		keys[str(t)] = true
	for l: Dictionary in w.map._adj.get(place, []):
		keys[str(l.get("by", ""))] = true
		if l.has("terrain"):
			keys[str(l.terrain)] = true
	if w.economy.has_market(place):
		keys["market"] = true
	for id: String in w.sites.sites_at(place):
		keys["site"] = true
		for good: String in w.sites.site_data(id).get("produces", {}):
			keys[good] = true
	var total := 0.0
	var hit := false
	for k: String in sw:
		if k != "default" and keys.has(k):
			total += float(sw[k])
			hit = true
	return maxf(0.0, total if hit else float(sw.get("default", 1.0)))


## Picks one of [{ id, score }] (sorted by id first): at random by score, or the best (pick "best").
func pick(f: String, scored: Array) -> String:
	var live: Array = scored.filter(func(x): return float(x.score) > 0.0)
	if live.is_empty():
		return ""
	live.sort_custom(func(a, b): return str(a.id) < str(b.id))
	var rc := ro(f)
	if str(rc.get("pick", "weighted" if rc.has("site_weights") else "best")) == "best":
		var best: Dictionary = live[0]
		for x: Dictionary in live:
			if float(x.score) > float(best.score):
				best = x
		return best.id
	var sum := 0.0
	for x: Dictionary in live:
		sum += float(x.score)
	var r := w.rng.randf() * sum
	for x: Dictionary in live:
		r -= float(x.score)
		if r <= 0.0:
			return x.id
	return live[live.size() - 1].id


## What a band going out of a roaming lair carries: turn_by (an hour) with turn_days, else nothing.
func stamp(f: String) -> Dictionary:
	var days := float(ro(f).get("turn_days", 0.0))
	return { "turn_by": w.hour + int(days * 24.0) } if days > 0.0 else {}


# --- Prowling bands ------------------------------------------------------------------------------

## Once a day per lair with roam (LifeFactions._lairs_daily).
func prowl_daily(place: String, l: Dictionary) -> void:
	var rc := ro(l.faction)
	var chance := float(rc.get("prowl", 0.0))
	if chance <= 0.0 or float(l.hunger) > 0.8 or float(l.members) < 4.0 or float(l.get("prowl", 0.0)) > 0.0:
		return
	if w.rng.randf() >= chance:
		return
	var to := _next_stop(l.faction, place, place, [])
	if to == "":
		return
	var n := float(l.members) * float(rc.get("prowl_share", 0.15))
	var extra := { "members": 0.0, "wait_hours": int(rc.get("linger_hours", 12)) }
	var stops := int(rc.get("stops", 1))
	if stops > 1:
		extra.merge({ "stops_left": stops - 1, "visited": [to] })
	extra.merge(stamp(l.faction))
	var g: Dictionary = w.factions.send(l.faction, "prowlers", place, to, n, "prowl", extra)
	if g.is_empty():
		return
	l.members = float(l.members) - n
	l.prowl = float(l.get("prowl", 0.0)) + n


## A place in the home range to prowl to from here: not home, not a town (of prowl_kinds), not yet visited; drawn by
## site_weights when there are any, else evenly.
func _next_stop(f: String, home: String, from: String, skip: Array) -> String:
	var spots: Array = []
	for near: Dictionary in w.map.within(home, lair_range(home), ro(f).get("prowl_kinds", [])):
		if near.id != home and near.id != from and not s.settlements.has(near.id) and not skip.has(near.id):
			spots.append(near.id)
	if spots.is_empty():
		return ""
	if not ro(f).has("site_weights"):
		return spots[w.rng.randi() % spots.size()]
	var scored := []
	for id: String in spots:
		scored.append({ "id": id, "score": weight(f, id) })
	return pick(f, scored)


## A prowling band reached a stop: finds, then a wait.
func prowl_arrive(g: Dictionary) -> void:
	var finds: Dictionary = ro(g.faction).get("finds", {})
	for good: String in finds:
		g.cargo[good] = float(g.cargo.get(good, 0.0)) + float(finds[good]) * float(g.strength)
	g.wait_until = w.hour + int(g.get("wait_hours", 24))


## A prowling band is done waiting: true when it goes on to a next stop (else it goes home).
func prowl_next(g: Dictionary) -> bool:
	if int(g.get("stops_left", 0)) <= 0 or (g.has("turn_by") and w.hour >= int(g.turn_by)) or not _home_ok(g):
		return false
	var to := _next_stop(g.faction, g.home, g.at, g.get("visited", []))
	if to == "":
		return false
	var way := w.map.route(g.at, to, g.get("route_as", g.faction))
	if way.is_empty():
		return false
	g.stops_left = int(g.stops_left) - 1
	g.visited.append(to)
	g.target = to
	g.path = way.stops.duplicate()
	g.path.pop_front()
	return true


# --- Return deadlines ----------------------------------------------------------------------------

func _return_days(rc: Dictionary) -> float:
	return float(rc.get("return_days", float(rc.get("turn_days", 0.0)) * 2.0))


## Each hour for a band with turn_by, before it moves (LifeFactions.hourly). True: it does nothing else this hour.
func check(g: Dictionary) -> bool:
	if float(g.leg_left) > 0.0:
		return false
	if not g.returning and w.hour >= int(g.turn_by) and g.at != g.home:
		g.wait_until = -1
		w.factions.go_home(g)
		return true
	if g.returning and g.path.is_empty() and g.at != g.home:
		# Waiting out a blocked road: try again.
		var way := w.map.route(g.at, g.home, g.get("route_as", g.faction))
		if not way.is_empty():
			g.path = way.stops.duplicate()
			g.path.pop_front()
		return true
	return false


## LifeFactions.go_home asks first for a band with turn_by: true when there is no way home and it waits.
func home_blocked(g: Dictionary) -> bool:
	if g.at == g.home or not w.map.route(g.at, g.home, g.get("route_as", g.faction)).is_empty():
		return false
	g.returning = true
	g.job = "return"
	g.target = g.home
	g.path = []
	g.wait_until = -1
	return true


## Bands out past their lair's return_days stray (once a day; groups the game has spawned are the game's).
func deadlines() -> void:
	if _deadline_any < 0:
		_deadline_any = 0
		for f: String in data.get("factions", {}):
			if _return_days(data.factions[f].get("roam", {})) > 0.0:
				_deadline_any = 1
	if _deadline_any == 0:
		return
	var late: Array = []
	for g: Dictionary in s.groups:
		if g.shown_by != "" or not w.factions.lairfolk(g.faction) or g.has("warlord") or g.has("rampage"):
			continue
		var days := _return_days(ro(g.faction))
		if days > 0.0 and w.day() - int(g.left_day) > days and float(g.leg_left) <= 0.0:
			late.append(g)
	for g: Dictionary in late:
		var home := str(g.home)
		w.event("lair_strays", str(g.at), "a %s band from %s strays at %s" % [g.faction, home, g.at],
			{ "faction": g.faction, "lair": home, "band": int(g.id), "_because": "deadline" })
		unhome(g)
		if str(ro(g.faction).get("late", "settle")) == "scatter":
			w.factions.remove(g)
		else:
			rehome(g, "late")


## The lair no longer waits for this band (it strayed or was beaten): what it took out is gone from its count.
func unhome(g: Dictionary) -> void:
	if not _home_ok(g):
		return
	var l: Dictionary = s.lairs[str(g.home)]
	if g.kind == "prowlers":
		l.prowl = maxf(0.0, float(l.get("prowl", 0.0)) - float(g.strength))
	else:
		l.out = maxf(0.0, float(l.out) - float(g.get("members", g.strength)))


func _may_settle(f: String, place: String) -> bool:
	var kinds: Array = ro(f).get("settle_kinds", [])
	return not s.settlements.has(place) and not s.lairs.has(place) and (kinds.is_empty() or kinds.has(w.map.kind_of(place)))


## A band with no lair to go back to: joins one of its own in range, or makes a lair where it stands, or scatters.
func rehome(g: Dictionary, why: String) -> void:
	w.factions.remove(g)
	var place := str(g.at)
	var rc := ro(g.faction)
	var how := str(rc.get("homeless", "join")) if why == "homeless" else "settle"
	if how == "scatter":
		w.event("lair_rehomed", place, "the %s band scatters" % g.faction, { "faction": g.faction, "lair": g.home, "to": "", "how": "scatter", "_because": why })
		return
	if how == "join":
		for near: Dictionary in w.map.within(place, float(rc.get("range_days", w.factions.fdata(g.faction).get("raid_range", 4.0)))):
			var l: Dictionary = s.lairs.get(near.id, {})
			if not l.is_empty() and l.faction == g.faction:
				l.members = float(l.members) + float(g.strength)
				for good: String in g.cargo:
					l.stock[good] = float(l.stock.get(good, 0.0)) + float(g.cargo[good])
				w.event("lair_rehomed", near.id, "the %s band joins the lair at %s" % [g.faction, near.id],
					{ "faction": g.faction, "lair": g.home, "to": near.id, "how": "join", "_because": why })
				return
	if _may_settle(g.faction, place):
		w.factions.make_lair(place, g.faction, float(g.strength))
		for good: String in g.cargo:
			s.lairs[place].stock[good] = float(s.lairs[place].stock.get(good, 0.0)) + float(g.cargo[good])
		w.event("lair_rehomed", place, "the %s band makes a new lair at %s" % [g.faction, place],
			{ "faction": g.faction, "lair": g.home, "to": place, "how": "settle", "_because": why })
		return
	var lr: Dictionary = s.lairs.get(place, {})
	if not lr.is_empty() and lr.faction == g.faction:
		lr.members = float(lr.members) + float(g.strength)
		w.event("lair_rehomed", place, "the %s band joins the lair at %s" % [g.faction, place],
			{ "faction": g.faction, "lair": g.home, "to": place, "how": "join", "_because": why })
		return
	w.event("lair_rehomed", place, "the %s band scatters" % g.faction, { "faction": g.faction, "lair": g.home, "to": "", "how": "scatter", "_because": why })


# --- Sightings ---------------------------------------------------------------------------------------

## A band of a faction with roam.sight was seen where it stands (how: "seen" at a stop, "struck" when it raids).
## Rate-limited for "seen". Never at a lair, never naming one.
func seen(g: Dictionary, how := "seen") -> void:
	if g.at == g.home or s.lairs.has(g.at):
		return
	var sc: Dictionary = ro(g.faction).get("sight", {})
	if how == "seen" and g.has("seen_hour") and w.hour - int(g.seen_hour) < int(sc.get("every_hours", 24)):
		return
	var near := ""
	for p: Dictionary in w.map.within(g.at, float(sc.get("reach_days", 1.0))):
		if s.settlements.has(p.id) or w.economy.has_market(p.id):
			near = p.id
			break
	if near == "":
		return   # nobody about to see it
	var chance := float(sc.get("chance", 1.0))
	if chance < 1.0 and w.rng.randf() >= chance:
		return
	g.seen_hour = w.hour
	var tx: Dictionary = sc.get("text", {})
	var text := str(tx.get(how, "%s %s seen near %s" if how == "seen" else "%s %s strike near %s"))
	w.event("sighting", g.at, text % [g.faction, g.kind, near] if text.count("%s") == 3 else text,
		{ "faction": g.faction, "what": g.kind, "how": how, "near": near, "count": int(roundf(float(g.get("members", g.strength)))),
		  "_because": "sighted:" + how })


# --- Heralds ------------------------------------------------------------------------------------------

## Every event (LifeWorld.event, only with data "heralds"): heralds cry the big ones in the towns in reach.
func herald(e: Dictionary) -> void:
	if e.kind == "herald":
		return
	for h: Dictionary in data.heralds:
		if h.has("days_before") or not _matches(h, e):
			continue
		var text := str(h.get("text", "heralds cry: %s"))
		for town: String in _towns(str(e.place), h):
			w.event("herald", town, text % e.text if text.contains("%s") else text,
				{ "about": int(e.id), "on": e.kind, "key": str(h.get("key", "")), "faction": str(e.get("faction", "")),
				  "_because": "herald:" + str(e.kind) })


func _matches(h: Dictionary, e: Dictionary) -> bool:
	var on_k: Variant = h.get("on", "")
	if not (on_k == e.kind if on_k is String else on_k.has(e.kind)):
		return false
	if h.get("major", false) and not e.get("major", false):
		return false
	if h.has("factions") and not h.factions.has(str(e.get("faction", ""))):
		return false
	if h.has("min_salience"):
		var sal := float(e.get("salience", 0.75 if e.get("major", false) else 0.3))
		if sal < float(h.min_salience):
			return false
	return true


## The towns heralds reach from a place ("" = everywhere), nearest first, at most max_towns.
func _towns(place: String, h: Dictionary, regions: Array = []) -> Array:
	var out := []
	var cap := int(h.get("max_towns", 10))
	if place != "" and w.map.places.has(place):
		for p: Dictionary in w.map.within(place, float(h.get("reach_days", 5.0))):
			if s.settlements.has(p.id) and (regions.is_empty() or regions.has(w.map.region_of(p.id))):
				out.append(p.id)
	else:
		var all: Array = s.settlements.keys()
		all.sort()
		for p: String in all:
			if regions.is_empty() or regions.has(w.map.region_of(p)):
				out.append(p)
	return out.slice(0, cap)


## Once a day (LifeFactions.daily, only with data "heralds"): risings heralded days_before their start.
func heralds_daily() -> void:
	for h: Dictionary in data.heralds:
		if not h.has("days_before"):
			continue
		var on_k: Variant = h.get("on", "")
		if not (on_k == "rising_wakes" if on_k is String else on_k.has("rising_wakes")):
			continue
		var n := int(h.days_before)
		for r: Dictionary in data.get("risings", []):
			if h.has("factions") and not h.factions.has(str(r.faction)):
				continue
			if not _starts_in(r, n):
				continue
			var places: Array = r.get("from_places", [])
			var at: String = places[0] if not places.is_empty() else ""
			var text := str(h.get("text_before", "heralds warn: the %s will rise in %d days"))
			var line := text % [r.faction, n] if text.count("%") >= 2 else text
			for town: String in _towns(at, h, r.get("regions", [])):
				w.event("herald", town, line, { "on": "rising_wakes", "rising": str(r.id), "key": str(h.get("key", "")),
					"faction": str(r.faction), "days_before": n, "_because": "herald_before:rising_wakes" })


## True on the one day that is n days before the rising starts.
func _starts_in(r: Dictionary, n: int) -> bool:
	var d := w.day()
	if r.has("start_day"):
		return d + n == int(r.start_day)
	var start := str(r.get("start", ""))
	if start == "" or d + n - 1 < 0:
		return false
	return w.date_string(d + n) >= start and w.date_string(d + n - 1) < start
