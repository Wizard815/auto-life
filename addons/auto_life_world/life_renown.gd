class_name LifeRenown
extends LifeModule
## Renown and rising: how one ordinary fighter can climb (docs/08-renown-and-scale.md, parts A and B).
##
## Renown is an agent's "fame". Deeds add fixed amounts; it fades slowly unless the person holds a post.
## Posts are a faction's seats (squad leader, captain, general...). Their number grows with the towns the faction
## holds, and you only rise into an EMPTY seat (the Nemesis rule), picked by the faction's lord (the patron gate) from
## people in its service with enough renown. A class not in the post's "classes" needs more renown (low_born).
## Armies get a commander and carry named soldiers. After every battle a few men stand out: someone from the crowd
## gets a name (Dwarf Fortress: a figure is made when something happens to them), or a named soldier earns more.
## A soldier who keeps standing out and surviving is made captain when a seat opens.
##
## Data "renown" (nothing happens without it):
##   deeds: { standout, win, commander_win, commander_kill, storm, promoted }   renown per deed
##   fade_per_year: 0.3        share of renown lost per year by people without a post
##   standouts: { per_100, max, win_factor, again }   expected standouts per 100 men; "again": chance it's someone
##                                                    already named in the army
##   death: { lose, win, commander_lose }              chance a named man dies in a lost / won battle
##   soldier_classes: { class: weight }               classes standouts come from (default: classes that serve)
##   soldiers_take: 4          named soldiers who march with each army
##   army_jobs: ["attack"]     group jobs that get a commander and soldiers
##   command_bonus: 0.25       most a commander's renown adds to the army's fighting
##   posts_every: 7            days between appointments
##   heard: { carry: 0.6, rate: 0.5, fade_per_week: 0.01, min_fame: 1 }   who has heard of whom (part E): a deed is
##     known in full in its region; each week it spreads to the next regions (up to carry x what the neighbour knows)
##     and slowly fades away from home. renown_at(id, place) = renown x how well that place's region knows them.
##   posts: [{ id, title, rank, count, per_town, needs, low_born, classes, command, keeps, power, major }]
##     keeps: the holder keeps a town for the faction (LifeAmbition: a keeper can betray it).
##     faction data "posts" replaces the list for one faction.

signal promoted(agent_id: String, post_id: String)


func _cfg() -> Dictionary:
	return data.get("renown", {})


func on() -> bool:
	return not _cfg().is_empty()


func deed(a: Dictionary, what: String, why: String) -> void:
	var v := float(_cfg().get("deeds", {}).get(what, 0.0))
	if v <= 0.0 or a.is_empty():
		return
	a.fame = float(a.fame) + v
	a.deeds = int(a.get("deeds", 0)) + 1
	heard_at(a, a.get("at", ""))
	feat(a, what, a.get("at", ""), why)
	w.agents.remember(a, why)
	w.ambition.house_gain(a, v)


func posts_of(f: String) -> Array:
	var list: Array = w.factions.fdata(f).get("posts", _cfg().get("posts", []))
	var out := list.duplicate()
	out.sort_custom(func(x, y): return int(x.rank) > int(y.rank))
	return out


func seats(f: String, p: Dictionary) -> int:
	return int(float(p.get("count", 0)) + float(p.get("per_town", 0.0)) * w.factions.settlements_of(f).size())


func holders(f: String, post_id: String) -> Array:
	return w.agents.of_faction(f).filter(func(a): return a.get("post", "") == post_id and a.faction == f and a.state != "dead")


## People who serve a faction and could be picked (not its lord, not children).
func members(f: String) -> Array:
	return w.agents.of_faction(f).filter(func(a): return a.faction == f and a.state != "dead" and a.role != "child" \
		and a.role != "lord" and not str(a.get("title", "")).begins_with("lord"))


func daily() -> void:
	if not on():
		return
	# Once a week: news spreads, and renown fades by a week's worth (the same over a year, a seventh of the work).
	if w.day() % 7 == 3:
		_spread()
		var fade := float(_cfg().get("fade_per_year", 0.0)) / 365.0
		if fade > 0.0:
			var k := pow(1.0 - fade, 7.0)
			for a: Dictionary in s.agents.values():
				if float(a.fame) > 0.0 and a.get("post", "") == "" and a.state != "dead":
					a.fame = float(a.fame) * k
	if w.day() % int(_cfg().get("posts_every", 7)) != 0:
		return
	for f: String in s.factions:
		if w.factions.kind(f) == "kingdom" and s.factions[f].get("alive", true):
			_appoint(f)


