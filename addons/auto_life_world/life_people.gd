class_name LifePeople
extends LifeModule
## Ordinary people: every settlement's population as classes (data "people.classes"), and a few of them promoted to
## named people when something needs an actor (the Dwarf Fortress rule: most people are numbers, only notable ones
## get a record). Songs of Syx style needs: each class is happy or not from food, safety, work and the laws, and that
## drives growth, people moving away, crime and unrest.
##
## Each town is looked at once every "every_days" (towns are spread across the days, so the cost is even).
##   happiness   per class: weighted food (the staple's price), safety (unrest, ruin, siege), work (a class that
##               "serves" needs an owner that is a kingdom), plus the owner's laws. Moves part of the way each look.
##   growth      happy classes grow, unhappy ones shrink; very unhappy ones move to a happier town nearby.
##   masterless  when a town changes hands, part of a class that "serves" loses its master ("unemployed_to").
##   crime       from unhappy, crime-prone classes against the guards and the laws. High crime raises unrest
##               and, where a masterless class with a "band" has grown, a band leaves to make a lair.
##   notables    named people promoted from the classes (data "notables"): they marry, have children (a house,
##               so a lineage), age and die (LifeHistory), inherit, and act on their wants each look:
##               the masterless seek a master, take contract work or join a band; the desperate turn outlaw or
##               leave; people of a banned class flee to a town that allows them.
##
## Data "people": { every_days, per_size, per_man, staple, classes: { id: { share, crime, growth, serves,
##   unemployed_to, band: { faction, kind, at, size }, banned_by, weights } }, notables: { per_town, max, chance,
##   marry, child, adult_age, death, death_child (per year), roles: { class: role }, gang_faction } }
## At the "max", the least remembered named person fades back into the crowd (state "faded") to make room.

const LOOK_KEYS := ["food", "safety", "work"]


func _cfg() -> Dictionary:
	return data.get("people", {})


func _classes() -> Dictionary:
	return _cfg().get("classes", {})


func setup() -> void:
	s.people = {}
	s.notables = {}
	s.people_next = 1
	if _classes().is_empty():
		return
	for p: String in data.get("settlements", {}):
		var sd: Dictionary = data.settlements[p]
		var total := float(sd.get("pop", float(sd.get("size", 1.0)) * float(_cfg().get("per_size", 2000))))
		var pop := {}
		var happy := {}
		for c: String in _classes():
			pop[c] = total * float(_classes()[c].get("share", 0.0))
			happy[c] = 0.6
		s.people[p] = { "pop": pop, "happy": happy, "crime": 0.1, "owner_seen": s.settlements[p].owner, "last_crime": -999 }
		s.notables[p] = []


# --- Questions --------------------------------------------------------------------

func total(place: String) -> float:
	var sum := 0.0
	for c: String in s.people.get(place, {}).get("pop", {}):
		sum += float(s.people[place].pop[c])
	return sum


func count(place: String, cls: String) -> float:
	return float(s.people.get(place, {}).get("pop", {}).get(cls, 0.0))


func happiness(place: String, cls := "") -> float:
	var pp: Dictionary = s.people.get(place, {})
	if pp.is_empty():
		return 0.5
	if cls != "":
		return float(pp.happy.get(cls, 0.5))
	var sum := 0.0
	var n := 0.0
	for c: String in pp.pop:
		sum += float(pp.happy[c]) * float(pp.pop[c])
		n += float(pp.pop[c])
	return sum / maxf(1.0, n)


func crime(place: String) -> float:
	return float(s.people.get(place, {}).get("crime", 0.0))


func class_total(cls: String) -> float:
	var sum := 0.0
	for p: String in s.people:
		sum += count(p, cls)
	return sum


func notables_at(place: String) -> Array:
	return s.notables.get(place, []).filter(func(id): return w.agents.alive(id))


# --- The look ----------------------------------------------------------------------

func daily() -> void:
	if _classes().is_empty():
		return
	var every := maxi(1, int(_cfg().get("every_days", 7)))
	var i := 0
	for p: String in s.people:
		if (i + w.day()) % every == 0:
			_look(p, every)
		i += 1


