#!/usr/bin/env python3
"""Checks tools/import_azgaar.py on the hand-written fixture tests/data/azgaar_small.json.

    python3 tests/test_import_azgaar.py

The kept output (tests/data/azgaar_small_world, loaded by tests/test_azgaar.gd) must be what the importer makes now.
"""
import json
import os
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
sys.path.insert(0, os.path.join(ROOT, "tools"))
import import_azgaar  # noqa: E402

FIX = os.path.join(HERE, "data", "azgaar_small.json")
KEPT = os.path.join(HERE, "data", "azgaar_small_world")
passed, failed = 0, 0


def check(ok, what):
    global passed, failed
    if ok:
        passed += 1
    else:
        failed += 1
        print("FAIL: " + what)


def run(tmp, name, *args, src=FIX):
    out = os.path.join(tmp, name)
    import_azgaar.main(["--in", src, "--out", out] + list(args))
    return load(out)


def load(d):
    world = json.load(open(os.path.join(d, "world.json"), encoding="utf-8"))
    parts = {}
    for f in sorted(os.listdir(os.path.join(d, "regions"))):
        parts[f] = json.load(open(os.path.join(d, "regions", f), encoding="utf-8"))
    world["_places"] = {p["id"]: p for r in parts.values() for p in r["places"]}
    world["_links"] = [l for r in parts.values() for l in r["links"]]
    for k in ("markets", "settlements"):
        world["_" + k] = {key: v for r in parts.values() for key, v in r[k].items()}
    for k in ("sites", "lairs", "dungeons"):
        world["_" + k] = [x for r in parts.values() for x in r[k]]
    world["_files"] = parts
    return world


def link(w, a, b):
    for l in w["_links"]:
        if {l["a"], l["b"]} == {a, b}:
            return l
    return None


