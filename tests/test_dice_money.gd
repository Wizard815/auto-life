extends SceneTree
## The world's dice (LifeRng, PCG32) and exact money (docs/19-dice-and-money.md). Run:
##   godot --headless --path . -s tests/test_dice_money.gd
## PCG32 reference outputs, the exact conversions (the TS port's test vectors), state round trips, bounds, saves
## (new and old), and money kept as whole units.

var failed := 0
var passed := 0


func check(ok: bool, what: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("FAIL: ", what)


func _init() -> void:
	_reference()
	_vectors()
	_pinned()
	_round_trip()
	_ranges()
	_saves()
	_old_save_rng()
	_rounding()
	_money_is_whole()
	_transfers_exact()
	_old_save_money()
	_scale()
	_offline_money()
	print("dice and money: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


static func _bits(f: float) -> String:
	var b := PackedByteArray()
	b.resize(8)
	b.encode_double(0, f)
	return str(b.decode_s64(0))


static func _run_vector(vec: Dictionary) -> Dictionary:
	var d := LifeRng.new(str(vec.seed).to_int(), int(vec.get("stream", 54)))
	var out := []
	for roll: Array in vec.rolls:
		match str(roll[0]):
			"randi": out.append(d.randi())
			"randf": out.append(_bits(d.randf()))
			"randi_range": out.append(d.randi_range(int(roll[1]), int(roll[2])))
			"randf_range": out.append(_bits(d.randf_range(float(roll[1]), float(roll[2]))))
			"randfn": out.append(_bits(d.randfn(float(roll[1]), float(roll[2]))))
	return { "out": out, "state": str(d.state) }


## tests/data/dice_vectors.json: the same file `node tools/life_dice.mjs --check` checks (the JavaScript twin).
## `-- write` rewrites its expected outputs (only on purpose: they pin the dice).
func _pinned() -> void:
	var path := "res://tests/data/dice_vectors.json"
	var vectors: Array = JSON.parse_string(FileAccess.get_file_as_string(path))
	if "write" in OS.get_cmdline_user_args():
		for vec: Dictionary in vectors:
			vec.merge(_run_vector(vec), true)
		var f := FileAccess.open(path, FileAccess.WRITE)
		f.store_string(JSON.stringify(vectors) + "\n")
	for vec: Dictionary in vectors:
		var got := _run_vector(vec)
		# JSON reads every number as a float: compare as text.
		check(JSON.stringify(got.out) == JSON.stringify(vec.out.map(func(x): return int(x) if x is float else x)) and got.state == str(vec.state),
			"pinned vector %s" % vec.name)


func _draws(r: LifeRng, n: int) -> Array:
	var out := []
	for i in n:
		out.append(r.randi())
	return out


## pcg32 demo (pcg-c): pcg32_srandom_r(42, 54), then pcg32_random_r.
func _reference() -> void:
	var r := LifeRng.new(42, 54)
	check(_draws(r, 6) == [0xa15c02b7, 0x7b47f409, 0xba1d3330, 0x83d2f293, 0xbfa4784b, 0xcbed606e], "PCG32 reference: seed 42, stream 54")
	var d := LifeRng.new()
	d.seed = 42
	check(d.stream == 54 and _draws(d, 2) == [0xa15c02b7, 0x7b47f409], "seed = 42 uses the default stream 54")


## The vectors in docs/19 (checked there against a separate Python port).
func _vectors() -> void:
	var r := LifeRng.new(1)
	check(r.state == -921290177815730749, "seed 1: state after seeding")
	check(_draws(r, 6) == [0x9b6bdda9, 0x0c31fc48, 0xce97f8ef, 0x822c03d4, 0x943e8cf2, 0x1b75dde3], "seed 1: randi")
	r = LifeRng.new(0)
	check(_draws(r, 3) == [0x47c28b93, 0xb98f6a27, 0x7d3dcb1e], "seed 0: randi")
	r = LifeRng.new(-1)
	check(_draws(r, 3) == [0x11526277, 0xe6d82672, 0xaf1798ba], "seed -1 (2^64 - 1): randi")
	r = LifeRng.new(123456789, 7)
	check(_draws(r, 3) == [0xaa074806, 0x78cfca2c, 0xf585ad0f], "seed 123456789, stream 7: randi")
	# randf = randi * 2^-32, exactly.
	r = LifeRng.new(42)
	var ok := true
	for u: int in [0xa15c02b7, 0x7b47f409, 0xba1d3330, 0x83d2f293]:
		ok = ok and r.randf() == float(u) / 4294967296.0
	check(ok, "randf is randi * 2^-32, exactly")
	r = LifeRng.new(42)
	check(absf(r.randf() - 0.6303102204110473) < 1e-16, "seed 42: first randf 0.6303102204110473")
	r = LifeRng.new(42)
	var dice := []
	for i in 8:
		dice.append(r.randi_range(1, 6))
	check(dice == [4, 4, 3, 2, 2, 5, 6, 4], "seed 42: randi_range(1, 6) %s" % [dice])
	r = LifeRng.new(1)
	dice = []
	for i in 8:
		dice.append(r.randi_range(1, 6))
	check(dice == [2, 5, 2, 3, 5, 2, 5, 2], "seed 1: randi_range(1, 6)")
	r = LifeRng.new(42)
	var big := []
	for i in 4:
		big.append(r.randi_range(-1000000, 3000000000))
	check(big == [2706161783, 2067313097, 120475823, 2210639955], "seed 42: randi_range(-1000000, 3000000000)")
	r = LifeRng.new(42)
	check(r.randf_range(-2.5, 7.25) == -2.5 + 9.75 * (float(0xa15c02b7) / 4294967296.0), "randf_range = from + (to - from) * randf")
	r = LifeRng.new(42)
	var n1 := r.randfn(0.0, 1.0)
	var n2 := r.randfn(0.0, 1.0)
	check(n1 == 1.340085102012381 and n2 == -0.4450572144705802, "seed 42: randfn (Irwin-Hall), exact %s %s" % [n1, n2])
	check(r.state == 2374603583655398880, "randfn uses twelve draws each")
	r = LifeRng.new(1)
	check(r.randfn(0.0, 1.0) == -0.5733692005742341 and r.randfn(0.0, 1.0) == -0.10695864004082978, "seed 1: randfn")


func _round_trip() -> void:
	var r := LifeRng.new(7)
	for i in 1000:
		r.randi()
	var st := r.state
	var a := _draws(r, 50)
	var q := LifeRng.new(7)
	q.state = st
	check(_draws(q, 50) == a, "state read and set back continues the same")
	var other := LifeRng.new(99, 3)
	other.set_seed(7, 3)
	other.state = int(str(st))
	check(_draws(other, 5) != a.slice(0, 5), "the stream is part of the sequence (stream 3 differs)")
	var s2 := LifeRng.new(5)
	var first := _draws(s2, 4)
	s2.seed = 5
	check(_draws(s2, 4) == first and s2.seed == 5, "setting the seed again restarts")


func _ranges() -> void:
	var r := LifeRng.new(2024)
	var counts := [0, 0, 0, 0, 0, 0]
	var inside := true
	for i in 60000:
		var v := r.randi_range(1, 6)
		inside = inside and v >= 1 and v <= 6
		if v >= 1 and v <= 6:
			counts[v - 1] += 1
	check(inside, "randi_range(1, 6) stays in 1..6")
	check(counts.all(func(c): return c > 9500 and c < 10500), "and every face comes up about as often %s" % [counts])
	var lo := true
	for i in 2000:
		var v := r.randi_range(5, -3)
		lo = lo and v >= -3 and v <= 5
	check(lo, "from > to: swapped")
	check(r.randi_range(9, 9) == 9, "a range of one")
	var f_ok := true
	var hi := 0.0
	var mn := 1.0
	for i in 20000:
		var f := r.randf()
		f_ok = f_ok and f >= 0.0 and f < 1.0
		hi = maxf(hi, f)
		mn = minf(mn, f)
	check(f_ok and hi > 0.999 and mn < 0.001, "randf in [0, 1), spread over it")
	var sum := 0.0
	var sq := 0.0
	for i in 20000:
		var g := r.randfn(10.0, 2.0)
		sum += g
		sq += g * g
	var mean := sum / 20000.0
	var dev := sqrt(sq / 20000.0 - mean * mean)
	check(absf(mean - 10.0) < 0.1 and absf(dev - 2.0) < 0.1, "randfn: mean and deviation (%.3f, %.3f)" % [mean, dev])


func vale() -> LifeWorld:
	return LifeWorld.new(LifeWorld.load_json("res://tests/data/fantasy_vale.json"))


func _saves() -> void:
	var w := vale()
	w.advance_days(10)
	var d := w.to_dict()
	check(d.rng_kind == "pcg32" and d.has("rng_stream"), "a save says its dice are PCG32")
	var b := vale()
	b.from_bytes(w.to_bytes())
	check(b.rng.state == w.rng.state and b.rng.seed == w.rng.seed, "an exact save puts the dice back")
	w.advance_days(15)
	b.advance_days(15)
	check(w.to_bytes() == b.to_bytes(), "and the future is the same")
	var j := vale()
	j.from_dict(JSON.parse_string(JSON.stringify(w.to_dict())))
	check(j.rng.state == w.rng.state, "the dice survive JSON too (kept as strings)")


## A save from before LifeRng: Godot's generator's seed and state, no rng_kind.
func _old_save_rng() -> void:
	var w := vale()
	w.advance_days(5)
	var d := w.to_dict()
	d.erase("rng_kind")
	d.erase("rng_stream")
	d.rng_seed = "42"
	d.rng_state = "-4987421233214514821"   # any old Godot state
	var o := vale()
	o.from_dict(d)
	var expect := LifeRng.new(-4987421233214514821)
	check(o.rng.state == expect.state, "an old save: the dice start from set_seed(old state)")
	o.advance_days(10)
	var o2 := vale()
	o2.from_dict(d)
	o2.advance_days(10)
	check(o.to_bytes() == o2.to_bytes() and o.to_dict().rng_kind == "pcg32", "it runs on the same way each time, and saves as new")
	var off := LifeOffline.new({ "jobs": {} })
	off.from_dict({ "rng_state": "123456" })
	check(off.rng.state == LifeRng.new(123456).state, "an old offline save the same way")


# --- Money ----------------------------------------------------------------------

func _rounding() -> void:
	check(LifeWorld.units_of(0.125, 100) == 12 and LifeWorld.units_of(0.375, 100) == 38, "half to even: 12.5 -> 12, 37.5 -> 38")
	check(LifeWorld.units_of(-0.125, 100) == -12 and LifeWorld.units_of(-0.375, 100) == -38, "and below zero the same")
	check(LifeWorld.units_of(2.5, 1) == 2 and LifeWorld.units_of(3.5, 1) == 4 and LifeWorld.units_of(3.49, 1) == 3 and LifeWorld.units_of(3.51, 1) == 4, "whole halves")
	check(LifeWorld.units_of(0.1, 100) == 10 and LifeWorld.units_of(0.29, 100) == 29, "float noise (0.1 * 100) still gives the right unit")
	check(LifeWorld.share_units(1005, 0.1) == 100 and LifeWorld.share_units(1015, 0.1) == 102, "a share: 100.5 -> 100, 101.5 -> 102")
	var w := vale()
	check(w.money_scale == 100 and w.to_units(1.25) == 125 and w.coins(125) == 1.25, "default scale 100: to_units and coins")


func _ints(w: LifeWorld) -> bool:
	var ok := true
	for a: Dictionary in w.s.agents.values():
		ok = ok and typeof(a.money) == TYPE_INT
	for f: Dictionary in w.s.factions.values():
		ok = ok and typeof(f.money) == TYPE_INT
	for st: Dictionary in w.s.settlements.values():
		ok = ok and typeof(st.treasury) == TYPE_INT
	for l: Dictionary in w.s.get("lairs", {}).values():
		ok = ok and (not l.has("money") or typeof(l.money) == TYPE_INT)
	for c: Dictionary in w.s.get("contracts", {}).values():
		ok = ok and (not c.has("paid") or typeof(c.paid) == TYPE_INT)
	for g: Dictionary in w.s.groups:
		ok = ok and (not g.has("paid") or typeof(g.paid) == TYPE_INT)
	return ok


func _total(w: LifeWorld) -> int:
	var n := 0
	for a: Dictionary in w.s.agents.values():
		n += int(a.money)
	for f: Dictionary in w.s.factions.values():
		n += int(f.money)
	for st: Dictionary in w.s.settlements.values():
		n += int(st.treasury)
	return n


func _money_is_whole() -> void:
	var vd := LifeWorld.load_json("res://tests/data/fantasy_vale.json")
	vd.seed = 1   # a run where a contract is paid to an NPC
	var w := LifeWorld.new(vd)
	check(_ints(w), "a new world keeps money as whole units")
	check(w.s.settlements.kingsreach.treasury == w.to_units(float(w.data.settlements.kingsreach.get("treasury", 200))), "a treasury is the data's coins times the scale")
	w.advance_days(200)
	check(_ints(w), "200 days on, every stored balance is still a whole number of units")
	check(not w.events_of("contract_done").is_empty() and w.s.contracts.values().any(func(c): return c.has("paid")), "(contracts were paid in the run)")
	var paid := []
	var w2 := LifeWorld.new(vd)
	w2.contract_paid.connect(func(_cid, _actor, amount): paid.append(amount))
	w2.advance_days(200)
	check(not paid.is_empty() and paid.all(func(x): return typeof(x) == TYPE_FLOAT), "contract_paid still gives coins")
	check(w2.s.contracts.values().all(func(c): return typeof(c.reward) == TYPE_FLOAT), "a contract's reward is still in coins")
	var b := vale()
	b.from_dict(JSON.parse_string(JSON.stringify(w.to_dict())))
	check(_ints(b) and _total(b) == _total(w), "a JSON load gives whole units back (JSON reads numbers as floats)")


## Only transfers between holders: the total never moves, not by one unit, over a long run of odd amounts.
func _transfers_exact() -> void:
	var w := vale()
	var holders := []
	for id: String in w.s.agents.keys():
		holders.append([w.s.agents[id], "money"])
	for id: String in w.s.factions.keys():
		holders.append([w.s.factions[id], "money"])
	for id: String in w.s.settlements.keys():
		holders.append([w.s.settlements[id], "treasury"])
	var start := _total(w)
	var r := LifeRng.new(77)
	var float_total := 0.0
	var float_bal := []
	for h: Array in holders:
		float_bal.append(w.coins(h[0][h[1]]))
		float_total += w.coins(h[0][h[1]])
	for i in 100000:
		var a: int = r.randi() % holders.size()
		var b: int = r.randi() % holders.size()
		var coins := r.randf() * 7.3   # odd amounts with fractions
		w.pay(holders[a][0], holders[a][1], holders[b][0], holders[b][1], w.to_units(coins))
		float_bal[a] -= coins
		float_bal[b] += coins
	check(_total(w) == start, "100000 transfers of odd amounts: the total is exact (%d units)" % start)
	var after := 0.0
	for x: float in float_bal:
		after += x
	print("  (the same transfers in float coins end %.12f off)" % (after - float_total))
	# Inheritance and fines move money between holders without making or losing any.
	var v := vale()
	var kid := v.agents.add_agent({ "id": "kid", "name": "PLACEHOLDER kid", "role": "commoner", "faction": "free", "home": "kingsreach", "money": 0.37 })
	var mum := v.agents.add_agent({ "id": "mum", "name": "PLACEHOLDER mum", "role": "commoner", "faction": "free", "home": "kingsreach", "money": 123.45, "children": ["kid"] })
	var t0 := _total(v)
	v.people.on_death(mum)
	check(kid.money == 37 + 12345 and mum.money == 0 and _total(v) == t0, "an heir gets exactly the money (12382 units)")


func _strip_units(d: Dictionary, scale: float) -> void:
	for a: Dictionary in d.agents.values():
		a.money = float(a.money) / scale
	for f: Dictionary in d.factions.values():
		f.money = float(f.money) / scale
	for st: Dictionary in d.settlements.values():
		st.treasury = float(st.treasury) / scale + 0.004   # an old float, a little off a whole cent
	for l: Dictionary in d.get("lairs", {}).values():
		if l.has("money"):
			l.money = float(l.money) / scale
	for c: Dictionary in d.get("contracts", {}).values():
		if c.has("paid"):
			c.paid = float(c.paid) / scale
	for g: Dictionary in d.groups:
		if g.has("paid"):
			g.paid = float(g.paid) / scale
	d.erase("money_units")


## A save from before exact money: float coins, no money_units (and Godot's dice). Converted once on load.
func _old_save_money() -> void:
	var w := vale()
	w.advance_days(60)
	var units := w.to_dict()
	var old := w.to_dict()
	_strip_units(old, 100.0)
	old.erase("rng_kind")
	var o := vale()
	o.from_dict(old)
	var same := true
	for id: String in units.agents:
		same = same and o.s.agents[id].money == int(units.agents[id].money)
	for id: String in units.settlements:
		same = same and o.s.settlements[id].treasury == int(units.settlements[id].treasury)
	check(_ints(o) and same and o.s.money_units, "an old save: float coins become the same whole units, flagged")
	var again := vale()
	again.from_dict(o.to_dict())
	check(_total(again) == _total(o), "and a second load doesn't convert again")
	o.advance_days(30)
	check(_ints(o), "and it runs on in whole units")


func _scale() -> void:
	var d := LifeWorld.load_json("res://tests/data/fantasy_vale.json")
	d.money = { "scale": 1000 }
	var w := LifeWorld.new(d)
	check(w.money_scale == 1000 and w.s.settlements.kingsreach.treasury == int(float(d.settlements.kingsreach.get("treasury", 200)) * 1000), "data money.scale: 1000 units per coin")
	check(w.treasury_of("kingsreach") == float(d.settlements.kingsreach.get("treasury", 200)), "treasury_of reads coins")


func _offline_money() -> void:
	var cfg := { "jobs": { "dig": { "per_hour": 1.0, "unit_weight": 0.1, "unit_value": 0.333, "wage_per_hour": 0.125 } },
		"rules": { "capacity": 10.0, "damage": [0.1, 0.2], "travel_floor": 0.1, "death_tool_wear": 0.2, "repair_cost": 5.0,
			"rest_heal_per_hour": 0.1, "trip_hours": 1, "sleeper_danger_per_hour": 0.0 } }
	var off := LifeOffline.new(cfg)
	off.from_dict({ "records": { "p1": { "card": {}, "hours": 3, "money": 12.345, "follow": false, "events": [] } } })
	check(off.records.p1.money == 1234, "an old offline save: float coins to units (1234.5 -> 1234, half to even)")
	var b := LifeOffline.new(cfg)
	b.from_dict(off.to_dict())
	check(b.records.p1.money == 1234, "a new offline save keeps units")