func _look(p: String, every: int) -> void:
	var pp: Dictionary = s.people[p]
	var st: Dictionary = s.settlements[p]
	var owner: String = st.owner
	var dt := every / 365.0
	_owner_change(p, pp, st)
	var food := _food(p)
	var safety := clampf(1.0 - float(st.unrest) * 0.6 - (0.5 if w.factions.is_ruined(p) else 0.0) - (0.4 if st.get("besieged_by", "") != "" else 0.0), 0.0, 1.0)
	var served: bool = w.factions.kind(owner) == "kingdom" and s.factions.get(owner, {}).get("alive", false)
	var mean_sum := 0.0
	var mean_n := 0.0
	for c: String in pp.pop:
		var cd: Dictionary = _classes()[c]
		var looks := { "food": food, "safety": safety, "work": 1.0 if (served or not cd.get("serves", false)) else 0.1 }
		var weights: Dictionary = cd.get("weights", { "food": 0.5, "safety": 0.3, "work": 0.2 })
		var target := 0.0
		var wsum := 0.0
		for k: String in weights:
			target += float(looks.get(k, 0.5)) * float(weights[k])
			wsum += float(weights[k])
		target = target / maxf(0.01, wsum) + w.laws.happy_delta(owner, c)
		if cd.has("banned_by") and w.laws.has_ban(owner, cd.banned_by):
			target -= 0.4
		pp.happy[c] = lerpf(float(pp.happy[c]), clampf(target, 0.0, 1.0), 0.3)
		var h := float(pp.happy[c])
		var n := float(pp.pop[c])
		pp.pop[c] = maxf(0.0, n * (1.0 + float(cd.get("growth", 0.01)) * (h - 0.4) * 2.0 * dt))
		if h < 0.3 and n > 20.0:
			_move_away(p, c, n * 0.03)
		mean_sum += h * n
		mean_n += n
	_flows(p, pp, owner)
	var mean := mean_sum / maxf(1.0, mean_n)
	st.unrest = clampf(float(st.unrest) + (0.45 - mean) * 0.04 + w.laws.value(owner, "unrest") * every / 7.0, 0.0, 1.0)
	_crime(p, pp, st, owner)
	_notables(p, every)
	w.items.look(p, every)


## The staple's price against its normal price (no market or no staple: fairly fed).
func _food(p: String) -> float:
	var staple: String = _cfg().get("staple", "")
	if staple == "" or not w.economy.has_market(p) or not s.markets[p].price.has(staple):
		return 0.7
	return clampf(w.economy.base_price(staple) / maxf(0.01, w.economy.price(p, staple)), 0.0, 1.0)


## The town changed hands since the last look: part of every class that served the old master is left masterless.
func _owner_change(p: String, pp: Dictionary, st: Dictionary) -> void:
	if pp.owner_seen == st.owner:
		return
	pp.owner_seen = st.owner
	for c: String in pp.pop:
		var cd: Dictionary = _classes()[c]
		var to: String = cd.get("unemployed_to", "")
		if not cd.get("serves", false) or to == "" or not pp.pop.has(to):
			continue
		var lost := float(pp.pop[c]) * float(cd.get("lost_on_conquest", 0.4))
		pp.pop[c] = float(pp.pop[c]) - lost
		pp.pop[to] = float(pp.pop[to]) + lost
		if lost >= 10.0:
			w.event("masterless", p, "%d %s of %s are left without a master" % [int(lost), c, p], { "class": c, "count": lost })
	for id: String in notables_at(p):
		var a := w.agents.agent(id)
		if _classes().get(a.get("class", ""), {}).get("serves", false) and a.faction != st.owner:
			_set_class(a, _classes()[a["class"]].get("unemployed_to", a["class"]))
			a.faction = "free"
			w.agents.remember(a, "lost a master when %s fell" % p)


## Unhappy people leave for the happiest town in reach that will have them.
func _move_away(p: String, c: String, n: float) -> void:
	var best := ""
	var best_h := happiness(p, c) + 0.1
	for near: Dictionary in w.map.within(p, float(_cfg().get("move_reach", 3.0))):
		if near.id != p and s.people.has(near.id) and happiness(near.id, c) > best_h:
			best = near.id
			best_h = happiness(near.id, c)
	if best == "":
		return
	s.people[p].pop[c] = float(s.people[p].pop[c]) - n
	s.people[best].pop[c] = float(s.people[best].pop[c]) + n


## Laws move people between classes ({ from: { to: share per week } }).
func _flows(p: String, pp: Dictionary, owner: String) -> void:
	var flows := w.laws.flows(owner)
	for from: String in flows:
		if not pp.pop.has(from):
			continue
		for to: String in flows[from]:
			if not pp.pop.has(to):
				continue
			var n := float(pp.pop[from]) * float(flows[from][to])
			pp.pop[from] = float(pp.pop[from]) - n
			pp.pop[to] = float(pp.pop[to]) + n


