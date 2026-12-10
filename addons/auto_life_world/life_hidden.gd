class_name LifeHidden
extends LifeModule
## Hidden places (owner, 2026-12-10, L60: "close towns can know [they] are nearby and maybe a merchant has been there,
## can find sherpas and get taken there or just happen to find em"). A hidden place is in the world and lives (its
## people, market, rumours), but it is not on public maps: the game asks is_hidden() before drawing it.
##
## Who knows what:
##   - **That it is near:** every town within "near_days" knows there is something there (a hint, by region and
##     rough direction; the words come from the data). hints_at(place).
##   - **The way:** a few named people (by role: merchants, hunters, guides...) from nearby towns know how to get there.
##     Only they (and players who learned it) can lead others; the sim's merchants trade there only if they know the
##     way, and background trade (porters, carts) does not reach it unless "trade" is true. Each week someone who knows
##     the way may teach a named person where they are ("teach"), so knowledge spreads slowly.
## How a player finds it (the game calls these; all saved per player id):
##   - learn the way from someone who knows (LifeTalk talk.show_way(place), or learn(player, place, from));
##   - hire a guide (guides(place), hire(player, place, guide)): the game takes the party there and calls found();
##   - search an area they have a hint for (search(player, at)), or stumble on it (stumble(player, at)): seeded chances.
## A place found or learned is known to that player; tell(from, to, place) passes it on (players telling players).
##
## Data "hidden": { near_days: 1.5, know_way: 2 (named people who know the way at the start), roles: ["merchant", ...],
##   teach: 0.02 (a week, per knower), guide_fee: 40.0, search: 0.25, search_days: 1.0, stumble: 0.02, trade: false,
##   hint: "PLACEHOLDER %s: something lies %s of here" (region, direction), text: { found: "PLACEHOLDER %s finds %s" },
##   difficulty: 0.0 (0..1, makes searching harder: chance x (1 - difficulty); a tabletop host maps it to a DC),
##   hint_news: 0.0 (a week, per hidden place: a hint is told as news at a nearby town, so word of mouth carries it),
##   text: { found, learned, hint } (optional event words),
##   places: { <place id>: { the same keys, per place } } }
## A place can also carry "hidden": true (or the same keys) in its own map entry.
## "who" is any id: a person (an agent), a player, or a party or group the game keeps; parties know what they found.
## API: on(), is_hidden(place), knows_way(who, place), known_by(place), knowers(place), hints_at(place), difficulty,
##   learn, tell, guides, hire, search, stumble, found(who, place, how), found_by(place), visible_to(place, who),
##   set_hidden(place, hidden) (an override for the game or a GM; saved).
## Signals: place_found(who, place, how); way_learned(who, place, from, how) whenever anyone learns the way (found,
##   told, taught, guided); hidden_changed(place, hidden).

signal place_found(who: String, place: String, how: String)
signal way_learned(who: String, place: String, from: String, how: String)
signal hidden_changed(place: String, hidden: bool)

const DIRS := ["east", "north-east", "north", "north-west", "west", "south-west", "south", "south-east"]


func _cfg() -> Dictionary:
	return data.get("hidden", {})


func on() -> bool:
	return not s.get("hidden", {}).is_empty() or not _places().is_empty()


var _list := {}


## The hidden places and their settings (from data "hidden.places" and places marked "hidden"), worked out once.
func _places() -> Dictionary:
	if _list.is_empty():
		for id: String in _cfg().get("places", {}):
			_list[id] = _cfg().places[id]
		for p: Dictionary in data.get("places", []):
			var h: Variant = p.get("hidden", null)
			if h is Dictionary:
				_list[p.id] = h
			elif h == true:
				_list[p.id] = {}
		_list["__done"] = true
	return _data_places()


var _plist := {}


func _data_places() -> Dictionary:
	if _plist.is_empty() and _list.size() > 1:
		for k: String in _list:
			if k != "__done":
				_plist[k] = _list[k]
	return _plist


func _opt(place: String, key: String, def: Variant) -> Variant:
	return _places().get(place, {}).get(key, _cfg().get(key, def))


func setup() -> void:
	if not on():
		return
	s.hidden = {}
	for place: String in _places():
		s.hidden[place] = { "way": [], "found": {} }
		# A few named people of nearby towns, of the listed roles, know the way.
		var roles: Array = _opt(place, "roles", ["merchant", "hunter", "adventurer", "mercenary"])
		var cands := []
		for near: Dictionary in w.map.within(place, float(_opt(place, "near_days", 1.5)) * 2.0):
			for id: String in s.get("notables", {}).get(near.id, []):
				var a: Dictionary = s.agents.get(id, {})
				if not a.is_empty() and roles.has(str(a.get("role", ""))):
					cands.append(id)
		for a: Dictionary in s.agents.values():
			if roles.has(str(a.get("role", ""))) and not cands.has(a.id) and w.map.days(str(a.get("home", "")), place) <= float(_opt(place, "near_days", 1.5)) * 2.0:
				cands.append(a.id)
		for i in int(_opt(place, "know_way", 2)):
			if cands.is_empty():
				break
			var pick: String = cands.pop_at(w.rng.randi() % cands.size())
			s.hidden[place].way.append(pick)


