#!/usr/bin/env python3
"""Azgaar Fantasy Map Generator import for Auto-Life World (docs/14-building-worlds.md, the import table).

    python3 tools/import_azgaar.py --in map.json --out worlds/mymap [--speed 30] [--sea-speed 90] [--scale 1000]
                                   [--min-pop 0] [--seed 1]

--in is a "full JSON" export from Azgaar's Fantasy Map Generator (File > Export > JSON, "full"). The output is a world
folder like worlds/continent: world.json (rules, goods, factions, people, names) and regions/<region>.json (its places,
roads, markets, towns, sites, lairs), which LifeWorld.load_world_dir(dir) reads.

What becomes what:
  burgs     -> places: "city" (10,000 people or more), "town" (2,000 or more) or "village"; capitals and ports are
               flagged; region = the burg's province, else its state, else "wilds". Biome from the burg's cell.
               Each burg also gets a market and a settlement (size = people / 3000, as in the continent).
  states    -> factions (kind kingdom, its culture, form, a lord at the capital). Diplomacy: "Enemy" -> wars, "Rival"
               -> rivals, "Ally"/"Friendly" -> likes, "Suspicion" -> hates. Burgs of no state -> the "free_towns" side.
  cultures  -> a "culture" field on places and factions, and data names.cultures from the culture's name base.
  nameBases -> names.cultures.<culture>.samples (the "b" list), min/max: the engine makes new names from them.
  routes    -> links between the burgs (and marked places) a route passes, days = route length x distanceScale /
               speed; roads by "road", trails by "trail" (3/4 speed), sea routes by "sea" (--sea-speed).
               No routes in the file (older maps): each burg is joined to its nearest ones (guessed, said so).
  markers   -> places by type (see MARKER_KINDS): wild landmarks, ruins, dungeons, caves, lairs (brigands, pirates,
               monsters), mines (a site making iron). Inns, bridges, fairs and the like become "marks" on the nearest
               town. Unknown types become wild places. Names from the map's notes when it has them.
  population-> burg population x people per unit. Azgaar keeps burg population in thousands: the default unit is the
               map's own settings.populationRate x urbanization (1000 x 1 in a default map); --scale overrides it.

Ranges (merchant reach, war range, raid range...) are the continent's numbers scaled by how far apart this map's towns
are, so a small map and a huge map both get sensible trips. Everything not in the map (goods, workshops, numbers) is
made by rules and listed under "_import.guessed" in world.json. Numbers PROPOSED.

Checked on a hand-written fixture (tests/data/azgaar_small.json); still to be checked on a real FMG export.
"""
import json
import math
import os
import random
import re
import sys
import unicodedata

HERE = os.path.dirname(os.path.abspath(__file__))
AUTOLIFE = os.path.dirname(HERE)

UNIT_KM = {"km": 1.0, "mi": 1.609344, "nmi": 1.852, "nm": 1.852, "lg": 4.828, "league": 4.828, "vr": 1.0668, "m": 0.001}

# Marker type -> place kind. Lairs name the side that lives there.
MARKER_KINDS = {
    "volcanoes": "wild", "sacred-mountains": "wild", "sacred-forests": "wild", "sacred-pineries": "wild",
    "sacred-palm-groves": "wild", "waterfalls": "wild", "hot-springs": "wild", "springs": "wild", "mirage": "wild",
    "statues": "wild", "migration": "wild", "geysers": "wild",
    "ruins": "ruin", "necropolises": "ruin", "disturbed-burials": "ruin", "battlefields": "ruin",
    "dungeons": "dungeon", "portals": "dungeon", "rifts": "dungeon",
    "caves": "cave",
    "brigands": "lair", "pirates": "lair", "hill-monsters": "lair", "lake-monsters": "lair", "sea-monsters": "lair",
    "encounters": "lair",
    "mines": "site",
}
LAIR_SIDE = {"brigands": "outlaws", "pirates": "outlaws"}   # every other lair: "beasts"
TOWN_MARKS = {"inns", "lighthouses", "bridges", "libraries", "circuses", "jousts", "fairs", "canoes", "dances", "taverns"}
FOREST = {"tropical_seasonal_forest", "temperate_deciduous_forest", "tropical_rainforest", "temperate_rainforest", "taiga"}
OPEN = {"grassland", "savanna", "cold_desert", "hot_desert", "tundra"}
TERRAIN = {"wetland": 1.4, "taiga": 1.15, "temperate_deciduous_forest": 1.1, "temperate_rainforest": 1.2,
           "tropical_rainforest": 1.3, "tropical_seasonal_forest": 1.15, "hot_desert": 1.2, "cold_desert": 1.2,
           "tundra": 1.2, "glacier": 1.6}


