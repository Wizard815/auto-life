#!/usr/bin/env python3
"""A random continent for Auto-Life World: a second demo world with no real history or story behind it (owner,
2026-12-06: "something that isn't based on any irl or story", a random Europe-style continent, start in the 1300s,
a random 500-year history, about two Skyrims big).

    python3 tools/make_continent.py [--seed 1300] [--out worlds/continent] [--preview path.png]

Everything comes from the seed: the land, towns, roads, realms, houses, and 500 years of history (800 to 1300),
played out year by year by a quick macro simulation here (wars, conquests, successions, usurpers, partitions,
unions, rebellions, plagues, monsters, a free-city league). Its end state is the world the A-Life starts from on
1300-04-01. Its record becomes each town's history lines and the world's "past", and the old houses keep their renown.

Scale (MechanicaPlay's Skyrim page, 2026-12-06): Skyrim's game map is about 37 km2, the "real" province about 100
times wider. This continent has about 750,000 km2 of land, so at 1:100 the game map is about 75 km2, two
Skyrims. Positions ("at") are in km; game metres = km x 10. Travel is at the Japan demo's pace (about 190 km a game
day by road), so the two demos feel the same.

All names are made by code from syllables: PLACEHOLDER names, for the owner to replace or keep. History lines are
plain records ("year: X takes Y from Z"), not story text. Numbers PROPOSED.
"""
import heapq
import json
import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from happenings_catalog import HAPPENINGS as CATALOG  # noqa: E402  (500 happenings; tools/happenings_catalog.py)

ARGS = sys.argv[1:]
def arg(name, default):
    return ARGS[ARGS.index(name) + 1] if name in ARGS else default
SEED = int(arg("--seed", 1300))
HERE = os.path.dirname(os.path.abspath(__file__))
AUTOLIFE = os.path.dirname(HERE)
OUT = os.path.abspath(arg("--out", os.path.join(AUTOLIFE, "worlds", "continent")))
R = random.Random(SEED)

CELL = 10                 # km per cell
W, H = 170, 125           # 1700 x 1250 km (about 35% of it land)
LAND_CELLS = 7500         # 750,000 km2 of land
START, END = 800, 1300

# --- Names ----------------------------------------------------------------------------------------------------------
ON = ["al", "bra", "cor", "dun", "el", "fen", "gar", "hal", "is", "kar", "lor", "mar", "nor", "os", "pel", "quen", "ros",
      "sal", "tor", "ul", "val", "wen", "yr", "zel", "ard", "bel", "cas", "dor", "ess", "fal", "hed", "ith", "jor", "kel",
      "lan", "mor", "ner", "or", "pra", "rin", "sev", "tal", "urs", "ven", "wyn", "aun", "bre", "cael", "dra", "eri"]
MID = ["a", "e", "i", "o", "u", "an", "en", "ar", "or", "il", "ol", "ad", "ev"]
PLACE_END = ["ford", "holm", "burg", "mere", "stead", "wick", "gard", "dale", "more", "heim", "ton", "by", "ia", "ar", "en",
             "is", "um", "os", "a", "ac", "ey", "ach", "ance"]
REALM_END = ["ia", "and", "mark", "ar", "eth", "or", "ane", "ica", "en"]
MALE_END = ["ric", "an", "or", "us", "el", "win", "bert", "mund", "as", "o", "ard", "en", "ulf", "ald"]
FEMALE_END = ["a", "ia", "wen", "ild", "ys", "eth", "ine", "ra", "elle", "is", "ga", "unn"]
used = set()

def word(ends, parts=(1, 2)):
    for _ in range(200):
        w = R.choice(ON)
        for _ in range(R.randint(*parts) - 1):
            w += R.choice(MID)
        w += R.choice(ends)
        if 4 <= len(w) <= 11 and w not in used:
            used.add(w)
            return w
    raise SystemExit("names ran out")

def given(gender):
    return word(MALE_END if gender == "male" else FEMALE_END, (1, 1)).capitalize()

