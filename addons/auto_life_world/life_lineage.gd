class_name LifeLineage
extends LifeModule
## The lineage book (owner, 2026-12-09: "what about lineage? that matters a ton in the old world"; L45: blood gives a
## claim when the line had the power for it, and its extent depends on how great the line was: a fief, a castle (a
## town lordship) or the whole realm).
##
## Who descends from whom: every named person has "parents" (ids). A parent can be a living or dead agent, a record
## in the BOOK (s.lineage.book: compact records of people long dead, so a long run keeps its ancestry without keeping
## full agent dicts), or an ANCESTOR from the data (data "lineage.ancestors": the people of the world's past, written
## by a history generator).
## What a person held: "held" = { rank, of, title } is the greatest rank they ever held (a ruler of a realm, the
## keeper of a castle, a holder of land), noted when they become lord of a faction or take a post.
## A person's LINE is the greatest rank held by them or an ancestor within that rank's "generations" (a realm is
## remembered longer than a fief). Blood is one input among renown and ambition, never an automatic win:
##   posts      a line of at least a post's rank ("posts_up_to") counts as well born for it, needs less renown ("need")
##              and is preferred ("bonus" added to the pick).
##   seat       someone given a keeping post keeps the town their line held, if it has no keeper.
##   found      a keeper who rises at the town their line held needs less renown ("found" x ambition.found.fame).
##   usurp      the most renowned commander claiming a realm counts their renown x "usurp" (x "own" more when the
##              line held this very realm).
##   heir       a lord dies with no living heir: the nearest living blood of this realm takes it ("kin_heir"), else the
##              invented heir is a child of the dead lord, so the line goes on.
##   rise       every "rise.every_days": the living blood of a fallen realm (its lord, else the best claimant) may raise
##              its banner in a town loyal to it that is restless enough; the realm lives again, with them as lord.
##
## Data "lineage" (nothing happens without it):
##   ranks: [{ id, value, label, generations, posts_up_to, need, bonus, found, usurp }]   (higher value = greater)
##   held: { ruler: rank id, roles: { role: rank id }, posts: { post id: rank id } }      what makes a rank
##   own: 1.5                        extra factor when the claim is on this very realm (usurp)
##   kin_heir: true
##   rise: { every_days, chance, unrest, fame, adult_age, pool, text }
##   book: { after_years: 30, every_days: 365, keep_fame: 15, record_fame: 1 }   dead people move to the book after
##     "after_years" when nothing in the world still points at them (people with "keep_fame" renown stay full); a
##     record is kept only for someone with children, a rank or "record_fame" renown (the rest leave no trace)
##   cadets: { chance, houses: { house: [ancestor ids] } }   someone named from the crowd with an old house's name may
##     be a child of one of its younger children (years permitting)
##   famous: { per_rank: 10 }        famous_ancestor: renown + rank value x per_rank
##   texts: { heir, seat, rise }     PLACEHOLDER event texts
##   ancestors: [{ id, name, house, gender, born, died, parents, fame, held: { rank, of, title }, epithets }]
## API: person(id), parents_of(id), ancestors(id, depth), descends_from(id, ancestor_id), line(id), line_rank(id),
## rank_label(rank), claims(id), claim_on(id, of), famous_ancestor(id, depth), claimant(f).

signal blood_claim(agent_id: String, what: String, of: String)


func _cfg() -> Dictionary:
	return data.get("lineage", {})


func on() -> bool:
	return not _cfg().is_empty()


func setup() -> void:
	if not on():
		return
	s.lineage = { "book": {} }
	for a: Dictionary in s.agents.values():
		_start_held(a)


func loaded() -> void:
	_cache.clear()


# --- Ranks ---------------------------------------------------------------------------

var _ranks := {}


func _rank(id: String) -> Dictionary:
	if _ranks.is_empty():
		for r: Dictionary in _cfg().get("ranks", []):
			_ranks[r.id] = r
	return _ranks.get(id, {})


func rank_value(id: String) -> int:
	return int(_rank(id).get("value", 0))


func rank_label(id: String) -> String:
	return str(_rank(id).get("label", id))


func _max_gens() -> int:
	var n := 0
	for r: Dictionary in _cfg().get("ranks", []):
		n = maxi(n, int(r.get("generations", 3)))
	return mini(n, 16)


