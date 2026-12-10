#!/usr/bin/env python3
"""Turns a folder of batch runs (tests/batch.gd: run_<seed>.json) into tables to compare them.

    python3 tools/batch_report.py runs/latest

Writes into that folder:
  runs.csv       one row per run: how it ended (wars, towns taken and ruined, monsters, players, named people, happenings)
  series.csv     one row per run per month: people, staple price, unrest, wars, ruined towns, troll and goblin lairs,
                 the biggest realm's share of towns, players alive and their renown
  happenings.csv how often each world happening came, per run
  players.csv    what became of every simulated player in every run
  stories.csv    the best stories of each run, and whether a player is in them
  epithets.csv   every epithet earned, by whom (player or not)
and the same tables as dash_<name>.json ({rows, meta}: rows plus the code that made them), for the dashboard.
"""
import csv
import glob
import json
import os
import sys

folder = sys.argv[1] if len(sys.argv) > 1 else "runs/latest"
runs = []
for path in sorted(glob.glob(os.path.join(folder, "run_*.json"))):
    with open(path) as f:
        runs.append(json.load(f))
if not runs:
    raise SystemExit("no run_*.json in " + folder)


def write(name, rows, cols):
    with open(os.path.join(folder, name), "w", newline="") as f:
        w = csv.DictWriter(f, fieldnames=cols)
        w.writeheader()
        for r in rows:
            w.writerow({c: r.get(c, "") for c in cols})


def top_share(towns):
    total = sum(towns.values()) or 1
    name, n = max(towns.items(), key=lambda kv: kv[1])
    return name, round(n / total, 3)


