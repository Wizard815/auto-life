class_name LifeSpeciesLore
extends LifeModule
## Species knowledge (DG-19; owner 2026-12-12: monsters show as "???" until known, even after killing them; players learn
## names by researching local areas and such, "a simple way to learn a monster name, but not like it just pops up").
## Per player (any id: a player, a party), modelled on LifeHidden. All saved in w.s.species_lore.
##
## How a player learns a kind (the game calls these):
##   - research(who, town, species): in a town in or next to one of the kind's home regions (region neighbours as in
##     LifeEcology). A seeded chance; the game spends the time and the fee it returns (the engine holds no money).
##   - ask(who, npc, species): a named local (an agent of one of the listed roles, whose home region is or touches the
##     kind's home) tells what it is. A seeded chance.
##   - clue(who, species, n): a kill or a sighting adds to a count. Clues alone never reveal a kind; each one adds
##     clue_bonus to later research and asking chances, and "needed" clues may be asked for before either can work.
##     LifeEcology.hunt adds one clue for the hunter on every hunt.
##   - tell(from, to, species): someone who knows passes it on. learn(who, species, how, by): the game or a GM.
##
## Data "species_lore": { unknown: "???", research_chance: 0.3, research_days: 1.0, fee: 0.0, ask_chance: (research_chance),
##   roles: ["hunter"], clue_bonus: 0.1, needed: 0, text: { learned: "%s ... %s" (who, species name) },
##   species: { <species id>: { the same keys, per kind } } }
## A kind's real name is its "name" in data "species" (else its id). Off without "species_lore": no state, no draws.
## API: on(), known(who, species), name_for(who, species), known_kinds(who), clues(who, species), chance(who, species,
##   how), fits_region(species, region), research, ask, clue, tell, learn.
## Signals: species_learned(who, species, how, by); species_clue(who, species, count).

signal species_learned(who: String, species: String, how: String, by: String)
signal species_clue(who: String, species: String, count: int)


func _cfg() -> Dictionary:
	var c: Variant = data.get("species_lore", {})
	return c if c is Dictionary else {}


func on() -> bool:
	return not _cfg().is_empty()


func _opt(species: String, key: String, def: Variant) -> Variant:
	return _cfg().get("species", {}).get(species, {}).get(key, _cfg().get(key, def))


func setup() -> void:
	if on():
		s.species_lore = { "known": {}, "clues": {} }


func _state() -> Dictionary:
	if not s.has("species_lore"):
		s.species_lore = { "known": {}, "clues": {} }
	return s.species_lore


# --- Reading -----------------------------------------------------------------------------------

func known(who: String, species: String) -> bool:
	return s.get("species_lore", {}).get("known", {}).get(who, {}).has(species)


## What this player calls the kind: its name from data "species" once known, else the unknown text ("???").
## Without "species_lore" every kind is known.
func name_for(who: String, species: String) -> String:
	if not on() or known(who, species):
		return str(data.get("species", {}).get(species, {}).get("name", species))
	return str(_opt(species, "unknown", "???"))


## The kinds this player knows: { species: { day, how, by } }.
func known_kinds(who: String) -> Dictionary:
	return s.get("species_lore", {}).get("known", {}).get(who, {}).duplicate(true)


func clues(who: String, species: String) -> int:
	return int(s.get("species_lore", {}).get("clues", {}).get(who, {}).get(species, 0))


func _homes(species: String) -> Array:
	var home: Variant = data.get("species", {}).get(species, {}).get("home", "")
	return home if home is Array else ([] if str(home) == "" else [str(home)])


## Is this region one of the kind's homes or next to one (a kind with no home lives anywhere)?
func fits_region(species: String, region: String) -> bool:
	var homes := _homes(species)
	if homes.is_empty() or homes.has(region):
		return true
	var next := w.dungeons._eco().neighbours(region)
	for h: String in homes:
		if next.has(h):
			return true
	return false


## The chance a research ("research") or a question ("ask") works now: the base chance + clue_bonus per clue, capped
## at 1; 0 while the player has fewer than "needed" clues.
func chance(who: String, species: String, how := "research") -> float:
	var n := clues(who, species)
	if n < int(_opt(species, "needed", 0)):
		return 0.0
	var base := float(_opt(species, "research_chance", 0.3))
	if how == "ask":
		base = float(_opt(species, "ask_chance", base))
	return clampf(base + float(_opt(species, "clue_bonus", 0.1)) * n, 0.0, 1.0)


# --- Learning ------------------------------------------------------------------------------------

func _vis_of(who: String) -> String:
	return ("agent:" if s.agents.has(who) else "party:") + who


