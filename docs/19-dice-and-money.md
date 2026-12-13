# Dice and money: the same world on any machine, in any language

Research item 18 (owner agreed 2026-12-13): the world's random numbers come from our own PCG32 (`LifeRng`), not
Godot's generator, and every stored amount of money is a whole number. The same world data and seed give the same
world bit for bit on any machine, and a port (the TTRPG kit's TypeScript side) that follows this page gives the
same numbers. This was a one-time switch: every world's results changed once (new fingerprints are in
"Fingerprints" below).

## The dice (`life_rng.gd`, `LifeRng`)

`w.rng` is a `LifeRng`. It has the method names of Godot's `RandomNumberGenerator`, so call sites read the same:
`randi()`, `randf()`, `randi_range(a, b)`, `randf_range(a, b)`, `randfn(mean, dev)`, `seed`, `state`, plus
`stream` and `set_seed(seed, stream)`. Never call Godot's global `randi()`/`randf()` in the engine: they are not
seeded by the world.

### PCG32 exactly (pcg-c's `pcg32_random_r`)

All arithmetic is on unsigned 64-bit numbers, wrapping mod 2^64.

```
MULT = 6364136223846793005
inc  = (stream << 1) | 1                    default stream: 54
seed(seed, stream):  state = 0; step(); state += seed; step()      (pcg32_srandom_r)
step():              state = state * MULT + inc
randi():             old = state; step()
                     x   = ((old >> 18) ^ old) >> 27, low 32 bits
                     rot = old >> 59
                     return (x >> rot) | (x << ((-rot) & 31)), low 32 bits      (0 .. 4294967295)
```

The seed is taken mod 2^64 (seed -1 is 2^64 - 1). In GDScript the 64-bit state is kept as a signed int with the
same bits (it may print negative); right shifts are masked so they act as logical shifts. In TypeScript use
`BigInt` with `BigInt.asUintN(64, ...)` for the state, and plain numbers once the 32-bit value is out.

### The conversions

| Call | Exactly |
|---|---|
| `randi()` | the 32-bit value above, as a non-negative int |
| `randf()` | `randi() * 2^-32`: in [0, 1), never 1.0. Exact in a double (`u / 4294967296`). One draw. |
| `randf_range(a, b)` | `a + (b - a) * randf()`. One draw. |
| `randi_range(a, b)` | both ends included; if `a > b` they are swapped. `n = b - a + 1` (at most 2^32). If `n == 1`: `a`, no draw. Else unbiased as pcg-c's `pcg32_boundedrand_r`: `threshold = (2^32 - n) % n`; draw `r = randi()` until `r >= threshold`; return `a + r % n`. |
| `randfn(mean, dev)` | Box-Muller, two draws, nothing cached: `u1 = randf()`, `u2 = randf()`, `mean + dev * sqrt(-2 * ln(1 - u1)) * cos(2 * pi * u2)`. |

`randi() % n` (used in many places to pick from a list) is the plain remainder of the 32-bit value; ports must do
the same (it is slightly biased for big lists, but the same everywhere).

`randfn` is the only call that uses `ln` and `cos`: the C library and JavaScript engines agree on these to the last
bit almost always, but no standard promises it. Only weather uses `randfn` today. The integer calls and
`randf`/`randf_range` are exact everywhere.

### Test vectors (checked against a separate Python port; `tests/test_dice_money.gd` checks them in GDScript)

pcg-c's own demo, `pcg32_srandom_r(42, 54)`: `0xa15c02b7 0x7b47f409 0xba1d3330 0x83d2f293 0xbfa4784b 0xcbed606e`.

| seed, stream | state after seeding (signed) | first randi() | first randf() | randi_range(1, 6) x 8 | randi_range(-1000000, 3000000000) x 4 |
|---|---|---|---|---|---|
| 42, 54 | 1753877967969059832 | a15c02b7 7b47f409 ba1d3330 83d2f293 bfa4784b cbed606e | 0.6303102204110473, 0.4815666696522385, 0.7270080558955669, 0.5149375542532653 | 4 4 3 2 2 5 6 4 | 2706161783 2067313097 120475823 2210639955 |
| 1, 54 | -921290177815730749 | 9b6bdda9 0c31fc48 ce97f8ef 822c03d4 943e8cf2 1b75dde3 | 0.6071146524045616, 0.04763771779835224, 0.8070064147468656, 0.5084841148927808 | 2 5 2 3 5 2 5 2 | 2606537577 464066158 2182922644 2486127282 |
| 0, 54 | -7285426401662523754 | 47c28b93 b98f6a27 7d3dcb1e f0761116 9cc33f5b be0e744d | 0.2803122743498534, 0.7248445840086788, 0.4892241428606212, 0.9393015555106103 | 6 6 3 5 2 2 3 5 | 111183782 2100201694 1032269461 2629041435 |
| 2, 54 | 5442846046031062256 | 60388cd4 604a7911 14d3bf54 2414217b 6b355884 fad023bc | 0.375862886197865, 0.37613636651076376, 0.08135600853711367, 0.14093217137269676 | 1 6 3 6 3 1 3 2 | 1613318804 1614493393 1797658180 1205944635 |
| -1, 54 | 4797181448200234857 | 11526277 e6d82672 af1798ba d0751021 a734cdb8 ad4f9760 | 0.06766333966515958, 0.9017356899566948, 0.6839538053609431, 0.8142862396780401 | 2 5 3 6 3 5 5 1 | 870925297 2936559226 495332768 2804255608 |
| 123456789, 7 | 1531483705604565859 | aa074806 78cfca2c f585ad0f a9d286b8 df302b00 70ea81ae | 0.6641736044548452, 0.47192061971873045, 0.9590709840413183, 0.6633686255663633 | 1 1 6 5 3 5 3 5 | 2851603910 2025883628 1117178510 2848146552 |

Each column starts from a freshly seeded generator. More, from fresh generators:

- seed 42: `randf_range(-2.5, 7.25)` x 3 = 3.6455246490077116, 2.1952750291093253, 4.588328544981778
- seed 42: `randfn(0, 1)` x 2 = -1.4012867007922727, -1.6043128766874446 (state after: -1459273380013869420)
- seed 1: `randfn(0, 1)` x 2 = 1.3061459162459705, -1.8113133005467439

### Saves

`to_dict()` keeps `rng_seed`, `rng_state`, `rng_stream` (as strings, so JSON keeps all 64 bits) and
`rng_kind: "pcg32"`. Loading sets the seed and stream, then the state: the future is the same as if never saved.
`LifeOffline` saves its own dice the same way.

**Old saves** (before this change: no `rng_kind`; they held Godot's `RandomNumberGenerator` state) still load. The
dice are started with `set_seed(old rng_state)` on the default stream. They can't continue the old sequence (the
formulas differ), so a loaded old save runs on differently than it would have before; it is still the same each
time it is loaded.