func loaded() -> void:
	_list.clear()
	_plist.clear()


# --- Reading ---------------------------------------------------------------------------------

func is_hidden(place: String) -> bool:
	var h: Variant = s.get("hidden", {}).get(place, null)
	return h != null and not h.get("off", false)


## The game or a GM hides a place, or shows it to everyone (saved; a data place can be shown and hidden again).
func set_hidden(place: String, hidden: bool) -> void:
	if not s.has("hidden"):
		s.hidden = {}
	if not s.hidden.has(place):
		if not hidden:
			return
		s.hidden[place] = { "way": [], "found": {} }
	s.hidden[place].off = not hidden
	hidden_changed.emit(place, hidden)


## How hard it is to find by searching (0..1, data "difficulty").
func difficulty(place: String) -> float:
	return float(_opt(place, "difficulty", 0.0))


## Everyone who knows the way: named people, and players or parties who found it or were told. { id: how }
func known_by(place: String) -> Dictionary:
	var out := {}
	for id: String in knowers(place):
		out[id] = "way"
	for id: String in found_by(place):
		out[id] = str(found_by(place)[id].get("how", "found"))
	return out


## Who may hear of it: the person (an agent) or the party/player who found it (events "vis").
func _vis_of(who: String) -> String:
	return ("agent:" if s.agents.has(who) else "party:") + who


func _learned(who: String, place: String, from: String, how: String) -> void:
	way_learned.emit(who, place, from, how)
	if _cfg().get("text", {}).has("learned"):
		w.event("way_learned", place, str(_cfg().text.learned) % [s.agents.get(who, {}).get("name", who), place],
			{ "agent": who, "by": from, "how": how, "_vis": [_vis_of(who)], "_because": how })


## Does this person (an agent or a player id) know the way there? Its own people always do.
func knows_way(who: String, place: String) -> bool:
	if not is_hidden(place):
		return true
	var h: Dictionary = s.get("hidden", {}).get(place, {})
	if h.get("way", []).has(who) or h.get("found", {}).has(who):
		return true
	var a: Dictionary = s.agents.get(who, {})
	return not a.is_empty() and str(a.get("home", "")) == place


## Should the game show this place to this player (on their map, in their journal)?
func visible_to(place: String, who: String) -> bool:
	return not is_hidden(place) or knows_way(who, place)


func knowers(place: String) -> Array:
	return s.get("hidden", {}).get(place, {}).get("way", []).filter(func(id): return s.agents.has(id) and s.agents[id].state != "dead")


func found_by(place: String) -> Dictionary:
	return s.get("hidden", {}).get(place, {}).get("found", {})


## What people here know of hidden places near them: [{ place, region, direction, days, text }]. The place id is for the
## game's logic; what a player is told is "text" (from data "hint"), never the name.
func hints_at(place: String) -> Array:
	var out := []
	for hp: String in s.get("hidden", {}):
		if hp == place or not is_hidden(hp):
			continue
		var d := w.map.days(place, hp)
		if d <= float(_opt(hp, "near_days", 1.5)):
			var dir := _direction(place, hp)
			var reg := w.map.region_of(hp)
			var tx := str(_opt(hp, "hint", "PLACEHOLDER %s: something lies %s of here"))
			out.append({ "place": hp, "region": reg, "direction": dir, "days": snappedf(d, 0.1),
				"text": tx % [reg, dir] if tx.count("%s") == 2 else tx })
	return out


func _direction(from: String, to: String) -> String:
	var a: Array = w.map.places.get(from, {}).get("at", [])
	var b: Array = w.map.places.get(to, {}).get("at", [])
	if a.size() < 2 or b.size() < 2:
		return ""
	# Map y grows south (screen and game z): north is up.
	var ang := atan2(-(float(b[1]) - float(a[1])), float(b[0]) - float(a[0]))
	return DIRS[posmod(int(round(ang / (PI / 4.0))), 8)]


# --- Finding ----------------------------------------------------------------------------------

## Someone learns the way (from a person who knows it, a map, a player's word).
func learn(who: String, place: String, from := "") -> bool:
	if not is_hidden(place) or knows_way(who, place) or (from != "" and not knows_way(from, place)):
		return false
	if s.agents.has(who):
		s.hidden[place].way.append(who)
	else:
		s.hidden[place].found[who] = { "day": w.day(), "how": "told", "by": from }
	_learned(who, place, from, "told")
	return true