var _posted_day := -1
var _posted_list: Array = []


func loaded() -> void:
	_posted_day = -1
	_adj = {}


## Everyone holding a post (worked out once a day: the appointment round looks at it for every faction).
func _posted() -> Array:
	if _posted_day != w.day():
		_posted_day = w.day()
		_posted_list = s.agents.values().filter(func(a): return a.get("post", "") != "")
	return _posted_list


## Fill empty seats, highest first. A seat holder who left the faction has already lost it.
func _appoint(f: String) -> void:
	var people := members(f)
	for a: Dictionary in _posted():
		if a.get("post", "") != "" and (a.faction != f) and a.get("post_of", "") == f:
			_clear_post(a)
	var lord := w.agents.lord_of(f)
	var seat: String = w.factions.fdata(f).get("seat", "")
	if seat != "" and w.factions.owner_of(seat) != f:
		var towns := w.factions.settlements_of(f)
		seat = towns[0] if not towns.is_empty() else ""
	var blood_on := w.lineage.on()
	for p: Dictionary in posts_of(f):
		var open := seats(f, p) - holders(f, p.id).size()
		while open > 0:
			var best := {}
			var best_score := -INF
			for a: Dictionary in people:
				if int(a.get("rank", 0)) >= int(p.rank) or a.state == "away":
					continue
				var need := float(p.get("needs", 0.0))
				# Blood (data "lineage"): a line great enough for this post counts as well born, needs less and is preferred.
				var blood := w.lineage.post_help(a, p) if blood_on else {}
				if p.has("classes") and not p.classes.has(a.get("class", "")) and blood.is_empty():
					need *= w.ambition.low_born_factor(f, float(p.get("low_born", 2.0)))
				if not blood.is_empty():
					need *= float(blood.need)
				# The lord can only pick people whose name has reached the seat (renown known there).
				var known := renown_at(a.id, seat) if seat != "" else float(a.fame)
				if known < need:
					continue
				var score := known + float(a.traits.get("loyalty", 0.5)) * 5.0
				if not blood.is_empty():
					score += float(blood.bonus)
				if lord != "":
					score += w.agents.opinion(lord, a.id) / 10.0
				if score > best_score:
					best_score = score
					best = a
			if best.is_empty():
				break
			for a: Dictionary in people:
				if a.id != best.id and int(a.get("rank", 0)) < int(p.rank) and a.state != "away" and float(a.fame) >= float(best.fame) \
						and (not p.has("classes") or p.classes.has(a.get("class", ""))):
					w.ambition.passed_over(a, f, p.get("title", p.id))
			_give_post(best, f, p)
			open -= 1


func _give_post(a: Dictionary, f: String, p: Dictionary) -> void:
	var was: String = a.get("post", "")
	a.post = p.id
	a.post_of = f
	a.rank = int(p.rank)
	a.title = p.get("title", p.id)
	a.power = float(a.power) + float(p.get("power", 0.0))
	deed(a, "promoted", "made %s by %s" % [a.title, f])
	w.agents.remember(a, "made %s of %s" % [a.title, f])
	var text := "%s is made %s of %s" % [a.get("name", a.id), a.title, f]
	if was != "":
		text += " (was %s)" % was
	w.event("promoted", a.at, text, { "agent": a.id, "faction": f, "post": p.id, "class": a.get("class", ""),
		"major": p.get("major", false), "_because": "renown" })
	w.ambition.on_post(a, f, p)
	w.lineage.on_post(a, f, p)
	w.seals.on_post(a, f)
	promoted.emit(a.id, p.id)


func _clear_post(a: Dictionary) -> void:
	a.post = ""
	a.rank = 0
	if not a.get("title", "").begins_with("lord"):
		a.title = ""


# --- Feats and epithets (owner, 2026-12-08) -------------------------------------------
## Renown is the number; feats are the list of what someone did (kind, where, when, tier); epithets are names earned
## by feats ("killer of the white bear", "dungeon frontiersman"), next to their noble titles (posts, lordship).
## Data renown "feats": { kinds: { kind: tier }, keep: 40,
##   epithets: [{ id, text ("%s" = what the last such feat was about), feat (a kind) or tier (any feat of at least it),
##               count (how many), major }] }
## Feats come from deeds (standout, commander_kill...), work for a town (cleared), a warlord slain, a happening won,
## and any game call: feat(agent, kind, place, about). Events: "feat" (tier 2+), "epithet".

