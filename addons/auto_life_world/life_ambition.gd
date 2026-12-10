class_name LifeAmbition
extends LifeModule
## Ambition: people act to rise, and the caste system opens and shuts (docs/08-renown-and-scale.md, parts C and D).
##
## Only people who matter act: anyone with a post, or with at least "min_fame" renown. Each has a WAKE DAY (the
## start of part F): most days they do nothing. "energy" (a trait most people have little of, CK3) wakes them more
## often. When they wake they weigh how CONTENT they are with their lord (Three Kingdoms satisfaction):
##   their loyalty trait + what they think of their lord (raised me, passed me over...) + holding a post
##   - their side losing towns - outshining their lord (ambitious people mind that).
## Then, at most one move:
##   seek service   a free (masterless) person with renown takes service with a lord nearby (a masterless fighter finds a lord).
##   betray         keeps a town, very unhappy, little honour: hands the town to the enemy, followers with them.
##                  Famous enough while the caste system is open: keeps it and FOUNDS A NEW FACTION there (the low overthrows the high).
##   defect         unhappy: goes over to an enemy lord with their followers and a retinue of men. With no war on,
##                  they leave service and become masterless.
##   adoption       a low-born person in a high post is adopted into a house of the serving class (a commoner made noble).
## When a lord dies with a weak heir (missing, a child, or far less renowned), the most renowned ambitious commander
## may CLAIM the faction instead (usurp).
## FOLLOWERS are named people of the same side who think more of the leader than of the lord (fought under them,
## family). MOBILITY (0..1) is how open the caste system is: wars and fallen lords open it, peace and laws (a sword hunt)
## shut it. It scales low-born promotion, betrayal, founding and claims.
## HOUSE RENOWN: part of every deed goes to the person's house, and children start with some of it (CK3).
##
## Data "ambition" (nothing happens without it):
##   wake_days: 30, min_fame: 3
##   content: { loyalty, opinion, post, losing, outshine }       weights
##   mobility: { start, min, max, war, peace, lord_dies, laws: { law: change } }   war: rise per day while any war
##             is on; peace: fall per day while none is
##   defect: { below, chance, retinue_per_fame, retinue_max, follow_margin, cooldown_days: 720, welcome: 25 }
##   betray: { below, honor_max, chance }
##   found:  { fame, mobility, chance }
##   claim:  { ambition, fame_ratio, chance }
##   adopt:  { rank, chance, into_class }
##   seek:   { fame, reach }
##   house:  { share, head_start }
##   houses: { house: renown }   renown houses start the world with (a made-up past, an old dynasty)

signal moved(agent_id: String, what: String)


func _cfg() -> Dictionary:
	return data.get("ambition", {})


func on() -> bool:
	return not _cfg().is_empty()


func setup() -> void:
	s.wake = {}
	s.houses = _cfg().get("houses", {}).duplicate()
	s.keepers = {}
	s.founded = {}
	s.mobility = float(_cfg().get("mobility", {}).get("start", 0.5))


# --- Questions ----------------------------------------------------------------------

## How open the caste system is for this faction (0 shut .. 1 wide open): the world's mobility plus its laws.
func mobility_of(f := "") -> float:
	var m: Dictionary = _cfg().get("mobility", {})
	var v := float(s.get("mobility", 0.5))
	for law: String in m.get("laws", {}):
		if f != "" and w.laws.has_law(f, law):
			v += float(m.laws[law])
	return clampf(v, 0.0, 1.0)


## Renown needed for a seat, scaled by how open the caste system is (used by LifeRenown for the low-born).
func low_born_factor(f: String, low_born: float) -> float:
	if not on():
		return low_born
	return 1.0 + (low_born - 1.0) * (1.5 - mobility_of(f))


## Who keeps a town for its owner (a post with "keeps": true), or "".
func keeper(place: String) -> String:
	var id: String = s.get("keepers", {}).get(place, "")
	var a := w.agents.agent(id)
	if a.is_empty() or not w.agents.alive(id) or a.get("post", "") == "" or a.faction != w.factions.owner_of(place):
		return ""
	return id


func house_renown(house: String) -> float:
	return float(s.get("houses", {}).get(house, 0.0))