def parse_args(argv):
    opts = {"in": "", "out": "", "speed": 30.0, "sea-speed": 0.0, "scale": 0.0, "min-pop": 0.0, "seed": None}
    i = 0
    while i < len(argv):
        k = argv[i]
        if not k.startswith("--") or k[2:] not in opts or i + 1 >= len(argv):
            raise SystemExit("usage: import_azgaar.py --in map.json --out dir [--speed km/day] [--sea-speed km/day] "
                             "[--scale people per unit] [--min-pop people] [--seed n]  (bad: %s)" % k)
        opts[k[2:]] = argv[i + 1]
        i += 2
    if not opts["in"] or not opts["out"]:
        raise SystemExit("--in and --out are needed")
    for k in ("speed", "sea-speed", "scale", "min-pop"):
        opts[k] = float(opts[k])
    return opts


def slug(text, fallback="x"):
    t = unicodedata.normalize("NFKD", str(text)).encode("ascii", "ignore").decode("ascii").lower()
    t = re.sub(r"[^a-z0-9]+", "_", t).strip("_")
    return t or fallback


class Ids:
    """Unique ids from names: the second "PLACEHOLDER Burg" becomes ..._2."""
    def __init__(self):
        self.used = set()

    def take(self, text, fallback):
        base = slug(text, fallback)
        cand, n = base, 2
        while cand in self.used:
            cand = "%s_%d" % (base, n)
            n += 1
        self.used.add(cand)
        return cand


def entries(lst):
    """Azgaar lists start with a placeholder (0 or {}): keep real, not removed entries with an id."""
    out = []
    for e in lst or []:
        if isinstance(e, dict) and "i" in e and not e.get("removed", False):
            out.append(e)
    return out


class Cells:
    """pack.cells as a list of {i, ...} or as columns {key: [values]}."""
    def __init__(self, cells):
        self.rows, self.cols = {}, {}
        if isinstance(cells, list):
            for n, c in enumerate(cells):
                if isinstance(c, dict):
                    self.rows[int(c.get("i", n))] = c
        elif isinstance(cells, dict):
            self.cols = cells

    def get(self, i, key, default=None):
        if i is None:
            return default
        i = int(i)
        if i in self.rows:
            return self.rows[i].get(key, default)
        col = self.cols.get(key)
        if isinstance(col, (list, tuple)) and 0 <= i < len(col):
            return col[i]
        if isinstance(col, dict):
            return col.get(str(i), default)
        return default


def num(v, default):
    try:
        return float(v) if v is not None else default
    except (TypeError, ValueError):
        return default


def singular(word):
    return word[:-3] + "y" if word.endswith("ies") else word[:-1] if word.endswith("s") else word


def biome_names(bd):
    if isinstance(bd, dict) and isinstance(bd.get("name"), list):
        ids = bd.get("i", list(range(len(bd["name"]))))
        return {int(i): slug(n) for i, n in zip(ids, bd["name"])}
    if isinstance(bd, list):
        return {int(b.get("i", n)): slug(b.get("name", "")) for n, b in enumerate(bd) if isinstance(b, dict)}
    return {}


# --- A small letter chain, the same as the engine's LifeNames, for the starting lords' names ----------------------------
def chain_name(rnd, samples, lo, hi, order=2, avoid=()):
    words = [str(s).strip().lower().replace(" ", "") for s in samples if str(s).strip()]
    if not words:
        return ""
    nxt = {}
    for wd in words:
        key = "^" * order
        for c in wd + "$":
            nxt.setdefault(key, []).append(c)
            key = (key + c)[-order:]
    seen = set(words)
    for _ in range(30):
        key, out = "^" * order, ""
        while len(out) <= hi:
            c = rnd.choice(nxt.get(key, ["$"]))
            if c == "$":
                break
            out += c
            key = (key + c)[-order:]
        else:
            continue
        if lo <= len(out) <= hi and out not in seen and out.capitalize() not in avoid and not re.search(r"(.)\1\1", out):
            return out.capitalize()
    return rnd.choice(words).capitalize()