signal epithet_earned(agent_id: String, epithet_id: String)


func feat(a: Dictionary, kind: String, place := "", about := "") -> void:
	var fc: Dictionary = _cfg().get("feats", {})
	var tier := int(fc.get("kinds", {}).get(kind, 0))
	if tier <= 0 or a.is_empty():
		return
	if not a.has("feats"):
		a.feats = []
	a.feats.append({ "day": w.day(), "date": w.date_string(), "kind": kind, "place": place, "about": about, "tier": tier })
	while a.feats.size() > int(fc.get("keep", 40)):
		a.feats.pop_front()
	if tier >= 2:
		w.event("feat", place, "%s: %s (%s)" % [a.get("name", a.id), kind, about], { "agent": a.id, "feat": kind, "tier": tier, "major": tier >= 3 })
	for e: Dictionary in fc.get("epithets", []):
		if a.get("epithets", []).any(func(x): return x.id == e.id):
			continue
		var n := 0
		for f: Dictionary in a.feats:
			if (e.has("feat") and f.kind == e.feat) or (e.has("tier") and int(f.tier) >= int(e.tier)):
				n += 1
		if n >= int(e.get("count", 1)):
			if not a.has("epithets"):
				a.epithets = []
			var text: String = e.get("text", e.id)
			a.epithets.append({ "id": e.id, "text": text % about if text.contains("%s") else text, "date": w.date_string() })
			w.agents.remember(a, "became known as %s" % a.epithets[-1].text)
			w.event("epithet", place, "%s is called %s" % [a.get("name", a.id), a.epithets[-1].text], { "agent": a.id, "epithet": e.id,
				"major": e.get("major", true) })
			epithet_earned.emit(a.id, e.id)


## A lair destroyed: not every kill is a feat. Against the odds (the lair at least "underdog" times as strong as the
## ones who cleared it), a great lair (at least "great_lair" strong), or the last lair of its people in the region
## ("exterminated": "bane of wolves") is. Kinds: cleared_against_odds, cleared_great_lair, exterminated.
func lair_feats(a: Dictionary, place: String, faction: String, members: float, odds: float) -> void:
	if a.is_empty():
		return
	var fc: Dictionary = _cfg().get("feats", {})
	if odds >= float(fc.get("underdog", 0.8)):
		feat(a, "cleared_against_odds", place, faction)
	if members >= float(fc.get("great_lair", 80.0)):
		feat(a, "cleared_great_lair", place, faction)
	var region := w.map.region_of(place)
	var left := false
	for p: String in s.lairs:
		if s.lairs[p].faction == faction and w.map.region_of(p) == region:
			left = true
			break
	if not left:
		feat(a, "exterminated", place, faction)   # the lair, a real place (the region name went nowhere)


## Raiders beaten off against the odds: one named person of the town stood out (a feat with the town's name).
func held_town(place: String, raiders: String) -> void:
	var here: Array = s.get("notables", {}).get(place, []).filter(func(id): return w.agents.alive(id) and w.agents.agent(id).role != "child")
	if here.is_empty():
		return
	var a := w.agents.agent(here[w.rng.randi() % here.size()])
	a.fame = float(a.fame) + float(_cfg().get("deeds", {}).get("held_town", 2.0))
	heard_at(a, place)
	feat(a, "held_the_town", place, raiders)


## Titles to show: noble ones (post, lordship) and epithets.
func titles_of(a: Dictionary) -> Array:
	var out := []
	if str(a.get("title", "")) != "":
		out.append(a.title)
	for e: Dictionary in a.get("epithets", []):
		out.append(e.text)
	return out


# --- Who has heard of whom (part E) -------------------------------------------------

var _adj := {}


func _heard_cfg() -> Dictionary:
	return _cfg().get("heard", {})


## Regions next to each other (a link joins them).
func _regions_next() -> Dictionary:
	if _adj.is_empty():
		for a: String in w.map._adj:
			for l: Dictionary in w.map._adj[a]:
				var ra := w.map.region_of(a)
				var rb := w.map.region_of(l.to)
				if ra == "" or rb == "" or ra == rb:
					continue
				if not _adj.has(ra):
					_adj[ra] = {}
				if not _adj.has(rb):
					_adj[rb] = {}
				_adj[ra][rb] = true
				_adj[rb][ra] = true
	return _adj