## 0..1-ish: how content a person is with their lord. Below about 0.3 they think of leaving.
func content(a: Dictionary) -> float:
	var c: Dictionary = _cfg().get("content", {})
	var f: String = a.faction
	var lord := w.agents.lord_of(f)
	var v := float(a.traits.get("loyalty", 0.5)) * float(c.get("loyalty", 1.0))
	if lord != "":
		v += clampf(w.agents.opinion(a.id, lord) / 50.0, -1.0, 1.0) * float(c.get("opinion", 0.5))
		var lf := float(w.agents.agent(lord).fame)
		if float(a.fame) > lf:
			v -= (float(a.fame) - lf) / (float(a.fame) + 10.0) * float(a.traits.get("ambition", 0.5)) * float(c.get("outshine", 0.3))
	if a.get("post", "") != "":
		v += float(c.get("post", 0.15))
	var held := w.factions.settlements_of(f).size()
	var lost := int(_lost().get(f, 0))
	v -= float(c.get("losing", 0.3)) * float(lost) / float(held + lost) if held + lost > 0 else 0.0
	return v


## Why someone is unhappy with their lord, as a code for an event's "_because": the largest of the things that pull
## their contentment down (the same parts as content(), worked out apart so content() itself is unchanged).
func discontent(a: Dictionary) -> String:
	var c: Dictionary = _cfg().get("content", {})
	var f: String = a.faction
	var lord := w.agents.lord_of(f)
	var parts := { "low_loyalty": maxf(0.0, 0.5 - float(a.traits.get("loyalty", 0.5))) * float(c.get("loyalty", 1.0)) }
	if lord != "":
		parts.lord = maxf(0.0, -clampf(w.agents.opinion(a.id, lord) / 50.0, -1.0, 1.0)) * float(c.get("opinion", 0.5))
		var lf := float(w.agents.agent(lord).fame)
		if float(a.fame) > lf:
			parts.outshone = (float(a.fame) - lf) / (float(a.fame) + 10.0) * float(a.traits.get("ambition", 0.5)) * float(c.get("outshine", 0.3))
	var held := w.factions.settlements_of(f).size()
	var lost := int(_lost().get(f, 0))
	if held + lost > 0:
		parts.side_losing = float(c.get("losing", 0.3)) * float(lost) / float(held + lost)
	var top := "low_loyalty"
	for k: String in parts:
		if float(parts[k]) > float(parts[top]):
			top = k
	return top


var _lost_day := -1
var _lost_cache := {}


## Towns each faction lost in the last 180 days (worked out once a day).
func _lost() -> Dictionary:
	if _lost_day != w.day():
		_lost_day = w.day()
		_lost_cache = {}
		for e: Dictionary in s.events:
			if e.kind == "town_taken" and w.day() - int(e.get("day", 0)) <= 180:
				_lost_cache[e.get("from", "")] = int(_lost_cache.get(e.get("from", ""), 0)) + 1
	return _lost_cache


# --- The day ------------------------------------------------------------------------

func daily() -> void:
	if not on():
		return
	if not s.has("wake"):
		setup()
	_mobility_daily()
	var day := w.day()
	var base := float(_cfg().get("wake_days", 30))
	if not _due_built:
		_due = {}
		for id: String in s.wake:
			_put(id, int(s.wake[id]))
		_due_built = true
		# The first day of a world scans; after a load, only on the usual scan day (or the future would change).
		if day == 0 or day % 7 == 1:
			_scan(day, base)
	elif day % 7 == 1:
		_scan(day, base)
	# Only the people whose wake day it is (step 4: most people do nothing on most days).
	# Each person once, in one fixed order, so a loaded world (which rebuilds this list from s.wake) acts exactly as
	# the running one did (the running list was in the order people were scheduled, and could hold someone twice).
	var today: Array = []
	for id: String in _due.get(day, []):
		if not today.has(id):
			today.append(id)
	today.sort()
	_due.erase(day)
	for id: String in today:
		var a := w.agents.agent(id)
		if a.is_empty() or a.state in ["dead", "faded"] or int(s.wake.get(id, -1)) != day:
			continue
		if not _eligible(a):
			s.wake.erase(id)
			continue
		if a.state != "idle":
			_schedule(id, day + w.rng.randi_range(1, 7))
			continue
		_schedule(id, day + maxi(1, int(base / (0.5 + float(a.traits.energy)) * w.rng.randf_range(0.5, 1.5))))
		act(a)


## Wake days by day (rebuilt from s.wake after a load), so a day only looks at who wakes on it.
var _due := {}
var _due_built := false