## What the people at the start held: a faction's lord rules it; other roles from data (a lord keeps their town).
func _start_held(a: Dictionary) -> void:
	if a.has("held"):
		return
	var hc: Dictionary = _cfg().get("held", {})
	for f: String in data.get("factions", {}):
		if data.factions[f].get("lord", "") == a.id and hc.has("ruler"):
			note_held(a, hc.ruler, f, "lord of " + f)
			return
	var r: String = hc.get("roles", {}).get(a.get("role", ""), "")
	if r != "":
		var town: String = a.get("home", "")
		for p: String in data.get("settlements", {}):
			if data.settlements[p].get("leader", "") == a.id:
				town = p
		note_held(a, r, town, str(a.get("title", "")))


## Someone came to hold a rank (only kept when greater than what they held before).
func note_held(a: Dictionary, rank: String, of: String, title := "") -> void:
	if not on() or a.is_empty() or rank_value(rank) <= 0:
		return
	var was: Dictionary = a.get("held", {})
	if not was.is_empty() and rank_value(str(was.get("rank", ""))) >= rank_value(rank):
		return
	a.held = { "rank": rank, "of": of, "title": title, "year": w.history.year() }
	_cache.clear()


## A lord of a faction is set (LifeHistory.set_lord).
func on_lord(a: Dictionary, f: String) -> void:
	if on() and w.factions.kind(f) == "kingdom":
		note_held(a, str(_cfg().get("held", {}).get("ruler", "")), f, "lord of " + f)


## A post is given (LifeRenown): a keeping post holds the town it keeps.
func on_post(a: Dictionary, f: String, p: Dictionary) -> void:
	if not on():
		return
	var r: String = _cfg().get("held", {}).get("posts", {}).get(p.id, "")
	if r == "":
		return
	var of := f
	for t: String in s.get("keepers", {}):
		if s.keepers[t] == a.id:
			of = t
	note_held(a, r, of, str(p.get("title", p.id)))


# --- Who is who --------------------------------------------------------------------------

var _anc := {}


func _ancestors_data() -> Dictionary:
	if _anc.is_empty():
		_anc["-"] = {}
		for r: Dictionary in _cfg().get("ancestors", []):
			_anc[r.id] = r
	return _anc


## A person by id: a named person (alive or dead), a record in the book, or an ancestor from the data.
func person(id: String) -> Dictionary:
	if id == "":
		return {}
	var a: Dictionary = s.agents.get(id, {})
	if not a.is_empty():
		return a
	if s.has("lineage") and s.lineage.book.has(id):
		return s.lineage.book[id]
	return _ancestors_data().get(id, {})


func parents_of(id: String) -> Array:
	return person(id).get("parents", [])


## Ancestors up to depth generations back, nearest first: [{ id, name, gens, held }].
func ancestors(id: String, depth := 4) -> Array:
	var out := []
	var seen := { id: true }
	var row := [id]
	for g in range(1, depth + 1):
		var next := []
		for x: String in row:
			for p in parents_of(x):
				var pid := str(p)
				if seen.has(pid):
					continue
				seen[pid] = true
				var r := person(pid)
				if r.is_empty():
					continue
				next.append(pid)
				out.append({ "id": pid, "name": str(r.get("name", pid)), "gens": g, "held": r.get("held", {}) })
		row = next
		if row.is_empty():
			break
	return out


func descends_from(id: String, ancestor_id: String, depth := 32) -> bool:
	for x: Dictionary in ancestors(id, depth):
		if x.id == ancestor_id:
			return true
	return false


## Cached per person: a pure function of the saved state (cleared whenever anyone's "held" changes or a game loads;
## parents never change once set).
var _cache := {}


## Every claim of a person's blood: the best rank per thing held (a realm, a town), within each rank's generations.
## [{ rank, value, of, by, gens }], greatest first.
func claims(id: String) -> Array:
	if _cache.has(id):
		return _cache[id]
	var best := {}
	var self_rec := person(id)
	var todo := [[id, 0]]
	var seen := { id: true }
	var maxg := _max_gens()
	var i := 0
	while i < todo.size():
		var x: String = todo[i][0]
		var g: int = todo[i][1]
		i += 1
		var r := self_rec if g == 0 else person(x)
		var h: Dictionary = r.get("held", {})
		if not h.is_empty():
			var rk := _rank(str(h.get("rank", "")))
			if not rk.is_empty() and g <= int(rk.get("generations", 3)):
				var of := str(h.get("of", ""))
				var key := of if g > 0 else of + "|self"   # their own holding apart from their forebears'
				var v := int(rk.get("value", 0))
				if not best.has(key) or v > int(best[key].value) or (v == int(best[key].value) and g < int(best[key].gens)):
					best[key] = { "rank": rk.id, "value": v, "of": of, "by": x, "gens": g }
		if g < maxg:
			for p in r.get("parents", []):
				var pid := str(p)
				if not seen.has(pid):
					seen[pid] = true
					todo.append([pid, g + 1])
	var out := best.values()
	out.sort_custom(func(a, b): return int(a.value) > int(b.value) or (int(a.value) == int(b.value) and int(a.gens) < int(b.gens)))
	_cache[id] = out
	return out


