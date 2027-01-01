class_name LifeWorld
extends RefCounted
## Auto-Life World: a living world that runs as numbers while the player is elsewhere.
## See ../../README.md and ../../docs/ for the design. Pure RefCounted (no scene tree), one authority,
## seeded RNG stored in the save, everything that changes kept in one Dictionary (`s`).
##
## Parts (each a LifeModule, run once a day in this order, then movement every hour):
##   economy    goods, markets, prices, seasons, workshops (recipes)
##   sites      mines, farms, camps: produce goods, get raided, fall, recover
##   factions   kingdoms, monster lairs with needs, settlements, groups that travel and fight, wars
##   contracts  threats each town notices and its answer: guards -> job board -> ask the lord
##   agents     named NPCs with traits and motives: merchants, mercenaries, adventurers, lords
##   history    calendar, aging, deaths and heirs, scripted history, storyteller, chronicle (legends)
##   dungeons   dungeons that hum, break, crumble and grow new bosses; monster nests; dungeon makers
##   plans      factions working through a plan (step by step), ambushers, patrols
##   relics     special places factions race for (attune, poison, destroy) whose state changes world numbers
##   laws       each kingdom's laws (tax, crime, class flows, bans), passed and repealed by its lord
##   people     every town's population as classes with needs; named people promoted from them, with families
##   items      notable items (blades, charms) with owners and histories
##   lineage    the lineage book: who descends from whom, the long dead kept compactly, blood claims
##   weather    climate and weather: snow closes high roads, storms and snow slow travel, harvests follow the warmth
##   states     timed states of towns and sides (famine, boom, unrest...): pending, active, recovering
##   draws      places and items that pull visitors: pilgrims, traders, seekers; fame, crowds, items that move
##   species_lore  what players know of monster kinds: unknown text until researched in a town, asked of a local, told
##   hidden     hidden places: known nearby only by hints, the way known to a few; found by asking, guides, searching
## Also here: world-settings sliders, reputation per actor, rumours, a change list per region for servers.
##
## Event lines are test text (PLACEHOLDER): the game writes the real words.

## Anything happened (see event()).
signal event_added(e: Dictionary)
## A contract paid someone (an NPC id or a player actor id).
signal contract_paid(contract_id: String, actor: String, amount: float)
## A watcher can now see this group: the game may spawn it for real (then call hand_back).
signal group_seen(group_id: int, watcher: String)
## An old event left memory (over rules.max_events). A game can keep it (SQLite, a server's store); set_archive()
## also writes it to a file that history.story_at reads back.
signal event_archived(e: Dictionary)

const ORDER := ["history", "weather", "economy", "sites", "factions", "dungeons", "plans", "relics", "laws", "people", "items", "renown", "seals", "ambition", "fate", "risings", "happenings", "meetings", "stories", "gossip", "contracts", "agents", "personality", "lineage", "hidden", "states", "reactions", "draws", "species_lore"]

var data: Dictionary
var map: LifeMap
var rng := LifeRng.new()
var economy: LifeEconomy
var sites: LifeSites
var factions: LifeFactions
var contracts: LifeContracts
var agents: LifeAgents
var history: LifeHistory
var dungeons: LifeDungeons
var plans: LifePlans
var relics: LifeRelics
var laws: LifeLaws
var people: LifePeople
var items: LifeItems
var renown: LifeRenown
var seals: LifeSeals
var ambition: LifeAmbition
var fate: LifeFate
var risings: LifeRisings
var stories: LifeStories
var happenings: LifeHappenings
var meetings: LifeMeetings
var gossip: LifeGossip
var personality: LifePersonality
var lineage: LifeLineage
var hidden: LifeHidden
var weather: LifeWeather
var states: LifeStates
## Lite (docs/15-lite.md): reactions, mood, bonds; off without data "reactions".
var reactions: LifeReactions
## Draws: places and items that pull visitors (pilgrims, traders, seekers); off without data "draws".
var draws: LifeDraws
## Species knowledge per player (DG-19): a kind shows as the data's unknown text until learned; off without "species_lore".
var species_lore: LifeSpeciesLore
## Distance detail (docs/22): far regions run every few days; off without data "detail". Not a module.
var detail: LifeDetail
## Per-culture names from samples (data "names.cultures"; not a module, off without the data).
var culture_names: LifeNames
## Money (docs/19-dice-and-money.md): every stored balance (agents' money, factions' money, treasuries, lairs' money,
## what a contract or caravan paid) is a whole number of units; data and the coins() readers speak coins.
## units = coins * money_scale (data "money": { "scale": 100 }), rounded half to even when money moves or is stored.
var money_scale := 100
## The whole changing state. Save = duplicate of this (+ rng). Keys are strings so it survives JSON.
var s: Dictionary = {}
## Modules an add-on put in (add_module): name -> LifeModule. They run after the built-in ones, in the order added.
var extra: Dictionary = {}
var _extra_list: Array = []
## Gates an add-on put in (add_gate): each is asked by allows() before a big decision.
var _gates: Array[Callable] = []