func loaded() -> void:
	_due_built = false


func _put(id: String, day: int) -> void:
	if not _due.has(day):
		_due[day] = []
	_due[day].append(id)


func _schedule(id: String, day: int) -> void:
	s.wake[id] = day
	_put(id, day)


func _eligible(a: Dictionary) -> bool:
	return not (a.role in ["child", "lord"]) and (a.get("post", "") != "" or float(a.fame) >= float(_cfg().get("min_fame", 3.0)))


## Once a week: people who have come to matter get their first wake day.
func _scan(day: int, base: float) -> void:
	for a: Dictionary in s.agents.values():
		if s.wake.has(a.id) or a.state in ["dead", "faded"] or not _eligible(a):
			continue
		if not a.traits.has("energy"):
			a.traits.energy = snappedf(pow(w.rng.randf(), 2.0), 0.01)
		_schedule(a.id, day + w.rng.randi_range(1, int(base)))


func _mobility_daily() -> void:
	var m: Dictionary = _cfg().get("mobility", {})
	var v := float(s.mobility)
	if s.wars.is_empty():
		v -= float(m.get("peace", 0.0005))
	else:
		v += float(m.get("war", 0.0003))
	s.mobility = clampf(v, float(m.get("min", 0.1)), float(m.get("max", 0.9)))


## One decision (the game can call this for someone it wants to act now).
func act(a: Dictionary) -> void:
	var f: String = a.faction
	if w.factions.kind(f) != "kingdom":
		# Only free people (masterless, adventurers) look for a lord; monsters and outlaws don't.
		if w.factions.kind(f) == "free" or f == "":
			_seek_service(a)
		return
	if not s.factions.get(f, {}).get("alive", false):
		return
	# Someone who just changed sides doesn't change again soon (they'd be trusted by nobody).
	if w.day() - int(a.get("moved_day", -99999)) < int(_cfg().get("defect", {}).get("cooldown_days", 720)):
		_maybe_adopt(a, mobility_of(f))
		return
	var c := content(a)
	var mob := mobility_of(f)
	var b: Dictionary = _cfg().get("betray", {})
	var d: Dictionary = _cfg().get("defect", {})
	var t: Dictionary = a.traits
	var town := ""
	for p: String in s.keepers:
		if s.keepers[p] == a.id and keeper(p) == a.id:
			town = p
	if town != "" and c < float(b.get("below", 0.2)) and w.factions.at_war(f) and float(t.get("honor", 0.5)) <= float(b.get("honor_max", 0.4)) \
			and w.rng.randf() < float(b.get("chance", 0.4)) * float(t.get("ambition", 0.5)) * (0.5 + mob):
		var fo: Dictionary = _cfg().get("found", {})
		if float(a.fame) >= float(fo.get("fame", 80.0)) * w.lineage.found_factor(a, town) and mob >= float(fo.get("mobility", 0.5)) and w.rng.randf() < float(fo.get("chance", 0.5)):
			found(a, town)
		else:
			betray(a, town)
		return
	if c < float(d.get("below", 0.3)) and w.rng.randf() < float(d.get("chance", 0.5)) * (1.0 - float(t.get("loyalty", 0.5))):
		defect(a)
		return
	_maybe_adopt(a, mob)


# --- Moves --------------------------------------------------------------------------

func _seek_service(a: Dictionary) -> void:
	var sk: Dictionary = _cfg().get("seek", {})
	if float(a.fame) < float(sk.get("fame", 5.0)) or a.role in ["merchant"]:
		return
	var best := ""
	var best_d := INF
	for near: Dictionary in [{ "id": a.at, "days": 0.0 }] + w.map.within(a.at, float(sk.get("reach", 3.0))):
		var o := w.factions.owner_of(near.id)
		if o != "" and w.factions.kind(o) == "kingdom" and s.factions[o].alive and float(near.days) < best_d \
				and w.allows("join", { "agent": a.id, "from": a.faction, "to": o }):
			best = o
			best_d = float(near.days)
	if best == "":
		return
	var old: String = a.faction
	_leave(a, best)
	var cls := w.people._master_for(a.get("class", ""))
	if cls != "":
		w.people._set_class(a, cls)
	a.soldier = true
	var lord := w.agents.lord_of(best)
	if lord != "":
		w.agents.add_opinion(lord, a.id, 10.0, "took service with me", 720)
		w.agents.add_opinion(a.id, lord, 15.0, "took me in", 1800)
	w.event("takes_service", a.at, "%s takes service with %s" % [a.get("name", a.id), best], { "agent": a.id, "faction": best, "from": old })
	moved.emit(a.id, "seek_service")