## The game or a GM: this player knows the kind from now on. False if they knew it already.
func learn(who: String, species: String, how := "told", by := "", place := "") -> bool:
	if not on() or species == "" or known(who, species):
		return false
	var st := _state()
	if not st.known.has(who):
		st.known[who] = {}
	st.known[who][species] = { "day": w.day(), "how": how, "by": by }
	species_learned.emit(who, species, how, by)
	var tx := str(_cfg().get("text", {}).get("learned", ""))
	if tx != "":
		var nm := str(data.get("species", {}).get(species, {}).get("name", species))
		w.event("species_learned", place, tx % [s.agents.get(who, {}).get("name", who), nm] if tx.count("%s") == 2 else tx,
			{ "agent": who, "species": species, "how": how, "by": by, "_vis": [_vis_of(who)], "_because": how })
	return true


## A kill or a sighting: one more clue (never reveals the kind by itself). Returns the count.
func clue(who: String, species: String, n := 1) -> int:
	if not on() or species == "" or n <= 0 or known(who, species):
		return clues(who, species)
	var st := _state()
	if not st.clues.has(who):
		st.clues[who] = {}
	st.clues[who][species] = int(st.clues[who].get(species, 0)) + n
	species_clue.emit(who, species, int(st.clues[who][species]))
	return int(st.clues[who][species])


## The unknown kind to look into when the game names none: most clues first, then by id. "" if none fits.
func _pick(who: String, fits: Callable) -> String:
	var best := ""
	var best_n := -1
	var ids: Array = data.get("species", {}).keys()
	ids.sort()
	for id: String in ids:
		if known(who, id) or not fits.call(id):
			continue
		var n := clues(who, id)
		if n > best_n:
			best = id
			best_n = n
	return best


## Research in a town: { species, learned, days, fee, why }. The game spends days and fee whatever the result (the engine
## does not move time or money). why: "" when it was tried, else "off", "not_town", "far" (the town is not in or next to
## the kind's home), "known", "clues" (fewer than "needed"), "none" (nothing left to learn here).
## species "" looks into the unknown kind the player has most clues of that fits this town (and has its "needed" clues).
func research(who: String, town: String, species := "") -> Dictionary:
	var out := { "species": species, "learned": false, "days": 0.0, "fee": 0.0, "why": "" }
	if not on():
		out.why = "off"
		return out
	if not s.get("settlements", {}).has(town):
		out.why = "not_town"
		return out
	var region := w.map.region_of(town)
	if species == "":
		species = _pick(who, func(id): return fits_region(id, region) and clues(who, id) >= int(_opt(id, "needed", 0)))
		out.species = species
		if species == "":
			out.why = "none"
			return out
	if known(who, species):
		out.why = "known"
		return out
	if not fits_region(species, region):
		out.why = "far"
		return out
	if clues(who, species) < int(_opt(species, "needed", 0)):
		out.why = "clues"
		return out
	out.days = float(_opt(species, "research_days", 1.0))
	out.fee = float(_opt(species, "fee", 0.0))
	if w.rng.randf() < chance(who, species, "research"):
		out.learned = learn(who, species, "research", town, town)
	return out


## Does this named person know the kind (a local of the right role)?
func knows_kind(npc: String, species: String) -> bool:
	var a: Dictionary = s.agents.get(npc, {})
	if a.is_empty() or str(a.get("state", "")) == "dead":
		return false
	if not _opt(species, "roles", ["hunter"]).has(str(a.get("role", ""))):
		return false
	return fits_region(species, w.map.region_of(str(a.get("home", ""))))


## Ask a named local: { species, learned, why } (why as research's, plus "no_local": this person doesn't know it).
## species "" asks about the unknown kind the player has most clues of that this person knows (asking needs something
## to describe, so at least one clue).
func ask(who: String, npc: String, species := "") -> Dictionary:
	var out := { "species": species, "learned": false, "why": "" }
	if not on():
		out.why = "off"
		return out
	if species == "":
		species = _pick(who, func(id): return clues(who, id) > 0 and knows_kind(npc, id))
		out.species = species
		if species == "":
			out.why = "none"
			return out
	if known(who, species):
		out.why = "known"
		return out
	if not knows_kind(npc, species):
		out.why = "no_local"
		return out
	if clues(who, species) < int(_opt(species, "needed", 0)):
		out.why = "clues"
		return out
	if w.rng.randf() < chance(who, species, "ask"):
		out.learned = learn(who, species, "asked", npc, str(s.agents[npc].get("at", "")))
	return out


## Someone who knows tells another (players telling players, a party sharing). False if from doesn't know or to does.
func tell(from: String, to: String, species: String) -> bool:
	if not known(from, species):
		return false
	return learn(to, species, "told", from)