func _init(world_data: Dictionary) -> void:
	data = world_data
	map = LifeMap.new(data)
	rng.seed = int(data.get("seed", 1))
	money_scale = maxi(1, int(data.get("money", {}).get("scale", 100)))
	s = { "hour": 0, "next_id": 1, "next_event": 1, "events": [], "groups": [], "watchers": {}, "closed_links": [], "money_units": true }
	economy = LifeEconomy.new(self)
	sites = LifeSites.new(self)
	factions = LifeFactions.new(self)
	contracts = LifeContracts.new(self)
	agents = LifeAgents.new(self)
	history = LifeHistory.new(self)
	dungeons = LifeDungeons.new(self)
	plans = LifePlans.new(self)
	relics = LifeRelics.new(self)
	laws = LifeLaws.new(self)
	people = LifePeople.new(self)
	items = LifeItems.new(self)
	renown = LifeRenown.new(self)
	seals = LifeSeals.new(self)
	ambition = LifeAmbition.new(self)
	fate = LifeFate.new(self)
	risings = LifeRisings.new(self)
	stories = LifeStories.new(self)
	happenings = LifeHappenings.new(self)
	meetings = LifeMeetings.new(self)
	gossip = LifeGossip.new(self)
	personality = LifePersonality.new(self)
	lineage = LifeLineage.new(self)
	hidden = LifeHidden.new(self)
	weather = LifeWeather.new(self)
	states = LifeStates.new(self)
	reactions = LifeReactions.new(self)   # Lite
	draws = LifeDraws.new(self)
	species_lore = LifeSpeciesLore.new(self)
	culture_names = LifeNames.new(self)
	detail = LifeDetail.new(self)
	s.settings = default_settings(data)
	s.reputation = {}
	s.hostility = {}
	s.place_changed = {}
	s.removed = []
	for m: LifeModule in [history, factions, sites, economy, dungeons, plans, relics, laws, people, items, renown, seals, ambition, fate, risings, happenings, meetings, stories, gossip, contracts, agents, personality, lineage, hidden, weather, states, reactions, draws, species_lore]:
		m.setup()


static func load_json(path: String) -> Dictionary:
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}


## Loads a world kept as a folder: world.json, then every regions/*.json (in name order), then secret/dm.json when
## dm is true (the DM's view: hidden lore, never shipped). Any game sharing a world loads the same folder.
static func load_world_dir(dir: String, dm := false) -> Dictionary:
	var out := load_json(dir.path_join("world.json"))
	var files := Array(DirAccess.get_files_at(dir.path_join("regions")))
	files.sort()
	for f: String in files:
		if f.ends_with(".json"):
			out = merge_data(out, load_json(dir.path_join("regions").path_join(f)))
	if dm and FileAccess.file_exists(dir.path_join("secret/dm.json")):
		out = merge_data(out, load_json(dir.path_join("secret/dm.json")))
	return out


## Lays an overlay over a world file (secrets kept in their own file, a mod, a scenario). Dictionaries merge key by
## key; lists of entries with an "id" merge by id (overlay wins); other lists add the overlay's entries.
static func merge_data(base: Dictionary, overlay: Dictionary) -> Dictionary:
	var out := base.duplicate(true)
	for key in overlay:
		var v = overlay[key]
		if out.has(key) and out[key] is Dictionary and v is Dictionary:
			out[key] = merge_data(out[key], v)
		elif out.has(key) and out[key] is Array and v is Array:
			var list: Array = out[key]
			for item in v:
				var at := -1
				if item is Dictionary and item.has("id"):
					for i in list.size():
						if list[i] is Dictionary and list[i].get("id", null) == item.id:
							at = i
				if at >= 0:
					list[at] = merge_data(list[at], item)
				else:
					list.append(item)
		else:
			out[key] = v
	return out


func _modules() -> Array:
	var out: Array = [history, weather, economy, sites, factions, dungeons, plans, relics, laws, people, items, renown, seals, ambition, fate, risings, happenings, meetings, stories, gossip, contracts, agents, personality, lineage, hidden, states, reactions, draws, species_lore]
	if not _extra_list.is_empty():
		out.append_array(_extra_list)
	return out


# --- Add-ons ----------------------------------------------------------------------
# An add-on (a world kit, a game's own rules) can put in modules of its own and gates on big decisions. With none,
# the world runs exactly as before.

## Puts in a module of an add-on's: it is set up now, runs daily and hourly after the built-in ones, keeps its state
## in w.s like the rest, and is told loaded() after a load. Add it again (same name) after making a world from a save.
func add_module(module_name: String, m: LifeModule) -> void:
	if extra.has(module_name):
		_extra_list.erase(extra[module_name])
	extra[module_name] = m
	_extra_list.append(m)
	m.setup()


## An add-on's module by name, or null.
func module(module_name: String) -> LifeModule:
	return extra.get(module_name)


## True when a module is in use in this world: an add-on put it in, or the world data has its section (a built-in
## module with no data does nothing). "core" is always there.
func has_module(module_name: String) -> bool:
	if module_name == "core" or extra.has(module_name):
		return true
	var v = data.get(module_name)
	if v == null:
		return false
	if v is Dictionary or v is Array:
		return not v.is_empty()
	return true


## Puts in a gate: gate.call(action, ctx) -> bool, asked before a big decision. Any gate saying false stops it.
func add_gate(gate: Callable) -> void:
	_gates.append(gate)


## May this happen? Actions asked today: "war" { a, b }, "peace" { a, b }, "ruin" { place, by }, "death" { agent, why },
## "marry" { a, b } (agent ids), "pass_law" { faction, law, forced }, "defect" { agent, from } (a keeper handing
## over their town also has town and to), "found" { agent, from, town } (a blood claim raising a fallen realm also has
## faction and blood: true), "happening" { id, place, tags }. With no gates the answer is always yes.
## A "no" is asked before anything changes, so a refused act leaves no half-done state behind: a founding or blood rise
## whose war is refused does not happen, and a refused death gives nobody the feat for it.
func allows(action: String, ctx: Dictionary) -> bool:
	for g: Callable in _gates:
		if not g.call(action, ctx):
			return false
	return true