## The people who would follow this person out: their side's named people who think more of them than of the lord,
## and their grown family.
func followers(a: Dictionary) -> Array:
	var f: String = a.faction
	var lord := w.agents.lord_of(f)
	var margin := float(_cfg().get("defect", {}).get("follow_margin", 10.0))
	var out := []
	for b: Dictionary in s.agents.values():
		if b.id == a.id or b.faction != f or not w.agents.alive(b.id) or b.role in ["lord", "child"] or b.state == "away":
			continue
		var family: bool = b.id == a.get("spouse", "") or a.get("children", []).has(b.id)
		var fond := w.agents.opinion(b.id, a.id) - (w.agents.opinion(b.id, lord) if lord != "" else 0.0)
		if family or (fond > margin and float(b.traits.get("loyalty", 0.5)) < 0.7):
			out.append(b)
	return out


## Men who go with them: a share of the faction's pool, by renown and followers.
func _retinue(a: Dictionary, f: String, n_followers: int) -> float:
	var d: Dictionary = _cfg().get("defect", {})
	var pool := float(s.factions[f].pool)
	var men := minf(pool * float(d.get("retinue_max", 0.2)), (float(a.fame) + n_followers * 5.0) * float(d.get("retinue_per_fame", 2.0)))
	s.factions[f].pool = pool - men
	return men


func defect(a: Dictionary) -> void:
	var f: String = a.faction
	if not w.allows("defect", { "agent": a.id, "from": f }):
		return
	var to := ""
	var best := -1.0
	for e: String in w.factions.enemies_of(f):
		if w.factions.kind(e) != "kingdom" or not s.factions[e].alive:
			continue
		if not w.allows("join", { "agent": a.id, "from": f, "to": e }):
			continue   # a gate says they would never serve that side
		var strength := float(s.factions[e].pool) * w.factions.might(e)
		if strength > best:
			best = strength
			to = e
	var lord := w.agents.lord_of(f)
	var fol := followers(a)
	if to == "":
		# No enemy to go to: leave service, masterless.
		_leave(a, "free" if not s.factions.has("free") else "free")
		var cd: Dictionary = data.get("people", {}).get("classes", {}).get(a.get("class", ""), {})
		if cd.has("unemployed_to"):
			w.people._set_class(a, cd.unemployed_to)
		w.event("leaves_service", a.at, "%s leaves the service of %s" % [a.get("name", a.id), f], { "agent": a.id, "from": f,
			"_because": "discontent:" + discontent(a) })
		moved.emit(a.id, "leave")
		return
	var men := _retinue(a, f, fol.size())
	s.factions[to].pool = float(s.factions[to].pool) + men
	for b: Dictionary in [a] + fol:
		_leave(b, to)
	if lord != "":
		w.agents.add_opinion(lord, a.id, -60.0, "went over to %s" % to, 3650)
	var new_lord := w.agents.lord_of(to)
	if new_lord != "":
		w.agents.add_opinion(new_lord, a.id, 15.0 + float(a.fame) / 2.0, "came over to us", 1800)
	w.event("defects", a.at, "%s goes over from %s to %s with %d followers and %d men" % [a.get("name", a.id), f, to, fol.size(), int(men)],
		{ "agent": a.id, "from": f, "faction": to, "followers": fol.size(), "men": men, "major": float(a.fame) >= 12.0 or fol.size() >= 3,
		"_because": "discontent:" + discontent(a) })
	moved.emit(a.id, "defect")


func betray(a: Dictionary, town: String) -> void:
	var f: String = a.faction
	var to := ""
	var best := INF
	for e: String in w.factions.enemies_of(f):
		if w.factions.kind(e) != "kingdom" or not s.factions[e].alive:
			continue
		for p: String in w.factions.settlements_of(e):
			var dd := w.map.days(town, p)
			if dd < best:
				best = dd
				to = e
	if to == "":
		defect(a)
		return
	if not w.allows("defect", { "agent": a.id, "from": f, "town": town, "to": to }):
		return
	var fol := followers(a)
	var men := _retinue(a, f, fol.size())
	s.factions[to].pool = float(s.factions[to].pool) + men
	for b: Dictionary in [a] + fol:
		_leave(b, to)
	w.factions.change_owner(town, to, "betrayal", a.id)
	a.betrayed = int(a.get("betrayed", 0)) + 1
	var lord := w.agents.lord_of(f)
	if lord != "":
		w.agents.add_opinion(lord, a.id, -100.0, "betrayed %s" % town, 7300)
	w.agents.remember(a, "gave %s to %s" % [town, to])
	moved.emit(a.id, "betray")


