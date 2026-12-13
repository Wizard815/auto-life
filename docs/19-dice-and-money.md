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
| `randfn(mean, dev)` | Irwin-Hall, twelve draws: `sum = r1 + ... + r12` (raw `randi()` values added as doubles: exact, under 2^36), `mean + dev * (sum * 2^-32 - 6)`. Mean and deviation exact; never past 6 deviations. |

`randi() % n` (used in many places to pick from a list) is the plain remainder of the 32-bit value; ports must do
the same (it is slightly biased for big lists, but the same everywhere).

Every call is plain integer and double arithmetic (no `ln`, `sqrt` or `cos`), so all of them are exact everywhere.

**JavaScript twin:** `tools/life_dice.mjs` (class `LifeRng`, BigInt state) follows this page. `tests/data/dice_vectors.json`
pins both sides: `node tools/life_dice.mjs --check`, and `tests/test_dice_money.gd` checks the same file in GDScript
(floats are kept there as their 64-bit patterns, so JSON can't round them).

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
- seed 42: `randfn(0, 1)` x 2 = 1.340085102012381, -0.4450572144705802 (state after: 2374603583655398880)
- seed 1: `randfn(0, 1)` x 2 = -0.5733692005742341, -0.10695864004082978

### Saves

`to_dict()` keeps `rng_seed`, `rng_state`, `rng_stream` (as strings, so JSON keeps all 64 bits) and
`rng_kind: "pcg32"`. Loading sets the seed and stream, then the state: the future is the same as if never saved.
`LifeOffline` saves its own dice the same way.

**Old saves** (before this change: no `rng_kind`; they held Godot's `RandomNumberGenerator` state) still load. The
dice are started with `set_seed(old rng_state)` on the default stream. They can't continue the old sequence (the
formulas differ), so a loaded old save runs on differently than it would have before; it is still the same each
time it is loaded.

## Money (`LifeWorld` helpers)

Data is written in coins, exactly as before (treasury 200, tax 5, an agent's money 600, prices, fees, costs). The
engine keeps every **stored balance** as a whole number of **units**:

```
units = coins * scale          data "money": { "scale": 100 }   (default 100: one unit is a hundredth of a coin)
```

Why 100: the data's smallest fractions are hundredths (`transport_per_day` 0.12, `spend` 0.5, prices like 1.37), so
a hundredth keeps every amount the data can say, and a 64-bit int still holds 9e16 coins. A world that wants finer
money sets a bigger scale.

Prices, shares and wages are still worked out as floats; they become units the moment money moves or is stored,
rounded **half to even**:

```
units_of(coins, scale):  v = coins * scale; f = floor(v); n = f; d = v - f
                         if d > 0.5 or (d == 0.5 and n is odd): n += 1
```

| Helper | What |
|---|---|
| `w.money_scale` | units per coin (from data) |
| `w.to_units(coins) -> int`, `LifeWorld.units_of(coins, scale)` | coins to units, half to even |
| `w.coins(units) -> float` | units / scale, for reading and showing |
| `LifeWorld.share_units(units, share) -> int` | a share of an amount (a 10% fine), half to even |
| `w.pay(from, from_key, to, to_key, units)` | moves exactly `units` between two holders (`"money"`, `"treasury"`): nothing made, nothing lost |
| `w.add_money(holder, key, units)` | money from or to outside the holders (tax, a market, visitors, a fire) |
| `w.money_of(agent_id)`, `w.treasury_of(place)`, `w.faction_money(f)` | readers in coins |

Transfers between holders (a seal's price, a checkpoint fine, an inheritance, a bounty into a contract, a town
paying a contract) are exact, so the total over holders only changes by taxes, trade and other outside money.
`tests/test_dice_money.gd` runs 100000 odd-sized transfers and checks the total doesn't move by one unit.

## Moving to exact money

What a game or the kit reading the engine must change. Writing world data: nothing (still coins).

| Field | Before | Now | Read coins with |
|---|---|---|---|
| `s.agents[id].money` | float coins | int units | `w.money_of(id)` or `w.coins(a.money)` |
| `s.settlements[p].treasury` | float coins | int units | `w.treasury_of(p)` |
| `s.factions[f].money` | float coins | int units | `w.faction_money(f)` |
| `s.lairs[p].money` | float coins | int units | `w.coins(l.money)` |
| `s.contracts[id].paid` | float coins | int units | `w.coins(c.paid)` |
| caravan group `paid` | float coins | int units | `w.coins(g.paid)` |
| `agents.paid(id, amount, c)` | amount in coins | amount in units | |
| `contracts.add_bounty(agent, f, amount)` | amount in coins | amount in units | |
| `seals.st_money(f, amount)` | amount in coins | amount in units | |
| `LifeOffline` record `money` | float coins | int units (`rules.money_scale`, 100) | `come_back()`'s `money` (whole coins, as before) or `money_units` |
| a game writing `a.money = 500.0` | coins | write `w.to_units(500.0)` | |

Unchanged (still coins, floats): `economy.price`, `economy.base_price`, a contract's `reward` (the kit shows it as
an int and sorts by it), the `contract_paid` signal's amount, a `stopped` event's `fine`, `hidden` guide `fee`s,
the limbo brain's blackboard `money`, `add_agent({ "money": ... })` (give coins; it stores units), every data field.

**Old saves** (no `money_units` in the save) load: every stored balance above is turned from float coins into units
once (`to_units`), and the save is flagged `s.money_units = true` so it never happens again. A JSON load of a new
save (JSON reads every number as a float) is made whole ints again. `LifeOffline` saves do the same with their own
`money_units` flag.

## Fingerprints

The switch changed every world once. `tests/fingerprint.gd` (the exact save after N days, hashed):

| Run | Before (Godot's generator, float money) | After |
|---|---|---|
| `world=japan seed=2 days=120 players=30` | `501759ef6bd3b0e8` (1692 events) | `5d6b36142ed8abb7` (1454 events) |
| `world=continent seed=1 days=120 players=50` | `649b8279e143438c` (2246 events) | `2c47baa29d41aa8b` (2122 events) |

Each was run twice with the same result; `save_load_check` (japan seed 666 at 60, 120, 200; continent seed 3 at 40,
90) finds 0 that differ. (Steps on the way: the dice alone gave japan `89ea3a475954e437`; with exact money japan `9abddaf482d3d3bf`,
continent `de46caeb4336e6fc`; the table is the final switch, with the Irwin-Hall `randfn` and the one-roll
happenings below.)

Speed: a `LifeRng` call costs about 0.5 µs (`randf`) to 0.9 µs (`randi_range`) against Godot's 0.06 µs, but the
japan fingerprint run makes only about 28 000 draws, so the cost is some 15 ms of a 25-45 s run: not measurable
(runs before and after, interleaved on the same machine, were within a second of each other).

The continent made about 46 000 draws a day, 45 000 of them in one loop: `per_year` happenings rolled once per
town per happening per day. Now, while a happening's town chances add up to under 1, it rolls once a day and walks
the towns to the one the roll lands on (each town keeps exactly its own chance; only two towns on the same day is
given up); otherwise it rolls per town as before. The continent is down to about 1 000 draws a day, and a year has
the same number of happenings (2526 against 2460 before, one seed).