func _crime(p: String, pp: Dictionary, st: Dictionary, owner: String) -> void:
	var tot := total(p)
	if tot <= 0.0:
		return
	var prone := 0.0
	for c: String in pp.pop:
		prone += float(pp.pop[c]) / tot * float(_classes()[c].get("crime", 0.5)) * (1.0 - float(pp.happy[c]))
	var watch := clampf(float(st.guards) * float(_cfg().get("per_man", 20)) / tot * 5.0, 0.0, 1.0)
	var target := prone * w.laws.value(owner, "crime", 1.0) / (0.5 + watch)
	pp.crime = lerpf(float(pp.crime), clampf(target, 0.0, 1.0), 0.3)
	st.unrest = minf(1.0, float(st.unrest) + float(pp.crime) * 0.01)
	var cr := float(pp.crime)
	if cr > 0.3 and w.day() - int(pp.last_crime) >= int(_cfg().get("crime_news_days", 30)):
		pp.last_crime = w.day()
		var kinds: Array = _cfg().get("crime_kinds", ["crime"])
		w.event("crime", p, "%s spreads in %s" % [kinds[w.rng.randi() % kinds.size()], p], { "crime": cr })
	# A masterless class that has grown big, in a lawless town, sends out a band that makes a lair.
	for c: String in pp.pop:
		var band: Dictionary = _classes()[c].get("band", {})
		if band.is_empty() or cr < float(band.get("crime", 0.25)) or float(pp.pop[c]) < float(band.get("at", 300)):
			continue
		var to := _wild_near(p)
		if to == "":
			continue
		var people := float(pp.pop[c]) * float(band.get("share", 0.5))
		var strength := people / float(_cfg().get("per_man", 20))
		pp.pop[c] = float(pp.pop[c]) - people
		w.factions.send(band.faction, band.get("kind", "band"), p, to, strength, "settle")
		var leader := promote(p, c, band.faction)
		w.event("band_formed", p, "%s leads %d %s out of %s to %s" % [leader.get("name", "someone"), int(people), c, p, to],
			{ "faction": band.faction, "agent": leader.get("id", ""), "class": c })


func _wild_near(p: String) -> String:
	for near: Dictionary in w.map.within(p, float(_cfg().get("band_reach", 3.0)), _cfg().get("band_kinds", ["wild", "fort", "lair"])):
		if near.id != p and not s.settlements.has(near.id) and not s.lairs.has(near.id):
			return near.id
	return ""


# --- Named people (notables) -------------------------------------------------------

func _ncfg() -> Dictionary:
	return _cfg().get("notables", {})


## Makes a named person out of a town's class (someone the world needs to name). Returns the agent ({} at the cap).
func promote(p: String, cls: String, faction := "", house := "", born := -1) -> Dictionary:
	if s.notables.values().reduce(func(acc, l): return acc + l.size(), 0) >= int(_ncfg().get("max", 300)) and not _make_room():
		return {}
	# Recast before create (research report #8): someone of this place who faded back into the crowd may be the one
	# who is needed again, so a face players knew comes back instead of a stranger (data "notables.recast").
	var rc: Dictionary = _ncfg().get("recast", {})
	if not rc.is_empty() and house == "" and w.rng.randf() < float(rc.get("chance", 0.5)):
		var back := _recast(p, cls)
		if not back.is_empty():
			return back
	var gender := "female" if w.rng.randf() < 0.5 else "male"
	var custom := w.name_for({ "gender": gender, "place": p, "class": cls, "faction": faction, "house": house }) if w.namer.is_valid() else ""
	var nm := custom if custom != "" else w.random_name(gender, { "place": p, "faction": faction })
	var surname := nm.split(" ")[0] if nm != "" else "PLACEHOLDER"
	if house != "" and nm != "" and custom == "" and nm.contains(" "):
		nm = "%s %s" % [house, nm.split(" ")[1]]
	var id := "person_%d" % int(s.people_next)
	s.people_next = int(s.people_next) + 1
	var role: String = _ncfg().get("roles", {}).get(cls, "commoner")
	var a := w.agents.add_agent({ "id": id, "name": nm if nm != "" else "PLACEHOLDER %s" % id, "role": role, "class": cls,
		"faction": faction if faction != "" else (s.settlements[p].owner if _classes().get(cls, {}).get("serves", false) else "free"),
		"home": p, "gender": gender, "house": house if house != "" else surname, "spouse": "", "children": [], "parents": [],
		"born": born if born >= 0 else w.history.year() - w.rng.randi_range(16, 45), "money": 20.0, "power": float(_classes().get(cls, {}).get("power", 3.0)) })
	if house == "":
		w.lineage.on_promote(a)   # of an old house's blood, maybe (data "lineage")
	s.notables[p].append(id)
	return a