## The low overthrows the high: keeps the town and starts a faction of their own there, at war with the old lord.
func found(a: Dictionary, town: String) -> String:
	var f: String = a.faction
	if not w.allows("found", { "agent": a.id, "from": f, "town": town }):
		return ""
	var house: String = a.get("house", a.get("name", a.id).split(" ")[0])
	var id := "house_%s_%d" % [house.to_lower().replace(" ", "_"), w.new_id()]
	# Founding starts a war with the old lord: if that war may not happen, neither does the founding.
	if not w.allows("war", { "a": id, "b": f }):
		return ""
	var fd: Dictionary = w.factions.fdata(f).duplicate(true)
	for k in ["laws", "refuses", "rivals", "plan", "seeks_relics", "neutral"]:
		fd.erase(k)
	fd.lord = a.id
	fd.seat = town
	fd.parent = f
	fd.founded_by = a.id
	fd.house = house
	s.founded[id] = fd
	var fol := followers(a)
	s.factions[id] = { "pool": 0.0, "money": 0.0, "alive": true }
	s.factions[id].pool = _retinue(a, f, fol.size())
	for b: Dictionary in fol:
		_leave(b, id)
	_leave(a, id)
	a.role = "lord"
	a.heir = ""
	a.founded = id
	w.history.set_lord(id, a.id, "founded")
	w.factions.change_owner(town, id, "rising", a.id)
	w.factions.declare_war(id, f, "founded")
	var lord := w.agents.lord_of(f)
	if lord != "":
		w.agents.add_opinion(lord, a.id, -100.0, "rose against me at %s" % town, 7300)
	s.mobility = minf(1.0, float(s.mobility) + float(_cfg().get("mobility", {}).get("lord_dies", 0.05)))
	w.event("founds", town, "%s takes %s for themself and founds a house of their own" % [a.get("name", a.id), town],
		{ "agent": a.id, "faction": id, "from": f, "major": true, "_because": "ambition" })
	moved.emit(a.id, "found")
	return id


func _leave(b: Dictionary, to: String) -> void:
	var was: String = b.faction
	if b.get("post", "") != "":
		w.renown._clear_post(b)
	b.post_of = ""
	b.faction = to
	b.moved_day = w.day()
	w.agents.note(b)
	if was != to and w.factions.kind(to) == "kingdom":
		b.sides = int(b.get("sides", 0)) + 1
	if was != to:
		w.seals.revoke(b, was, "went over to %s" % to)
	w.agents.remember(b, "left %s for %s" % [was, to])
	# The new lord welcomes them, and they owe the new lord for it.
	var lord := w.agents.lord_of(to)
	if lord != "" and lord != b.id:
		w.agents.add_opinion(b.id, lord, float(_cfg().get("defect", {}).get("welcome", 25.0)), "took me in", 1800)


func _maybe_adopt(a: Dictionary, mob: float) -> void:
	var ad: Dictionary = _cfg().get("adopt", {})
	var into: String = ad.get("into_class", "")
	if ad.is_empty() or into == "" or a.get("class", "") == into or int(a.get("rank", 0)) < int(ad.get("rank", 2)):
		return
	if w.rng.randf() > float(ad.get("chance", 0.3)) * mob * 2.0:
		return
	# A house of the serving class in the same faction takes them in: the most renowned one.
	var house := ""
	for b: Dictionary in s.agents.values():
		if b.faction == a.faction and b.get("class", "") == into and w.agents.alive(b.id) and b.get("house", "") != "" \
				and b.house != a.get("house", "") and b.house != a.get("name", "").split(" ")[0] and (house == "" or house_renown(b.house) > house_renown(house)):
			house = b.house
	if house == "":
		return
	var was: String = a.get("house", "")
	if was == "":
		was = a.get("name", a.id).split(" ")[0]
	a.house = house
	w.people._set_class(a, into)
	var given: String = a.get("name", a.id).split(" ")[-1]
	a.name = "%s %s" % [house, given]
	a.adopted = true
	w.agents.remember(a, "adopted into house %s" % house)
	w.event("adopted", a.at, "%s (born %s) is adopted into house %s" % [a.name, was, house],
		{ "agent": a.id, "house": house, "was": was, "major": true })
	moved.emit(a.id, "adopted")