# --- Clock ----------------------------------------------------------------------

var hour: int:
	get:
		return int(s.hour)


## Whole days since the start.
func day() -> int:
	return int(s.hour) / 24


var _season_day := -1
var _season := ""


func season() -> String:
	if _season_day != day():
		_season_day = day()
		_season = history.season_for(_season_day)
	return _season


## "1866-03-01" style date of today (or of a given world day).
func date_string(world_day := -1) -> String:
	return history.date_string(day() if world_day < 0 else world_day)


## Runs the world forward. Decisions once a day (at hour 0), movement and meetings every hour.
## Call advance(1) per frame (or per second) to spread the work.
func advance(hours: int) -> void:
	for i in hours:
		if int(s.hour) % 24 == 0:
			for m: LifeModule in _modules():
				m.daily()
		dungeons.hourly()
		factions.hourly()
		for m: LifeModule in _extra_list:
			m.hourly()
		s.hour = int(s.hour) + 1


func advance_days(n: int) -> void:
	advance(n * 24)


## A number from data.rules, or the default. A world-settings slider with the same id overrides it.
func rule(id: String, default: float) -> float:
	if s.has("settings") and s.settings.has(id):
		return float(s.settings[id])
	return float(data.get("rules", {}).get(id, default))


# --- World settings (sliders the player sets when starting a world) -----------------
## data "settings": [{ id, label, min, max, step, default }]. A slider whose id is a rule replaces that rule; any
## other slider is a "knob" that data fields refer to by name (aggression_knob, break_knob, recruit_knob...) and
## that scales them. knob("") and unknown knobs are 1.

static func default_settings(world: Dictionary) -> Dictionary:
	var values := {}
	for slider: Dictionary in world.get("settings", []):
		values[slider.id] = float(slider.default)
	return values


func apply_settings(values: Dictionary) -> void:
	for slider: Dictionary in data.get("settings", []):
		if values.has(slider.id):
			s.settings[slider.id] = clampf(float(values[slider.id]), float(slider.min), float(slider.max))


func knob(id: String) -> float:
	if id == "" or not s.has("settings"):
		return 1.0
	return float(s.settings.get(id, 1.0))


# --- Actors, hostility, hand-overs -------------------------------------------------

## How one character (a player, an NPC) stands with a faction. Contracts done raise it with the town's owner.
func add_reputation(actor: String, faction: String, amount: float) -> void:
	if not s.reputation.has(actor):
		s.reputation[actor] = {}
	s.reputation[actor][faction] = float(s.reputation[actor].get(faction, 0.0)) + amount


func reputation_of(actor: String, faction: String) -> float:
	return float(s.reputation.get(actor, {}).get(faction, 0.0))


## Changes hostility at runtime (a treaty, a betrayal, the players' doing). Overrides the data both ways.
func set_hostile(a: String, b: String, hostile: bool) -> void:
	s.hostility[a + "|" + b] = hostile
	s.hostility[b + "|" + a] = hostile


## Someone (a player, a quest) hands a town to a faction, with this many guards.
func hand_over(place: String, faction: String, guards: float, by := "") -> void:
	factions.change_owner(place, faction, "hand_over", by)
	s.settlements[place].guards = guards


## Works out every route from these places now (all places if empty), so the first days don't stall.
func warm_routes(from_places: Array = []) -> void:
	if map.big:
		return   # big maps route on demand (LifePaths); there are no trees to warm
	for id: String in (from_places if not from_places.is_empty() else map.places.keys()):
		map._tree(id)


func new_id() -> int:
	s.next_id = int(s.next_id) + 1
	return int(s.next_id) - 1


# --- Events and news --------------------------------------------------------------

## Records something that happened. kind is a short tag (raid, site_fell, price_spike, contract_posted...).
func event(kind: String, place: String, text: String, extra := {}) -> Dictionary:
	var e := { "id": int(s.next_event), "hour": int(s.hour), "day": day(), "date": date_string(), "place": place,
		"region": map.region_of(place), "kind": kind, "text": text }
	e.merge(extra)
	# Engine code gives its reason codes and audiences as "_because" / "_vis": they become "because" / "vis" only for
	# worlds that ask for them (data "events"). A "because" or "vis" the caller gives itself is always kept.
	if data.has("events"):
		if e.has("_because") and str(e.get("because", "")) == "":
			e.because = e._because
		if e.has("_vis") and not e.has("vis"):
			e.vis = e._vis
		_annotate(e)
	e.erase("_because")
	e.erase("_vis")
	s.next_event = int(s.next_event) + 1
	s.events.append(e)
	var cap := int(rule("max_events", 2000))
	while s.events.size() > cap:
		var old: Dictionary = s.events.pop_front()
		if _archive != null:
			_archive.store_line(JSON.stringify(old))
		event_archived.emit(old)
	if e.get("major", false):
		history._chronicle(text, place, kind)
	gossip.happened(e)
	event_added.emit(e)
	# Heralds cry big events in the towns in reach (LifeRoam; only with data "heralds").
	if data.has("heralds") and factions.roam != null:
		factions.roam.herald(e)
	return e