## People of each place who faded back into the crowd: place -> { id: true }. Built from the saved state when first
## needed and kept up to date on every fade and return; the pick from it does not depend on its order.
var _faded := {}
var _faded_built := false


func loaded() -> void:
	_faded_built = false
	_faded = {}


func _faded_index() -> void:
	if _faded_built:
		return
	_faded_built = true
	_faded = {}
	for a: Dictionary in s.agents.values():
		if a.state == "faded" and s.notables.has(str(a.get("home", ""))):
			note_faded(a)


func note_faded(a: Dictionary) -> void:
	if not _faded_built:
		return
	var p := str(a.get("home", ""))
	if not _faded.has(p):
		_faded[p] = {}
	_faded[p][a.id] = true


## Brings back the best-remembered faded person of this place (and class): most renowned, then most remembered, then
## the lowest id, so the pick is the same in a loaded world.
func _recast(p: String, cls: String) -> Dictionary:
	_faded_index()
	var best := {}
	for id: String in _faded.get(p, {}):
		var a: Dictionary = s.agents.get(id, {})
		if a.is_empty() or a.state != "faded" or (cls != "" and str(a.get("class", "")) != cls):
			continue
		if best.is_empty() or _better(a, best):
			best = a
	if best.is_empty():
		return {}
	_faded[p].erase(best.id)
	best.state = "idle"
	best.at = p
	s.notables[p].append(best.id)
	w.agents.note(best)
	w.agents.remember(best, "comes back to notice")
	return best


## Most renowned first, then most remembered, then the lower id.
func _better(a: Dictionary, b: Dictionary) -> bool:
	var fa := float(a.get("fame", 0.0))
	var fb := float(b.get("fame", 0.0))
	if fa != fb:
		return fa > fb
	var ma: int = a.get("memory", []).size()
	var mb: int = b.get("memory", []).size()
	if ma != mb:
		return ma > mb
	return str(a.id) < str(b.id)


## At the cap: the least remembered named person (no spouse, children, fame or items; the oldest of them) fades
## back into the crowd, so new people can be named (Dwarf Fortress culls minor figures the same way).
func _make_room() -> bool:
	# The candidates are worked out at most once a day, oldest first (a full search for every new person was the
	# biggest cost at tens of thousands of people); each is checked again when its turn comes.
	var day := int(s.hour) / 24
	if _fade_day != day or _fade_list.is_empty():
		_fade_day = day
		_fade_list = []
		for p: String in s.notables:
			for id: String in s.notables[p]:
				var a: Dictionary = s.agents.get(id, {})
				if _can_fade(a):
					_fade_list.append(a)
		_fade_list.sort_custom(func(x, y): return int(x.born) < int(y.born))
		_fade_list.reverse()
	while not _fade_list.is_empty():
		var pick: Dictionary = _fade_list.pop_back()
		if not _can_fade(pick):
			continue
		pick.state = "faded"
		s.notables[pick.home].erase(pick.id)
		note_faded(pick)
		return true
	return false


var _fade_day := -1
var _fade_list: Array = []


func _can_fade(a: Dictionary) -> bool:
	return not a.is_empty() and not (a.state in ["dead", "faded"]) and a.role != "child" and a.get("spouse", "") == "" \
		and a.get("children", []).is_empty() and float(a.fame) < 1.0 and not w.items.holds_any(a.id)


func _set_class(a: Dictionary, cls: String) -> void:
	a["class"] = cls
	if a.role != "child":
		a.role = _ncfg().get("roles", {}).get(cls, a.role)
	w.agents.note(a)