## The greatest claim of a person's line ({} when none).
func line(id: String) -> Dictionary:
	var c := claims(id)
	return c[0] if not c.is_empty() else {}


## The greatest rank held in their line within its generations ("" = none).
func line_rank(id: String) -> String:
	return str(line(id).get("rank", ""))


## Their blood's claim on one thing (a realm, a town), or {}.
func claim_on(id: String, of: String) -> Dictionary:
	for c: Dictionary in claims(id):
		if c.of == of:
			return c
	return {}


## The best claim from their forebears only (not what they held themself), or {}; of: one thing only.
func blood(id: String, of := "") -> Dictionary:
	for c: Dictionary in claims(id):
		if int(c.gens) >= 1 and (of == "" or c.of == of):
			return c
	return {}


## The most famous ancestor (renown + rank), or "".
func famous_ancestor(id: String, depth := 6) -> String:
	var per := float(_cfg().get("famous", {}).get("per_rank", 10.0))
	var best := ""
	var best_v := 0.0
	for x: Dictionary in ancestors(id, depth):
		var r := person(x.id)
		var v := float(r.get("fame", 0.0)) + rank_value(str(x.held.get("rank", ""))) * per
		if v > best_v:
			best_v = v
			best = x.id
	return best


# --- Blood in the existing mechanisms --------------------------------------------------------

## A post's pick (LifeRenown): {} when blood does not help, else { need, bonus } from the line's rank when it reaches
## the post's rank.
func post_help(a: Dictionary, p: Dictionary) -> Dictionary:
	if not on():
		return {}
	var c := blood(a.id)
	if c.is_empty():
		return {}
	var rk := _rank(c.rank)
	if int(rk.get("posts_up_to", 0)) < int(p.get("rank", 0)):
		return {}
	return { "need": float(rk.get("need", 1.0)), "bonus": float(rk.get("bonus", 0.0)) }


## A commander's weight when claiming a realm over a weak heir (LifeAmbition.claim): renown x this.
func usurp_factor(a: Dictionary, f: String) -> float:
	if not on():
		return 1.0
	var c := blood(a.id)
	if c.is_empty():
		return 1.0
	var k := float(_rank(c.rank).get("usurp", 1.0))
	if not blood(a.id, f).is_empty():
		k *= float(_cfg().get("own", 1.5))
	return k


## The renown a keeper needs to found a house at a town, as a share (LifeAmbition.act): less where the line held it.
func found_factor(a: Dictionary, town: String) -> float:
	if not on():
		return 1.0
	var c := blood(a.id, town)
	return float(_rank(c.rank).get("found", 1.0)) if not c.is_empty() else 1.0


## A town of these the person's line held and that has no keeper (LifeAmbition.on_post), or "".
func seat_for(a: Dictionary, towns: Array) -> String:
	if not on():
		return ""
	for c: Dictionary in claims(a.id):
		if int(c.gens) >= 1 and towns.has(c.of) and w.ambition.keeper(c.of) == "":
			return c.of
	return ""


## The seat was given by blood: an event.
func seated(a: Dictionary, town: String) -> void:
	w.event("blood_seat", town, _text("seat", "PLACEHOLDER %s holds %s as their forebears did") % [a.get("name", a.id), town],
		{ "agent": a.id })
	blood_claim.emit(a.id, "seat", town)


## The living blood with the best claim on a faction: its lord if alive, else the nearest and eldest of the blood.
func claimant(f: String, skip := "") -> String:
	var lord := w.agents.lord_of(f)
	if lord != "" and lord != skip:
		return lord
	var adult := int(_cfg().get("rise", {}).get("adult_age", 16))
	var best := ""
	var best_g := 99
	var best_born := 0
	for a: Dictionary in s.agents.values():
		if a.id == skip or a.state == "dead" or a.state == "faded" or w.history.year() - int(a.get("born", 0)) < adult:
			continue
		if a.get("parents", []).is_empty() and not a.has("held") or a.role == "lord" and a.faction != f:
			continue   # no blood to speak of, or already the lord of another realm
		var c := claim_on(a.id, f)
		if c.is_empty() or c.rank != str(_cfg().get("held", {}).get("ruler", "")):
			continue
		if int(c.gens) < best_g or (int(c.gens) == best_g and int(a.born) < best_born):
			best = a.id
			best_g = int(c.gens)
			best_born = int(a.born)
	return best


