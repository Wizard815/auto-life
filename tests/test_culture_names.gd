extends SceneTree
## Per-culture names (data "names.cultures", life_names.gd; docs/02-data-format.md). Run:
##   godot --headless --path . -s tests/test_culture_names.gd
## Off without the data (no rng draws), names made from samples (not copies, within length, not repeated), the
## culture picked from ctx, the place, its owner or the faction, a game's namer still first, seeded and saved.

var failed := 0
var passed := 0

const SOFT := ["Lirava", "Melosa", "Talinor", "Serivan", "Olamire", "Velisa", "Marovel", "Taniel", "Selora", "Livanor", "Amorel",
	"Nerivan", "Pelisa", "Ravolin", "Simara", "Teloria", "Valorin", "Lomira", "Saverin", "Moralis"]
const HARD := ["Krogar", "Durnak", "Brakka", "Gorvek", "Thrandok", "Kazgor", "Rugnar", "Drakkel", "Borgun", "Hrothak", "Grimdal",
	"Vorkan", "Tarkus", "Brodnek", "Kargun", "Dolgrim", "Hakkon", "Murdak", "Gorrak", "Skarnok"]


func check(ok: bool, what: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("FAIL: ", what)


func vale() -> Dictionary:
	return LifeWorld.load_json("res://tests/data/fantasy_vale.json")


func with_cultures(extra := {}) -> Dictionary:
	var d := vale()
	d.names = { "cultures": {
		"soft": { "samples": SOFT, "min": 4, "max": 9 },
		"hard": { "samples": { "given_m": HARD.slice(0, 10), "given_f": SOFT.slice(0, 10), "family": HARD.slice(10) }, "min": 3, "max": 9, "order": 2 },
	} }
	d.names.merge(extra, true)
	for p: Dictionary in d.places:
		if p.id == "kingsreach":
			p.culture = "soft"
	d.factions.rebels.culture = "hard"
	return d


func _init() -> void:
	_off()
	_made()
	_pick()
	_namer_first()
	_seeded_and_saved()
	print("culture names: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _off() -> void:
	var w := LifeWorld.new(vale())
	var before := w.rng.state
	var n := w.new_name("male", { "place": "kingsreach", "faction": "crown" })
	check(n == "" and w.rng.state == before, "no names data: no name and no rng draw")
	check(not w.culture_names.on() and w.culture_names.culture_for({ "culture": "soft" }) == "", "no cultures: off")
	var d := vale()
	d.names = { "surnames": ["PLACEHOLDER Fam"], "male": ["PLACEHOLDER Him"], "female": ["PLACEHOLDER Her"] }
	var w2 := LifeWorld.new(d)
	var w3 := LifeWorld.new(d.duplicate(true))
	check(w2.new_name("male", { "place": "kingsreach" }) == w3.random_name("male") and w2.rng.state == w3.rng.state, "plain lists: the old pick, same draws")
	check(not w2.s.has("made_names"), "plain lists keep no culture state")


func _made() -> void:
	var w := LifeWorld.new(with_cultures())
	var seen := {}
	var lower := {}
	for s: String in SOFT:
		lower[s.to_lower()] = true
	var ok_len := true
	var copies := 0
	var stutter := 0
	for i in 60:
		var g := w.culture_name("soft", "given_m")
		ok_len = ok_len and g.length() >= 4 and g.length() <= 9 and g == g.left(1).to_upper() + g.substr(1)
		if lower.has(g.to_lower()):
			copies += 1
		if LifeNames._stutters(g):
			stutter += 1
		seen[g] = true
	check(ok_len, "made names keep the culture's length and start with a capital")
	check(copies == 0, "made names never copy a sample (%d did)" % copies)
	check(stutter == 0, "no stutters like Annna")
	check(seen.size() >= 50, "60 names, few or no repeats (%d different)" % seen.size())
	var full := w.culture_name("hard", "", "female")
	check(full.split(" ").size() == 2, "a full name is \"Family Given\": %s" % full)
	check(w.culture_name("hard", "place") != "", "a place kind falls back to the culture's other samples")
	check(w.culture_name("nobody", "given") == "", "an unknown culture makes nothing")
	check(LifeNames._stutters("Lalala") and LifeNames._stutters("Annna") and not LifeNames._stutters("Lirava"), "stutter check")
	check(w.s.made_names.soft.size() <= 200, "recent names are capped")


func _pick() -> void:
	var w := LifeWorld.new(with_cultures({ "default_culture": "soft" }))
	var cn: LifeNames = w.culture_names
	check(cn.culture_for({ "place": "kingsreach" }) == "soft", "the place's own culture")
	check(cn.culture_for({ "place": "stonegate" }) == "hard", "else its owner's culture (stonegate is the rebels')")
	check(cn.culture_for({ "faction": "rebels" }) == "hard", "the faction's culture")
	check(cn.culture_for({ "culture": "hard", "place": "kingsreach" }) == "hard", "ctx.culture first")
	check(cn.culture_for({ "place": "ironford" }) == "soft", "no culture anywhere: the default culture")
	var w2 := LifeWorld.new(with_cultures())
	check(w2.culture_names.culture_for({ "place": "ironford" }) == "", "no default: none")
	var hn := w.new_name("male", { "faction": "rebels", "house": "Krogarsson" })
	check(hn.begins_with("Krogarsson "), "a house keeps its name: %s" % hn)
	# The engine's own new people get culture names: a notable promoted in kingsreach.
	var nm := w.random_name("female", { "place": "kingsreach" })
	var given := nm.split(" ")[1] if nm.contains(" ") else ""
	check(given != "" and not SOFT.has(given), "a soft name for kingsreach: %s" % nm)


func _namer_first() -> void:
	var w := LifeWorld.new(with_cultures())
	w.namer = func(ctx: Dictionary) -> String: return "PLACEHOLDER game name"
	check(w.new_name("male", { "place": "kingsreach" }) == "PLACEHOLDER game name", "a game's namer still wins")
	w.namer = func(ctx: Dictionary) -> String: return ""
	check(w.new_name("male", { "place": "kingsreach" }) != "", "a namer with nothing to say: culture names")


func _seeded_and_saved() -> void:
	var a := LifeWorld.new(with_cultures())
	var b := LifeWorld.new(with_cultures())
	var na := []
	var nb := []
	for i in 10:
		na.append(a.new_name("", { "place": "kingsreach" }))
		nb.append(b.new_name("", { "place": "kingsreach" }))
	check(na == nb, "the same seed makes the same names")
	var save := a.to_bytes()
	var c := LifeWorld.new(with_cultures())
	c.from_bytes(save)
	var after_a := []
	var after_c := []
	for i in 10:
		after_a.append(a.new_name("", { "faction": "rebels" }))
		after_c.append(c.new_name("", { "faction": "rebels" }))
	check(after_a == after_c, "after a load the names go on the same")
	# A run with cultures goes the same both times and names the people it makes.
	var r1 := LifeWorld.new(with_cultures({ "default_culture": "soft" }))
	var r2 := LifeWorld.new(with_cultures({ "default_culture": "soft" }))
	r1.advance_days(40)
	r2.advance_days(40)
	check(r1.rng.state == r2.rng.state and r1.s.agents.size() == r2.s.agents.size(), "40 days with culture names, twice the same")