func _notables(p: String, every: int) -> void:
	var ww := w
	var n := _ncfg()
	if n.is_empty():
		return
	var list: Array = s.notables[p]
	var agents_all: Dictionary = s.agents
	s.notables[p] = list.filter(func(id): return agents_all.has(id) and not (agents_all[id].state in ["dead", "faded"]))
	var here: Array = s.notables[p]
	if here.size() < int(n.get("per_town", 1)) and ww.rng.randf() < float(n.get("chance", 0.2)):
		var cls := _pick_class(p)
		if cls != "":
			promote(p, cls)
	var dt := every / 365.0
	# Quiet people (no renown, no post, no family yet) are looked at every "quiet_every"-th look, with that many
	# looks' worth of chances: the same over time, a fraction of the work at tens of thousands of people.
	var quiet := maxi(1, int(n.get("quiet_every", 1)))
	var turn := ww.day() / every
	var yr := ww.history.year()
	for id: String in here.duplicate():
		var a: Dictionary = agents_all.get(id, {})
		if a.is_empty() or a.state == "dead" or a.at != p:
			continue
		var k := 1
		if quiet > 1 and float(a.fame) < 1.0 and a.get("post", "") == "" and a.get("spouse", "") == "" and a.role != "child":
			if (hash(id) + turn) % quiet != 0:
				continue
			k = quiet
		dt = every * k / 365.0
		var age := yr - int(a.born)
		# Illness, accidents, childbirth: people die before old age too (old age itself is LifeHistory's).
		if ww.rng.randf() < float(n.get("death_child" if a.role == "child" else "death", 0.0)) * dt:
			ww.agents.kill(id, "illness", "illness")
			continue
		if a.role == "child":
			if age >= int(n.get("adult_age", 16)):
				_set_class(a, a["class"])
				ww.agents.remember(a, "came of age")
			continue
		_family(p, a, age, dt, n, ww)
		_wants(p, a, ww)


func _pick_class(p: String) -> String:
	var tot := total(p)
	if tot <= 0.0:
		return ""
	var roll := w.rng.randf() * tot
	for c: String in s.people[p].pop:
		roll -= float(s.people[p].pop[c])
		if roll <= 0.0:
			return c
	return ""


## Marriage within a town (or someone promoted to marry), children who carry the house name: lineages.
func _family(p: String, a: Dictionary, age: int, dt: float, n: Dictionary, ww: LifeWorld = null) -> void:
	if ww == null:
		ww = w
	if a.spouse == "" and age >= int(n.get("adult_age", 16)) and age < 50 and ww.rng.randf() < float(n.get("marry", 0.3)) * dt * 7.0:
		var partner := {}
		# A sample of the town, not everyone in it (a big town may hold hundreds of named people).
		var town: Array = s.notables.get(p, [])
		var tries := mini(town.size(), 24)
		var start := ww.rng.randi() % maxi(1, town.size())
		for j in tries:
			var other: String = town[(start + j) % town.size()]
			var b: Dictionary = s.agents.get(other, {})
			if other != a.id and not b.is_empty() and not (b.state in ["dead", "faded"]) and b.role != "child" and b.spouse == "" \
					and b.gender != a.gender and absi(int(b.born) - int(a.born)) < 15:
				partner = b
				break
		if partner.is_empty() and ww.rng.randf() < 0.5:
			partner = promote(p, a["class"], a.faction if a.faction != "free" else "", "", int(a.born) + ww.rng.randi_range(-5, 5))
			if not partner.is_empty():
				partner.gender = "female" if a.gender == "male" else "male"
		if not partner.is_empty() and not ww._gates.is_empty() and not ww.allows("marry", { "a": a.id, "b": partner.id }):
			partner = {}
		if not partner.is_empty():
			a.spouse = partner.id
			partner.spouse = a.id
			ww.agents.add_opinion(a.id, partner.id, 30, "married", 3650)
			ww.agents.add_opinion(partner.id, a.id, 30, "married", 3650)
			ww.event("marriage", p, "%s marries %s in %s" % [a.name, partner.name, p], { "agent": a.id, "other": partner.id })
	if a.gender == "female" and a.spouse != "" and ww.agents.alive(a.spouse) and age < 42 and ww.rng.randf() < float(n.get("child", 0.3)) * dt:
		var father := ww.agents.agent(a.spouse)
		var house: String = father.get("house", a.get("house", ""))
		var child := promote(p, a["class"], a.faction if a.faction != "free" else "", house, ww.history.year())
		if child.is_empty():
			return
		child.role = "child"
		child.parents = [a.spouse, a.id]
		ww.personality.inherit(child, father, a)
		ww.ambition.born(child)
		a.children.append(child.id)
		father.children.append(child.id)
		ww.event("birth", p, "a child of house %s is born in %s" % [house, p], { "agent": child.id })


