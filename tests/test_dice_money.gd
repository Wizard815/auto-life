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
	_round_trip()
	_ranges()
	_saves()
	_old_save_rng()
	print("dice and money: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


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
	check(absf(n1 - -1.4012867007922727) < 1e-12 and absf(n2 - -1.6043128766874446) < 1e-12, "seed 42: randfn (Box-Muller) %f %f" % [n1, n2])
	check(r.state == -1459273380013869420, "randfn uses two draws each")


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