## Who may know, why, and how much it matters (owner 2026-12-10, research report #1, #2, #5; shared with the TTRPG
## kit, which reads the same keys). With data "events", every event gets:
##   vis: who may know: ["all"], ["gm"], ["party:<id>"] or ["agent:<id>"] (from the caller, else data "vis" per kind)
##   because: a short reason code from the code that made it (data ids, never prose: "rival", "discontent:outshone",
##     "on:raid", "requires:at_war,unrest_above"); a game or a kit turns codes into words from its own data. A caller
##     (a kit, a game) may give its own "because" (even words) and "vis"; those are kept with or without data "events"
##   salience: 0..1, how much it matters: the kind's base (data "salience"), more for major events, famous people and
##     big towns
## Data "events": { vis: { default: ["all"], kinds: { <kind>: [...] } }, because: { <kind>: code } (a code for kinds
##   whose maker gives none), salience: { default: 0.3, major: 0.75, kinds: { <kind>: n }, fame_scale: 100.0,
##   fame_max: 0.25, size: 0.03, size_max: 0.15 } }
func _annotate(e: Dictionary) -> void:
	var ec: Dictionary = data.events
	var vc: Dictionary = ec.get("vis", {})
	if not e.has("vis"):
		e.vis = vc.get("kinds", {}).get(e.kind, vc.get("default", ["all"])).duplicate()
	if not e.has("because") or str(e.because) == "":
		var bc := str(ec.get("because", {}).get(e.kind, ""))
		if bc != "":
			e.because = bc
		else:
			e.erase("because")
	var sc: Dictionary = ec.get("salience", {})
	var v := float(sc.get("kinds", {}).get(e.kind, sc.get("major", 0.75) if e.get("major", false) else sc.get("default", 0.3)))
	var fame := 0.0
	for k: String in ["agent", "by", "subject", "winner"]:
		var a: Dictionary = s.agents.get(str(e.get(k, "")), {})
		if not a.is_empty():
			fame = maxf(fame, float(a.get("fame", 0.0)))
	v += minf(float(sc.get("fame_max", 0.25)), fame / maxf(1.0, float(sc.get("fame_scale", 100.0))))
	var size := float(data.get("settlements", {}).get(str(e.get("place", "")), {}).get("size", 0.0))
	v += minf(float(sc.get("size_max", 0.15)), size * float(sc.get("size", 0.03)))
	e.salience = snappedf(clampf(v, 0.0, 1.0), 0.01)


## Events that have reached a place: carried there by people when the world has data "gossip" (LifeGossip),
## else at travel speed * rules.news_speed.
func news_at(place: String, max_age_days := 30.0) -> Array:
	if gossip.on():
		return gossip.news_at(place, max_age_days)
	var out := []
	var speed := rule("news_speed", 1.0)
	for i in range(s.events.size() - 1, -1, -1):
		var e: Dictionary = s.events[i]
		var age := (int(s.hour) - int(e.hour)) / 24.0
		if age > max_age_days:
			break
		if age >= map.days(e.place, place) / speed:
			out.push_front(e)
	return out


## What people in this place talk about: news that has reached it, newest first. data "rumours":
## { max_age_days, headline_kinds }. headlines_only: only those kinds, in that order. skip: event ids already told.
func rumours_at(place: String, count: int, headlines_only := false, skip: Array = []) -> Array:
	var cfg: Dictionary = data.get("rumours", {})
	var kinds: Array = cfg.get("headline_kinds", [])
	var found: Array = news_at(place, float(cfg.get("max_age_days", 20.0))).filter(func(e):
		return not skip.has(e.id) and (not headlines_only or kinds.has(e.kind)))
	found.sort_custom(func(a, b):
		if headlines_only and a.kind != b.kind:
			return kinds.find(a.kind) < kinds.find(b.kind)
		return int(a.hour) > int(b.hour))
	return found.slice(0, count)


func rumour_line(e: Dictionary) -> String:
	var ago := (int(s.hour) - int(e.hour)) / 24
	var when := "today" if ago < 1 else ("1 day ago" if ago == 1 else "%d days ago" % ago)
	return "%s (%s)" % [e.text, when]


## What changed since an hour, so a world server can send each region only its own news (filter by "region" /
## "regions"): events, settlements that changed owner, garrison or siege, groups that moved or changed (with the
## regions they are in or heading into), and ids of groups that are gone.
func changes_since(since_hour: int) -> Dictionary:
	var places := []
	for p: String in s.place_changed:
		if int(s.place_changed[p]) >= since_hour and s.settlements.has(p):
			var st: Dictionary = s.settlements[p]
			places.append({ "place": p, "region": map.region_of(p), "owner": st.owner, "guards": st.guards, "besieged_by": st.get("besieged_by", "") })
	var moved := []
	for g: Dictionary in s.groups:
		if int(g.get("changed", 0)) >= since_hour:
			var regions := [map.region_of(g.at)]
			if not g.path.is_empty() and not regions.has(map.region_of(g.path[0])):
				regions.append(map.region_of(g.path[0]))
			moved.append({ "id": g.id, "faction": g.faction, "kind": g.kind, "strength": g.strength, "job": g.job,
				"position": group_position(g), "regions": regions })
	var gone: Array = s.removed.filter(func(r): return int(r.hour) >= since_hour).map(func(r): return int(r.id))
	var evs := []
	for i in range(s.events.size() - 1, -1, -1):
		if int(s.events[i].hour) < since_hour:
			break
		evs.push_front(s.events[i])
	return { "events": evs, "places": places, "groups": moved, "gone": gone }


