// LifeRng in JavaScript: the same PCG32 rolls as addons/auto_life_world/life_rng.gd, bit for bit (docs/19).
// For tools, servers and table kits that must roll what the Godot world rolls (same seed, same state, same answers).
// tests/data/dice_vectors.json pins both (tests/test_dice_money.gd checks it in GDScript);
// `node tools/life_dice.mjs --check` checks this file against it.
// state and stream are 64-bit: kept here as BigInt, saved as decimal strings (signed, as Godot writes them).

const MASK = (1n << 64n) - 1n;
const MULT = 6364136223846793005n;
const STREAM = 54n;
const TWO32 = 4294967296;

const toSigned = (v) => (v >= 1n << 63n ? v - (1n << 64n) : v);

export class LifeRng {
  constructor(seed = 0, stream = STREAM) {
    this.stream = BigInt(stream);
    this.setSeed(seed, stream);
  }

  get inc() {
    return ((this.stream << 1n) | 1n) & MASK;
  }

  setSeed(seed, stream = this.stream) {
    this.seed = BigInt(seed);
    this.stream = BigInt(stream);
    this.state = 0n;
    this.state = (this.state * MULT + this.inc) & MASK;
    this.state = (this.state + (BigInt(seed) & MASK)) & MASK;
    this.state = (this.state * MULT + this.inc) & MASK;
  }

  // Next raw 32-bit output, 0 .. 4294967295.
  randi() {
    const old = this.state;
    this.state = (old * MULT + this.inc) & MASK;
    const x = Number((((old >> 18n) ^ old) >> 27n) & 0xffffffffn);
    const r = Number(old >> 59n);
    return ((x >>> r) | (x << ((32 - r) & 31))) >>> 0;
  }

  randf() {
    return this.randi() / TWO32;
  }

  randiRange(a, b) {
    if (b < a) [a, b] = [b, a];
    const span = b - a + 1;
    if (span <= 1) return a;
    const threshold = (TWO32 - span) % span;
    for (;;) {
      const r = this.randi();
      if (r >= threshold) return a + (r % span);
    }
  }

  randfRange(a, b) {
    return a + (b - a) * (this.randi() / TWO32);
  }

  // Irwin-Hall: twelve raw draws added as doubles (exact), mean + dev * (sum * 2^-32 - 6).
  randfn(mean = 0, dev = 1) {
    let sum = 0;
    for (let i = 0; i < 12; i++) sum += this.randi();
    return mean + dev * (sum * (1 / TWO32) - 6);
  }

  save() {
    return { seed: String(this.seed), state: String(toSigned(this.state)), stream: String(this.stream) };
  }

  // Like LifeWorld.from_dict: seed and stream, then the state.
  load(d) {
    this.seed = BigInt(d.seed ?? 0);
    this.stream = BigInt(d.stream ?? STREAM);
    this.state = BigInt(d.state ?? 0) & MASK;
  }
}

// The bit pattern of a double as a signed 64-bit decimal string (how the vectors keep floats exactly).
export function floatBits(f) {
  const v = new DataView(new ArrayBuffer(8));
  v.setFloat64(0, f, true);
  return String(v.getBigInt64(0, true));
}

// Runs one vector script: [{ "seed", "stream"?, "rolls": [[op, ...args]] }] -> outputs (ints as numbers, floats as bits).
export function runVector(vec) {
  const d = new LifeRng(BigInt(vec.seed), vec.stream ?? 54);
  const out = [];
  for (const [op, ...args] of vec.rolls) {
    if (op === "randi") out.push(d.randi());
    else if (op === "randf") out.push(floatBits(d.randf()));
    else if (op === "randi_range") out.push(d.randiRange(args[0], args[1]));
    else if (op === "randf_range") out.push(floatBits(d.randfRange(args[0], args[1])));
    else if (op === "randfn") out.push(floatBits(d.randfn(args[0], args[1])));
    else throw new Error("unknown roll " + op);
  }
  return { out, state: d.save().state };
}

if (process.argv.includes("--check")) {
  const fs = await import("node:fs");
  const url = new URL("../tests/data/dice_vectors.json", import.meta.url);
  const vectors = JSON.parse(fs.readFileSync(url, "utf8"));
  let bad = 0;
  for (const vec of vectors) {
    const got = runVector(vec);
    if (JSON.stringify(got.out) !== JSON.stringify(vec.out) || got.state !== vec.state) {
      bad++;
      console.log("FAIL", vec.name, JSON.stringify(got));
    }
  }
  console.log(`dice vectors: ${vectors.length - bad} passed, ${bad} failed`);
  process.exit(bad ? 1 : 0);
}