## Something this person did is known in full where it happened.
func heard_at(a: Dictionary, place: String) -> void:
	var r := w.map.region_of(place)
	if r == "":
		return
	if not a.has("known"):
		a.known = {}
	a.known[r] = 1.0


## 0..1: how well the people of a place know this person (their home region always knows them).
func known_at(a: Dictionary, place: String) -> float:
	var r := w.map.region_of(place)
	if r == "" or r == w.map.region_of(a.get("home", "")):
		return 1.0
	return float(a.get("known", {}).get(r, 0.0))


## The renown a person has in a place: what the people there have heard ("have the people of this town heard of that soldier?").
## Works the same for players' characters.
func renown_at(id: String, place: String) -> float:
	var a := w.agents.agent(id)
	if a.is_empty():
		return 0.0
	return float(a.fame) * known_at(a, place)


func _spread() -> void:
	var h := _heard_cfg()
	var carry := float(h.get("carry", 0.6))
	var rate := float(h.get("rate", 0.5))
	var fade := float(h.get("fade_per_week", 0.01))
	var min_fame := float(h.get("min_fame", 1.0))
	var next := _regions_next()
	for a: Dictionary in s.agents.values():
		if not a.has("known") or float(a.fame) < min_fame or a.state in ["faded"]:
			continue
		var home := w.map.region_of(a.get("home", ""))
		var was: Dictionary = a.known.duplicate()
		if home != "":
			was[home] = 1.0
		for r: String in was:
			for nb: String in next.get(r, {}):
				var target := float(was[r]) * carry
				var have := float(a.known.get(nb, 0.0))
				if have < target:
					a.known[nb] = have + (target - have) * rate
		for r: String in a.known.keys():
			if r != home and float(was.get(r, 0.0)) <= float(a.known[r]):
				a.known[r] = maxf(0.0, float(a.known[r]) - fade)


# --- Armies ---------------------------------------------------------------------

## A new army: give it a commander (the highest free seat holder with command) and named soldiers from home.
func army_leaves(g: Dictionary) -> void:
	if not on() or not _cfg().get("army_jobs", ["attack"]).has(g.job) or w.factions.kind(g.faction) != "kingdom":
		return
	g.named = []
	g.commander = ""
	var best := {}
	for a: Dictionary in members(g.faction):
		if a.state != "idle" or not _commands(g.faction, a):
			continue
		if best.is_empty() or int(a.rank) > int(best.rank) or (int(a.rank) == int(best.rank) and float(a.fame) > float(best.fame)):
			best = a
	if best.is_empty():
		best = _from_crowd(g.home, g.faction)
	if not best.is_empty():
		g.commander = best.id
		_march(best, g)
	var take := int(_cfg().get("soldiers_take", 4))
	for a: Dictionary in members(g.faction):
		if take <= 0:
			break
		if a.get("soldier", false) and a.state == "idle" and a.id != g.commander and w.map.days(a.at, g.home) <= 1.0:
			g.named.append(a.id)
			_march(a, g)
			take -= 1


func _commands(f: String, a: Dictionary) -> bool:
	for p: Dictionary in posts_of(f):
		if p.id == a.get("post", "") and p.get("command", false):
			return true
	return false


func _march(a: Dictionary, g: Dictionary) -> void:
	a.state = "away"
	a.at = g.home
	a.soldier = true


## A named person made from the crowd of a town, serving a faction.
func _from_crowd(place: String, f: String) -> Dictionary:
	var weights: Dictionary = _cfg().get("soldier_classes", {})
	var cls := ""
	if not weights.is_empty():
		var total := 0.0
		for c: String in weights:
			total += float(weights[c])
		var roll := w.rng.randf() * total
		for c: String in weights:
			roll -= float(weights[c])
			if roll <= 0.0:
				cls = c
				break
	if not data.get("people", {}).get("notables", {}).is_empty() and s.has("notables") and s.notables.has(place):
		if cls == "":
			for c: String in data.people.get("classes", {}):
				if data.people.classes[c].get("serves", false):
					cls = c
					break
		var a := w.people.promote(place, cls, f)
		if not a.is_empty():
			a.faction = f
			a.origin = "crowd"
			w.agents.note(a)
		return a
	var id := "fighter_%d" % w.new_id()
	var nm := w.new_name("", { "place": place, "faction": f, "role": "soldier" })
	return w.agents.add_agent({ "id": id, "name": nm if nm != "" else "PLACEHOLDER " + id,
		"role": "soldier", "class": cls, "faction": f, "home": place, "origin": "crowd" })