## Where a group is: on the link from "from" to "to", "t" of the way along (0 when standing at "from").
func group_position(g: Dictionary) -> Dictionary:
	if float(g.leg_left) <= 0.0 or g.path.is_empty():
		return { "from": g.at, "to": g.at, "t": 0.0 }
	return { "from": g.at, "to": g.path[0], "t": clampf(1.0 - float(g.leg_left) / maxf(float(g.get("leg_total", 1.0)), 0.01), 0.0, 1.0) }


# --- Danger (read only, for games, GM tools and encounter tables; docs/22) ------------------------------------------

const DANGER_KINDS := ["raid", "clash", "host_marches", "town_taken", "town_ruined", "beaten"]
var _danger_key := ""
var _danger := {}
var _danger_ver := 0   # bumped when groups change between hours (show, hand back, load)


## 0..1: how dangerous a place is now. Each raid, clash, march, fall or beating there in the last `days` days adds
## 0.2, and each band out fighting (monsters' and bandits', or anyone's raid, siege or attack) standing there or on
## a road into it adds 0.15. Reads
## the state only (no dice, nothing saved), so asking never changes the world.
func danger_at(place: String, days := 7) -> float:
	var key := "%d|%d|%d|%d|%d" % [int(s.hour), int(s.next_event), int(s.next_id), _danger_ver, days]
	if key != _danger_key:
		_danger_key = key
		_danger = _danger_table(days)
	return minf(1.0, float(_danger.get(place, 0.0)))


func _danger_table(days: int) -> Dictionary:
	var out := {}
	var since := int(s.hour) - days * 24
	for i in range(s.events.size() - 1, -1, -1):
		var e: Dictionary = s.events[i]
		if int(e.get("hour", 0)) < since:
			break
		if DANGER_KINDS.has(e.kind) and str(e.get("place", "")) != "":
			out[e.place] = float(out.get(e.place, 0.0)) + 0.2
	for g: Dictionary in s.groups:
		var wild := ["monster", "bandit"].has(factions.kind(str(g.faction))) and LifeFactions.FIGHTERS.has(g.job)
		if not wild and not ["raid", "siege", "attack", "take"].has(g.job):
			continue
		out[g.at] = float(out.get(g.at, 0.0)) + 0.15
		if not g.path.is_empty() and float(g.leg_left) > 0.0:
			out[g.path[0]] = float(out.get(g.path[0], 0.0)) + 0.15
	return out


## 0..1: the worst danger on the quickest road from one place to another (both ends and every stop between).
func road_danger(from: String, to: String, days := 7) -> float:
	var worst := danger_at(from, days)
	for stop: String in map.route(from, to).get("stops", []):
		worst = maxf(worst, danger_at(stop, days))
	return worst


## 0..1: a region's danger: the average over its places, with the worst place counting double.
func region_danger(region: String, days := 7) -> float:
	var n := 0
	var sum := 0.0
	var worst := 0.0
	for id: String in map.places:
		if map.region_of(id) == region:
			var d := danger_at(id, days)
			sum += d
			worst = maxf(worst, d)
			n += 1
	return 0.0 if n == 0 else minf(1.0, (sum + worst) / float(n + 1))


## Puts a group at a spot on a road: at "from", "t" of the way to "to", going on to its target from there.
func _put_on_road(g: Dictionary, from: String, to: String, t: float) -> void:
	var who: String = g.get("route_as", g.faction)
	if to == from or t <= 0.0 or not map.places.has(to):
		g.at = from
		g.leg_left = 0.0
		var way := map.route(from, str(g.target), who)
		g.path = [] if way.is_empty() else way.stops.slice(1)
		if g.path.is_empty() and g.at == str(g.target):
			factions._arrive(g)
		return
	if t >= 1.0:
		_put_on_road(g, to, to, 0.0)
		return
	g.at = from
	var rest := map.route(to, str(g.target), who)
	g.path = [to] + ([] if rest.is_empty() else rest.stops.slice(1))
	var leg := map.leg_days(from, to, who) * 24.0
	g.leg_total = leg
	g.leg_left = leg * (1.0 - t)


## Travel days from a place to where a group is now (part way along a road counts).
func days_from(place: String, g: Dictionary) -> float:
	var pos := group_position(g)
	if float(pos.t) <= 0.0:
		return map.days(place, pos.from)
	var leg := map.leg_days(pos.from, pos.to, g.get("faction", ""))
	return minf(map.days(place, pos.from) + float(pos.t) * leg, map.days(place, pos.to) + (1.0 - float(pos.t)) * leg)


func events_of(kind: String) -> Array:
	return s.events.filter(func(e): return e.kind == kind)


func log_lines(from_index := 0) -> PackedStringArray:
	var out := PackedStringArray()
	for i in range(from_index, s.events.size()):
		out.append("%s  %s" % [s.events[i].get("date", str(s.events[i].day)), s.events[i].text])
	return out


# --- Online layer hand-off (the game shows what a watcher can see) ---------------

## A player, party or loaded area. radius in travel days.
func watch(id: String, place: String, radius_days := 0.5) -> void:
	s.watchers[id] = { "place": place, "radius": radius_days }
	for g: Dictionary in groups_seen_by(id):
		group_seen.emit(int(g.id), id)


func unwatch(id: String) -> void:
	s.watchers.erase(id)
	for g: Dictionary in s.groups:
		if g.get("shown_by", "") == id:
			g.shown_by = ""


func groups_seen_by(watcher: String) -> Array:
	var wt: Dictionary = s.watchers.get(watcher, {})
	if wt.is_empty():
		return []
	return _groups_within(str(wt.place), float(wt.radius))