## A lord died with no living heir (LifeHistory.on_death): the nearest living blood of the realm, or "".
func blood_heir(f: String, dead: Dictionary) -> String:
	if not on() or not _cfg().get("kin_heir", true):
		return ""
	var id := claimant(f, dead.get("id", ""))
	if id == "":
		return ""
	var a := w.agents.agent(id)
	w.renown._clear_post(a)
	a.post_of = ""
	if a.faction != f:
		a.faction = f
		w.agents.note(a)
	a.role = "lord"
	w.agents.note(a)
	w.event("blood_heir", a.get("at", ""), _text("heir", "PLACEHOLDER %s, of the blood, takes up %s") % [a.get("name", id), f],
		{ "agent": id, "faction": f, "major": true })
	blood_claim.emit(id, "heir", f)
	return id


## An heir made up for a lord who left none: a child of the dead lord (so the line goes on), of their house.
func made_heir(h: Dictionary, dead: Dictionary) -> void:
	if not on():
		return
	h.parents = [dead.id]
	if dead.get("house", "") != "":
		h.house = dead.house
	_cache.erase(h.id)


## Someone named from the crowd with an old house's name may be a child of one of its cadets (data "cadets":
## { chance, houses: { house: [ancestor ids] } }), if the years fit.
func on_promote(a: Dictionary) -> void:
	if not on() or not a.get("parents", []).is_empty():
		return
	var cad: Dictionary = _cfg().get("cadets", {})
	var list: Array = cad.get("houses", {}).get(str(a.get("house", "")), [])
	if list.is_empty() or w.rng.randf() >= float(cad.get("chance", 0.3)):
		return
	var fit := list.filter(func(c): return int(a.born) - int(person(c).get("born", 0)) in range(18, 46))
	if fit.is_empty():
		return
	a.parents = [fit[w.rng.randi() % fit.size()]]


func _text(key: String, def: String) -> String:
	return str(_cfg().get("texts", {}).get(key, def))


# --- The day --------------------------------------------------------------------------

func daily() -> void:
	if not on():
		return
	var rise: Dictionary = _cfg().get("rise", {})
	var every := int(rise.get("every_days", 0))
	if every > 0 and w.day() % every == every - 1:
		_rises(rise)
	var book: Dictionary = _cfg().get("book", {})
	var bevery := int(book.get("every_days", 0))
	if bevery > 0 and w.day() % bevery == bevery / 2:
		archive()


## The blood of a fallen realm raises its banner in a restless town loyal to it.
func _rises(rise: Dictionary) -> void:
	for f: String in s.factions:
		if s.factions[f].get("alive", true) or w.factions.kind(f) != "kingdom":
			continue
		var id := claimant(f)
		if id == "":
			continue
		var a := w.agents.agent(id)
		if a.is_empty() or a.state != "idle" and a.state != "injured" or float(a.fame) < float(rise.get("fame", 0.0)):
			continue
		var town := ""
		var worst := float(rise.get("unrest", 0.4))
		for p: String in s.settlements:
			var st: Dictionary = s.settlements[p]
			if st.owner == f or st.get("besieged_by", "") != "" or w.factions.kind(st.owner) != "kingdom":
				continue
			if data.settlements[p].get("loyal_to", "") != f and claim_on(id, p).is_empty():
				continue
			if float(st.unrest) >= worst:
				worst = float(st.unrest)
				town = p
		if town == "":
			continue
		var chance := float(rise.get("chance", 0.1)) * worst * (0.5 + float(a.traits.get("ambition", 0.5))) * (0.5 + w.ambition.mobility_of(f))
		if w.rng.randf() >= chance:
			continue
		raise_banner(a, f, town, float(rise.get("pool", 30.0)))