func lead(g: Dictionary) -> float:
	var c := w.agents.agent(g.get("commander", ""))
	if c.is_empty() or not w.agents.alive(c.id):
		return 1.0
	return 1.0 + float(_cfg().get("command_bonus", 0.25)) * float(c.fame) / (float(c.fame) + 30.0)


## After any fight between groups (or a group and a town): standouts, renown, deaths. "foe" may be {}.
func after_battle(g: Dictionary, won: bool, men: float, place: String, foe: Dictionary = {}) -> void:
	if not on() or not g.has("named"):
		return
	var st: Dictionary = _cfg().get("standouts", {})
	var expect := float(st.get("per_100", 1.0)) * men / 100.0 * (float(st.get("win_factor", 1.5)) if won else 1.0)
	var n := mini(int(expect) + (1 if w.rng.randf() < expect - floorf(expect) else 0), int(st.get("max", 3)))
	var stood := []
	for i in n:
		var a := {}
		# Each man stands out at most once per battle.
		var named: Array = g.named.filter(func(id): return w.agents.alive(id) and not stood.any(func(x): return x.id == id))
		if not named.is_empty() and w.rng.randf() < float(st.get("again", 0.5)):
			a = w.agents.agent(named[w.rng.randi() % named.size()])
		else:
			a = _from_crowd(g.home, g.faction)
			if a.is_empty():
				continue
			g.named.append(a.id)
			_march(a, g)
		deed(a, "standout", "stood out at %s" % place)
		if won:
			deed(a, "win", "won at %s" % place)
		stood.append(a)
		w.ambition.fought_under(a, g.get("commander", ""))
		w.event("standout", place, "%s stands out at %s" % [a.get("name", a.id), place], { "agent": a.id, "faction": g.faction })
	# Everyone named in the army fought beside the commander: it keeps met people in mind (LifeMeetings).
	var cmd := w.agents.agent(g.get("commander", ""))
	for id: String in g.named:
		w.meetings.bond(cmd, w.agents.agent(id))
	var c := w.agents.agent(g.get("commander", ""))
	if not c.is_empty() and w.agents.alive(c.id) and won:
		deed(c, "commander_win", "led the win at %s" % place)
	# The dead. A commander who falls on the losing side is someone's great deed.
	var death: Dictionary = _cfg().get("death", {})
	for id: String in g.named + ([g.commander] if g.get("commander", "") != "" else []):
		var a := w.agents.agent(id)
		if a.is_empty() or not w.agents.alive(id):
			continue
		var chance := float(death.get("win", 0.03)) if won else float(death.get("lose", 0.3))
		if id == g.get("commander", "") and not won:
			chance = float(death.get("commander_lose", 0.25))
		if w.rng.randf() < chance:
			w.agents.kill(id, "fell at %s" % place, "battle")
			if w.agents.alive(id):
				continue  # a gate kept them alive: no death, no feat
			if id == g.get("commander", "") and not foe.is_empty():
				_commander_killed(foe, a, place)


func _commander_killed(foe: Dictionary, dead: Dictionary, place: String) -> void:
	var pool: Array = foe.get("named", []).filter(func(id): return w.agents.alive(id))
	if pool.is_empty():
		return
	var killer := w.agents.agent(pool[w.rng.randi() % pool.size()])
	deed(killer, "commander_kill", "cut down %s at %s" % [dead.get("name", dead.id), place])
	w.event("commander_killed", place, "%s cuts down %s at %s" % [killer.get("name", killer.id), dead.get("name", dead.id), place],
		{ "agent": killer.id, "victim": dead.id, "major": true })


## The army is gone (home, beaten, disbanded): its people go home.
func release(g: Dictionary) -> void:
	if not g.has("named"):
		return
	for id: String in g.named + ([g.commander] if g.get("commander", "") != "" else []):
		var a := w.agents.agent(id)
		if not a.is_empty() and w.agents.alive(id) and a.state == "away":
			a.state = "idle"
			a.at = g.home