def main(argv):
    o = parse_args(argv)
    src = json.load(open(o["in"], encoding="utf-8"))
    out_dir = os.path.abspath(o["out"])
    guessed = []
    info = src.get("info", {}) or {}
    st = src.get("settings", {}) or {}
    pack = src.get("pack", {}) or {}
    seed = o["seed"]
    if seed is None:
        try:
            seed = int(str(info.get("seed", st.get("seed", 1))))
        except ValueError:
            seed = 1
    seed = int(seed)
    R = random.Random(seed)

    unit = str(st.get("distanceUnit", "km")).lower()
    if unit not in UNIT_KM:
        guessed.append("distance unit %r unknown: read as km" % unit)
    km_per_px = float(st.get("distanceScale", 3) or 3) * UNIT_KM.get(unit, 1.0)
    if "distanceScale" not in st:
        guessed.append("no distanceScale: 3 per pixel")
    people_per_unit = o["scale"] or float(st.get("populationRate", 1000) or 1000) * float(st.get("urbanization", 1) or 1)
    speed = o["speed"]
    sea_speed = o["sea-speed"] or speed * 3
    speeds = {"road": speed, "trail": round(speed * 0.75, 2), "sea": sea_speed}
    year = int((st.get("options", {}) or {}).get("year", 1000) or 1000)

    cells = Cells(pack.get("cells", []))
    biomes = biome_names(src.get("biomesData", {}))
    ids = Ids()

    # Cultures and their name bases.
    bases = {}
    for n, b in enumerate(src.get("nameBases", []) or []):
        if isinstance(b, dict):
            bases[int(b.get("i", n))] = b
    cultures, culture_id = {}, {}
    for c in entries(pack.get("cultures", [])):
        cid = ids.take("culture " + str(c.get("name", c["i"])), "culture_%d" % c["i"])
        culture_id[int(c["i"])] = cid
        cultures[cid] = {"name": c.get("name", cid), "type": c.get("type", ""), "base": c.get("base", None)}
    name_cultures = {}
    for cid, c in sorted(cultures.items()):
        b = bases.get(int(c["base"])) if c["base"] is not None else None
        if not b:
            continue
        samples = [x.strip() for x in str(b.get("b", "")).split(",") if x.strip()]
        if samples:
            name_cultures[cid] = {"samples": samples, "min": int(b.get("min", 3) or 3), "max": max(int(b.get("max", 12) or 12), 4)}

    religions = {int(r["i"]): r.get("name", "") for r in entries(pack.get("religions", [])) if int(r["i"]) > 0}

    # States -> factions; provinces -> regions.
    states = {int(s_["i"]): s_ for s_ in entries(pack.get("states", [])) if int(s_["i"]) > 0}
    state_id = {i: ids.take(s_.get("name", "state %d" % i), "state_%d" % i) for i, s_ in sorted(states.items())}
    provinces = {int(p["i"]): p for p in entries(pack.get("provinces", [])) if int(p["i"]) > 0}
    region_ids = Ids()
    prov_region = {i: region_ids.take(p.get("name", "province %d" % i), "province_%d" % i) for i, p in sorted(provinces.items())}
    state_region = {i: region_ids.take(s_.get("name", "state %d" % i), "state_%d" % i) for i, s_ in sorted(states.items())}

    def region_at(cell, state):
        pv = cells.get(cell, "province", 0) or 0
        if int(pv) in prov_region:
            return prov_region[int(pv)]
        stt = state if state is not None else cells.get(cell, "state", 0)
        if int(stt or 0) in state_region:
            return state_region[int(stt)]
        return "wilds"

    def pos(x, y):
        return [round(float(x) * km_per_px, 1), round(float(y) * km_per_px, 1)]

    def xy_of_cell(cell):
        p = cells.get(cell, "p")
        return (float(p[0]), float(p[1])) if isinstance(p, (list, tuple)) and len(p) >= 2 else None

    # Burgs -> places.
    places, burg_place, cell_place, town_ids = [], {}, {}, []
    info_of = {}
    for b in entries(pack.get("burgs", [])):
        cell = b.get("cell")
        people = int(round(float(b.get("population", 0) or 0) * people_per_unit))
        capital = bool(b.get("capital", 0))
        if people < o["min-pop"] and not capital:
            continue
        xy = (b["x"], b["y"]) if "x" in b and "y" in b else xy_of_cell(cell)
        if xy is None:
            guessed.append("burg %s has no position: left out" % b.get("name", b["i"]))
            continue
        pid = ids.take(b.get("name", "burg %d" % b["i"]), "burg_%d" % b["i"])
        stt = int(b.get("state", 0) or 0)
        kind = "city" if people >= 10000 else "town" if people >= 2000 else "village"
        p = {"id": pid, "name": b.get("name", pid), "kind": kind, "region": region_at(cell, stt), "at": pos(*xy)}
        bio = biomes.get(int(num(cells.get(cell, "biome"), -1)))
        if bio:
            p["biome"] = bio
        cul = culture_id.get(int(b.get("culture", cells.get(cell, "culture", 0)) or 0))
        if cul:
            p["culture"] = cul
        rel = religions.get(int(cells.get(cell, "religion", 0) or 0))
        if rel:
            p["religion"] = rel
        if capital:
            p["capital"] = True
        if b.get("port"):
            p["port"] = True
        p["population"] = people
        places.append(p)
        burg_place[int(b["i"])] = pid
        if cell is not None:
            cell_place[int(cell)] = pid
        town_ids.append(pid)
        info_of[pid] = {"xy": (float(xy[0]), float(xy[1])), "people": people, "state": stt, "capital": capital,
                        "port": bool(b.get("port")), "walls": bool(b.get("walls")), "citadel": bool(b.get("citadel")),
                        "biome": bio or "", "h": num(cells.get(cell, "h"), 20.0)}
    if not town_ids:
        raise SystemExit("no burgs in the map: nothing to import")
    pid_of = {p["id"]: p for p in places}

    # Markers -> places, sites, lairs.
    notes = {str(n.get("id", "")): n for n in (src.get("notes", []) or []) if isinstance(n, dict)}
    marks, lair_rows, site_rows, dungeon_rows = {}, [], [], []

    def nearest_town(xy):
        return min(town_ids, key=lambda t: math.dist(xy, info_of[t]["xy"]))

    for m in entries(pack.get("markers", [])):
        mtype = str(m.get("type", "")).lower()
        cell = m.get("cell")
        xy = (m["x"], m["y"]) if "x" in m and "y" in m else xy_of_cell(cell)
        if xy is None:
            continue
        xy = (float(xy[0]), float(xy[1]))
        if mtype in TOWN_MARKS:
            t = nearest_town(xy)
            marks.setdefault(t, []).append(singular(mtype))
            continue
        kind = MARKER_KINDS.get(mtype)
        if kind is None:
            kind = "wild"
            guessed.append("marker type %r unknown: a wild place" % mtype)
        note = notes.get("marker%s" % m["i"], {})
        near = nearest_town(xy)
        label = note.get("name") or "%s %s" % (near, mtype.replace("-", " "))
        pid = ids.take(label, "marker_%s" % m["i"])
        p = {"id": pid, "name": label, "kind": kind, "region": region_at(cell, None), "at": pos(*xy), "marker": mtype}
        bio = biomes.get(int(num(cells.get(cell, "biome"), -1)))
        if bio:
            p["biome"] = bio
        cul = culture_id.get(int(cells.get(cell, "culture", 0) or 0))
        if cul:
            p["culture"] = cul
        places.append(p)
        pid_of[pid] = p
        info_of[pid] = {"xy": xy, "near": near, "water": num(cells.get(cell, "h"), 20.0) < 20}
        if cell is not None and int(cell) not in cell_place:
            cell_place[int(cell)] = pid
        if kind == "lair":
            lair_rows.append({"place": pid, "faction": LAIR_SIDE.get(mtype, "beasts"), "members": 20 if mtype in LAIR_SIDE else 30})
        elif kind == "site":
            site_rows.append({"id": pid, "place": pid, "town": near, "produces": {"iron": 10}, "workers": 30, "defense": 5,
                              "recover_days": 14, "collapse_chance": 0.0003})
        elif kind == "dungeon":
            dungeon_rows.append({"id": pid, "place": pid, "type": "real", "monsters": {"faction": "deep_things", "size": 6},
                                 "rebirth_days": 20})

    # Routes -> links. A route is cut at every place it passes; each piece is a link (shortest kept).
    links = {}

    def add_link(a, b, by, length_km, why=""):
        if a == b:
            return
        key = tuple(sorted((a, b)))
        days = round(max(0.05, length_km / speeds[by]), 2)
        old = links.get(key)
        if old is None or days < old["days"]:
            links[key] = {"a": key[0], "b": key[1], "by": by, "days": days}

    routes = [r for r in (pack.get("routes", []) or []) if isinstance(r, dict)]
    for r in routes:
        grp = str(r.get("group", "roads")).lower()
        by = "sea" if "sea" in grp else "trail" if "trail" in grp else "road"
        last, run, prev = None, 0.0, None
        for pt in r.get("points", []) or []:
            if not isinstance(pt, (list, tuple)) or len(pt) < 2:
                continue
            xy = (float(pt[0]), float(pt[1]))
            if prev is not None:
                run += math.dist(prev, xy) * km_per_px
            prev = xy
            here = cell_place.get(int(pt[2])) if len(pt) >= 3 and pt[2] is not None else None
            if here:
                if last is not None:
                    add_link(last, here, by, run)
                last, run = here, 0.0
    if not routes:
        guessed.append("no routes in the map: towns joined to their nearest ones by road")
        for t in sorted(town_ids):
            for u in sorted([u for u in town_ids if u != t], key=lambda u: math.dist(info_of[t]["xy"], info_of[u]["xy"]))[:3]:
                add_link(t, u, "road", math.dist(info_of[t]["xy"], info_of[u]["xy"]) * km_per_px * 1.25)

    # Marked places off every route: a path to the nearest town (by sea for a place in the water).
    for p in places:
        if p["id"] in info_of and "near" in info_of[p["id"]] and not any(p["id"] in k for k in links):
            near = info_of[p["id"]]["near"]
            d = math.dist(info_of[p["id"]]["xy"], info_of[near]["xy"]) * km_per_px * 1.3
            add_link(p["id"], near, "sea" if info_of[p["id"]]["water"] else "trail", d)

    # Everything reachable: join each cut-off part to the main one at its closest pair (sea if both ends are ports).
    def adjacency():
        adj = {p["id"]: set() for p in places}
        for a, b in links:
            adj[a].add(b)
            adj[b].add(a)
        return adj
    start = max(town_ids, key=lambda t: (info_of[t]["capital"], info_of[t]["people"], t))
    for _ in range(len(places)):
        adj = adjacency()
        got, todo = {start}, [start]
        while todo:
            for n in adj[todo.pop()]:
                if n not in got:
                    got.add(n)
                    todo.append(n)
        miss = sorted(p["id"] for p in places if p["id"] not in got)
        if not miss:
            break
        towns = set(town_ids)
        froms = [m_ for m_ in miss if m_ in towns] or miss
        tos = [g for g in sorted(got) if g in towns] or sorted(got)
        a, b = min(((m_, g) for m_ in froms for g in tos), key=lambda ab: math.dist(info_of[ab[0]]["xy"], info_of[ab[1]]["xy"]))
        by = "sea" if info_of[a].get("port") and info_of[b].get("port") else "road"
        add_link(a, b, by, math.dist(info_of[a]["xy"], info_of[b]["xy"]) * km_per_px * 1.25)
        guessed.append("%s was cut off: a %s to %s added" % (a, by, b))
    link_list = [links[k] for k in sorted(links)]

    # How far apart the towns are (in days), to scale the continent's ranges.
    near_days = []
    for t in town_ids:
        ds = [l["days"] for l in link_list if t in (l["a"], l["b"]) and l["by"] != "sea"]
        if ds:
            near_days.append(min(ds))
    near_days.sort()
    typical = near_days[len(near_days) // 2] if near_days else 1.0
    k = max(0.2, typical / 0.4)   # the continent's towns are about 0.4 days apart

    def rng_(v):
        return round(v * k, 2)

    # Factions.
    F = {"free": {"kind": "free", "might": 1.0}}
    agents, lords = [], {}
    used_names = set()
    for i, s_ in sorted(states.items()):
        fid = state_id[i]
        mine = [t for t in town_ids if info_of[t]["state"] == i]
        cap = burg_place.get(int(s_.get("capital", 0) or 0))
        if cap is None and mine:
            cap = max(mine, key=lambda t: (info_of[t]["people"], t))
        if not mine:
            guessed.append("state %s holds no burg: left out" % s_.get("name", i))
            continue
        cul = culture_id.get(int(s_.get("culture", 0) or 0), "")
        nc = name_cultures.get(cul, {})
        given = chain_name(R, nc.get("samples", []), nc.get("min", 3), nc.get("max", 10), avoid=used_names) or "PLACEHOLDER"
        house = chain_name(R, nc.get("samples", []), nc.get("min", 3), nc.get("max", 10), avoid=used_names) or slug(fid).capitalize()
        used_names.update([given, house])
        lord = ids.take("%s %s" % (house, given), "lord_%d" % i)
        gender = "male" if R.random() < 0.6 else "female"
        n = len(mine)
        F[fid] = {"kind": "kingdom", "name": s_.get("fullName", s_.get("name", fid)), "might": round(R.uniform(0.9, 1.2), 2),
                  "pool": int(60 + 70 * n), "recruit_per_town": 0.12, "army_fraction": 0.4, "war_range": rng_(2.34),
                  "aggression": round(0.01 + 0.02 * float(s_.get("expansionism", 1) or 1) / 2, 3), "margin": 1.3,
                  "max_armies": 2 if n >= 8 else 1, "march_every": 30, "lord": lord, "seat": cap, "house": house}
        if s_.get("form") or s_.get("formName"):
            F[fid]["form"] = s_.get("formName") or s_.get("form")
        if cul:
            F[fid]["culture"] = cul
        if n >= 6:
            F[fid]["patrols"] = {"count": 2, "size": 8, "wait_hours": 12}
        agents.append({"id": lord, "name": "%s %s" % (house, given), "role": "lord", "faction": fid, "home": cap,
                       "born": year - R.randint(25, 55), "gender": gender, "house": house,
                       "traits": {x: round(R.uniform(0.15, 0.95), 2) for x in ("ambition", "loyalty", "honor", "bravery", "greed")}})
        lords[fid] = lord
    free_towns = [t for t in town_ids if state_id.get(info_of[t]["state"]) not in F]
    if free_towns:
        F["free_towns"] = {"kind": "kingdom", "name": "PLACEHOLDER free towns", "might": 1.0, "pool": 40 + 30 * len(free_towns),
                           "recruit_per_town": 0.12, "army_fraction": 0.4, "war_range": rng_(2.34), "aggression": 0.002, "margin": 1.3,
                           "max_armies": 1, "march_every": 30, "neutral": True,
                           "seat": max(free_towns, key=lambda t: (info_of[t]["people"], t))}
    def owner_of(t):
        f = state_id.get(info_of[t]["state"])
        return f if f in F else "free_towns"

    # Diplomacy: Azgaar's diplomacy[j] is how this state sees state j.
    wars = set()
    for i, s_ in sorted(states.items()):
        fid = state_id[i]
        if fid not in F:
            continue
        for j, rel in enumerate(s_.get("diplomacy", []) or []):
            other = state_id.get(j)
            if other is None or other not in F or other == fid:
                continue
            rel = str(rel).lower()
            if rel == "enemy":
                wars.add(tuple(sorted((fid, other))))
            elif rel == "rival":
                F[fid].setdefault("rivals", []).append(other)
            elif rel in ("ally", "friendly"):
                F[fid].setdefault("likes", {})[other] = 0.8 if rel == "ally" else 0.4
            elif rel == "suspicion":
                F[fid].setdefault("hates", {})[other] = 0.3
    # Monster and outlaw sides, only when the map has places for them.
    sides = {l["faction"] for l in lair_rows}
    if "outlaws" in sides:
        F["outlaws"] = {"kind": "bandit", "might": 1.0, "needs": {"grain": 0.15, "iron": 0.03}, "growth": 0.02, "starve": 0.04, "cap": 50,
                        "raid_range": rng_(0.94), "raid_fraction": 0.5, "raid_hunger": 0.25, "carry": 2.5, "caution": 1.4,
                        "crafts": [{"in": {"iron": 2}, "out": "weapons", "per_day": 1}], "gear": {"weapons": {"bonus": 0.25}}, "max_gear_bonus": 1.0}
    if "beasts" in sides:
        F["beasts"] = {"kind": "monster", "might": 1.2, "needs": {"grain": 0.1, "fish": 0.05}, "growth": 0.015, "starve": 0.02, "cap": 120,
                       "raid_range": rng_(0.8), "raid_fraction": 0.4, "raid_hunger": 0.3, "carry": 2}
    if dungeon_rows:
        F["deep_things"] = {"kind": "monster", "might": 1.2, "nest": {"per_dungeon": 1, "wait_hours": 24, "kind": "deep things"}}

    # Goods and markets (the continent's rules, smaller).
    GOODS = {
        "grain": {"base": 2, "spoil": 0.0005, "days_cover": 200,
                  "seasons": {"winter": {"produce": 0.5, "demand": 1.1}, "spring": {"produce": 0.4}, "summer": {"produce": 0.8}, "autumn": {"produce": 2.3}}},
        "fish": {"base": 2, "spoil": 0.02, "days_cover": 10, "seasons": {"winter": {"produce": 0.5}}},
        "salt": {"base": 3}, "timber": {"base": 2}, "iron": {"base": 8}, "wool": {"base": 4}, "cloth": {"base": 14},
        "ale": {"base": 4}, "tools": {"base": 18}, "weapons": {"base": 30},
    }
    WORKSHOPS = {"ale": {"in": {"grain": 2}, "out": {"ale": 1}, "per_day": 4}, "cloth": {"in": {"wool": 2}, "out": {"cloth": 1}, "per_day": 2},
                 "tools": {"in": {"iron": 1}, "out": {"tools": 1}, "per_day": 2}, "weapons": {"in": {"iron": 2}, "out": {"weapons": 1}, "per_day": 1.5}}
    markets, settlements = {}, {}
    iron_from_sites = sum(s_["produces"]["iron"] for s_ in site_rows)
    for t in town_ids:
        inf = info_of[t]
        sz = round(min(6.0, max(0.3, inf["people"] / 3000.0)), 2)
        bio = inf["biome"]
        produce = {"grain": round((7 if sz < 4 else 2) * sz, 1)}
        if inf["port"]:
            produce["fish"] = round(4 * sz, 1)
            produce["salt"] = round(1.5 * sz, 1)
        if bio in FOREST:
            produce["timber"] = round(6 * sz, 1)
        if bio in OPEN or not bio:
            produce["wool"] = round(3 * sz, 1)
        if inf["h"] >= 50 or (not iron_from_sites and inf["capital"]):
            produce["iron"] = round(2 * sz, 1)
        shops = []
        if sz >= 1.5:
            shops += [dict(WORKSHOPS["ale"]), dict(WORKSHOPS["tools"]), dict(WORKSHOPS["cloth" if sz < 3 else "weapons"])]
        for ws in shops:
            ws["per_day"] = round(ws["per_day"] * max(1.0, sz / 1.5), 1)
        consume = {"grain": round(8 * sz, 1), "salt": round(0.6 * sz, 2), "tools": round(0.25 * sz, 2), "fish": round(1.2 * sz, 1),
                   "ale": round(0.5 * sz, 2), "timber": round(0.8 * sz, 2), "cloth": round(0.3 * sz, 2), "wool": round(0.2 * sz, 2)}
        if sz >= 2:
            consume["weapons"] = round(0.08 * sz, 2)
        markets[t] = {"produce": produce, "consume": consume, "workshops": shops, "trades": ["iron", "salt"] if sz >= 1.5 else []}
        fort = 2.0 if inf["citadel"] else 1.6 if inf["walls"] else 1.3 if sz >= 1 else 1.0
        sd = {"owner": owner_of(t), "loyal_to": owner_of(t), "stubborn": round(R.uniform(0.3, 0.7), 2), "guards": round(12 * sz + 6, 1),
              "guard_cap": round(16 * sz + 8, 1), "guard_growth": round(0.12 * sz + 0.05, 2), "fort": fort, "tax": round(4 * sz, 1),
              "size": sz, "treasury": int(250 * sz + 100), "rebuild_days": 240, "population": inf["people"]}
        if pid_of[t].get("culture"):
            sd["culture"] = pid_of[t]["culture"]
        if t in marks:
            pid_of[t]["marks"] = sorted(set(marks[t]))
        settlements[t] = sd
    # Feed everyone: grain to what is eaten and brewed, other made goods to what is used (as the continent does).
    def use_of(g):
        return sum(m["consume"].get(g, 0) for m in markets.values()) + sum(ws["in"].get(g, 0) * ws["per_day"] for m in markets.values() for ws in m["workshops"])
    def made_of(g):
        return sum(m["produce"].get(g, 0) for m in markets.values()) + (iron_from_sites if g == "iron" else 0) + \
            sum(ws["out"].get(g, 0) * ws["per_day"] for m in markets.values() for ws in m["workshops"])
    for g in ("grain", "fish", "salt", "timber", "wool", "iron"):
        use, made = use_of(g), made_of(g)
        if use <= 0:
            continue
        growers = [m for m in markets.values() if g in m["produce"]]
        if g == "iron" and iron_from_sites >= use * 1.08:
            continue
        if not growers:
            big = max(town_ids, key=lambda t: (info_of[t]["people"], t))
            markets[big]["produce"][g] = round(use * 1.08 - (iron_from_sites if g == "iron" else 0), 2)
            guessed.append("%s: not enough made in the map, %s makes the rest" % (g, big))
            continue
        need = use * 1.08 - (iron_from_sites if g == "iron" else 0)
        have = sum(m["produce"][g] for m in growers)
        for m in growers:
            m["produce"][g] = round(m["produce"][g] * need / have, 2)
    for g in ("tools", "ale", "cloth", "weapons"):
        shop_use = sum(ws["in"].get(g, 0) * ws["per_day"] for m in markets.values() for ws in m["workshops"])
        made, people = made_of(g), sum(m["consume"].get(g, 0) for m in markets.values())
        if people > 0:
            kk = max(0.0, made - shop_use) / 1.08 / people
            for m in markets.values():
                if g in m["consume"]:
                    m["consume"][g] = round(m["consume"][g] * kk, 3)
    guessed.append("goods, workshops and town numbers made by rules from size, biome and ports")

    names = {}
    if name_cultures:
        counts = {}
        for t in town_ids:
            c = pid_of[t].get("culture")
            if c in name_cultures:
                counts[c] = counts.get(c, 0) + info_of[t]["people"]
        names = {"cultures": name_cultures,
                 "default_culture": max(sorted(counts), key=lambda c: counts[c]) if counts else sorted(name_cultures)[0]}
    else:
        guessed.append("no name bases: the game's namer or PLACEHOLDER names")

    world = {
        "_read_me": "PLACEHOLDER world imported from an Azgaar Fantasy Map Generator map (%s) by Auto-Life/tools/import_azgaar.py. "
                    "Places, roads, sides, cultures and names come from the map; goods and numbers are made by rules (see _import). "
                    "Positions in km. Numbers PROPOSED." % (info.get("mapName") or st.get("mapName") or "unnamed"),
        "_import": {"source": os.path.basename(o["in"]), "map": info.get("mapName") or st.get("mapName") or "", "fmg_version": info.get("version", ""),
                    "km_per_px": km_per_px, "people_per_unit": people_per_unit, "speeds": speeds, "range_scale": round(k, 3),
                    "counts": {"towns": len(town_ids), "places": len(places), "links": len(link_list), "factions": len(F),
                               "cultures": len(cultures), "name_cultures": len(name_cultures)},
                    "guessed": guessed},
        "seed": seed,
        "calendar": {"start": [year, 4, 1], "leap": "gregorian", "month_days": [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31],
                     "season_of_month": ["winter", "winter", "spring", "spring", "spring", "summer", "summer", "summer", "autumn", "autumn", "autumn", "winter"]},
        "speeds": speeds,
        "rules": {"price_smoothing": 0.15, "price_elasticity": 0.7, "craft_markup": 1.25, "days_cover": 20, "transport_per_day": round(0.64 / k, 3),
                  "flow_reach": rng_(1.6), "flow_per_pair": 14, "fight_luck": 0.3, "news_speed": 1.5, "max_events": 6000, "siege_days_per_fort": 4,
                  "allegiance_every": 15, "allegiance_reach": rng_(0.93), "defect_chance": 0.08, "retake_cooldown": 120, "march_every": 45,
                  "neutral_join_factor": 0.25, "rebuild_days": 240, "refugee_reach": rng_(0.6), "nest_range": rng_(0.35)},
        "contract_rules": {"escalate_days": 8, "ask_again_days": 15, "base_reward": 120, "reward_per_strength": 6},
        "diplomacy": {"peace_after_days": 240, "peace_chance": 0.005, "war_chance": 0.004},
        "war_goods": {"weapons": 1.6, "grain": 1.1, "iron": 1.2},
        "lifespan": {"old_age": 55, "death_per_year_after": 0.05},
        "goods": GOODS,
        "factions": F,
        "wars": [list(w_) for w_ in sorted(wars)],
        "agents": agents,
        "floors": [{"role": "merchant", "min": max(4, int(len(town_ids) * 1.5)), "template": {"faction": "free", "money": 500, "capacity": 50, "reach": rng_(2.8)}},
                   {"role": "adventurer", "min": max(2, len(town_ids) // 10), "template": {"faction": "free", "power": 20, "reach": rng_(1.9)}},
                   {"role": "mercenary", "min": max(2, len(town_ids) // 15), "template": {"faction": "free", "power": 35, "reach": rng_(2.3), "min_fee": 300}}],
        "dungeon_rules": {"warn_fraction": 0.7, "rebirth_days": 20, "crumble_hours": 2},
        "terrain": {"factor": TERRAIN, "from_biome": True},
        "cultures": cultures,
    }
    if names:
        world["names"] = names

    # Write: world.json + one file per region (a link belongs to the region of its first end).
    regions = sorted({p["region"] for p in places})
    os.makedirs(os.path.join(out_dir, "regions"), exist_ok=True)
    for f in os.listdir(os.path.join(out_dir, "regions")):
        if f.endswith(".json"):
            os.remove(os.path.join(out_dir, "regions", f))
    with open(os.path.join(out_dir, "world.json"), "w", encoding="utf-8") as fh:
        json.dump(world, fh, indent=1, ensure_ascii=False)
        fh.write("\n")
    for rg in regions:
        mine = [p for p in places if p["region"] == rg]
        ids_here = {p["id"] for p in mine}
        part = {"_read_me": "Region %s of an imported Azgaar map: its places, roads, markets, towns, sites, lairs and dungeons." % rg,
                "places": mine,
                "links": [l for l in link_list if pid_of[l["a"]]["region"] == rg],
                "markets": {t: markets[t] for t in sorted(markets) if t in ids_here},
                "settlements": {t: settlements[t] for t in sorted(settlements) if t in ids_here},
                "sites": [s_ for s_ in site_rows if s_["place"] in ids_here],
                "lairs": [l for l in lair_rows if l["place"] in ids_here],
                "dungeons": [d for d in dungeon_rows if d["place"] in ids_here]}
        with open(os.path.join(out_dir, "regions", rg + ".json"), "w", encoding="utf-8") as fh:
            json.dump(part, fh, indent=1, ensure_ascii=False)
            fh.write("\n")
    print("azgaar: %d towns, %d places, %d links, %d factions (%d wars), %d cultures with names, %d regions -> %s" % (
        len(town_ids), len(places), len(link_list), len(F), len(wars), len(name_cultures), len(regions), out_dir))
    for g in guessed:
        print("  guessed: " + g)
    return world


if __name__ == "__main__":
    main(sys.argv[1:])