## A lord of f died. Returns someone who takes the faction instead of the heir, or "".
func claim(f: String, heir: String) -> String:
	if not on():
		return ""
	var cl: Dictionary = _cfg().get("claim", {})
	s.mobility = minf(1.0, float(s.mobility) + float(_cfg().get("mobility", {}).get("lord_dies", 0.05)))
	var h := w.agents.agent(heir)
	var heir_fame := 0.0 if h.is_empty() or not w.agents.alive(heir) else float(h.fame)
	var heir_young: bool = not h.is_empty() and w.history.year() - int(h.get("born", 0)) < 16
	var best := {}
	var best_v := 0.0
	for a: Dictionary in w.renown.members(f):
		if not w.renown._commands(f, a) or float(a.traits.get("ambition", 0.5)) < float(cl.get("ambition", 0.6)):
			continue
		# Blood (data "lineage"): a line that held a realm, above all this one, weighs with renown.
		var v := float(a.fame) * w.lineage.usurp_factor(a, f)
		if best.is_empty() or v > best_v:
			best = a
			best_v = v
	if best.is_empty():
		return ""
	var weak := h.is_empty() or heir_young or best_v >= maxf(1.0, heir_fame) * float(cl.get("fame_ratio", 2.0))
	if not weak or w.rng.randf() > float(cl.get("chance", 0.5)) * mobility_of(f) * 2.0:
		return ""
	w.renown._clear_post(best)
	best.role = "lord"
	best.post_of = ""
	best.usurped = true
	w.agents.remember(best, "took %s for themself" % f)
	w.event("usurps", best.at, "%s takes the lordship of %s over the heir" % [best.get("name", best.id), f],
		{ "agent": best.id, "faction": f, "heir": heir, "major": true,
		"_because": "weak_heir:" + ("none" if h.is_empty() else ("young" if heir_young else "less_renowned")) })
	moved.emit(best.id, "claim")
	return best.id


# --- Hooks from other parts ---------------------------------------------------------

## A deed's share for the person's house.
func house_gain(a: Dictionary, v: float) -> void:
	if not on() or a.get("house", "") == "":
		return
	s.houses[a.house] = house_renown(a.house) + v * float(_cfg().get("house", {}).get("share", 0.25))


## A child is born into a house: a head start from its renown.
func born(child: Dictionary) -> void:
	if not on():
		return
	child.fame = float(child.fame) + house_renown(child.get("house", "")) * float(_cfg().get("house", {}).get("head_start", 0.1))


## A post was given: the person thinks better of the lord who raised them, and a keeping post gets a town.
func on_post(a: Dictionary, f: String, p: Dictionary) -> void:
	if not on():
		return
	var lord := w.agents.lord_of(f)
	if lord != "":
		w.agents.add_opinion(a.id, lord, 20.0, "raised me to %s" % a.title, 1800)
		w.agents.add_opinion(lord, a.id, 10.0, "I raised them", 1800)
	if p.get("keeps", false):
		var pick := ""
		for t: String in w.factions.settlements_of(f):
			if keeper(t) == "" and (pick == "" or t == a.home):
				pick = t
		# Blood (data "lineage"): the town their line held, if it has no keeper.
		var seat := w.lineage.seat_for(a, w.factions.settlements_of(f))
		if seat != "":
			pick = seat
		if pick != "":
			s.keepers[pick] = a.id
			w.agents.remember(a, "keeps %s" % pick)
			if seat != "":
				w.lineage.seated(a, seat)


## Someone eligible was passed over for a seat.
func passed_over(a: Dictionary, f: String, title: String) -> void:
	if not on():
		return
	var lord := w.agents.lord_of(f)
	if lord != "":
		w.agents.add_opinion(a.id, lord, -15.0, "passed over for %s" % title, 1080)


## A standout fought under a commander.
func fought_under(a: Dictionary, commander: String) -> void:
	if on() and commander != "" and commander != a.id:
		w.agents.add_opinion(a.id, commander, 8.0, "fought under them", 1800)