## Groups within some travel days of a place (part way along a road counts), the same answer as testing days_from on
## every group, but from one search around the place instead of one per group (docs/22).
func _groups_within(place: String, radius: float) -> Array:
	var near := {}
	for e: Dictionary in map.within(place, radius):
		near[e.id] = e.days
	var out := []
	for g: Dictionary in s.groups:
		var pos := group_position(g)
		var df: float = near.get(pos.from, INF)
		if float(pos.t) <= 0.0:
			if df <= radius:
				out.append(g)
			continue
		var dt: float = near.get(pos.to, INF)
		if df == INF and dt == INF:
			continue
		var leg := map.leg_days(pos.from, pos.to, g.get("faction", ""))
		if minf(df + float(pos.t) * leg, dt + (1.0 - float(pos.t)) * leg) <= radius:
			out.append(g)
	return out


## Shown groups this watcher should give back: farther than its radius x keep (a little past where they were shown, so
## a group on the edge isn't shown and hidden over and over). The game calls hand_back for each.
func groups_to_hide(watcher: String, keep := 1.25) -> Array:
	var wt: Dictionary = s.watchers.get(watcher, {})
	var mine: Array = s.groups.filter(func(g): return g.get("shown_by", "") == watcher)
	if wt.is_empty():
		return mine
	var seen: Array = _groups_within(str(wt.place), float(wt.radius) * keep)
	return mine.filter(func(g): return not seen.has(g))


## Where a group is on the map, in the map's "at" units: part way along its road when travelling. The game turns this
## into a spot in its scene (game metres, the nearest navmesh point) when it shows the group.
func group_point(g: Dictionary) -> Vector2:
	var pos := group_position(g)
	return map.point_between(pos.from, pos.to, float(pos.t))


## The game takes this group on screen: the sim stops moving it until hand_back.
func show_group(id: int, watcher: String) -> bool:
	var g := factions.group(id)
	if g.is_empty() or g.get("shown_by", "") != "":
		return false
	g.shown_by = watcher
	g.changed = int(s.hour)
	_danger_ver += 1
	return true


## The game gives a shown group back: what is left of it (0 = wiped out) and who beat it.
## where (optional): where the game left it, { "from", "to", "t" } as group_position gives (t = how far along the road
## from "from" to "to"), so the sim goes on from that spot and not from where it was shown.
func hand_back(id: int, strength_left: float, beaten_by := "", where := {}) -> void:
	var g := factions.group(id)
	if g.is_empty():
		return
	g.shown_by = ""
	g.changed = int(s.hour)
	_danger_ver += 1
	var has_spot: bool = not where.is_empty() and map.places.has(str(where.get("from", "")))
	if strength_left <= 0.0:
		# Lost on screen: it is lost where it fell, and never "arrives" (no waiting, no looting) first.
		if has_spot:
			var to := str(where.get("to", where.from))
			g.at = to if float(where.get("t", 0.0)) >= 0.5 and map.places.has(to) else str(where.from)
			g.leg_left = 0.0
		factions.group_lost(g, beaten_by)
		if beaten_by != "":
			event("beaten", g.at, "%s beat %s %s at %s" % [beaten_by, g.faction, g.kind, g.at], { "by": beaten_by, "faction": g.faction })
		return
	# The new strength first, so a group put down at its target arrives as it is now.
	g.strength = strength_left
	if has_spot:
		_put_on_road(g, str(where.from), str(where.get("to", where.from)), clampf(float(where.get("t", 0.0)), 0.0, 1.0))


## The game reports that a lair was wiped out on screen (by a player or anyone). Pays any contract on it.
func report_lair_cleared(place: String, by: String) -> void:
	factions.destroy_lair(place, by)


## Pick a name from data "names" ({ surnames, male, female } lists); "" when the data has none.
## An add-on or game may name the people the engine creates (a people's own name pools): namer.call(ctx) -> String,
## ctx = { gender, place, faction, class, house, role } (whatever the caller knows). "" or no namer: the engine's names.
var namer: Callable


func name_for(ctx: Dictionary) -> String:
	if namer.is_valid():
		return str(namer.call(ctx))
	return ""


## A name for someone new: the namer's, else one from data "names" (a culture's own names when the world has
## "names.cultures" and ctx leads to one: ctx.culture, the place's, its owner's, ctx.faction's; LifeNames).
func new_name(gender := "", ctx := {}) -> String:
	if namer.is_valid():
		var c := ctx.duplicate()
		c.gender = gender
		var n := name_for(c)
		if n != "":
			return n
	return random_name(gender, ctx)


## A made name of a culture ("Family Given"), or one word with kind (given_m, given_f, family, place) for a game
## naming its own things. "" without that culture's samples.
func culture_name(culture: String, kind := "", gender := "") -> String:
	if kind != "":
		return culture_names.make(culture, kind)
	return culture_names.person(culture, gender)


func random_name(gender := "", ctx := {}) -> String:
	if culture_names.on():
		var cul := culture_names.culture_for(ctx)
		if cul != "":
			var made := culture_names.person(cul, gender, str(ctx.get("house", "")))
			if made != "":
				return made
	var n: Dictionary = data.get("names", {})
	var given: Array = n.get(gender, []) if gender != "" else n.get("male", []) + n.get("female", [])
	var sur: Array = n.get("surnames", [])
	if given.is_empty() or sur.is_empty():
		return ""
	return "%s %s" % [sur[rng.randi() % sur.size()], given[rng.randi() % given.size()]]


