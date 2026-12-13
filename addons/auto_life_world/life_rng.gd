class_name LifeRng
extends RefCounted
## The world's dice: PCG32 (64-bit LCG state, XSH RR output), written out in full so any machine and any port (the
## TTRPG kit's TypeScript side) gives the same numbers, bit for bit. Same method names as Godot's
## RandomNumberGenerator, so call sites read the same. docs/19-dice-and-money.md has the exact formulas and test vectors.
##
## GDScript ints are signed 64-bit: the state is kept as the two's-complement bit pattern of the unsigned value
## (it may print negative). Multiply and add wrap mod 2^64; every right shift that could see the sign bit is masked
## to a logical shift.

## PCG's LCG multiplier.
const MULT := 6364136223846793005
## The stream used when only a seed is given (as in the pcg32 demo: seed 42, stream 54).
const DEFAULT_STREAM := 54
const _M32 := 0xFFFFFFFF
const _TO_UNIT := 1.0 / 4294967296.0   # 2^-32

## The seed last given (set_seed or seed = x). Setting it restarts the sequence (stream DEFAULT_STREAM unless
## set_seed names one).
var seed: int:
	get:
		return _seed
	set(v):
		set_seed(v)
## The 64-bit state (as a signed int). Reading it and setting it back later continues the same sequence (with the
## same stream). Saves keep it as a string.
var state: int:
	get:
		return _s
	set(v):
		_s = v
## The stream number (0..2^63-1); the LCG increment is (stream << 1) | 1.
var stream: int:
	get:
		return _stream
	set(v):
		_stream = v
		_inc = (v << 1) | 1

var _s := 0
var _inc := (DEFAULT_STREAM << 1) | 1
var _seed := 0
var _stream := DEFAULT_STREAM


func _init(seed_in := 0, stream_in := DEFAULT_STREAM) -> void:
	set_seed(seed_in, stream_in)


## pcg32_srandom: state = 0, inc = (stream << 1) | 1, step, state += seed, step.
func set_seed(seed_in: int, stream_in := DEFAULT_STREAM) -> void:
	_seed = seed_in
	stream = stream_in
	_s = 0
	_s = _s * MULT + _inc
	_s += seed_in
	_s = _s * MULT + _inc


## The next unsigned 32-bit value (0..4294967295), pcg32_random_r.
func randi() -> int:
	var old := _s
	_s = old * MULT + _inc
	var x := ((((old >> 18) & 0x3FFFFFFFFFFF) ^ old) >> 27) & _M32
	var rot := (old >> 59) & 31
	return ((x >> rot) | (x << ((32 - rot) & 31))) & _M32


# The step and output, for the methods below. (Inside this class a bare randi()/randf() would be Godot's global,
# unseeded one, so nothing here calls them by name.)
func _next() -> int:
	var old := _s
	_s = old * MULT + _inc
	var x := ((((old >> 18) & 0x3FFFFFFFFFFF) ^ old) >> 27) & _M32
	var rot := (old >> 59) & 31
	return ((x >> rot) | (x << ((32 - rot) & 31))) & _M32


## [0, 1): one randi() times 2^-32 (exact in a double; never 1.0).
func randf() -> float:
	var old := _s
	_s = old * MULT + _inc
	var x := ((((old >> 18) & 0x3FFFFFFFFFFF) ^ old) >> 27) & _M32
	var rot := (old >> 59) & 31
	return float(((x >> rot) | (x << ((32 - rot) & 31))) & _M32) * _TO_UNIT


## from + (to - from) * randf().
func randf_range(from: float, to: float) -> float:
	var old := _s
	_s = old * MULT + _inc
	var x := ((((old >> 18) & 0x3FFFFFFFFFFF) ^ old) >> 27) & _M32
	var rot := (old >> 59) & 31
	return from + (to - from) * (float(((x >> rot) | (x << ((32 - rot) & 31))) & _M32) * _TO_UNIT)


## A whole number in [from, to], both ends included (swapped when from > to). Unbiased, as pcg32_boundedrand_r:
## n = to - from + 1, threshold = (2^32 - n) % n; draw r = randi() until r >= threshold; result from + r % n.
## n may be at most 2^32.
func randi_range(from: int, to: int) -> int:
	if from > to:
		var t := from
		from = to
		to = t
	var n := to - from + 1
	if n == 1:
		return from
	if n > 4294967296 or n <= 0:
		push_error("LifeRng.randi_range: a range of more than 2^32 numbers")
		return from
	var threshold := (4294967296 - n) % n
	while true:
		var r := _next()
		if r >= threshold:
			return from + r % n
	return from


## Near-normal (Irwin-Hall, twelve draws): sum = r1 + ... + r12 (the raw randi() values, added as floats: exact,
## under 2^36), mean + deviation * (sum * 2^-32 - 6). No ln, sqrt or cos, so every machine and port gives the same
## bits. Mean and deviation are exact; it never goes past 6 deviations.
func randfn(mean := 0.0, deviation := 1.0) -> float:
	var sum := 0.0
	for i in 12:
		sum += float(_next())
	return mean + deviation * (sum * _TO_UNIT - 6.0)


## A generator for an old save that held a Godot RandomNumberGenerator: set_seed(old state), default stream. The
## old sequence doesn't continue (it can't: the formulas differ), but each save point gets its own future.
static func from_old_state(old_state: int) -> LifeRng:
	return LifeRng.new(old_state)
