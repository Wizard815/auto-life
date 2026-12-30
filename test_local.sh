#!/bin/bash
# Runs Auto-Life tests on a local copy (not on the NAS share, see ../RULES.md section 8).
#   bash test_local.sh                         all checks
#   bash test_local.sh tests/run_demo.gd days=900 watch=edo,osaka goods=rice,iron
set -e
G=~/Applications/godot-4.7.2/Godot_v4.7.2-stable_linux.x86_64
L=${AL_LOCAL:-~/.cache/auto-life-local}
mkdir -p "$L"
rsync -a --delete --exclude .godot "$(dirname "$0")/" "$L/"
# The shared Japan world (Games/Japan/alife) is tested here too, as res://japan_alife.
J="${AL_JAPAN:-$(dirname "$0")/../Japan/alife}"
if [ -d "$J" ]; then rsync -a --delete "$J/" "$L/japan_alife/"; fi
cd "$L"
"$G" --headless --path . --import >/dev/null 2>&1 || true
script=${1:-tests/test_auto_life_world.gd}
shift || true
"$G" --headless --path . -s "$script" -- "$@"
# The owner's private checks (gitignored tests/private/), when they're here and the full suite ran.
if [ "$script" = "tests/test_auto_life_world.gd" ]; then
	for p in tests/private/*.gd; do
		[ -f "$p" ] && "$G" --headless --path . -s "$p"
	done
fi