# --- The archive: old events kept outside memory --------------------------------------
## A plain file, one event per line (JSON), appended as events leave memory. Big worlds keep years of history this
## way without holding it all in memory or in the save; a game that wants SQLite listens to event_archived instead.

var _archive: FileAccess
var archive_path := ""


func set_archive(path: String) -> void:
	archive_path = path
	_archive = FileAccess.open(path, FileAccess.READ_WRITE) if FileAccess.file_exists(path) else FileAccess.open(path, FileAccess.WRITE_READ)
	if _archive != null:
		_archive.seek_end()


## Archived events at or within reach_days of a place (any place with ""), from since_day on, oldest first.
func archived(place := "", since_day := 0, reach_days := 0.0) -> Array:
	if _archive == null:
		return []
	_archive.flush()
	var near := {}
	if place != "":
		near[place] = true
		for n: Dictionary in map.within(place, reach_days):
			near[n.id] = true
	var out := []
	var f := FileAccess.open(archive_path, FileAccess.READ)
	if f == null:
		return []
	while not f.eof_reached():
		var line := f.get_line()
		if line == "":
			continue
		var e = JSON.parse_string(line)
		if e is Dictionary and int(e.get("day", 0)) >= since_day and (place == "" or near.has(e.get("place", ""))):
			out.append(e)
	return out


# --- Money (docs/19-dice-and-money.md) ---------------------------------------------

## Coins (as data writes them, may have a fraction) to whole units: coins * scale, rounded half to even.
static func units_of(coins_in: float, scale: int) -> int:
	var v := coins_in * float(scale)
	var f := floorf(v)
	var n := int(f)
	var frac := v - f
	if frac > 0.5 or (frac == 0.5 and n % 2 != 0):
		n += 1
	return n


## Coins to whole units with this world's scale.
func to_units(coins_in: float) -> int:
	return units_of(coins_in, money_scale)


## Units (a stored balance) to coins, for reading and showing: units / scale.
func coins(units: Variant) -> float:
	return float(units) / float(money_scale)


## A share of an amount of units (a fine of 10%...), rounded half to even.
static func share_units(units: int, share: float) -> int:
	return units_of(float(units) * share, 1)


## Moves exactly `units` from one holder's field to another's (agent "money", faction "money", settlement
## "treasury"...). Nothing is made or lost. Returns units.
func pay(from: Dictionary, from_key: String, to: Dictionary, to_key: String, units: int) -> int:
	from[from_key] = int(from.get(from_key, 0)) - units
	to[to_key] = int(to.get(to_key, 0)) + units
	return units


## Money made or spent outside the world's holders (taxes, trade with a market, visitors, a fire): adds units
## (negative: takes them).
func add_money(holder: Dictionary, key: String, units: int) -> void:
	holder[key] = int(holder.get(key, 0)) + units


## Readers in coins (what games and the kit show): an agent's money, a town's treasury, a faction's money.
func money_of(agent_id: String) -> float:
	return coins(s.agents.get(agent_id, {}).get("money", 0))


func treasury_of(place: String) -> float:
	return coins(s.settlements.get(place, {}).get("treasury", 0))


func faction_money(f: String) -> float:
	return coins(s.factions.get(f, {}).get("money", 0))


# Every stored balance as an int. convert: an old save (coins as floats, before money_units) is turned into units
# once; otherwise only made int again (a JSON load reads every number as a float).
func _money_ints(convert: bool) -> void:
	var fix := func(d: Dictionary, k: String) -> void:
		if d.has(k):
			d[k] = to_units(float(d[k])) if convert else int(d[k])
	for id: String in s.get("agents", {}):
		fix.call(s.agents[id], "money")
	for id: String in s.get("factions", {}):
		fix.call(s.factions[id], "money")
	for id: String in s.get("settlements", {}):
		fix.call(s.settlements[id], "treasury")
	for id: String in s.get("lairs", {}):
		fix.call(s.lairs[id], "money")
	for id: String in s.get("contracts", {}):
		fix.call(s.contracts[id], "paid")
	for g: Dictionary in s.get("groups", []):
		fix.call(g, "paid")
	s.money_units = true


# --- Save -----------------------------------------------------------------------

func to_dict() -> Dictionary:
	var out := s.duplicate(true)
	out.closed_links = map.closed.keys()
	out.link_passes = map.passes.duplicate(true)
	out.rng_seed = str(rng.seed)
	out.rng_state = str(rng.state)
	out.rng_stream = str(rng.stream)
	out.rng_kind = "pcg32"
	return out


## An exact save (Godot's binary form). Use this when the future must not change after a load: Godot's JSON reader
## is off in the last digit for about a third of decimal numbers, and over months the world drifts apart.
## JSON (to_dict) is fine for viewing, tools and servers that can live with that drift.
func to_bytes() -> PackedByteArray:
	return var_to_bytes(to_dict())


func from_bytes(bytes: PackedByteArray) -> void:
	from_dict(bytes_to_var(bytes))


## Puts a save's dice back (docs/19-dice-and-money.md). A save from before LifeRng (no "rng_kind": it held Godot's
## RandomNumberGenerator) gets set_seed(its old rng_state), default stream: it loads and runs, on a new sequence.
static func load_rng(r: LifeRng, state: Dictionary) -> void:
	if str(state.get("rng_kind", "")) == "pcg32":
		r.set_seed(int(str(state.rng_seed)), int(str(state.get("rng_stream", LifeRng.DEFAULT_STREAM))))
		r.state = int(str(state.rng_state))
	else:
		r.set_seed(int(str(state.get("rng_state", state.get("rng_seed", 1)))))