# --- Land --------------------------------------------------------------------------------------------------------------
def lattice(step):
    return [[R.random() for _ in range(W // step + 3)] for _ in range(H // step + 3)]

def sample(lat, step, x, y):
    gx, gy = x / step, y / step
    x0, y0 = int(gx), int(gy)
    fx, fy = gx - x0, gy - y0
    fx, fy = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
    a = lat[y0][x0] * (1 - fx) + lat[y0][x0 + 1] * fx
    b = lat[y0 + 1][x0] * (1 - fx) + lat[y0 + 1][x0 + 1] * fx
    return a * (1 - fy) + b * fy

OCT = [(32, 1.0), (16, 0.5), (8, 0.25), (4, 0.12)]
lats = [(lattice(s), s, w) for s, w in OCT]
blobs = [(R.uniform(0.3, 0.7) * W, R.uniform(0.3, 0.7) * H, R.uniform(0.18, 0.3) * W) for _ in range(3)]
blobs += [(R.uniform(0.12, 0.88) * W, R.uniform(0.12, 0.88) * H, R.uniform(0.06, 0.13) * W) for _ in range(8)]   # peninsulas, islands
raw = {}
for y in range(H):
    for x in range(W):
        n = sum(sample(l, s, x, y) * w for l, s, w in lats) / sum(w for _, _, w in lats)
        m = max(1 - math.dist((x, y), (bx, by)) / br for bx, by, br in blobs)
        edge = min(x, y, W - 1 - x, H - 1 - y) / 14.0
        raw[(x, y)] = 0.85 * n + 0.5 * m - (0.0 if edge >= 1 else (1 - edge) * 0.8)
thr = sorted(raw.values(), reverse=True)[LAND_CELLS]
land = {c for c, v in raw.items() if v > thr}
# Drop specks of land (under 12 cells): keep real islands only.
def parts_of(cells):
    left, out = set(cells), []
    while left:
        s = left.pop(); grp, todo = {s}, [s]
        while todo:
            cx, cy = todo.pop()
            for n in ((cx + 1, cy), (cx - 1, cy), (cx, cy + 1), (cx, cy - 1)):
                if n in left:
                    left.remove(n); grp.add(n); todo.append(n)
        out.append(grp)
    return out
islands = [g for g in parts_of(land) if len(g) >= 12]
land = set().union(*islands)
island_of = {c: i for i, g in enumerate(islands) for c in g}
elev = {c: raw[c] - thr for c in land}
mount_thr = sorted(elev.values(), reverse=True)[int(len(land) * 0.12)]
mountain = {c for c in land if elev[c] >= mount_thr}
coast = {c for c in land if any(n not in land for n in ((c[0] + 1, c[1]), (c[0] - 1, c[1]), (c[0], c[1] + 1), (c[0], c[1] - 1)))}
forest_lat = lattice(12)
forest = {c for c in land if c not in mountain and sample(forest_lat, 12, *c) > 0.58}

def km(c):
    return [c[0] * CELL + CELL / 2, c[1] * CELL + CELL / 2]

# --- Regions (by k-means over the land) -------------------------------------------------------------------------------
NREG = 9
landl = sorted(land)
cent = [R.choice(landl)]
while len(cent) < NREG:
    cent.append(max(landl, key=lambda c: min(math.dist(c, k) for k in cent)))
cent = [list(c) for c in cent]
for _ in range(12):
    groups = [[] for _ in cent]
    for c in landl:
        groups[min(range(len(cent)), key=lambda i: math.dist(c, cent[i]))].append(c)
    cent = [[sum(p[0] for p in g) / len(g), sum(p[1] for p in g) / len(g)] if g else cent[i] for i, g in enumerate(groups)]
REGIONS = [word(REALM_END, (1, 1)) for _ in cent]
def region_of(c):
    return REGIONS[min(range(len(cent)), key=lambda i: math.dist(c, cent[i]))]

# --- Places -----------------------------------------------------------------------------------------------------------
NTOWNS = 125
score = {c: R.random() + (0.35 if c in coast else 0) - (0.6 if c in mountain else 0) - (0.15 if c in forest else 0) for c in land}
towns = []
for c in sorted(land, key=lambda c: -score[c]):
    if all(math.dist(c, t["cell"]) * CELL >= 45 for t in towns):
        towns.append({"cell": c})
    if len(towns) >= NTOWNS:
        break
R.shuffle(towns)
for i, t in enumerate(towns):
    t["id"] = word(PLACE_END)
    t["size"] = round(R.uniform(3.5, 5.0), 1) if i < 7 else round(R.uniform(1.5, 3.0), 1) if i < 45 else round(R.uniform(0.5, 1.2), 1)
    t["coast"] = t["cell"] in coast
    t["region"] = region_of(t["cell"])
    t["founded"] = START - R.randint(50, 600) if i < 45 else R.randint(START - 200, 1250)
tid = {t["id"]: t for t in towns}

def far_cells(n, pick, min_town_km, min_gap_km):
    got = []
    cells = [c for c in landl if pick(c) and all(math.dist(c, t["cell"]) * CELL >= min_town_km for t in towns)]
    R.shuffle(cells)
    for c in cells:
        if all(math.dist(c, g) * CELL >= min_gap_km for g in got):
            got.append(c)
        if len(got) >= n:
            break
    return got
wild = [{"id": word(["wood", "fells", "moor", "wastes", "crags", "fen", "weald", "heights"], (1, 1)), "cell": c, "kind": "wild"}
        for c in far_cells(18, lambda c: c in mountain or c in forest or R.random() < 0.2, 35, 120)]
relic_places = [{"id": "relic_" + word(["stone", "altar", "spire", "well", "tomb"], (1, 1)), "cell": c, "kind": "relic"}
                for c in far_cells(7, lambda c: True, 30, 200)]
def near_town_cells(n, pick, lo, hi):
    out = []
    cells = [c for c in landl if pick(c)]
    R.shuffle(cells)
    for c in cells:
        t = min(towns, key=lambda t: math.dist(c, t["cell"]))
        d = math.dist(c, t["cell"]) * CELL
        if lo <= d <= hi and all(math.dist(c, o[0]) * CELL > 60 for o in out):
            out.append((c, t["id"]))
        if len(out) >= n:
            break
    return out
SITE_KINDS = [("iron", 14, "mine"), ("iron", 10, "mine"), ("iron", 10, "mine"), ("iron", 8, "mine"), ("iron", 8, "mine"),
              ("salt", 10, "saltworks"), ("salt", 8, "saltworks"), ("charcoal", 14, "burners"), ("charcoal", 12, "burners"), ("charcoal", 10, "burners")]
sites, site_places = [], []
for (good, qty, kind), (c, town) in zip(SITE_KINDS, near_town_cells(10, lambda c: c in mountain or c in forest or c in coast, 15, 60)):
    pid = town + "_" + kind
    site_places.append({"id": pid, "cell": c, "kind": "site", "town": town})
    sites.append({"id": pid, "place": pid, "town": town, "produces": {good: qty}, "workers": 40, "defense": 5, "recover_days": 14,
                  "collapse_chance": 0.0003 if kind == "mine" else 0.0})
dungeon_places = []
for i, (c, town) in enumerate(near_town_cells(3, lambda c: c in mountain, 20, 70)):
    dungeon_places.append({"id": town + "_deeps", "cell": c, "kind": "fort", "town": town})

# Caves all over the mountains: where the trolls wake (owner, 2026-12-07). Own random stream, so the rest of the world
# stays as it was.
CR = random.Random(SEED * 7 + 1)
cave_places = []
mcells = sorted(mountain)
CR.shuffle(mcells)
for c in mcells:
    if all(math.dist(c, o["cell"]) * CELL >= 70 for o in cave_places) and all(math.dist(c, t["cell"]) * CELL >= 20 for t in towns):
        near = min(towns, key=lambda t: math.dist(c, t["cell"]))["id"]
        cid = near + "_caves"
        if cid not in [o["id"] for o in cave_places]:
            cave_places.append({"id": cid, "cell": c, "kind": "cave"})
    if len(cave_places) >= 16:
        break

places = [{"id": t["id"], "kind": "town" if t["size"] >= 1 else "village", "region": t["region"], "at": km(t["cell"])} for t in towns]
for p in wild + relic_places + site_places + dungeon_places + cave_places:
    places.append({"id": p["id"], "kind": p["kind"], "region": region_of(p["cell"]), "at": km(p["cell"])})
cell_of = {t["id"]: t["cell"] for t in towns}
for p in wild + relic_places + site_places + dungeon_places + cave_places:
    cell_of[p["id"]] = p["cell"]
ids = [p["id"] for p in places]
reg = {p["id"]: p["region"] for p in places}

# --- Roads and sea lanes ----------------------------------------------------------------------------------------------
SPEED = {"road": 190.0, "mountain": 115.0, "sea": 470.0}
def dist(a, b):
    return math.dist(cell_of[a], cell_of[b]) * CELL
def over(a, b):
    (x0, y0), (x1, y1) = cell_of[a], cell_of[b]
    cells = [(round(x0 + (x1 - x0) * i / 14), round(y0 + (y1 - y0) * i / 14)) for i in range(15)]
    if any(c not in land for c in cells):
        return "sea"
    return "mountain" if sum(c in mountain for c in cells) >= 4 else "road"
links, seen = [], set()
def link(a, b, by):
    k = tuple(sorted((a, b)))
    if a != b and k not in seen:
        seen.add(k)
        links.append({"a": a, "b": b, "by": by, "days": round(max(0.05, dist(a, b) / SPEED[by] * (1.25 if by != "sea" else 1.0)), 2)})
for a in ids:
    for b in sorted([b for b in ids if b != a], key=lambda b: dist(a, b))[:4]:
        if dist(a, b) < 100 and over(a, b) != "sea":
            link(a, b, over(a, b))
ports = [t["id"] for t in towns if t["coast"]]
for a in ports:
    for b in sorted([b for b in ports if b != a], key=lambda b: dist(a, b))[:2]:
        if dist(a, b) < 280 and over(a, b) == "sea":
            link(a, b, "sea")
def adj_of():
    adj = {}
    for l in links:
        adj.setdefault(l["a"], []).append((l["b"], l["days"]))
        adj.setdefault(l["b"], []).append((l["a"], l["days"]))
    return adj
def reach(start):
    adj = adj_of(); got, todo = {start}, [start]
    while todo:
        for n, _ in adj.get(todo.pop(), []):
            if n not in got:
                got.add(n); todo.append(n)
    return got
capital0 = towns[0]["id"]
for _ in range(40):
    got = reach(capital0)
    miss = [i for i in ids if i not in got]
    if not miss:
        break
    m = miss[0]
    b = min(sorted(got), key=lambda g: dist(m, g))
    link(m, b, "sea" if over(m, b) == "sea" else over(m, b))
assert all(i in reach(capital0) for i in ids), "map not connected"

def travel(src, allowed=None):
    adj = adj_of(); best = {src: 0.0}; q = [(0.0, src)]
    while q:
        c, n = heapq.heappop(q)
        if c > best[n]:
            continue
        for m, d in adj.get(n, []):
            if allowed is not None and m not in allowed:
                continue
            if c + d < best.get(m, 1e9):
                best[m] = c + d; heapq.heappush(q, (c + d, m))
    return best
town_ids = [t["id"] for t in towns]
neighbours = {t: set() for t in town_ids}   # towns within 1.2 days of each other border each other
for t in town_ids:
    for o, d in travel(t).items():
        if o != t and o in tid and d <= 1.2:
            neighbours[t].add(o)
neighbours = {t: sorted(n) for t, n in neighbours.items()}   # sorted: string sets change order between runs

# --- 500 years (800-1300) ---------------------------------------------------------------------------------------------
houses = {}            # name -> renown
realms = {}            # id -> realm
owner = {}             # town -> realm id ("" = free, not yet founded = absent)
held = {t: {} for t in town_ids}   # town -> realm -> years held since 1150
tlog = {t: [] for t in town_ids}   # town -> [(year, text)]
past = []
wars = {}              # (a, b) -> start year
war_count = {}
def new_house():
    h = word(["", "s", "ing", "ard", "ell", "ow", "ey"], (1, 2)).capitalize()
    houses[h] = houses.get(h, 0.0)
    return h
def person(house, born, gender=None):
    g = gender or ("male" if R.random() < 0.6 else "female")
    return {"name": "%s %s" % (given(g), house), "born": born, "gender": g, "house": house}
def new_realm(year, house=None, kind="realm"):
    rid = word(REALM_END, (1, 1))
    h = house or new_house()
    realms[rid] = {"id": rid, "house": h, "ruler": person(h, year - R.randint(18, 45)), "founded": year, "alive": True,
                   "might": round(R.uniform(0.9, 1.25), 2), "ambition": R.uniform(0.3, 1.0), "kind": kind, "fell": None, "capital": ""}
    crown(rid, year, "founded")
    return rid
# Every reign, for the lineage book (bookkeeping only: no random numbers, so the world stays as it was).
reigns = []            # [{realm, person, from, how}]
def crown(r, y, how):
    reigns.append({"realm": r, "person": realms[r]["ruler"], "from": y, "how": how})
def towns_of(r):
    return [t for t, o in owner.items() if o == r]
def note(y, text, place="", kind="history", major=True):
    if place:
        tlog[place].append((y, text))
    if major:
        past.append({"year": y, "text": text, "place": place, "kind": kind})
def take(y, t, to, how):
    frm = owner.get(t, "")
    owner[t] = to
    if not realms[to]["capital"]:
        realms[to]["capital"] = t
    fr = "%s (house %s)" % (frm, realms[frm]["house"]) if frm else "no lord"
    note(y, "%d: %s (house %s) takes %s from %s by %s" % (y, to, realms[to]["house"], t, fr, how), t, how, major=tid[t]["size"] >= 3)
    if frm and not towns_of(frm):
        fall(y, frm, to)
def fall(y, r, by):
    realms[r]["alive"] = False
    realms[r]["fell"] = y
    for k in [k for k in wars if r in k]:
        del wars[k]
    note(y, "%d: the realm of %s falls to %s; house %s loses its last town" % (y, r, by, realms[r]["house"]), kind="fall")

alive_towns = [t for t in town_ids if tid[t]["founded"] <= START]
seeds = sorted(alive_towns, key=lambda t: -tid[t]["size"] - R.random() * 2)[:22]
for s in seeds:
    r = new_realm(START)
    owner[s] = r
    realms[r]["capital"] = s
dists = {s: travel(s) for s in seeds}
for t in alive_towns:
    if t in owner:
        continue
    s = min(seeds, key=lambda s: dists[s].get(t, 1e9))
    owner[t] = owner[s] if dists[s].get(t, 1e9) < 2.2 else ""
note(START, "%d: the record begins: %d realms hold the land" % (START, len(seeds)), kind="start")

PLAGUES = sorted(R.sample(range(START + 60, END - 20), 3))
LEAGUE_YEAR = R.randint(1080, 1200)
ORDER_YEAR = R.randint(900, 1000)
order_realm = ""
league_realm = ""
for y in range(START + 1, END + 1):
    # New towns are founded: the nearest lord takes them in.
    for t in town_ids:
        if tid[t]["founded"] == y:
            near = [o for o in neighbours[t] if owner.get(o)]
            owner[t] = owner[near[0]] if near else ""
            note(y, "%d: %s is founded%s" % (y, t, " under %s" % owner[t] if owner[t] else ""), t, "founded", major=False)
    if y in PLAGUES:
        note(y, "%d: a great plague; towns empty and many houses die out" % y, kind="plague")
        for h in list(houses):
            houses[h] *= 0.8
    # A holy order takes a few towns near the old relics.
    if y == ORDER_YEAR:
        order_realm = new_realm(y, kind="order")
        realms[order_realm]["ambition"] = 0.15
        rp = relic_places[0]["cell"]
        for t in sorted(owner, key=lambda t: math.dist(cell_of[t], rp))[:3]:
            take(y, t, order_realm, "grant")
        note(y, "%d: the holy order of %s is granted towns about the old stones" % (y, order_realm), kind="order")
    # Cities buy or seize their freedom and band together.
    if y == LEAGUE_YEAR:
        league_realm = new_realm(y, kind="league")
        realms[league_realm]["ambition"] = 0.2
        cities = [t for t in owner if tid[t]["size"] >= 3 and owner[t] != order_realm and R.random() < 0.45]
        for t in cities[:4] or [max(owner, key=lambda t: tid[t]["size"])]:
            take(y, t, league_realm, "charter")
        note(y, "%d: the free cities swear the league of %s" % (y, league_realm), kind="league")
    live = [r for r in realms if realms[r]["alive"]]
    for r in live:
        if not realms[r]["alive"]:
            continue
        rr = realms[r]
        mine = towns_of(r)
        if not mine:
            rr["alive"] = False; rr["fell"] = y
            continue
        if rr["capital"] not in mine:
            rr["capital"] = max(mine, key=lambda t: tid[t]["size"])
        # The ruler ages and dies.
        age = y - rr["ruler"]["born"]
        if R.random() < 0.02 + max(0, age - 45) * 0.012 or (y in PLAGUES and R.random() < 0.3):
            dead = rr["ruler"]["name"]
            roll = R.random()
            if rr["kind"] in ("order", "league"):
                rr["ruler"] = person(new_house() if R.random() < 0.5 else rr["house"], y - R.randint(30, 55))
                crown(r, y, "chosen")
            elif roll < 0.1:
                h = new_house()
                rr["house"] = h
                rr["ruler"] = person(h, y - R.randint(25, 45), "male")
                crown(r, y, "usurp")
                houses[h] += 20
                note(y, "%d: %s dies without a strong heir; %s of a vassal house takes %s" % (y, dead, rr["ruler"]["name"], r), rr["capital"], "usurp")
            elif roll < 0.25 and len(mine) >= 5:
                h = new_house() if R.random() < 0.5 else rr["house"]
                nr = new_realm(y, h)
                cut = sorted(mine, key=lambda t: -math.dist(cell_of[t], cell_of[rr["capital"]]))[:len(mine) // 2]
                for t in cut:
                    owner[t] = nr
                    tlog[t].append((y, "%d: %s passes to %s when %s is divided" % (y, t, nr, r)))
                realms[nr]["capital"] = max(cut, key=lambda t: tid[t]["size"])
                rr["ruler"] = person(rr["house"], y - R.randint(16, 40))
                crown(r, y, "succession")
                wars[(r, nr)] = y if R.random() < 0.5 else wars.get((r, nr), None)
                wars = {k: v for k, v in wars.items() if v is not None}
                note(y, "%d: on the death of %s, %s is divided; %s is founded from its far half" % (y, dead, r, nr), rr["capital"], "partition")
            else:
                rr["ruler"] = person(rr["house"], y - R.randint(14, 40))
                crown(r, y, "succession")
                note(y, "%d: %s dies; %s rules %s" % (y, dead, rr["ruler"]["name"], r), rr["capital"], "succession", major=False)
        houses[rr["house"]] = houses.get(rr["house"], 0.0) + 0.05 * len(mine)
        # Too big to hold: a far province rises under a rebel lord.
        if len(mine) > 6 and R.random() < 0.05 * (len(mine) - 6) / 4 and rr["kind"] == "realm":
            far = max(mine, key=lambda t: math.dist(cell_of[t], cell_of[rr["capital"]]))
            grp = [far] + [o for o in neighbours[far] if owner.get(o) == r][:R.randint(1, 4)]
            nr = new_realm(y)
            houses[realms[nr]["house"]] += 10
            for t in grp:
                take(y, t, nr, "rebellion")
            wars[tuple(sorted((r, nr)))] = y
            note(y, "%d: %s of house %s rises against %s at %s and founds %s" % (y, realms[nr]["ruler"]["name"], realms[nr]["house"], r, far, nr), far, "rebellion")
    # Wars start between neighbours.
    live = [r for r in realms if realms[r]["alive"]]
    border = set()
    for t, o in owner.items():
        for n in neighbours[t]:
            p = owner.get(n, "")
            if o and p and o != p:
                border.add(tuple(sorted((o, p))))
    for a, b in sorted(border):
        if (a, b) in wars:
            continue
        amb = max(realms[a]["ambition"], realms[b]["ambition"])
        if R.random() < 0.015 * amb:
            wars[(a, b)] = y
            war_count[(a, b)] = war_count.get((a, b), 0) + 1
            note(y, "%d: war between %s and %s" % (y, a, b), kind="war", major=war_count[(a, b)] == 1 or R.random() < 0.3)
        elif R.random() < 0.003 and len(towns_of(a)) + len(towns_of(b)) <= 8 and realms[a]["kind"] == realms[b]["kind"] == "realm":
            # A marriage joins two small realms.
            for t in towns_of(b):
                owner[t] = a
                tlog[t].append((y, "%d: %s joins %s by marriage" % (y, t, a)))
            realms[b]["alive"] = False; realms[b]["fell"] = y
            houses[realms[a]["house"]] += 5
            note(y, "%d: %s and %s are joined by marriage under house %s" % (y, a, b, realms[a]["house"]), kind="union")
    # Each war year: the stronger side takes border towns; wars end by exhaustion.
    for (a, b), since in list(wars.items()):
        if not (realms[a]["alive"] and realms[b]["alive"]):
            wars.pop((a, b), None); continue
        sa = sum(tid[t]["size"] for t in towns_of(a)) * realms[a]["might"] * R.uniform(0.6, 1.4)
        sb = sum(tid[t]["size"] for t in towns_of(b)) * realms[b]["might"] * R.uniform(0.6, 1.4)
        win, lose = (a, b) if sa > sb else (b, a)
        if max(sa, sb) < 1.3 * min(sa, sb):
            continue   # a stalemate year
        if realms[lose]["kind"] == "order" and R.random() < 0.7:
            win, lose = lose, win   # the order's walls and faith hold
        front = [t for t in towns_of(lose) if any(owner.get(n) == win for n in neighbours[t])]
        for t in R.sample(front, min(len(front), R.randint(0, 1))):
            take(y, t, win, "the sword")
            houses[realms[win]["house"]] += 2
        if y - since >= 2 and R.random() < 0.3:
            wars.pop((a, b), None)
            note(y, "%d: peace between %s and %s" % (y, a, b), kind="peace", major=False)
    # Monsters: the wild throws up trouble now and then.
    if R.random() < 0.04:
        w = R.choice(wild)
        t = min(town_ids, key=lambda t: math.dist(cell_of[t], w["cell"]))
        note(y, "%d: things come out of %s and burn the country about %s" % (y, w["id"], t), t, "monsters", major=False)
    if y % 100 == 0:
        print("  year %d: %d realms" % (y, len([r for r in realms if realms[r]["alive"] and towns_of(r)])))
    if y >= END - 150:
        for t, o in owner.items():
            if o:
                held[t][o] = held[t].get(o, 0) + 1

# --- The world in 1300 ------------------------------------------------------------------------------------------------
alive = [r for r in realms if realms[r]["alive"] and towns_of(r)]
pretenders = sorted([r for r in realms if not realms[r]["alive"] and realms[r]["fell"] and realms[r]["fell"] >= END - 80 and realms[r]["kind"] == "realm"],
                    key=lambda r: -realms[r]["fell"])[:8]
free_towns = [t for t in town_ids if owner.get(t, "") == ""]
if free_towns:
    fr = new_realm(END, kind="free_towns")
    realms[fr]["ambition"] = 0.1
    for t in free_towns:
        owner[t] = fr
    alive.append(fr)
print("history: %d realms over 500 years, %d stand in 1300, %d pretenders, %d past lines" % (len(realms), len(alive), len(pretenders), len(past)))

def kingdom(**k):
    d = {"kind": "kingdom", "might": 1.0, "pool": 80, "recruit_per_town": 0.12, "army_fraction": 0.4, "war_range": 2.34, "aggression": 0.015,
         "margin": 1.3, "max_armies": 1, "march_every": 30}
    d.update(k)
    return d
F, agents, SETTLE = {}, [], {}
leaders = {}
for r in alive + pretenders:
    rr = realms[r]
    n = len(towns_of(r))
    lord_id = rr["ruler"]["name"].lower().replace(" ", "_")
    k = rr["kind"]
    F[r] = kingdom(might=rr["might"], pool=int(60 + 70 * n), aggression=round(0.01 + 0.03 * rr["ambition"], 3) if k == "realm" else 0.002,
                   max_armies=2 if n >= 8 else 1, lord=lord_id, seat=rr["capital"] if r in alive else "",
                   neutral=k in ("order", "free_towns") or None, house=rr["house"])
    F[r] = {kk: v for kk, v in F[r].items() if v is not None}
    if n >= 6:
        F[r]["patrols"] = {"count": 2, "size": 8, "wait_hours": 12}
    if k == "order":
        F[r]["refuses"] = ["witch_hunt"]
        F[r]["seeks_relics"] = {"chance": 0.008, "team": 30, "action": "attune", "range_days": 3.5, "discover": 0.005, "kind": "pilgrims"}
    traits = {t: round(R.uniform(0.15, 0.95), 2) for t in ("ambition", "loyalty", "honor", "bravery", "greed")}
    traits["ambition"] = round(min(0.95, rr["ambition"]), 2)
    home = rr["capital"] if r in alive else min(town_ids, key=lambda t: math.dist(cell_of[t], cell_of[rr["capital"]]) if rr["capital"] else 0)
    agents.append({"id": lord_id, "name": rr["ruler"]["name"], "role": "lord", "faction": r, "home": home, "born": rr["ruler"]["born"],
                   "gender": rr["ruler"]["gender"], "house": rr["house"], "traits": traits})
    if r in pretenders:
        agents[-1]["title"] = "pretender"
        F[r]["alive"] = False
        continue
    # An heir, sometimes still a child (a claim waits for a weak heir), and vassals who keep towns.
    age = END - rr["ruler"]["born"]
    if age > 30 and R.random() < 0.8:
        heir = person(rr["house"], END - R.randint(4, max(5, age - 18)))
        hid = heir["name"].lower().replace(" ", "_")
        agents.append({"id": hid, "name": heir["name"], "role": "heir", "faction": r, "home": home, "born": heir["born"], "gender": heir["gender"],
                       "house": rr["house"]})
        agents[[a["id"] for a in agents].index(lord_id)]["heir"] = hid
    for t in sorted(towns_of(r), key=lambda t: -tid[t]["size"])[1:min(n, 4)]:
        vh = R.choice([h for h in houses if h != rr["house"]] or [new_house()])
        v = person(vh, END - R.randint(25, 60))
        vid = v["name"].lower().replace(" ", "_")
        agents.append({"id": vid, "name": v["name"], "role": "lord", "faction": r, "home": t, "born": v["born"], "gender": v["gender"], "house": vh,
                       "traits": {x: round(R.uniform(0.1, 0.95), 2) for x in ("ambition", "loyalty", "honor", "bravery", "greed")}})
        leaders[t] = vid

FORT = {}
for t in town_ids:
    s = tid[t]["size"]
    o = owner[t]
    since = [y for y, _ in tlog[t] if True]
    loyal = max(held[t], key=held[t].get) if held[t] else o
    if loyal not in F:
        loyal = o
    changes = sum(1 for y, txt in tlog[t] if " takes " in txt and y >= END - 150)
    sd = {"owner": o, "loyal_to": loyal, "stubborn": round(max(0.1, min(0.95, 0.6 - 0.08 * changes + (0.2 if s >= 3 else 0))), 2),
          "guards": round(12 * s + 6, 1), "guard_cap": round(16 * s + 8, 1), "guard_growth": round(0.12 * s + 0.05, 2),
          "fort": 2.0 if s >= 4 else 1.6 if s >= 2.5 else 1.3 if s >= 1 else 1.0, "tax": round(4 * s, 1), "size": s,
          "treasury": int(250 * s + 100), "rebuild_days": 240, "founded": tid[t]["founded"]}
    if t in leaders:
        sd["leader"] = leaders[t]
    lines = [txt for y, txt in tlog[t]]
    sd["history"] = (["%d: %s is founded" % (tid[t]["founded"], t)] if tid[t]["founded"] < START else []) + lines[-10:]
    SETTLE[t] = sd

# Toll towns: a town on a realm's border (next to another realm's town) keeps a checkpoint; up to 14 of the biggest.
border_towns = sorted([t for t in town_ids if tid[t]["size"] >= 1 and any(owner.get(n) and owner[n] != owner[t] for n in neighbours[t])],
                      key=lambda t: -tid[t]["size"])[:14]
for t in border_towns:
    SETTLE[t]["checkpoint"] = True

# Wars still going in 1300; old enemies are rivals.
WARS = [[a, b] for (a, b) in wars if a in F and b in F and realms[a]["alive"] and realms[b]["alive"]]
for (a, b), n in war_count.items():
    if n >= 2 and a in F and b in F and realms[a]["alive"] and realms[b]["alive"]:
        F[a].setdefault("rivals", []).append(b)
        F[b].setdefault("rivals", []).append(a)

# --- Goods, markets ---------------------------------------------------------------------------------------------------
GOODS = {
    "grain": {"base": 2, "spoil": 0.0005, "days_cover": 200,
              "seasons": {"winter": {"produce": 0.5, "demand": 1.1}, "spring": {"produce": 0.4}, "summer": {"produce": 0.8}, "autumn": {"produce": 2.3}}},
    "fish": {"base": 2, "spoil": 0.02, "days_cover": 10, "seasons": {"winter": {"produce": 0.5}}},
    "salt": {"base": 3}, "timber": {"base": 2}, "charcoal": {"base": 3}, "iron": {"base": 8}, "wool": {"base": 4},
    "cloth": {"base": 14}, "ale": {"base": 4}, "wine": {"base": 8}, "tools": {"base": 18}, "weapons": {"base": 30}, "armor": {"base": 45},
    "horses": {"base": 40}, "spices": {"base": 35}, "herbs": {"base": 12}, "wyrm_scales": {"base": 40, "spoil": 0.01},
}
WORKSHOPS = {"ale": {"in": {"grain": 2}, "out": {"ale": 1}, "per_day": 4}, "cloth": {"in": {"wool": 2}, "out": {"cloth": 1}, "per_day": 2},
             "weapons": {"in": {"iron": 2, "charcoal": 1}, "out": {"weapons": 1}, "per_day": 1.5},
             "armor": {"in": {"iron": 3, "charcoal": 1}, "out": {"armor": 1}, "per_day": 1}, "tools": {"in": {"iron": 1}, "out": {"tools": 1}, "per_day": 2}}
markets = {}
south = H * 0.55
for t in towns:
    s, c = t["size"], t["cell"]
    near_forest = any(math.dist(c, f) <= 3 for f in forest if abs(f[0] - c[0]) <= 3 and abs(f[1] - c[1]) <= 3)
    near_mount = any((c[0] + dx, c[1] + dy) in mountain for dx in range(-3, 4) for dy in range(-3, 4))
    produce = {"grain": round((7 if s < 4 else 2) * s, 1)}
    shops = []
    if t["coast"]:
        produce["fish"] = round(4 * s, 1)
        produce["salt"] = round(1.5 * s, 1)
    if near_forest:
        produce["timber"] = round(6 * s, 1); produce["charcoal"] = round(2 * s, 1); produce["herbs"] = round(0.5 * s, 2)
    if c[1] > south and not near_mount:
        produce["wine"] = round(3 * s, 1)
    if not t["coast"] and not near_forest:
        produce["wool"] = round(3 * s, 1)
        if R.random() < 0.4:
            produce["horses"] = round(0.3 * s, 2)
    if s >= 1.5:
        shops.append(dict(WORKSHOPS["ale"]))
        shops.append(dict(WORKSHOPS["tools"]))
        for k in R.sample(["cloth", "weapons", "armor"], 2 if s >= 3 else 1):
            shops.append(dict(WORKSHOPS[k]))
    if t["coast"] and s >= 3:
        produce["spices"] = round(0.3 * s, 2)   # ships from beyond the map
    for ws in shops:
        ws["per_day"] = round(ws["per_day"] * max(1.0, s / 1.5), 1)
    consume = {"grain": round(8 * s, 1), "salt": round(0.6 * s, 2), "tools": round(0.25 * s, 2), "fish": round(1.2 * s, 1), "ale": round(0.5 * s, 2),
               "timber": round(0.8 * s, 2), "cloth": round(0.3 * s, 2), "wool": round(0.2 * s, 2)}
    if s >= 2:
        consume.update({"weapons": round(0.08 * s, 2), "armor": round(0.05 * s, 2), "wine": round(0.25 * s, 2), "spices": round(0.06 * s, 2),
                        "herbs": round(0.1 * s, 2), "horses": round(0.05 * s, 2), "wyrm_scales": round(0.03 * s, 2)})
    trades = ["iron", "charcoal", "salt", "wyrm_scales"] if s >= 1.5 else []
    markets[t["id"]] = {"produce": produce, "consume": consume, "workshops": shops, "trades": trades}
need = sum(m["consume"]["grain"] for m in markets.values()) + sum(ws["in"].get("grain", 0) * ws["per_day"] for m in markets.values() for ws in m["workshops"])
have = sum(m["produce"]["grain"] for m in markets.values())
for m in markets.values():
    m["produce"]["grain"] = round(m["produce"]["grain"] * need * 1.08 / have, 1)
SITE_OUT = {}
for s_ in sites:
    for g, q in s_["produces"].items():
        SITE_OUT[g] = SITE_OUT.get(g, 0) + q
def balance():
    for g in GOODS:
        if g in ("grain", "wyrm_scales", "spices"):
            continue
        use = sum(m["consume"].get(g, 0) for m in markets.values()) + sum(ws["in"].get(g, 0) * ws["per_day"] for m in markets.values() for ws in m["workshops"])
        made = sum(m["produce"].get(g, 0) for m in markets.values()) + SITE_OUT.get(g, 0) + \
            sum(ws["out"].get(g, 0) * ws["per_day"] for m in markets.values() for ws in m["workshops"])
        if use <= 0 or made <= 0:
            continue
        k = use * 1.08 / made
        if g in SITE_OUT or not any(g in m["produce"] for m in markets.values()):
            if k > 1:
                for m in markets.values():
                    for ws in m["workshops"]:
                        if g in ws["in"]:
                            ws["per_day"] = round(ws["per_day"] / k, 2)
            continue
        for m in markets.values():
            if g in m["produce"]:
                m["produce"][g] = round(m["produce"][g] * k, 2)
balance(); balance()
for g in ("tools", "ale", "weapons", "armor", "cloth"):
    shop_use = sum(ws["in"].get(g, 0) * ws["per_day"] for m in markets.values() for ws in m["workshops"])
    made = sum(m["produce"].get(g, 0) for m in markets.values()) + sum(ws["out"].get(g, 0) * ws["per_day"] for m in markets.values() for ws in m["workshops"])
    people = sum(m["consume"].get(g, 0) for m in markets.values())
    if people > 0 and made > shop_use:
        k = (made - shop_use) / 1.08 / people
        for m in markets.values():
            if g in m["consume"]:
                m["consume"][g] = round(m["consume"][g] * k, 3)

# --- Monsters, outlaws, relics, dungeons ------------------------------------------------------------------------------
wild_ids = [w["id"] for w in wild]
F.update({
    "free": {"kind": "free", "might": 1.0},
    # Trolls (owner, 2026-12-07): they wake in caves all over, and once the first few bands are killed the rest unite
    # under a warlord and march on the towns (the "risings" block below). Big, strong, hungry, few.
    "goblins": {"kind": "monster", "might": 1.0, "needs": {"grain": 0.1, "iron": 0.03}, "growth": 0.03, "starve": 0.04, "cap": 120,
                "raid_range": 0.9, "raid_fraction": 0.5, "raid_hunger": 0.2, "carry": 2.5,
                "crafts": [{"in": {"iron": 3}, "out": "weapons", "per_day": 1}], "gear": {"weapons": {"bonus": 0.2}}, "max_gear_bonus": 0.8},
    "trolls": {"kind": "monster", "might": 1.8, "needs": {"grain": 0.08, "fish": 0.05}, "growth": 0.02, "starve": 0.02, "cap": 150,
               "raid_range": 0.8, "raid_fraction": 0.4, "raid_hunger": 0.3, "carry": 2.0, "caution": 0.7},
    "beastkin": {"kind": "monster", "might": 1.2, "needs": {"grain": 0.1, "fish": 0.05}, "growth": 0.015, "starve": 0.02, "cap": 150, "raid_range": 0.8,
                 "raid_fraction": 0.4, "raid_hunger": 0.3, "carry": 2},
    "barrow_dead": {"kind": "monster", "might": 1.1, "needs": {}, "growth": 0.01, "cap": 100, "raid_range": 0.7, "raid_fraction": 0.4, "raid_hunger": -1,
                    "raid_chance": 0.03, "raid_seasons": {"autumn": 3.0, "winter": 1.5}, "carry": 0, "caution": 0.8},
    "wyrm": {"kind": "monster", "might": 3.0, "ruins": True, "leaves": {"wyrm_scales": 60}},
    "deep_things": {"kind": "monster", "might": 1.2, "nest": {"per_dungeon": 1, "wait_hours": 24, "kind": "deep things"}},
    "outlaws": {"kind": "bandit", "might": 1.0, "needs": {"grain": 0.15, "iron": 0.03}, "growth": 0.02, "starve": 0.04, "cap": 50, "raid_range": 0.94,
                "raid_fraction": 0.5, "raid_hunger": 0.25, "carry": 2.5, "caution": 1.4, "crafts": [{"in": {"iron": 2}, "out": "weapons", "per_day": 1}],
                "gear": {"weapons": {"bonus": 0.25}, "armor": {"bonus": 0.6}}, "max_gear_bonus": 1.0,
                "fence": {"places": [t for t in town_ids if tid[t]["coast"] and tid[t]["size"] >= 1.5][:5], "goods": ["grain", "iron", "cloth"], "keep_days": 10, "cut": 0.5},
                "ambush": {"spots": R.sample([t for t in town_ids if tid[t]["size"] < 1], 6), "count": 2, "size": 6, "wait_hours": 48},
                "home": wild_ids[0], "pool": 30},
    "free_lances": {"kind": "bandit", "might": 1.3, "needs": {"grain": 0.15}, "growth": 0.01, "starve": 0.03, "cap": 60, "raid_range": 0.9,
                    "raid_fraction": 0.5, "raid_hunger": 0.3, "carry": 2, "caution": 1.2, "home": wild_ids[1], "pool": 20},
    "cult": {"kind": "bandit", "might": 1.8, "needs": {"grain": 0.1}, "growth": 0.01, "starve": 0.02, "cap": 20, "raid_range": 0.7, "raid_fraction": 0.4,
             "raid_hunger": 0.4, "carry": 1, "caution": 2.0, "home": wild_ids[2], "pool": 40,
             "seeks_relics": {"chance": 0.02, "team": 15, "action": "corrupt", "range_days": 3.3, "discover": 0.01, "kind": "cell"}},
})
lairs = [{"place": wild_ids[i], "faction": f, "members": m} for i, (f, m) in
         enumerate([("beastkin", 120), ("barrow_dead", 60), ("beastkin", 80), ("outlaws", 30), ("barrow_dead", 50), ("free_lances", 25)][:len(wild_ids)])]
dungeons = []
for i, d in enumerate(dungeon_places):
    dungeons.append({"id": d["id"], "place": d["id"], "type": "artificial" if i == 0 else "real", "monsters": {"faction": "deep_things", "size": 6},
                     **({"break_days": 60} if i == 0 else {"rebirth_days": 20})})
relics = []
for i, rp in enumerate(relic_places):
    st = "attuned" if i == 0 and order_realm in F else "found" if i < 3 else "known" if i < 5 else "hidden"
    rel = {"id": rp["id"], "place": rp["id"], "state": st, "ward": R.choice([10, 20, 30])}
    if st == "attuned":
        rel["holder"] = order_realm
    relics.append(rel)
coastal = [t for t in town_ids if tid[t]["coast"]]
links += [{"a": rp["id"], "b": min(town_ids, key=lambda t: dist(rp["id"], t)), "by": "mountain", "days": 0.2} for rp in relic_places
          if not any(rp["id"] in (l["a"], l["b"]) for l in links)]

# --- Ordinary people, laws, items, renown, ambition, fate -------------------------------------------------------------
people = {
    "every_days": 7, "per_size": 3000, "per_man": 20, "staple": "grain", "move_reach": 0.7, "crime_news_days": 45,
    "crime_kinds": ["theft", "smuggling", "a run of robberies", "brawls", "extortion"], "band_kinds": ["wild", "fort", "lair"], "band_reach": 0.7,
    "classes": {
        "peasant": {"share": 0.80, "crime": 0.5, "growth": 0.012, "weights": {"food": 0.6, "safety": 0.3, "work": 0.1}},
        "burgher": {"share": 0.11, "crime": 0.4, "growth": 0.01, "weights": {"food": 0.4, "safety": 0.4, "work": 0.2}},
        "knight": {"share": 0.04, "crime": 0.1, "growth": 0.005, "serves": True, "unemployed_to": "lance", "lost_on_conquest": 0.4, "power": 12,
                   "weights": {"food": 0.2, "safety": 0.2, "work": 0.6}},
        "lance": {"share": 0.01, "crime": 1.6, "growth": 0.0, "power": 10, "weights": {"food": 0.4, "safety": 0.2, "work": 0.4},
                  "band": {"faction": "free_lances", "kind": "free company", "at": 120, "crime": 0.15, "share": 0.5}},
        "clergy": {"share": 0.03, "crime": 0.1, "growth": 0.004, "power": 4, "weights": {"food": 0.3, "safety": 0.5, "work": 0.2}},
        "hedge_mage": {"share": 0.01, "crime": 0.3, "growth": 0.005, "banned_by": "magic", "power": 6, "weights": {"food": 0.4, "safety": 0.6}}},
    "notables": {"per_town": 2, "max": 5000, "quiet_every": 4, "chance": 0.25, "marry": 0.35, "child": 0.4, "adult_age": 16, "death": 0.015, "death_child": 0.03,
                 "gang_faction": "outlaws",
                 "roles": {"peasant": "commoner", "burgher": "commoner", "knight": "knight", "lance": "sellsword", "clergy": "priest", "hedge_mage": "mystic"}},
}
laws = {
    "ban_free_companies": {"crime": 0.85, "flows": {"lance": {"peasant": 0.05}}, "happy": {"knight": 0.05, "lance": -0.25, "peasant": -0.05},
                           "wants": {"masterless": 2.0, "crime": 1.0}, "opposes": ["hire_free_companies"]},
    "hire_free_companies": {"recruit": 1.25, "flows": {"lance": {"knight": 0.08}}, "happy": {"lance": 0.2},
                            "wants": {"war": 1.0, "masterless": 1.5, "peace": -0.4}, "opposes": ["ban_free_companies"]},
    "curfew": {"crime": 0.7, "happy": {"burgher": -0.1, "peasant": -0.03}, "wants": {"crime": 2.5, "unrest": 1.0}},
    "levy": {"recruit": 1.5, "unrest": 0.004, "happy": {"peasant": -0.12}, "wants": {"war": 1.2, "peace": -0.8}},
    "tax_relief": {"tax": 0.6, "happy": {"peasant": 0.1, "burgher": 0.05}, "wants": {"unrest": 2.0, "poor": -1.5}, "opposes": ["war_tax"]},
    "war_tax": {"tax": 1.5, "unrest": 0.003, "happy": {"peasant": -0.08, "burgher": -0.08}, "wants": {"poor": 1.5, "war": 0.5, "unrest": -1.5}, "opposes": ["tax_relief"]},
    "witch_hunt": {"bans": ["magic"], "crime": 0.95, "happy": {"hedge_mage": -0.3, "clergy": 0.05}, "wants": {"banned": 1.6, "crime": 0.5, "peace": -0.3},
                   "opposes": ["sanctuary"]},
    "sanctuary": {"happy": {"hedge_mage": 0.2, "clergy": 0.05, "peasant": 0.03}, "wants": {"banned": 0.8, "unrest": 0.6}, "opposes": ["witch_hunt"]},
}
for r in F:
    if F[r].get("kind") == "kingdom" and R.random() < 0.35:
        F[r]["laws"] = [R.choice(["levy", "curfew", "war_tax", "witch_hunt", "hire_free_companies"])]
items = {"max": 150, "kinds": {
    "blade": {"made_with": "weapons", "chance": 0.6, "to_roles": ["knight", "lord", "mercenary", "adventurer", "sellsword"], "power": 4},
    "charm": {"made_by_class": "hedge_mage", "chance": 1.0, "to_roles": ["mystic", "adventurer", "lord"], "power": 2, "magic": True},
    # Made only by happenings (a smith forging a blade from a slain warlord's metal for the slayer).
    "trophy_blade": {"power": 8, "to_roles": []}}}
renown = {
    # Renown is harder to come by (owner, 2026-12-08): smaller deeds, faster fading, higher bars, and a lord only picks
    # people whose name has reached the seat.
    "deeds": {"standout": 2, "win": 0.5, "commander_win": 2, "commander_kill": 6, "promoted": 0, "held_town": 2}, "fade_per_year": 0.3, "posts_every": 7, "soldiers_take": 4,
    "heard": {"carry": 0.6, "rate": 0.5, "fade_per_week": 0.01, "min_fame": 1},
    # Feats and epithets (owner, 2026-12-08): the list of what someone did, and names earned by it. Texts are PLACEHOLDER.
    # Not every kill is a feat: against the odds, a great lair, the last of them in a region, holding a town.
    "feats": {"underdog": 0.8, "great_lair": 80,
              "kinds": {"standout": 1, "commander_win": 1, "commander_kill": 3, "cleared_against_odds": 2, "cleared_great_lair": 2,
                        "exterminated": 3, "held_the_town": 2, "warlord_slain": 4, "trophy_blade": 2,
                        "won_the_tourney": 2, "fought_beside_a_hero": 1, "helped_a_hero": 1, "saved_by_a_hero": 1,
                        # From the happenings catalog (tools/happenings_catalog.py).
                        "freed_the_captives": 3, "saved_from_fire": 2, "won_the_duel": 1, "won_the_contest": 1, "hunted_the_beast": 2,
                        "caught_the_outlaw": 1, "beat_off_raiders": 1, "masterwork_blade": 2},
              "epithets": [{"id": "lair_breaker", "text": "PLACEHOLDER the lair-breaker", "feat": "cleared_against_odds", "count": 2},
                           {"id": "bane", "text": "PLACEHOLDER bane of %s", "feat": "exterminated", "count": 1},
                           {"id": "frontiersman", "text": "PLACEHOLDER frontiersman", "feat": "exterminated", "count": 3},
                           {"id": "gatekeeper", "text": "PLACEHOLDER the gatekeeper", "feat": "held_the_town", "count": 2},
                           {"id": "knight_slayer", "text": "PLACEHOLDER bane of %s", "feat": "commander_kill", "count": 1},
                           {"id": "warlord_slayer", "text": "PLACEHOLDER slayer of %s", "feat": "warlord_slain", "count": 1},
                           {"id": "champion", "text": "PLACEHOLDER champion of the lists", "feat": "won_the_tourney", "count": 2},
                           {"id": "veteran", "text": "PLACEHOLDER the steadfast", "feat": "standout", "count": 6},
                           {"id": "hero_friend", "text": "PLACEHOLDER friend of heroes", "feat": "fought_beside_a_hero", "count": 3},
                           # From the happenings catalog: the owner's "saved the princess against the troll king" -> Troll Warden.
                           {"id": "troll_warden", "text": "PLACEHOLDER the troll warden", "feat": "freed_the_captives", "count": 1},
                           {"id": "fire_warden", "text": "PLACEHOLDER the fire walker", "feat": "saved_from_fire", "count": 2},
                           {"id": "duelist", "text": "PLACEHOLDER the duelist", "feat": "won_the_duel", "count": 3},
                           {"id": "marksman", "text": "PLACEHOLDER the sure-eyed", "feat": "won_the_contest", "count": 3},
                           {"id": "beast_hunter", "text": "PLACEHOLDER the beast hunter", "feat": "hunted_the_beast", "count": 2},
                           {"id": "thief_taker", "text": "PLACEHOLDER the thief taker", "feat": "caught_the_outlaw", "count": 3},
                           {"id": "shield_of_the_town", "text": "PLACEHOLDER shield of the town", "feat": "beat_off_raiders", "count": 3},
                           {"id": "master_forged", "text": "PLACEHOLDER bearer of the master blade", "feat": "masterwork_blade", "count": 1}]},
    "command_bonus": 0.25, "standouts": {"per_100": 1.5, "max": 3, "win_factor": 1.5, "again": 0.5},
    "death": {"lose": 0.25, "win": 0.03, "commander_lose": 0.2}, "soldier_classes": {"knight": 0.4, "peasant": 0.5, "burgher": 0.1},
    "posts": [
        {"id": "sergeant", "title": "sergeant", "rank": 1, "per_town": 0.6, "needs": 6, "classes": ["knight"], "low_born": 1.5},
        {"id": "captain", "title": "captain", "rank": 2, "per_town": 0.25, "needs": 15, "classes": ["knight"], "low_born": 2.0, "command": True, "keeps": True, "power": 4},
        {"id": "marshal", "title": "marshal", "rank": 3, "count": 1, "per_town": 0.05, "needs": 35, "classes": ["knight"], "low_born": 2.5, "command": True,
         "keeps": True, "power": 6, "major": True},
        {"id": "seneschal", "title": "seneschal", "rank": 4, "count": 1, "needs": 70, "classes": ["knight"], "low_born": 3.0, "command": True, "power": 8, "major": True}]}
top_houses = dict(sorted(((h, round(v, 1)) for h, v in houses.items() if v >= 5), key=lambda x: -x[1])[:60])
ambition = {
    "wake_days": 30, "min_fame": 3, "content": {"loyalty": 1.0, "opinion": 0.5, "post": 0.15, "losing": 0.3, "outshine": 0.3},
    "mobility": {"start": 0.5, "min": 0.05, "max": 0.95, "war": 0.0004, "peace": 0.001, "lord_dies": 0.05,
                 "laws": {"ban_free_companies": -0.3, "hire_free_companies": 0.1}},
    "defect": {"below": 0.3, "chance": 0.4, "retinue_per_fame": 2.0, "retinue_max": 0.1, "follow_margin": 10, "cooldown_days": 720, "welcome": 25},
    "betray": {"below": 0.2, "honor_max": 0.4, "chance": 0.3}, "found": {"fame": 80, "mobility": 0.55, "chance": 0.5},
    "claim": {"ambition": 0.6, "fame_ratio": 2.0, "chance": 0.4}, "adopt": {"rank": 2, "chance": 0.15, "into_class": "knight"},
    "seek": {"fame": 5, "reach": 0.7}, "house": {"share": 0.25, "head_start": 0.1}, "houses": top_houses}

realm_ids = [r for r in alive if realms[r]["kind"] == "realm"]
big = max(realm_ids, key=lambda r: len(towns_of(r)))
fates = [{"id": "great_ban", "tier": "golden", "date": "1302-05-01", "place": realms[big]["capital"],
          "do": [{"do": "pass_law", "faction": big, "law": "ban_free_companies", "text": "PLACEHOLDER the great ban on free companies"},
                 {"do": "mobility", "add": -0.25}],
          "text": "PLACEHOLDER the great ban on free companies", "turned_text": "PLACEHOLDER the great ban never comes",
          "rests_on": [{"alive": big}, {"holds": [big, realms[big]["capital"]]}, {"lord": [big, F[big]["lord"]]}]}]
pairs = sorted({tuple(sorted((a, b))) for a in realm_ids for b in F[a].get("rivals", []) if b in realm_ids and [a, b] not in WARS and [b, a] not in WARS})
if pairs:
    a, b = pairs[0]
    fates.append({"id": "old_feud", "tier": "epic", "date": "1301-04-01", "do": {"do": "war", "a": a, "b": b},
                  "text": "PLACEHOLDER the old feud flares", "rests_on": [{"alive": a}, {"alive": b}, {"at_peace": [a, b]}]})
oldest = max((a for a in agents if a["role"] == "lord" and a.get("title") != "pretender" and a["id"] == F[a["faction"]].get("lord")),
             key=lambda a: END - a["born"])
fates.append({"id": "old_king_dies", "tier": "rare", "date": "1300-12-01", "do": {"do": "death", "agent": oldest["id"], "why": "PLACEHOLDER a long illness"},
              "text": "PLACEHOLDER the old ruler's death", "rests_on": [{"agent_alive": oldest["id"]}]})
if WARS:
    a, b = WARS[0]
    fates.append({"id": "weary_peace", "tier": "uncommon", "date": "1301-09-01", "do": {"do": "peace", "a": a, "b": b},
                  "text": "PLACEHOLDER a weary peace", "rests_on": [{"at_war": [a, b]}]})
fates.append({"id": "beast_autumn", "tier": "common", "date": "1300-10-01",
              "do": {"do": "spawn", "faction": "beastkin", "kind": "warband", "from_any": wild_ids[:4], "to_any": ["wild"], "strength": 40},
              "text": "PLACEHOLDER the beasts come down in autumn", "rests_on": []})

world = {
    "_read_me": "PLACEHOLDER random continent (seed %d), 1300-04-01. Made by Auto-Life/tools/make_continent.py: land, towns, realms, houses and "
                "500 years of history (800-1300) are all from the seed. Names are machine-made PLACEHOLDERs. Positions in km (game metres = km x 10). "
                "Numbers PROPOSED. Places, roads, markets, towns and sites are in regions/<region>.json." % SEED,
    "seed": SEED,
    "calendar": {"start": [END, 4, 1], "leap": "gregorian", "month_days": [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31],
                 "season_of_month": ["winter", "winter", "spring", "spring", "spring", "summer", "summer", "summer", "autumn", "autumn", "autumn", "winter"]},
    "speeds": dict(SPEED),
    "rules": {"price_smoothing": 0.15, "price_elasticity": 0.7, "craft_markup": 1.25, "days_cover": 20, "transport_per_day": 0.64, "flow_reach": 1.6,
              "flow_per_pair": 14, "fight_luck": 0.3, "news_speed": 1.5, "max_events": 6000, "siege_days_per_fort": 4, "allegiance_every": 15,
              "allegiance_reach": 0.93, "defect_chance": 0.08, "retake_cooldown": 120, "march_every": 45, "neutral_join_factor": 0.25,
              "rebuild_days": 240, "refugee_reach": 0.6, "nest_range": 0.35, "law_every": 30, "max_laws": 3, "overextension_free": 15,
              "overextension_unrest": 0.02, "revive_fallen": 1},
    "contract_rules": {"escalate_days": 8, "ask_again_days": 15, "base_reward": 120, "reward_per_strength": 6},
    "diplomacy": {"peace_after_days": 240, "peace_chance": 0.005, "war_chance": 0.004,
                  # Each realm hates one realm and likes one, picked at random every world (owner, 2026-12-08).
                  "feelings": {"random": True, "min": 0.1, "max": 1.0}},
    "war_goods": {"weapons": 1.6, "armor": 1.8, "grain": 1.1, "iron": 1.2, "horses": 1.4},
    "lifespan": {"old_age": 55, "death_per_year_after": 0.05},
    "names": {"surnames": sorted(houses)[:400], "male": sorted({given("male") for _ in range(150)}), "female": sorted({given("female") for _ in range(150)})},
    "goods": GOODS, "places": places, "links": links, "markets": markets, "settlements": SETTLE, "sites": sites, "factions": F, "wars": WARS,
    "lairs": lairs, "dungeons": dungeons, "agents": agents, "script": [],
    "relic_rules": {"no_destroy": True, "sides": {"cult": "dark", "barrow_dead": "dark", "wyrm": "dark"}, "prestige": 0.15,
                    "ward": {"against": ["wyrm", "barrow_dead"], "range_days": 0.7, "bonus": 1.5},
                    "effects": {"attuned": {"knobs": {"wyrm_pressure": 0.15}}, "corrupted": {"knobs": {"wyrm_pressure": 0.3, "wyrm_power": 0.1}}},
                    "goals": [{"id": "all_gathered", "state": "attuned", "at_least": len(relics), "side": "light", "text": "PLACEHOLDER all the old stones answer"},
                              {"id": "dark_wins", "state": "corrupted", "at_least": 4, "text": "PLACEHOLDER the old stones are fouled"}]},
    "relics": relics,
    "dungeon_rules": {"warn_fraction": 0.7, "rebirth_days": 20, "crumble_hours": 2},
    "rumours": {"max_age_days": 25, "headline_kinds": ["town_ruined", "town_taken", "remains", "war", "peace", "death", "contract_done", "lair_founded",
                                                        "dungeon_break", "defects", "founds", "usurps", "fate", "fate_turned", "omen"]},
    "seasonal_closures": [],
    "storyteller": {"calm_days": 10, "events": [
        {"id": "wyrm", "weight": 0.4, "weight_knob": "wyrm_pressure", "do": "spawn", "faction": "wyrm", "kind": "wyrm", "to_places": R.sample(town_ids, 20),
         "job": "raid", "strength": [10, 20, 30, 45, 70], "strength_knob": "wyrm_power", "text": "a wyrm is seen over the hills"},
        {"id": "storm", "weight": 1.5, "seasons": ["autumn", "winter"], "do": "storm", "by": "sea", "days": 6, "spoils": "grain"},
        {"id": "bread_riot", "weight": 1, "do": "unrest", "good": "grain", "ratio": 1.6, "cooldown_days": 120},
        {"id": "outlaws", "weight": 2, "do": "spawn", "faction": "outlaws", "kind": "outlaw band", "from_any": wild_ids[:6], "to_any": ["wild"], "strength": 16},
        {"id": "cult", "weight": 1, "do": "spawn", "faction": "cult", "kind": "cell", "from_any": wild_ids[2:5], "to_any": ["wild"], "strength": 8},
        {"id": "cave_in", "weight": 0.5, "do": "collapse", "days": 25}]},
    "floors": [{"role": "merchant", "min": 45, "template": {"faction": "free", "money": 500, "capacity": 50, "reach": 2.8}},
               {"role": "adventurer", "min": 8, "template": {"faction": "free", "power": 20, "reach": 1.9}},
               {"role": "mercenary", "min": 6, "template": {"faction": "free", "power": 35, "reach": 2.3, "min_fee": 300}}],
    "people": people, "laws": laws, "items": items, "renown": renown, "ambition": ambition,
    "seals": {"kinds": {"safe_conduct": {"rights": ["pass"], "cost": 30, "needs": 10, "days": 365},
                        "charter": {"rights": ["pass", "trade"], "cost": 120, "days": 365}},
              "checkpoint": {"stop": 0.5, "fine": 0.1, "turn_back": 0.35, "arrest": 0.05, "arrest_days": 10},
              "forge": {"chance": 0.015, "caught": 0.3}, "post_seal": "safe_conduct", "service_seal": "safe_conduct", "trade_bonus": 0.04, "ask_every": 30},
    "fate": {"tiers": {"common": 0.3, "uncommon": 0.5, "rare": 0.7, "epic": 0.85, "golden": 0.95}, "check_every": 7, "slip": 0.1, "recover": 0.02,
             "threshold": 0.5, "events": fates},
    "past": sorted(past, key=lambda p: p["year"]),
    # World happenings (owner, 2026-12-08): dated festivals and random troubles; all PROPOSED, texts PLACEHOLDER.
    # Plus the 500 of tools/happenings_catalog.py (the catalog wins on a shared id).
    "happenings": [h for h in [
        {"id": "spring_fair", "date": "04-25", "where": {"min_size": 2}, "text": "PLACEHOLDER the spring fair at %s",
         "effects": {"unrest": -0.05, "treasury": 40, "happy": {"burgher": 0.05}}},
        {"id": "midsummer", "date": "06-21", "text": "PLACEHOLDER midsummer at %s", "effects": {"unrest": -0.1, "happy": {"*": 0.04}}},
        {"id": "tourney", "date": "07-15", "where": {"capitals": True}, "text": "PLACEHOLDER a tourney at %s", "major": True,
         "effects": {"treasury": -60, "unrest": -0.05, "fame": {"amount": 4, "roles": ["knight", "soldier", "mercenary", "adventurer"], "feat": "won_the_tourney"}}},
        {"id": "harvest_feast", "date": "09-29", "text": "PLACEHOLDER the harvest feast at %s", "effects": {"unrest": -0.1, "happy": {"peasant": 0.06}}},
        {"id": "midwinter", "date": "12-21", "text": "PLACEHOLDER midwinter at %s", "effects": {"unrest": -0.05, "stock": {"ale": 0.7}}},
        {"id": "noble_wedding", "per_year": 0.15, "where": {"capitals": True}, "text": "PLACEHOLDER a great wedding at %s", "major": True,
         "effects": {"treasury": -80, "unrest": -0.1}},
        {"id": "town_fire", "per_year": 0.06, "by_size": True, "seasons": ["summer", "autumn"], "text": "PLACEHOLDER fire in %s",
         "effects": {"stock": {"grain": 0.6, "timber": 0.4, "cloth": 0.6}, "unrest": 0.15, "kill_chance": 0.02}, "spread": {"chance": 0.15, "reach": 0.25}},
        {"id": "great_fire", "per_year": 0.004, "by_size": True, "text": "PLACEHOLDER a great fire burns %s", "major": True,
         "effects": {"ruin_days": 90, "kill_chance": 0.1}},
        {"id": "flood", "per_year": 0.05, "seasons": ["spring"], "where": {"coast": True}, "text": "PLACEHOLDER floods at %s",
         "effects": {"stock": {"grain": 0.7}, "pop": 0.995, "unrest": 0.1}},
        {"id": "drought", "per_year": 0.03, "seasons": ["summer"], "text": "PLACEHOLDER drought about %s",
         "effects": {"stock": {"grain": 0.75}, "unrest": 0.1}, "spread": {"chance": 0.5, "reach": 0.6}},
        {"id": "plague", "per_year": 0.006, "by_size": True, "text": "PLACEHOLDER plague in %s", "major": True,
         "effects": {"pop": 0.9, "kill_chance": 0.08, "unrest": 0.25, "happy": {"*": -0.1}}, "spread": {"chance": 0.35, "reach": 0.5}},
        {"id": "accident", "per_year": 0.3, "where": {"min_size": 1}, "text": "PLACEHOLDER an accident in %s", "effects": {"kill": 1}},
        {"id": "murder", "per_year": 0.15, "where": {"min_size": 1}, "text": "PLACEHOLDER a murder in %s", "effects": {"kill": 1, "unrest": 0.05}},
        {"id": "baby_boom", "per_year": 0.05, "text": "PLACEHOLDER many children are born in %s", "effects": {"pop": 1.02, "happy": {"*": 0.03}}},
        {"id": "good_harvest", "per_year": 0.2, "seasons": ["autumn"], "text": "PLACEHOLDER a rich harvest about %s", "effects": {"produce": {"grain": 20}}},
        {"id": "poor_harvest", "per_year": 0.15, "seasons": ["autumn"], "text": "PLACEHOLDER the harvest fails about %s",
         "effects": {"stock": {"grain": 0.8}, "unrest": 0.1}, "spread": {"chance": 0.3, "reach": 0.5}},
        {"id": "riot_of_apprentices", "per_year": 0.05, "where": {"min_size": 3}, "text": "PLACEHOLDER apprentices riot in %s",
         "effects": {"unrest": 0.15, "guards": 0.9}},
        {"id": "quake", "per_year": 0.002, "text": "PLACEHOLDER the earth shakes at %s", "major": True,
         "effects": {"stock": {"*": 0.8}, "kill_chance": 0.03, "unrest": 0.2}, "spread": {"chance": 0.6, "reach": 0.4}}]
        if h["id"] not in {c["id"] for c in CATALOG}] + CATALOG,
    "meetings": {"name_at": 1.0, "forget_days": 90, "faces_per_place": 80, "famous_bonus": 0.02},
    # Word of mouth (owner, 2026-12-09): news goes only where people carry it (armies, caravans, trade, movers, players).
    "gossip": {"seen_days": 0.3, "cool": 0.05, "forget_at": 0.1, "pass_at": 0.25, "keep": 30, "legends": 15, "per_trip": 6, "renown": 0.5,
               "heat": {"default": 1.0, "major": 3.0, "town_ruined": 4.0, "town_taken": 3.0, "war": 3.0, "peace": 2.5, "raid": 1.5,
                        "siege": 2.0, "epithet": 2.0, "feat": 1.5, "birth": 0.4, "marriage": 0.6, "price_high": 0.7},
               "quiet": ["tale", "price_normal", "seal_granted", "stopped", "arrival", "contract_posted", "contract_taken", "guards_sent", "named"],
               "carry": {"default": 0.75, "trade": 0.6, "moved": 0.8, "player": 0.9, "caravan": 0.85, "courier": 1.0},
               # Step 2 (owner L32-L34): retellings change a little; songs come a month to years after; huge events are known at once.
               "drift": {"forget_who": {"default": 0.08, "trade": 0.15, "moved": 0.1, "player": 0.02, "courier": 0.03, "army": 0.05},
                         "slip_place": 0.04, "grow": 0.08, "grow_up": 0.65, "grow_kinds": {"raid": 0.15, "lair_cleared": 0.12, "siege": 0.1},
                         "min_scale": 0.6, "max_scale": 2.5, "famous": 10, "fix_chance": {"who": 0.25, "at": 0.4, "scale": 0.0}, "fix_major": 0.5},
               "tales": {"min_days": 30, "care": 12.0, "chance": 0.012, "care_by_tier": [1.0, 1.5, 3.0, 4.0], "chance_by_tier": [0.5, 1.0, 2.0, 3.0], "heard_care": 0.5, "heat": 0.5, "keep": 20,
                         "kinds": {"war": "PLACEHOLDER war song", "peace": "PLACEHOLDER peace song", "town_ruined": "PLACEHOLDER lament",
                                   "town_taken": "PLACEHOLDER conquest tale", "siege": "PLACEHOLDER siege tale", "epithet": "PLACEHOLDER hero tale",
                                   "feat": "PLACEHOLDER hero tale", "lair_cleared": "PLACEHOLDER monster tale", "raid": "PLACEHOLDER raid tale",
                                   "rising_unites": "PLACEHOLDER monster tale", "host_marches": "PLACEHOLDER monster tale",
                                   "relic_attuned": "PLACEHOLDER relic legend", "relic_corrupted": "PLACEHOLDER relic legend",
                                   "happening": "PLACEHOLDER folk tale"},
                         "default": "", "quiet": ["price_high", "birth", "marriage", "tale"],
                         "text": "PLACEHOLDER a %s is sung at %s"},
               "renown_instant": 3.5, "instant_known": 0.6,
               # Step 3: lore tiers. Nothing starts as a legend (owner L42): a story earns it by spreading, growing, songs and being liked.
               "lore": {"tiers": ["PLACEHOLDER rumour", "PLACEHOLDER story", "PLACEHOLDER legend", "PLACEHOLDER myth"],
                        "keep": [1.0, 1.08, 1.2, 1.3], "floor": [0.0, 0.0, 0.5, 0.8], "renown": [1.0, 1.3, 1.8, 2.5],
                        "start": {"major": 1, "epithet": 1, "feat_tier": {"3": 1}},
                        "grow_up": 1.5, "song_up": 1, "name_down": 1, "like_at": 0.3, "warm": 0.3, "tier_chance": 0.15,
                        "tastes": {"bravery": ["war", "siege", "feat", "epithet", "lair_cleared", "clash", "rising_broken", "host_marches"],
                                   "greed": ["relic_attuned", "relic_captured", "relic_corrupted", "contract_done", "town_taken"],
                                   "loyalty": ["peace", "town_taken", "siege", "war"],
                                   "honor": ["feat", "epithet", "lair_cleared", "peace"],
                                   "ambition": ["town_taken", "war", "epithet", "rising_unites"]},
                        "sides": {"kinds": ["war", "town_taken", "siege", "raid", "clash", "town_ruined", "feat", "epithet"], "own": 0.4, "enemy": -0.4},
                        "personal_like": 0.25},
               # Step 3.2 (owner L44): nameless deeds can be claimed by the real doer, or by impostors who may be found out (about 2.4 years on average; sooner while the real doer is near).
               "claims": {"chance": 0.08, "boast": 1.0, "impostor": 0.02, "kinds": ["feat", "epithet", "lair_cleared"], "fame": 3.0,
                          "expose": 0.008, "expose_doer": 0.15,
                          "text": {"claimed": "PLACEHOLDER %s is known as the one who did it, in %s",
                                   "exposed": "PLACEHOLDER %s is found out as a false claimant; it was %s"}}},
    # Personality (owner L43: general traits like the Sims, plus talkative, honest/liar, pious, kind/cruel, curious, proud).
    "personality": {"count": 3, "inherit": 0.35, "chemistry": {"same": 4, "opposite": -6}, "traits": [
        {"id": "cheerful", "label": "PLACEHOLDER cheerful", "opposite": "gloomy", "likes": ["happening", "peace", "marriage", "birth"]},
        {"id": "gloomy", "label": "PLACEHOLDER gloomy", "opposite": "cheerful", "likes": ["town_ruined", "siege"]},
        {"id": "hot_headed", "label": "PLACEHOLDER hot-headed", "opposite": "calm", "shift": {"bravery": 0.15, "honor": -0.05}, "likes": ["war", "clash", "raid"]},
        {"id": "calm", "label": "PLACEHOLDER calm", "opposite": "hot_headed", "shift": {"honor": 0.05}, "likes": ["peace"]},
        {"id": "outgoing", "label": "PLACEHOLDER outgoing", "opposite": "loner", "gossip": {"per_trip": 2}},
        {"id": "loner", "label": "PLACEHOLDER loner", "opposite": "outgoing", "gossip": {"per_trip": -2}},
        {"id": "talkative", "label": "PLACEHOLDER talkative", "opposite": "quiet", "gossip": {"per_trip": 3}},
        {"id": "quiet", "label": "PLACEHOLDER quiet", "opposite": "talkative", "gossip": {"per_trip": -3}},
        {"id": "active", "label": "PLACEHOLDER active", "opposite": "lazy", "shift": {"ambition": 0.05}},
        {"id": "lazy", "label": "PLACEHOLDER lazy", "opposite": "active", "shift": {"ambition": -0.1}},
        {"id": "romantic", "label": "PLACEHOLDER romantic", "opposite": "cold", "likes": ["marriage", "epithet"]},
        {"id": "cold", "label": "PLACEHOLDER cold", "opposite": "romantic"},
        {"id": "family_minded", "label": "PLACEHOLDER family-minded", "shift": {"loyalty": 0.1}, "likes": ["birth", "marriage"]},
        {"id": "kind", "label": "PLACEHOLDER kind", "opposite": "cruel", "shift": {"honor": 0.1}, "likes": ["peace", "feat"]},
        {"id": "cruel", "label": "PLACEHOLDER cruel", "opposite": "kind", "shift": {"honor": -0.15, "bravery": 0.05}, "likes": ["raid", "town_ruined"]},
        {"id": "honest", "label": "PLACEHOLDER honest", "opposite": "liar", "gossip": {"lie": 0.3}, "shift": {"honor": 0.05}},
        {"id": "liar", "label": "PLACEHOLDER liar", "opposite": "honest", "gossip": {"lie": 2.0}, "claim": 1.0, "shift": {"honor": -0.1}, "weight": 0.6},
        {"id": "pious", "label": "PLACEHOLDER pious", "opposite": "irreverent", "likes": ["happening", "relic_attuned"]},
        {"id": "irreverent", "label": "PLACEHOLDER irreverent", "opposite": "pious", "likes": ["relic_corrupted"]},
        {"id": "curious", "label": "PLACEHOLDER curious", "gossip": {"per_trip": 1}, "likes": ["relic_attuned", "relic_captured", "happening"]},
        {"id": "proud", "label": "PLACEHOLDER proud", "opposite": "humble", "gossip": {"boast": 0.5}, "claim": 0.4},
        {"id": "humble", "label": "PLACEHOLDER humble", "opposite": "proud", "likes": ["peace"]},
        {"id": "greedy", "label": "PLACEHOLDER greedy", "opposite": "generous", "shift": {"greed": 0.15}, "likes": ["contract_done", "relic_captured"]},
        {"id": "generous", "label": "PLACEHOLDER generous", "opposite": "greedy", "shift": {"greed": -0.15}},
        {"id": "jealous", "label": "PLACEHOLDER jealous", "claim": 0.3, "likes": ["town_taken"]},
        {"id": "creative", "label": "PLACEHOLDER creative", "likes": ["happening", "epithet"]}]},
    # Trolls are a smaller thing now (owner, 2026-12-08), and goblins are a second rising; the two feud.
    "risings": [{"id": "troll_rising", "faction": "trolls", "start": "1300-06-01", "from_kinds": ["cave"], "wake_chance": 0.025, "wake_boost": 0.3,
                 "band": [15, 30], "max_lairs": 6, "fury_per_death": 1, "unite_at": 5, "gather_share": 0.4, "rally_days": 25, "host_every": 50,
                 "host_share": 0.6, "rampage": 2, "rampage_reach": 1.0, "warlord": {"power": 80, "fame": 30},
                 "foes": ["goblins"], "foe_chance": 0.4, "foe_reach": 2.5,
                 "fury_cap": 4, "fury_cool": 0.003, "wake_cooldown": 10, "max_per_year": 12,
                 "text": {"wake": "PLACEHOLDER %s come out of %s", "unite": "PLACEHOLDER the %s gather under %s at %s",
                          "host": "PLACEHOLDER a host of %d %s marches on %s", "feud": "PLACEHOLDER a host of %d %s marches on the %s at %s",
                          "broken": "PLACEHOLDER the %s host is broken"}},
                {"id": "goblin_rising", "faction": "goblins", "start": "1300-05-01", "from_kinds": ["wild", "cave"], "wake_chance": 0.05, "wake_boost": 0.3,
                 "fury_cap": 4, "fury_cool": 0.003, "wake_cooldown": 7, "max_per_year": 20,
                 "band": [25, 45], "max_lairs": 10, "fury_per_death": 1, "unite_at": 6, "gather_share": 0.5, "rally_days": 20, "host_every": 35,
                 "host_share": 0.6, "rampage": 2, "rampage_reach": 1.0, "warlord": {"power": 50, "fame": 20},
                 "foes": ["trolls"], "foe_chance": 0.35, "foe_reach": 2.5,
                 "text": {"wake": "PLACEHOLDER %s swarm out of %s", "unite": "PLACEHOLDER the %s bow to %s at %s",
                          "host": "PLACEHOLDER a warband of %d %s marches on %s", "feud": "PLACEHOLDER a warband of %d %s goes for the %s at %s",
                          "broken": "PLACEHOLDER the %s warband scatters"}}],
}
# The trolls rose once before, long ago (a line in the past, so it isn't the first time).
_troll_year = CR.randint(START + 100, START + 300)
world["past"].append({"year": _troll_year, "text": "%d: trolls come out of the caves and burn the hill country; it takes years to drive them back" % _troll_year,
                      "place": "", "kind": "monsters"})
world["past"].sort(key=lambda p: p["year"])
world["rumours"]["headline_kinds"] += ["rising_unites", "host_marches", "rising_broken"]

# --- Lineage: the past's rulers become real ancestors (lineage book, owner L45) ------------------------------------------
# The people of the 500-year past who matter to the living: each start lord's line back up to GEN_BACK generations
# (rulers of realms from the reign record, made-up forebears where the record is silent), and a few younger children
# ("cadets") of the old houses, whose children can turn up among the named people. Its own random stream, after
# everything else, so the rest of the world is exactly as it was. Ranks: a realm's ruler; a castle (a town lordship);
# a fief (land). Texts are PLACEHOLDER.
LR = random.Random(SEED * 13 + 5)
GEN_BACK = 6
def lgiven(gender):
    return (LR.choice(ON) + LR.choice(MID if LR.random() < 0.4 else [""]) + LR.choice(MALE_END if gender == "male" else FEMALE_END)).capitalize()
by_realm = {}
for rg in reigns:
    by_realm.setdefault(rg["realm"], []).append(rg)
for r, lst in by_realm.items():
    for i, rg in enumerate(lst):
        rg["to"] = lst[i + 1]["from"] if i + 1 < len(lst) else (realms[r]["fell"] or END)
reign_of = {}
heads = {}             # house -> its rulers' reigns
for rg in reigns:
    reign_of.setdefault(id(rg["person"]), rg)
    heads.setdefault(rg["person"]["house"], []).append(rg)
anc = {}               # record id -> record
rec_p = {}             # record or agent id -> the person dict
pid = {}               # id(person dict) -> record or agent id
def seat_of(r):
    c = realms[r]["capital"]
    return c if c else min(town_ids, key=lambda t: tid[t]["founded"])
def rank_of(rg):
    r = rg["realm"]
    if realms[r]["kind"] == "realm":
        return {"rank": "realm", "of": r, "title": "PLACEHOLDER ruler of %s" % r}
    return {"rank": "castle", "of": seat_of(r), "title": "PLACEHOLDER head of %s" % r}
def record(P, held=None, died=None):
    if id(P) in pid:
        return pid[id(P)]
    rid = "anc_%s_%d" % (P["house"].lower(), len(anc) + 1)
    rg = reign_of.get(id(P))
    rec = {"id": rid, "name": P["name"], "house": P["house"], "gender": P["gender"], "born": P["born"], "parents": []}
    if rg:
        rec["held"] = rank_of(rg)
        rec["died"] = rg["to"] if rg["to"] < END else END - LR.randint(1, 10)
        rec["fame"] = round(min(60.0, 5 + (rg["to"] - rg["from"]) * 0.8), 1)
    else:
        rec["died"] = died if died else min(END - 1, P["born"] + LR.randint(35, 70))
        if held:
            rec["held"] = held
            rec["fame"] = 3.0 if held["rank"] == "castle" else 1.0
    anc[rid] = rec
    pid[id(P)] = rid
    rec_p[rid] = P
    return rid
def made_up(house, born, held=None, gender="male"):
    return {"name": "%s %s" % (lgiven(gender), house), "house": house, "gender": gender, "born": born, "made_up": held}
def parent_of(P):
    """The record id of P's parent (made now), or None."""
    b, house = P["born"], P["house"]
    rg = reign_of.get(id(P))
    near = [q for q in heads.get(house, []) if q["person"] is not P and 16 <= b - q["person"]["born"] <= 50]
    if near:
        near.sort(key=lambda q: (0 if rg and q["realm"] == rg["realm"] and q["from"] <= rg["from"] else 1, abs(b - q["person"]["born"] - 28)))
        return record(near[0]["person"])
    older = [q for q in heads.get(house, []) if 50 < b - q["person"]["born"] <= 150]   # beyond about 5 generations, forgotten
    if older:
        q = max(older, key=lambda q: q["person"]["born"])
        gap = b - q["person"]["born"]
        n = max(1, round(gap / 28) - 1)
        up = record(q["person"])
        seat = seat_of(q["realm"])
        for k in range(1, n + 1):
            held = {"rank": "castle" if k == 1 else "fief", "of": seat, "title": "PLACEHOLDER lord of %s" % seat if k == 1 else "PLACEHOLDER landholder"}
            m = made_up(house, q["person"]["born"] + round(gap * k / (n + 1)), held)
            rid = record(m, held)
            anc[rid]["parents"] = [up]
            up = rid
        return up
    # A house with no ruler before: a vassal house (a castle for founders of a realm, else land).
    founder = rg is not None and realms[rg["realm"]]["kind"] == "realm"
    seat = seat_of(rg["realm"]) if rg else P.get("home", town_ids[0])
    held = {"rank": "castle" if founder else "fief", "of": seat, "title": "PLACEHOLDER lord of %s" % seat if founder else "PLACEHOLDER landholder"}
    m = made_up(house, b - LR.randint(22, 38), held)
    m["made_up_root"] = 1
    return record(m, held)
def expand(start):
    """Breadth first from [(id, depth)]: give each record its parents, up to GEN_BACK generations from a living person."""
    todo, seen = list(start), set()
    while todo:
        x, d = todo.pop(0)
        if x in seen or d >= GEN_BACK:
            continue
        seen.add(x)
        P = rec_p[x]
        if x in anc and anc[x]["parents"]:
            todo += [(p, d + 1) for p in anc[x]["parents"]]
            continue
        if P.get("made_up_root", 0) >= 2:
            continue   # a made-up house's line ends after two
        par = parent_of(P)
        if par is None:
            continue
        if P.get("made_up_root"):
            rec_p[par]["made_up_root"] = P["made_up_root"] + 1
        if x in anc:
            anc[x]["parents"] = [par]
        else:
            parents_of_agent[x] = [par]
        todo.append((par, d + 1))
parents_of_agent = {}
start = []
by_id = {a["id"]: a for a in agents}
for r in alive + pretenders:
    lid = F[r]["lord"]
    pid[id(realms[r]["ruler"])] = lid
    rec_p[lid] = realms[r]["ruler"]
    start.append((lid, 0))
for a in agents:
    if a["id"] in rec_p:
        continue
    if a["role"] == "heir":
        parents_of_agent[a["id"]] = [F[a["faction"]]["lord"]]
        continue
    rec_p[a["id"]] = {"name": a["name"], "house": a["house"], "gender": a["gender"], "born": a["born"], "home": a["home"]}
    start.append((a["id"], 0))
expand(start)
# Cadets: younger children of old rulers born 1175-1240, whose own children may be among the named people of 1300.
cadets = {}
cad_start = []
for house in sorted(top_houses):
    for rg in heads.get(house, []):
        P = rg["person"]
        if not (END - 125 <= P["born"] <= END - 60):
            continue
        par = record(P)
        for _ in range(LR.randint(1, 2)):
            g = "male" if LR.random() < 0.55 else "female"
            c = made_up(house, P["born"] + LR.randint(20, 38), None, g)
            cid = record(c, None, min(END - 1, c["born"] + LR.randint(30, 70)))
            anc[cid]["parents"] = [par]
            cadets.setdefault(house, []).append(cid)
        cad_start.append((par, 1))
expand(cad_start)
for a in agents:
    if a["id"] in parents_of_agent:
        a["parents"] = parents_of_agent[a["id"]]
lineage = {
    # Ranks a line can hold, greatest last. generations: how long blood remembers it; posts_up_to: posts it counts as
    # well born for (renown post ranks); need: x the renown such a post needs; bonus: added to the pick; found: x the
    # renown a keeper needs to found a house at a town the line held; usurp: x renown when claiming a realm.
    "ranks": [{"id": "fief", "value": 1, "label": "PLACEHOLDER landed line", "generations": 2, "posts_up_to": 1, "need": 0.85, "bonus": 1},
              {"id": "castle", "value": 2, "label": "PLACEHOLDER castle line", "generations": 3, "posts_up_to": 3, "need": 0.8, "bonus": 3,
               "found": 0.6, "usurp": 1.2},
              {"id": "realm", "value": 3, "label": "PLACEHOLDER royal line", "generations": 5, "posts_up_to": 4, "need": 0.75, "bonus": 5,
               "found": 0.5, "usurp": 1.5}],
    "held": {"ruler": "realm", "roles": {"lord": "castle"}, "posts": {"sergeant": "fief", "captain": "castle", "marshal": "castle", "seneschal": "castle"}},
    "own": 1.5, "kin_heir": True,
    "rise": {"every_days": 30, "chance": 0.05, "unrest": 0.4, "fame": 0, "adult_age": 16, "pool": 40},
    "book": {"after_years": 30, "every_days": 365, "keep_fame": 15, "record_fame": 1},
    "famous": {"per_rank": 10},
    "cadets": {"chance": 0.35, "houses": cadets},
    "texts": {"heir": "PLACEHOLDER %s, of the blood, takes up %s", "seat": "PLACEHOLDER %s holds %s as their forebears did",
              "rise": "PLACEHOLDER %s raises the banner of %s at %s by right of blood"},
    "ancestors": sorted(anc.values(), key=lambda x: (x["born"], x["id"])),
}
for x in lineage["ancestors"]:
    if not x["parents"]:
        del x["parents"]
world["lineage"] = lineage
deep = {}
def depth_of(x, seen=()):
    if x in deep:
        return deep[x]
    ps = anc[x].get("parents", []) if x in anc else parents_of_agent.get(x, [])
    deep[x] = 1 + max([depth_of(p) for p in ps], default=-1) if ps else 0
    return deep[x]
print("lineage: %d ancestor records, %d cadets of %d houses, deepest start line %d generations" % (
    len(anc), sum(len(v) for v in cadets.values()), len(cadets), max(depth_of(a["id"]) for a in agents)))

# --- Hidden places (Auto-Life LifeHidden, owner L60): the three most out-of-the-way villages (fewest roads, then farthest
# from any town), picked by rule with no dice, so the rest of the world is unchanged. Nearby towns get a hint; a few
# merchants and hunters know the way; players learn it, hire a guide, search, or stumble on it. Numbers PROPOSED.
_deg = {}
for l in links:
    for e in (l["a"], l["b"]):
        _deg[e] = _deg.get(e, 0) + 1
_seats = {f.get("seat", "") for f in world["factions"].values()}
_town_ids = [p["id"] for p in places if p["kind"] == "town"]
_villages = [p["id"] for p in places if p["kind"] == "village" and p["id"] not in _seats]
_hidden = sorted(_villages, key=lambda v: (_deg.get(v, 0), -min(dist(v, tw) for tw in _town_ids), v))[:3]
world["hidden"] = {"near_days": 1.5, "know_way": 2, "roles": ["merchant", "adventurer", "mercenary", "commoner"], "teach": 0.02,
                   "guide_fee": 40.0, "search": 0.25, "search_days": 1.0, "stumble": 0.02, "trade": False, "hint_news": 0.05,
                   "hint": "PLACEHOLDER talk in %s of something %s of here",
                   "text": {"found": "PLACEHOLDER %s finds the hidden place %s", "hint": "PLACEHOLDER talk of something %s of %s"},
                   "places": {v: {} for v in _hidden}}
print("hidden places:", ", ".join(_hidden))

# --- Terrain and biomes (Auto-Life, 2026-12-10): each place's biome from the land it stands on (mountains, hills near
# them, forest, the coast, else plains), by rule (no dice). Roads through forest and hills are a little slower (the
# slower end counts); mountain roads are slow already (their own speed) and reach a high top, so snow shuts them sooner.
# The land's produce already follows forest and coast (above), so biomes add none here. Numbers PROPOSED.
def _biome(pid):
    c = cell_of[pid]
    if c in mountain:
        return "mountains"
    if any((c[0] + dx, c[1] + dy) in mountain for dx in range(-2, 3) for dy in range(-2, 3)):
        return "hills"
    if c in forest or any((c[0] + dx, c[1] + dy) in forest for dx in (-1, 0, 1) for dy in (-1, 0, 1)):
        return "forest"
    if pid in cell_of and any(t["id"] == pid and t["coast"] for t in towns):
        return "coast"
    return "plains"
for p in places:
    p["biome"] = _biome(p["id"])
for l in links:
    if l["by"] == "mountain":
        l["top"] = 1100
world["terrain"] = {"factor": {"forest": 1.15, "hills": 1.1, "marsh": 1.4}, "climb_per_100m": 0.03, "from_biome": True}
_bc = {}
for p in places:
    _bc[p["biome"]] = _bc.get(p["biome"], 0) + 1
print("biomes:", ", ".join("%s %d" % kv for kv in sorted(_bc.items())))

# --- Climate and weather (Auto-Life LifeWeather, owner L61): each region's climate from how far north it lies and how
# mountainous its roads are, by formula (no dice), so the rest of the world is unchanged. The north is cold with snow in
# winter, the south mild; mountain regions colder and wetter. The "air" model: fronts drift between regions. PROPOSED.
_ys = [p["at"][1] for p in places]
_y0, _y1 = min(_ys), max(_ys)
_mtn, _all = {}, {}
for l in links:
    r0 = reg[l["a"]]
    _all[r0] = _all.get(r0, 0) + 1
    if l["by"] == "mountain":
        _mtn[r0] = _mtn.get(r0, 0) + 1
_climate = {}
for r in REGIONS:
    ry = [p["at"][1] for p in places if p["region"] == r]
    if not ry:
        continue
    north = 1.0 - (sum(ry) / len(ry) - _y0) / max(1.0, _y1 - _y0)       # 1 = far north, 0 = far south
    hills = _mtn.get(r, 0) / max(1, _all.get(r, 1))
    mean = round(15.0 - 11.0 * north - 4.0 * hills, 1)
    amp = round(7.0 + 5.0 * north, 1)
    temp = [round(mean - amp * math.cos(2 * math.pi * (m - 0.5) / 12.0), 1) for m in range(12)]   # coldest mid-January
    rain = [round(55.0 + 30.0 * hills + 15.0 * math.cos(2 * math.pi * (m - 10.5) / 12.0), 1) for m in range(12)]
    snow = [round(max(0.0, 2.0 - temp[m]) * (14.0 + 20.0 * hills), 1) for m in range(12)]
    _climate[r] = {"temp": temp, "rain": rain, "snow": snow}
world["weather"] = {"model": "air", "climate": _climate, "swing": 3.0, "persist": 0.8, "year_swing": 1.5, "hard_year": 0.15,
                    "snow_at": 1.0, "melt": 0.6, "settle": 0.02, "wet_mm": 8.0, "close_by": ["mountain"], "close_cm": 40, "open_cm": 15,
                    "high_m": 900, "high_close": 0.5, "slow_per_cm": 0.01, "storm_pace": {"default": 0.5, "sea": 0.0}, "snowed_loss": 0.02, "flood_mm": 60, "flood_harm": 0.4,
                    "flood_days": 30, "crops": ["grain", "wine", "herbs"], "grow_months": [4, 5, 6, 7, 8, 9], "yield_per_deg": 0.04,
                    "yield": [0.6, 1.2], "air": {"fronts": 0.2, "strength": [3.0, 8.0], "mix": 0.25, "fade": 0.85, "storm_at": 6.0, "storm_rain": 3.0},
                    "text": {"closed": "PLACEHOLDER snow closes the mountain roads of %s", "open": "PLACEHOLDER the mountain roads of %s are open again",
                             "storm": "PLACEHOLDER a storm over %s", "flood": "PLACEHOLDER floods in %s", "hard_year": "PLACEHOLDER a hard winter is coming",
                             "snowed_in": "PLACEHOLDER travellers snowed in, in %s"}}
print("climate:", ", ".join("%s %.0f..%.0f C" % (r, min(c["temp"]), max(c["temp"])) for r, c in _climate.items()))

# --- Timed states (Auto-Life LifeStates, research report #7): towns and sides go through pending, active and recovering
# states. Famine where the staple is very dear, a boom where it is cheap, unrest in a restless town, war weariness on
# both sides after a peace. Numbers PROPOSED.
world["states"] = {
    "kinds": {"famine": {"target": "town", "pending": 5, "active": 30, "recovering": 20, "effects": {"produce": 0.8, "unrest": 0.004}, "again_after": 60},
              "boom": {"target": "town", "pending": 5, "active": 40, "recovering": 20, "effects": {"produce": 1.15, "unrest": -0.003}, "again_after": 90},
              "unrest": {"target": "town", "pending": 3, "active": 20, "recovering": 15, "effects": {"produce": 0.85}, "again_after": 45},
              "war_weary": {"target": "faction", "pending": 0, "active": 90, "recovering": 60, "effects": {"war_chance": 0.2}}},
    "triggers": [{"on": "peace", "state": "war_weary", "target": "both"}],
    "checks": [{"state": "famine", "when": {"staple_above": 1.8}, "chance": 0.3},
               {"state": "boom", "when": {"staple_below": 0.7, "at_war": False}, "chance": 0.15},
               {"state": "unrest", "when": {"unrest_above": 0.6}, "chance": 0.4}]}

# --- Draws (Auto-Life LifeDraws, AL-17): places and items that pull visitors. The old stones draw pilgrims (by their
# state: a corrupted stone draws few, a destroyed one none), the three biggest towns hold a fair that brings traders in
# spring and summer, and every trophy blade draws a crowd wherever its bearer goes. No random numbers here, so the rest
# of the world stays as it was. Numbers PROPOSED.
_fair_towns = sorted(town_ids, key=lambda t: (-tid[t]["size"], t))[:3]
world["draws"] = {
    "kinds": {"old_stone": {"strength": 1.0, "range_days": 3, "rate": 0.6, "classes": {"clergy": 4.0, "peasant": 1.0, "hedge_mage": 3.0},
                            "roles": {"priest": 1.0, "mystic": 1.0, "commoner": 0.2}, "named": 0.03, "stay_days": 3, "spend": 0.4,
                            "uses": {"grain": 0.01}, "settle": 0.002, "settle_class": "clergy",
                            "relic_states": {"hidden": 0.0, "known": 0.5, "found": 0.8, "attuned": 1.5, "corrupted": 0.2, "poisoned": 0.2, "destroyed": 0.0},
                            "fame_from": {"relic_attuned": 0.2, "relic_captured": 0.1}},
              "fair": {"strength": 1.5, "range_days": 2.5, "classes": {"burgher": 3.0, "peasant": 0.5}, "roles": {"commoner": 0.3},
                       "named": 0.02, "stay_days": 2, "spend": 0.8, "uses": {"ale": 0.02}, "unrest": 0.01,
                       "seasons": {"spring": 1.5, "summer": 1.3, "autumn": 0.8, "winter": 0.2}, "states": {"boom": 1.3, "famine": 0.5, "unrest": 0.6},
                       "fame_from": {"happening": 0.02}},
              "relic_blade": {"strength": 0.6, "range_days": 1.5, "classes": {"knight": 2.0, "lance": 2.0, "peasant": 0.3},
                              "roles": {"knight": 0.5, "sellsword": 0.5}, "named": 0.02, "stay_days": 1, "spend": 0.3}},
    "places": [{"id": "pilgrims_" + r["id"], "kind": "old_stone", "relic": r["id"], "fame": 0.4 if r["state"] in ("attuned", "found") else 0.2} for r in relics]
              + [{"id": "fair_" + t, "kind": "fair", "place": t, "fame": 0.5} for t in _fair_towns]
              + [{"id": "trophies", "kind": "relic_blade", "item_kind": "trophy_blade", "fame": 0.5}],
    "fame": {"fade": 0.005, "steps": [0.5, 0.8], "reach": 0.5}, "host_days": 1.0}

# --- Lair home, range and return (Auto-Life, research report #16): lairs prowl their home range (bands meet traders
# on the roads), bands too long away stray and settle, bands whose lair is gone join kin or settle. No random numbers
# here. Numbers PROPOSED.
for _f, _ro in {"goblins": {"prowl": 0.15, "prowl_share": 0.15, "return_days": 20, "late": "settle", "homeless": "join"},
                "beastkin": {"prowl": 0.1, "prowl_share": 0.15, "return_days": 25, "late": "settle", "homeless": "join"},
                "trolls": {"prowl": 0.05, "prowl_share": 0.2, "homeless": "settle"},
                "outlaws": {"prowl": 0.2, "prowl_share": 0.2, "return_days": 15, "late": "scatter", "homeless": "settle"},
                "free_lances": {"prowl": 0.1, "prowl_share": 0.2, "return_days": 15, "late": "scatter", "homeless": "settle"},
                "barrow_dead": {"homeless": "scatter"}}.items():
    if _f in world["factions"]:
        world["factions"][_f]["roam"] = _ro

# --- Event fields (Auto-Life, research report #1, #2, #5; shared with the TTRPG kit): who may know, why, how much it
# matters. Everyone may know by default; rumours of relics and seekers are for the GM; salience by kind. PROPOSED.
world["events"] = {"vis": {"default": ["all"], "kinds": {"relic_rumour": ["gm"], "relic_seekers": ["gm"], "threat": ["gm"]}},
                   "because": {"riot": "prices", "raid": "lair_hunger", "siege": "war", "price_high": "shortage"},
                   "salience": {"default": 0.3, "major": 0.75, "fame_scale": 100.0, "fame_max": 0.25, "size": 0.03, "size_max": 0.15,
                                "kinds": {"war": 0.9, "peace": 0.85, "town_ruined": 0.9, "town_taken": 0.8, "new_lord": 0.8, "usurps": 0.85,
                                          "marriage": 0.15, "birth": 0.1, "price_high": 0.2, "price_normal": 0.05, "weather": 0.2,
                                          "named": 0.05, "contract_posted": 0.1, "contract_taken": 0.05}}}

# --- Write: world.json + regions/*.json ----------------------------------------------------------------------------------
os.makedirs(os.path.join(OUT, "regions"), exist_ok=True)
for f in os.listdir(os.path.join(OUT, "regions")):
    if f.endswith(".json"):
        os.remove(os.path.join(OUT, "regions", f))
parts = {r: {"places": [], "links": [], "markets": {}, "settlements": {}, "sites": [], "lairs": [], "dungeons": []} for r in REGIONS}
for p in world.pop("places"):
    parts[p["region"]]["places"].append(p)
for l in world.pop("links"):
    parts[reg[l["a"]]]["links"].append(l)
for key in ("markets", "settlements"):
    for pid, v in world.pop(key).items():
        parts[reg[pid]][key][pid] = v
for key in ("sites", "lairs", "dungeons"):
    for item in world.pop(key):
        parts[reg[item["place"]]][key].append(item)
json.dump(world, open(os.path.join(OUT, "world.json"), "w"), indent=1)
for r in REGIONS:
    json.dump(dict(_read_me="Region %s of the PLACEHOLDER random continent (seed %d): its places, roads (a road belongs to the region of its first end), "
                            "markets, towns, sites, lairs and dungeons." % (r, SEED), **parts[r]),
              open(os.path.join(OUT, "regions", r + ".json"), "w"), indent=1)
land_km2 = len(land) * CELL * CELL
print("land %d km2 (%.1f Skyrims at 1:100), %d towns, %d places, %d links, %d realms + %d pretenders, %d wars, %d houses of note -> %s" % (
    land_km2, land_km2 / 100 / 100 / 37.0 * 1.0, len(towns), len(ids), len(links), len(alive), len(pretenders), len(WARS), len(top_houses), OUT))

# --- A preview picture for looking at it (not a game asset) ------------------------------------------------------------
if "--preview" in ARGS:
    from PIL import Image, ImageDraw
    S = 6
    img = Image.new("RGB", (W * S, H * S), (40, 70, 110))
    d = ImageDraw.Draw(img)
    pal = {}
    for i, r in enumerate(sorted(F)):
        rr = random.Random(i * 7 + 3)
        pal[r] = (rr.randint(60, 255), rr.randint(60, 255), rr.randint(60, 255))
    for (x, y) in land:
        col = (120, 110, 100) if (x, y) in mountain else (70, 110, 60) if (x, y) in forest else (140, 160, 100)
        d.rectangle([x * S, y * S, x * S + S - 1, y * S + S - 1], fill=col)
    pos = {p["id"]: (p["at"][0] / CELL * S, p["at"][1] / CELL * S) for r in parts.values() for p in r["places"]}
    for r in parts.values():
        for l in r["links"]:
            col = (200, 200, 230) if l["by"] == "sea" else (90, 70, 50)
            d.line([pos[l["a"]], pos[l["b"]]], fill=col, width=1)
    for t in town_ids:
        x, y = pos[t]
        rad = 2 + tid[t]["size"] * 1.5
        d.ellipse([x - rad, y - rad, x + rad, y + rad], fill=pal.get(owner[t], (255, 255, 255)), outline=(0, 0, 0))
    for p in wild + relic_places + site_places + dungeon_places + cave_places:
        x, y = pos[p["id"]]
        d.rectangle([x - 2, y - 2, x + 2, y + 2], fill={"wild": (20, 40, 20), "relic": (255, 255, 120), "site": (60, 60, 60), "fort": (150, 0, 0), "cave": (90, 0, 140)}[p["kind"]])
    img.save(arg("--preview", "continent.png"))
    print("preview ->", arg("--preview", "continent.png"))