run_rows, series_rows, hap_rows, player_rows, story_rows, epi_rows = [], [], [], [], [], []
for r in runs:
    ev = r["events"]
    ps = r["players_end"]
    alive = [p for p in ps if p["alive"]]
    best = max(ps, key=lambda p: p["fame"]) if ps else {}
    big, share = top_share(r["towns_end"])
    rs = r.get("risings", {})
    run_rows.append({
        "seed": r["seed"], "end": r["end"], "seconds": round(r["seconds"]), "ms_per_day": round(r["seconds"] * 1000 / max(1, r["days"])),
        "wars_started": ev.get("war", 0), "peaces": ev.get("peace", 0), "towns_taken": ev.get("town_taken", 0),
        "towns_ruined": ev.get("town_ruined", 0), "biggest_realm": big, "biggest_share": share,
        "troll_bands": rs.get("troll_rising", {}).get("woken", 0), "troll_hosts": rs.get("troll_rising", {}).get("hosts", 0),
        "troll_sacked": rs.get("troll_rising", {}).get("sacked", 0), "goblin_bands": rs.get("goblin_rising", {}).get("woken", 0),
        "goblin_hosts": rs.get("goblin_rising", {}).get("hosts", 0), "goblin_sacked": rs.get("goblin_rising", {}).get("sacked", 0),
        "lairs_cleared": ev.get("lair_cleared", 0), "happenings": ev.get("happening", 0), "named_by_meeting": ev.get("named", 0),
        "epithets": ev.get("epithet", 0), "defections": ev.get("defects", 0), "players_alive": len(alive),
        "players_with_post": sum(1 for p in ps if p["post"]), "players_with_epithet": sum(1 for p in ps if p["epithets"]),
        "news_by_trade": r.get("carriers", {}).get("trade", 0), "news_by_groups": sum(v for k, v in r.get("carriers", {}).items() if k not in ("trade", "saw", "moved", "player")),
        "news_seen": r.get("carriers", {}).get("saw", 0), "news_by_movers": r.get("carriers", {}).get("moved", 0),
        "tales": r.get("folklore", {}).get("tales", 0), "tale_places": r.get("folklore", {}).get("tale_places", 0),
        "tale_after_days_median": r.get("folklore", {}).get("after_days_median", ""), "tale_after_days_max": r.get("folklore", {}).get("after_days_max", ""),
        "news_name_lost": round(r.get("folklore", {}).get("name_lost", 0) / max(1, r.get("folklore", {}).get("told_elsewhere", 0)), 3),
        "news_place_moved": round(r.get("folklore", {}).get("place_moved", 0) / max(1, r.get("folklore", {}).get("told_elsewhere", 0)), 3),
        "news_grown_20": round(r.get("folklore", {}).get("grown_20", 0) / max(1, r.get("folklore", {}).get("told_elsewhere", 0)), 3),
        "legends": (r.get("folklore", {}).get("tiers") or [0, 0, 0, 0])[2], "myths": (r.get("folklore", {}).get("tiers") or [0, 0, 0, 0])[3],
        "deed_reach": r.get("folklore", {}).get("deed_reach", ""), "top10_regions": r.get("folklore", {}).get("top10_regions", ""),
        "deeds_claimed": ev.get("deed_claimed", 0), "false_claims": r.get("folklore", {}).get("false_claims_made", 0),
        "impostors_exposed": ev.get("impostor_exposed", 0), "people_with_unclaimed": r.get("folklore", {}).get("people_with_unclaimed", 0),
        "blood_rises": ev.get("blood_rises", 0), "blood_heirs": ev.get("blood_heir", 0), "blood_seats": ev.get("blood_seat", 0),
        "roads_snowed": r.get("weather", {}).get("closed", 0), "snowed_in": r.get("weather", {}).get("snowed_in", 0),
        "storms": r.get("weather", {}).get("storm", 0), "floods": r.get("weather", {}).get("flood", 0), "hard_years": r.get("weather", {}).get("hard_year", 0),
        "top_player": best.get("name", ""), "top_player_fame": best.get("fame", 0), "top_player_role": best.get("role", ""),
    })
    for s in r["series"]:
        big_m, share_m = top_share(s["towns"])
        series_rows.append({
            "seed": r["seed"], "day": s["day"], "date": s["date"], "people": s["pop"], "staple_price": s["staple_price"],
            "unrest": s["unrest"], "wars": s["wars"], "ruined": s["ruined"], "troll_lairs": s["lairs"].get("trolls", 0),
            "goblin_lairs": s["lairs"].get("goblins", 0), "biggest_share": share_m, "named": s["named"],
            "players_alive": s["players_alive"], "players_fame_top": round(s["players_fame_top"], 1),
            "players_fame_median": round(s["players_fame_median"], 1), "mobility": s["mobility"],
            "rumours_per_town": s.get("talk", 0), "great_news_reach": s.get("reach", 0),
        })
    for k, n in sorted(r["happenings"].items()):
        hap_rows.append({"seed": r["seed"], "happening": k, "count": n})
    for p in ps:
        player_rows.append({"seed": r["seed"], "player": p["name"], "role": p["role"], "side": p["faction"], "alive": p["alive"],
                            "renown": p["fame"], "post": p["post"], "epithets": "; ".join(p["epithets"]), "feats": p["feats"],
                            "people_named": p["named_others"], "sides_changed": p["sides"]})
    for s in r["stories"]:
        story_rows.append({"seed": r["seed"], "kind": s["kind"], "who": s["name"], "score": s["score"], "player": s["player"]})
    for e in r["epithets"]:
        epi_rows.append({"seed": r["seed"], "who": e["name"], "epithet": e["epithet"], "date": e["date"], "player": e["player"], "alive": e["alive"]})

write("runs.csv", run_rows, list(run_rows[0].keys()))
write("series.csv", series_rows, list(series_rows[0].keys()))
write("happenings.csv", hap_rows, ["seed", "happening", "count"])
write("players.csv", player_rows, list(player_rows[0].keys()))
write("stories.csv", story_rows, ["seed", "kind", "who", "score", "player"])
write("epithets.csv", epi_rows, ["seed", "who", "epithet", "date", "player", "alive"])
# The dashboard's copies: the rows, and how they were made (this script's own text, and the run settings).
here = os.path.abspath(__file__)
with open(here) as f:
    me = f.read()
how = "tests/batch.gd: %d runs of %s, %d game days each from %s, %d simulated players (tests/sim_players.gd); seeds %s" % (
    len(runs), runs[0]["world"], runs[0]["days"], "-".join(str(int(x)) for x in runs[0]["start"]), runs[0]["players"],
    ", ".join(str(r["seed"]) for r in runs))
for name, rows in [("runs", run_rows), ("series", series_rows), ("happenings", hap_rows), ("players", player_rows),
                   ("stories", story_rows), ("epithets", epi_rows)]:
    with open(os.path.join(folder, "dash_%s.json" % name), "w") as f:
        json.dump({"rows": rows, "meta": [{"label": "Made by", "value": how},
                                         {"label": "batch_report.py", "value": me, "type": "code", "lang": "python"}]}, f)
print("%d runs -> %s (runs, series, happenings, players, stories, epithets .csv and dash_*.json)" % (len(runs), folder))