func from_dict(state: Dictionary) -> void:
	s = state.duplicate(true)
	_money_ints(not s.get("money_units", false))   # an old save's float coins become units, once
	for m: LifeModule in _modules():
		m.s = s
		m.loaded()
	load_rng(rng, s)
	detail._day = -1
	_danger_key = ""
	_danger_ver += 1
	map.closed.clear()
	for key: String in s.get("closed_links", []):
		map.closed[key] = true
	map.passes = s.get("link_passes", {}).duplicate(true)
	map.clear_cache()


# --- Lite (Auto-Life Lite, docs/15-lite.md) ---------------------------------------------
# A small game's profile: the same engine with small defaults, and public calls so a game never touches w.s.
# Nothing here runs unless called; full worlds are unchanged.

## World data for a small game: config (any world data) over the Lite defaults below. config may also carry
##   days_per_year (360): a calendar of one month of that many days, unless config has its own "calendar";
##   hour_seconds (1.0): game seconds one engine hour stands for (kept in data "lite"; advance_seconds, "seconds");
##   places: ids or place dictionaries, in order; no links are needed (default: one place "here").
static func lite_data(config := {}) -> Dictionary:
	var d := config.duplicate(true)
	var dpy := int(d.get("days_per_year", 360))
	d.erase("days_per_year")
	var lc: Dictionary = d.get("lite", {})
	lc.hour_seconds = float(d.get("hour_seconds", lc.get("hour_seconds", 1.0)))
	d.erase("hour_seconds")
	d.lite = lc
	d.profile = "lite"
	if not d.has("calendar"):
		d.calendar = { "start": [1, 1, 1], "days_per_month": dpy, "months": 1 }
	var places := []
	for i in d.get("places", ["here"]).size():
		var p = d.get("places", ["here"])[i]
		var pd: Dictionary = { "id": str(p) } if not p is Dictionary else p.duplicate(true)
		pd.merge({ "kind": "town", "region": "here", "at": [i, 0] }, false)
		places.append(pd)
	d.places = places
	d.merge({ "seed": 1, "lifespan": { "old_age": 1000000 }, "memory": { "keep": 12, "dates": false },
		"opinions": { "repeat": "refresh", "cap": 20.0 } }, false)
	var rules: Dictionary = d.get("rules", {})
	rules.merge({ "march_every": 1000000, "allegiance_every": 1000000, "max_events": 400 }, false)
	d.rules = rules
	return d


## A new Lite world (see lite_data).
static func lite(config := {}) -> LifeWorld:
	return LifeWorld.new(lite_data(config))


func is_lite() -> bool:
	return str(data.get("profile", "")) == "lite"


## Game seconds per engine hour (data lite.hour_seconds; 1.0 when not set).
func hour_seconds() -> float:
	return float(data.get("lite", {}).get("hour_seconds", 1.0))


## Hours in this world's year (from the calendar).
func year_hours() -> int:
	return history._year_days(history.year()) * 24


## Runs to an hour (nothing when it is already past).
func advance_to(target_hour: int) -> void:
	if target_hour > hour:
		advance(target_hour - hour)


## Runs on by game seconds; the part of an hour left over is kept (in the save) for the next call.
func advance_seconds(seconds: float) -> void:
	var t := float(s.get("lite_carry", 0.0)) + seconds / maxf(0.000001, hour_seconds())
	var n := int(floor(t + 0.000001))
	s.lite_carry = t - n
	advance(n)


## The id of the newest event (0 before any). Events have rising ids; the list keeps only the newest (max_events).
func last_event_id() -> int:
	return int(s.next_event) - 1


## Events newer than an id, oldest first (only these kinds when kinds is not empty).
func events_since(after_id: int, kinds: Array = []) -> Array:
	var out := []
	for i in range(s.events.size() - 1, -1, -1):
		var e: Dictionary = s.events[i]
		if int(e.id) <= after_id:
			break
		if kinds.is_empty() or kinds.has(e.kind):
			out.push_front(e)
	return out


## Named people by role and faction ("" = any), living only unless all, sorted by id.
func find_agents(role := "", faction := "", all := false) -> Array:
	var out := []
	for a: Dictionary in s.agents.values():
		if (role == "" or a.get("role", "") == role) and (faction == "" or a.get("faction", "") == faction) \
				and (all or agents.alive(a.id)):
			out.append(a)
	out.sort_custom(func(x, y): return str(x.id) < str(y.id))
	return out


## A faction's men (its pool).
func pool(f: String) -> float:
	return float(s.factions.get(f, {}).get("pool", 0.0))


func set_pool(f: String, men: float) -> void:
	if s.factions.has(f):
		s.factions[f].pool = men


func faction_alive(f: String) -> bool:
	return bool(s.factions.get(f, {}).get("alive", false))


## Raises or ends a faction without any event (a game's own story did it).
func set_alive(f: String, alive: bool) -> void:
	if s.factions.has(f):
		s.factions[f].alive = alive


## Gives a place to a faction quietly (no event, no history; hand_over and factions.change_owner tell the world).
func set_owner(place: String, f: String) -> void:
	if s.settlements.has(place):
		s.settlements[place].owner = f
		s.place_changed[place] = int(s.hour)


func place_owner(place: String) -> String:
	return str(s.settlements.get(place, {}).get("owner", ""))


## A new number for making ids (the same counter the engine uses for its new people's ids, saved).
func next_count() -> int:
	s.gen_count = int(s.get("gen_count", 0)) + 1
	return int(s.gen_count)
