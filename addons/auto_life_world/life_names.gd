class_name LifeNames
extends RefCounted
## Per-culture names (data "names.cultures"; docs/02-data-format.md). Each culture has sample names; new names are made
## from them by a small letter chain (Markov chain): which letter follows the last few letters in the samples. So a
## culture's new names sound like its samples without copying them. Not a module: off without the data (no rng draws),
## and the chains are a pure cache of the data. The only state is the culture's recent names, in w.s.made_names, so a
## name is not made twice soon (saved with the world).
##
## names.cultures.<id>:
##   samples   { given_m, given_f, given, family, place } lists, or one list used for every kind
##   min, max  name length in letters (default 3 and 12)
##   order     letters the chain looks back (default 2; 3 copies the samples more closely)
##   tries     attempts before giving up (default 20)
##   keep      recent names remembered so they are not made again (default 200)
## names.default_culture: the culture for someone whose place and faction have none.

var w
## culture -> kind -> { order, next: { key: [letters] } }, built when first needed.
var _chains := {}
## culture -> kind -> { lower-case sample: true }
var _samples := {}


func _init(world) -> void:
	w = world


func _cultures() -> Dictionary:
	return w.data.get("names", {}).get("cultures", {})


func on() -> bool:
	return not _cultures().is_empty()


## The culture for a name: ctx.culture, else the place's (place data, then its settlement), else the owner's or
## ctx.faction's, else names.default_culture. "" when the world has no cultures or none of these fits.
func culture_for(ctx: Dictionary) -> String:
	var cs := _cultures()
	if cs.is_empty():
		return ""
	var c := str(ctx.get("culture", ""))
	if cs.has(c):
		return c
	var p := str(ctx.get("place", ""))
	if p != "":
		c = str(w.map.places.get(p, {}).get("culture", ""))
		if cs.has(c):
			return c
		c = str(w.s.get("settlements", {}).get(p, {}).get("culture", ""))
		if cs.has(c):
			return c
		c = _faction_culture(str(w.s.get("settlements", {}).get(p, {}).get("owner", "")))
		if cs.has(c):
			return c
	c = _faction_culture(str(ctx.get("faction", "")))
	if cs.has(c):
		return c
	c = str(w.data.get("names", {}).get("default_culture", ""))
	return c if cs.has(c) else ""


func _faction_culture(f: String) -> String:
	if f == "":
		return ""
	return str(w.data.get("factions", {}).get(f, {}).get("culture", ""))


## A full name "Family Given" (the engine's order, as in random_name) of a culture; "" when it has no samples.
func person(culture: String, gender := "", house := "") -> String:
	var kind := "given_f" if gender == "female" else "given_m" if gender == "male" else ("given_f" if w.rng.randf() < 0.5 else "given_m")
	var given := make(culture, kind)
	if given == "":
		return ""
	var family := house if house != "" else make(culture, "family")
	return given if family == "" else "%s %s" % [family, given]


## One new word of a culture: kind is given_m, given_f, given, family or place. "" when there are no samples for it.
func make(culture: String, kind: String) -> String:
	var ch := _chain(culture, kind)
	if ch.is_empty():
		return ""
	var cfg: Dictionary = _cultures().get(culture, {})
	var lo := int(cfg.get("min", 3))
	var hi := int(cfg.get("max", 12))
	var keep := int(cfg.get("keep", 200))
	if not w.s.has("made_names"):
		w.s.made_names = {}
	if not w.s.made_names.has(culture):
		w.s.made_names[culture] = []
	var recent: Array = w.s.made_names[culture]
	var seen: Dictionary = _samples[culture][kind]
	var last := ""
	for t in int(cfg.get("tries", 20)):
		var word := _walk(ch, hi)
		if word == "":
			continue
		last = word
		if word.length() < lo or seen.has(word.to_lower()) or _stutters(word) or recent.has(word):
			continue
		_remember(recent, word, keep)
		return word
	# Nothing new came out: a near miss rather than nothing (still never longer than max).
	if last == "":
		var all: Array = seen.keys()
		last = _cap(str(all[w.rng.randi() % all.size()]))
	_remember(recent, last, keep)
	return last


static func _cap(word: String) -> String:
	return word.left(1).to_upper() + word.substr(1)


func _remember(recent: Array, word: String, keep: int) -> void:
	recent.append(word)
	while recent.size() > keep:
		recent.pop_front()


## Three of a letter in a row ("Annna") or a two-letter run said three times ("Lalala").
static func _stutters(word: String) -> bool:
	var l := word.to_lower()
	for i in range(2, l.length()):
		if l[i] == l[i - 1] and l[i] == l[i - 2]:
			return true
	for i in range(5, l.length()):
		if l.substr(i - 5, 2) == l.substr(i - 3, 2) and l.substr(i - 3, 2) == l.substr(i - 1, 2):
			return true
	return false


func _walk(ch: Dictionary, hi: int) -> String:
	var order := int(ch.order)
	var nxt: Dictionary = ch.next
	var key := "^".repeat(order)
	var out := ""
	while out.length() <= hi:
		var opts: Array = nxt.get(key, [])
		if opts.is_empty():
			break
		var c: String = opts[w.rng.randi() % opts.size()]
		if c == "$":
			return _cap(out) if out.length() > 0 else ""
		out += c
		key = (key + c).right(order)
	return ""   # ran past max: no clean ending


## Samples of a culture for a kind: its own list, else a near kind's (given_m <-> given, family <- given...).
func _sample_list(culture: String, kind: String) -> Array:
	var sm = _cultures().get(culture, {}).get("samples", [])
	if sm is Array:
		return sm
	if not sm is Dictionary:
		return []
	var tries := { "given_m": ["given_m", "given", "given_f"], "given_f": ["given_f", "given", "given_m"],
		"given": ["given", "given_m", "given_f"], "family": ["family", "given", "given_m", "given_f"],
		"place": ["place", "family", "given"] }
	for k: String in tries.get(kind, [kind]):
		if sm.get(k, []) is Array and not sm.get(k, []).is_empty():
			return sm[k]
	return []


func _chain(culture: String, kind: String) -> Dictionary:
	if _chains.has(culture) and _chains[culture].has(kind):
		return _chains[culture][kind]
	if not _chains.has(culture):
		_chains[culture] = {}
		_samples[culture] = {}
	var order := clampi(int(_cultures().get(culture, {}).get("order", 2)), 1, 4)
	var nxt := {}
	var seen := {}
	for raw in _sample_list(culture, kind):
		var word := str(raw).strip_edges().to_lower()
		if kind != "place":
			word = word.replace(" ", "")   # a person's name is one word each, so "Family Given" splits cleanly
		if word == "":
			continue
		seen[word] = true
		var key := "^".repeat(order)
		for c in word + "$":
			if not nxt.has(key):
				nxt[key] = []
			nxt[key].append(c)
			key = (key + c).right(order)
	var ch := {} if nxt.is_empty() else { "order": order, "next": nxt }
	_chains[culture][kind] = ch
	_samples[culture][kind] = seen
	return ch