## The claimant takes the town for their fallen realm: it lives again, with them as its lord, at war with the holder.
func raise_banner(a: Dictionary, f: String, town: String, pool := 30.0) -> void:
	var old: String = s.settlements[town].owner
	if not w._gates.is_empty():
		if not w.allows("found", { "agent": a.id, "from": old, "town": town, "faction": f, "blood": true }):
			return
		if w.factions.kind(old) == "kingdom" and not w.allows("war", { "a": f, "b": old }):
			return
	w.renown._clear_post(a)
	a.post_of = ""
	a.faction = f
	a.role = "lord"
	w.agents.note(a)
	s.factions[f].alive = true
	s.factions[f].pool = maxf(float(s.factions[f].pool), pool + float(s.settlements[town].guards))
	if w.agents.lord_of(f) != a.id:
		w.history.set_lord(f, a.id, "blood")
	w.factions.change_owner(town, f, "blood", a.id)
	if w.factions.kind(old) == "kingdom":
		w.factions.declare_war(f, old, "blood_claim")
	w.event("blood_rises", town, _text("rise", "PLACEHOLDER %s raises the banner of %s at %s by right of blood") % [a.get("name", a.id), f, town],
		{ "agent": a.id, "faction": f, "from": old, "major": true })
	blood_claim.emit(a.id, "rise", f)


# --- The book: the long dead leave the agent list ------------------------------------------

## State kept per person that nothing reads once they are gone (dropped with them).
const PER_PERSON := ["wake", "heard", "reputation"]
## Parts of the state left out of the reference search: they never point at people, only at living ones, or read
## them safely when gone (word of mouth: a rumour about someone no longer listed just names nobody; it was also the
## costliest part to search).
const NO_REFS := ["agents", "lineage", "events", "markets", "people", "shipments", "notables", "wake", "heard", "reputation", "gossip"]


## Moves the long dead into the book: dead for book.after_years, not from the data, not too renowned, and not named
## anywhere else in the world (a lord's seat, a rumour, an item's owner, a rising's warlord, a living spouse or heir).
## Returns how many left the agent list.
func archive() -> int:
	var book: Dictionary = _cfg().get("book", {})
	var cutoff := w.history.year() - int(book.get("after_years", 30))
	var keep_fame := float(book.get("keep_fame", INF))
	var from_data := {}
	for d: Dictionary in data.get("agents", []):
		from_data[d.get("id", "")] = true
	var cands := {}
	for a: Dictionary in s.agents.values():
		if a.state != "dead" or from_data.has(a.id) or float(a.get("fame", 0.0)) >= keep_fame:
			continue
		if _died_year(a) <= cutoff:
			cands[a.id] = true
	if cands.is_empty():
		return 0
	for a: Dictionary in s.agents.values():
		if a.state != "dead":
			cands.erase(str(a.get("spouse", "")))
			cands.erase(str(a.get("heir", "")))
	for k: String in s:
		if not NO_REFS.has(k):
			_unmark(s[k], cands)
	var rec_fame := float(book.get("record_fame", 1.0))
	for id: String in cands:
		var a: Dictionary = s.agents[id]
		if not a.get("children", []).is_empty() or a.has("held") or float(a.get("fame", 0.0)) >= rec_fame:
			s.lineage.book[id] = _record(a)
		s.agents.erase(id)
		for k: String in PER_PERSON:
			if s.get(k) is Dictionary:
				s[k].erase(id)
	w.agents.changed()
	return cands.size()


func _died_year(a: Dictionary) -> int:
	var d := str(a.get("died", ""))
	if d == "":
		return 1 << 30
	var neg := d.begins_with("-")
	var y := int(d.trim_prefix("-").split("-")[0])
	return -y if neg else y


func _unmark(v: Variant, cands: Dictionary) -> void:
	if cands.is_empty():
		return
	match typeof(v):
		TYPE_STRING:
			if cands.has(v):
				cands.erase(v)
		TYPE_DICTIONARY:
			for k in v:
				if k is String and cands.has(k):
					cands.erase(k)
				var x = v[k]
				var t := typeof(x)
				if t == TYPE_STRING or t == TYPE_DICTIONARY or t == TYPE_ARRAY:
					_unmark(x, cands)
		TYPE_ARRAY:
			for x in v:
				var t := typeof(x)
				if t == TYPE_STRING or t == TYPE_DICTIONARY or t == TYPE_ARRAY:
					_unmark(x, cands)


## A compact record of the dead.
func _record(a: Dictionary) -> Dictionary:
	var r := { "name": a.get("name", a.id), "house": a.get("house", ""), "gender": a.get("gender", ""), "born": int(a.get("born", 0)),
		"died": _died_year(a), "parents": a.get("parents", []).duplicate(), "fame": snappedf(float(a.get("fame", 0.0)), 0.1) }
	if a.has("held"):
		r.held = a.held.duplicate()
	if not a.get("epithets", []).is_empty():
		r.epithets = a.epithets.map(func(e): return e.get("text", ""))
	if str(a.get("faction", "")) != "":
		r.faction = a.faction
	return r