with tempfile.TemporaryDirectory() as tmp:
    w = run(tmp, "a")
    P, S = w["_places"], w["_settlements"]
    # Burgs.
    check(sum(1 for p in P.values() if p["kind"] in ("city", "town", "village")) == 8, "8 live burgs (the removed one left out)")
    check(P["placeholder_burg_1"]["kind"] == "city" and P["placeholder_burg_2"]["kind"] == "town" and P["placeholder_burg_3"]["kind"] == "village",
          "kind by population")
    check(P["placeholder_burg_1"].get("capital") and P["placeholder_burg_1"].get("port") and not P["placeholder_burg_2"].get("port"), "capital, port")
    check(P["placeholder_burg_1"]["population"] == 14200 and S["placeholder_burg_1"]["population"] == 14200, "population x populationRate")
    check(P["placeholder_burg_1"]["at"] == [300.0, 300.0], "positions in km (x distanceScale)")
    check(P["placeholder_burg_1"]["region"] == "placeholder_province_1" and P["placeholder_burg_4"]["region"] == "placeholder_state_b"
          and P["placeholder_burg_7"]["region"] == "wilds", "region: province, state, wilds")
    check(P["placeholder_burg_3"]["biome"] == "temperate_deciduous_forest" and P["placeholder_burg_5"]["biome"] == "wetland", "biome from the cell")
    check(P["placeholder_burg_4"]["culture"] == "culture_placeholder_culture_b" and S["placeholder_burg_4"]["culture"] == "culture_placeholder_culture_b",
          "culture on places and settlements")
    check(P["placeholder_burg_1"].get("marks") == ["inn"], "an inn marker is a mark on the nearest town")
    check(S["placeholder_burg_1"]["fort"] == 2.0 and S["placeholder_burg_3"]["fort"] < 1.6, "citadels and walls make forts")
    # States.
    F = w["factions"]
    check(F["placeholder_state_a"]["kind"] == "kingdom" and F["placeholder_state_a"]["seat"] == "placeholder_burg_1"
          and F["placeholder_state_a"]["culture"] == "culture_placeholder_culture_a", "a state is a kingdom with its seat and culture")
    check("placeholder_state_gone" not in F, "removed states stay out")
    check(w["wars"] == [["placeholder_state_a", "placeholder_state_b"]], "Enemy -> war")
    check(S["placeholder_burg_7"]["owner"] == "free_towns" and F["free_towns"].get("neutral"), "burgs of no state: free towns")
    lords = {a["faction"]: a for a in w["agents"] if a["role"] == "lord"}
    check(set(lords) == {"placeholder_state_a", "placeholder_state_b"} and all(a["id"] == F[a["faction"]]["lord"] for a in lords.values()),
          "a lord per state")
    soft = set(json.load(open(FIX))["nameBases"][0]["b"].split(","))
    check(all(len(a["name"].split(" ")) == 2 for a in lords.values()) and lords["placeholder_state_a"]["name"].split(" ")[1] not in soft,
          "lords get made names, Family Given")
    # Routes.
    l12 = link(w, "placeholder_burg_1", "placeholder_burg_2")
    check(l12 is not None and l12["by"] == "road" and abs(l12["days"] - round(2 * 20.6155 * 3 / 30, 2)) < 0.02,
          "a road cut at the burgs it passes, days = length x scale / speed")
    check(link(w, "placeholder_burg_1", "placeholder_burg_4")["by"] == "sea", "sea routes are sea links")
    check(link(w, "placeholder_burg_2", "placeholder_burg_3")["by"] == "trail", "trails are trail links")
    check(link(w, "placeholder_burg_3", "placeholder_burg_6") is not None, "a trail through an empty cell runs on to the next burg")
    check(w["speeds"] == {"road": 30.0, "trail": 22.5, "sea": 90.0}, "speeds")
    check(any("placeholder_burg_8 was cut off" in g for g in w["_import"]["guessed"]), "a burg off every route is joined and reported")
    # Markers.
    check(P["placeholder_fire_mount"]["kind"] == "wild" and P["placeholder_fire_mount"]["marker"] == "volcanoes", "a volcano, named from the notes")
    check(P["placeholder_deep_hole"]["kind"] == "dungeon" and w["_dungeons"][0]["place"] == "placeholder_deep_hole", "a dungeon marker is a dungeon")
    check({"place": "placeholder_burg_3_brigands", "faction": "outlaws", "members": 20} in w["_lairs"], "brigands are an outlaw lair")
    check({"place": "placeholder_burg_4_sea_monsters", "faction": "beasts", "members": 30} in w["_lairs"], "sea monsters are a beasts' lair")
    check(w["_sites"][0]["produces"] == {"iron": 10} and w["_sites"][0]["town"] == "placeholder_burg_1", "a mine makes iron for its town")
    check(link(w, "placeholder_burg_4_sea_monsters", "placeholder_burg_4")["by"] == "sea", "a sea monster's lair is reached by sea")
    check(P["placeholder_burg_4_something_new"]["kind"] == "wild", "an unknown marker is a wild place")
    # Names.
    N = w["names"]
    check(sorted(N["cultures"]) == ["culture_placeholder_culture_a", "culture_placeholder_culture_b", "culture_wildlands"], "a names culture per culture")
    check(N["cultures"]["culture_placeholder_culture_a"]["samples"][0] == "Lirava" and N["cultures"]["culture_placeholder_culture_a"]["max"] == 9,
          "samples and lengths from the name base")
    check(N["default_culture"] == "culture_placeholder_culture_a", "the default culture is the most populous")
    # Everything can be reached.
    adj = {}
    for l in w["_links"]:
        adj.setdefault(l["a"], set()).add(l["b"])
        adj.setdefault(l["b"], set()).add(l["a"])
    got, todo = {"placeholder_burg_1"}, ["placeholder_burg_1"]
    while todo:
        for n in adj.get(todo.pop(), ()):
            if n not in got:
                got.add(n)
                todo.append(n)
    check(got == set(P), "every place reachable")
    check(all(l["a"] in P and l["b"] in P for l in w["_links"]), "links only between known places")
    # Grain is enough for everyone.
    M = w["_markets"]
    grain_use = sum(m["consume"]["grain"] for m in M.values()) + sum(ws["in"].get("grain", 0) * ws["per_day"] for m in M.values() for ws in m["workshops"])
    check(sum(m["produce"].get("grain", 0) for m in M.values()) >= grain_use, "enough grain grown")

    # Same input, same world; and the kept copy is up to date.
    w2 = run(tmp, "b")
    check(w2["_files"] == w["_files"] and w2["agents"] == w["agents"], "the same map gives the same world")
    kept = load(KEPT)
    check(kept["_files"] == w["_files"] and {k: v for k, v in kept.items() if k != "_import"} == {k: v for k, v in w.items() if k != "_import"},
          "tests/data/azgaar_small_world is up to date (python3 tools/import_azgaar.py --in tests/data/azgaar_small.json --out tests/data/azgaar_small_world)")

    # Options.
    w3 = run(tmp, "c", "--speed", "60", "--sea-speed", "120", "--min-pop", "1000", "--scale", "500", "--seed", "7")
    check(link(w3, "placeholder_burg_1", "placeholder_burg_2")["days"] == round(l12["days"] / 2, 2), "--speed halves the days")
    check(w3["speeds"]["sea"] == 120.0, "--sea-speed")
    check(w3["_places"]["placeholder_burg_1"]["population"] == 7100, "--scale: people per unit")
    check("placeholder_burg_3" not in w3["_places"] and "placeholder_burg_4" in w3["_places"], "--min-pop drops small burgs (never a capital)")
    check(w3["seed"] == 7 and w["seed"] == 4242, "--seed, else the map's seed")

    # A bare map: only burgs, cells as columns, no routes, no name bases.
    bare = {"pack": {"cells": {"i": [0, 1, 2, 3], "p": [[0, 0], [10, 0], [40, 0], [0, 30]], "biome": [0, 4, 6, 4], "h": [0, 30, 30, 30]},
                     "burgs": [{}, {"i": 1, "name": "PLACEHOLDER A", "cell": 1, "population": 5, "capital": 1},
                               {"i": 2, "name": "PLACEHOLDER A", "cell": 2, "population": 1}, {"i": 3, "name": "PLACEHOLDER C", "cell": 3, "population": 0.2}]},
            "biomesData": {"i": [0, 4, 6], "name": ["Marine", "Grassland", "Temperate deciduous forest"]}}
    bp = os.path.join(tmp, "bare.json")
    json.dump(bare, open(bp, "w"))
    w4 = run(tmp, "d", src=bp)
    check(set(w4["_places"]) == {"placeholder_a", "placeholder_a_2", "placeholder_c"}, "same names get their own ids")
    check(w4["_places"]["placeholder_a_2"]["biome"] == "temperate_deciduous_forest" and w4["_places"]["placeholder_a"]["at"] == [30.0, 0.0],
          "columns of cells read; positions from the cell")
    check(len(w4["_links"]) >= 2 and any("no routes" in g for g in w4["_import"]["guessed"]), "no routes: nearest roads, said so")
    check("names" not in w4 and set(w4["_settlements"][p]["owner"] for p in w4["_places"]) == {"free_towns"}, "no states, no names: free towns")

print("import_azgaar: %d passed, %d failed" % (passed, failed))
sys.exit(1 if failed else 0)