## A player (or anyone) has reached it: it is theirs to know from now on.
func found(who: String, place: String, how := "found") -> void:
	if not is_hidden(place) or s.hidden[place].found.has(who):
		return
	s.hidden[place].found[who] = { "day": w.day(), "how": how }
	if s.agents.has(who) and not s.hidden[place].way.has(who):
		s.hidden[place].way.append(who)
	place_found.emit(who, place, how)
	_learned(who, place, "", how)
	if _cfg().get("text", {}).has("found"):
		w.event("hidden_found", place, str(_cfg().text.found) % [s.agents.get(who, {}).get("name", who), place],
			{ "agent": who, "how": how, "quiet_place": true, "_vis": [_vis_of(who)], "_because": how })


func tell(from: String, to: String, place: String) -> bool:
	return learn(to, place, from)


## People who know the way and are where the player is (or within a day): they could guide. [{ id, name, fee }]
func guides(place: String, at := "") -> Array:
	var out := []
	for id: String in knowers(place):
		var a: Dictionary = s.agents[id]
		if a.state == "away" or (at != "" and w.map.days(str(a.get("at", "")), at) > 1.0):
			continue
		var fee := float(_opt(place, "guide_fee", 40.0)) * (0.5 + float(a.traits.get("greed", 0.5)))
		out.append({ "id": id, "name": a.get("name", id), "fee": snappedf(fee, 1.0) })
	return out


## The player hires a guide: the guide is paid by the game; the way is the player's once they arrive (the game calls
## found(player, place, "guided") on arrival, or this does it at once when "now" is true).
func hire(who: String, place: String, guide: String, now := false) -> bool:
	if not knowers(place).has(guide):
		return false
	w.agents.remember(s.agents[guide], "guides someone to a hidden place")
	if now:
		found(who, place, "guided")
	return true


## A player searches the country round "at" for something they have heard of. Returns the place found, or "".
func search(who: String, at: String) -> String:
	for h: Dictionary in hints_at(at):
		if knows_way(who, h.place) or float(h.days) > float(_opt(h.place, "search_days", 1.0)):
			continue
		if w.rng.randf() < float(_opt(h.place, "search", 0.25)) * (1.0 - difficulty(h.place)):
			found(who, h.place, "searched")
			return h.place
	return ""


## Wandering near one without looking. Returns the place found, or "".
func stumble(who: String, at: String) -> String:
	for hp: String in s.get("hidden", {}):
		if not is_hidden(hp) or knows_way(who, hp) or w.map.days(at, hp) > float(_opt(hp, "search_days", 1.0)):
			continue
		if w.rng.randf() < float(_opt(hp, "stumble", 0.02)):
			found(who, hp, "stumbled")
			return hp
	return ""


## Merchants and background trade: may goods go between these two places?
func may_trade(a: Dictionary, place: String) -> bool:
	return not is_hidden(place) or knows_way(str(a.get("id", "")), place)


func trade_open(from: String, to: String) -> bool:
	if s.get("hidden", {}).is_empty():
		return true
	for p: String in [from, to]:
		if is_hidden(p) and not bool(_opt(p, "trade", false)):
			return false
	return true


# --- The week: knowledge spreads slowly ---------------------------------------------------------

func daily() -> void:
	if s.get("hidden", {}).is_empty() or w.day() % 7 != 4:
		return
	for place: String in s.hidden:
		if not is_hidden(place):
			continue
		# Now and then a hint is told as news at a town nearby, and word of mouth carries it on.
		var hn := float(_opt(place, "hint_news", 0.0))
		if hn > 0.0 and w.rng.randf() < hn:
			var towns := []
			for near: Dictionary in w.map.within(place, float(_opt(place, "near_days", 1.5))):
				if near.id != place and s.settlements.has(near.id):
					towns.append(near.id)
			if not towns.is_empty():
				var at: String = towns[w.rng.randi() % towns.size()]
				var tx := str(_cfg().get("text", {}).get("hint", "PLACEHOLDER talk of something %s of %s"))
				w.event("hidden_hint", at, tx % [_direction(at, place), at] if tx.count("%s") == 2 else tx,
					{ "hint_of": place, "region": w.map.region_of(place), "direction": _direction(at, place) })
		var chance := float(_opt(place, "teach", 0.02))
		for id: String in knowers(place):
			if w.rng.randf() >= chance:
				continue
			var a: Dictionary = s.agents[id]
			var here: Array = s.get("notables", {}).get(str(a.get("at", "")), [])
			var pool := here.filter(func(x): return x != id and s.agents.has(x) and s.agents[x].state != "dead" and not s.hidden[place].way.has(x))
			if pool.is_empty():
				continue
			var who: String = pool[w.rng.randi() % pool.size()]
			s.hidden[place].way.append(who)
			_learned(who, place, id, "taught")