## What a named person does about their situation, by class and traits.
func _wants(p: String, a: Dictionary, ww: LifeWorld = null) -> void:
	if ww == null:
		ww = w
	var cd: Dictionary = _classes().get(a["class"], {})
	var t: Dictionary = a.traits
	var h := happiness(p, a["class"])
	# Of a banned class: leave for a town that allows it.
	if cd.has("banned_by") and ww.laws.has_ban(s.settlements[p].owner, cd.banned_by):
		var to := _town_without_ban(p, cd.banned_by)
		if to != "":
			_move_person(a, p, to)
			ww.event("flees", p, "%s flees %s for %s" % [a.name, p, to], { "agent": a.id })
		return
	# Masterless: a lord nearby takes them on, or they sell their sword, or they join a band.
	var to_class := _master_for(a["class"])
	if to_class != "" and ww.factions.kind(s.settlements[p].owner) == "kingdom" and ww.laws.flows(s.settlements[p].owner).get(a["class"], {}).has(to_class):
		_set_class(a, to_class)
		a.faction = s.settlements[p].owner
		ww.agents.remember(a, "took service with " + a.faction)
		return
	if cd.has("band") and a.role != "mercenary" and ww.rng.randf() < 0.05 * (0.5 + float(t.greed)):
		a.role = "mercenary"
		w.agents.note(a)
		a.power = maxf(float(a.power), 10.0 + 20.0 * float(t.bravery))
		a.reach = 6.0
		ww.agents.remember(a, "sells their sword")
		return
	# Desperate and greedy: turns outlaw (joins the gang faction); desperate and timid: leaves.
	if h < 0.25 and a.faction != _ncfg().get("gang_faction", "") and ww.rng.randf() < 0.1:
		if float(t.greed) > 0.6 and _ncfg().get("gang_faction", "") != "":
			a.faction = _ncfg().gang_faction
			a.role = "outlaw"
			w.agents.note(a)
			ww.seals.revoke(a, "", "turned outlaw")
			ww.event("outlaw", p, "%s turns outlaw in %s" % [a.name, p], { "agent": a.id })
		elif float(t.bravery) < 0.4:
			var best := ""
			var best_h := h + 0.15
			for near: Dictionary in ww.map.within(p, 3.0):
				if s.people.has(near.id) and happiness(near.id, a["class"]) > best_h:
					best = near.id
					best_h = happiness(near.id, a["class"])
			if best != "":
				_move_person(a, p, best)


## The class this masterless class becomes when someone takes it on (a class whose "unemployed_to" is it).
var _masters := {}


func _master_for(cls: String) -> String:
	if _masters.is_empty():
		_masters["-"] = ""
		for c: String in _classes():
			var u: String = _classes()[c].get("unemployed_to", "")
			if u != "":
				_masters[u] = c
	return _masters.get(cls, "")


func _town_without_ban(p: String, ban: String) -> String:
	for near: Dictionary in w.map.within(p, 6.0):
		if s.people.has(near.id) and not w.laws.has_ban(s.settlements[near.id].owner, ban):
			return near.id
	return ""


func _move_person(a: Dictionary, from: String, to: String) -> void:
	s.notables[from].erase(a.id)
	s.notables[to].append(a.id)
	a.at = to
	a.home = to
	w.gossip.carry(from, to, a.id, "moved")
	var c: String = a["class"]
	if s.people[from].pop.has(c):
		s.people[from].pop[c] = maxf(0.0, float(s.people[from].pop[c]) - 1.0)
		s.people[to].pop[c] = float(s.people[to].pop[c]) + 1.0


## A named person died: money and things go to the eldest living child, else the spouse.
func on_death(a: Dictionary) -> void:
	var heir := ""
	for c in a.get("children", []):
		var child := w.agents.agent(c)
		if not child.is_empty() and child.state != "dead" and (heir == "" or int(child.born) < int(w.agents.agent(heir).born)):
			heir = c
	if heir == "" and w.agents.alive(a.get("spouse", "")):
		heir = a.spouse
	if heir != "":
		var h := w.agents.agent(heir)
		h.money = float(h.money) + float(a.get("money", 0.0))
		a.money = 0.0
		w.agents.remember(h, "inherited from " + a.get("name", a.id))
	w.items.on_death(a, heir)
