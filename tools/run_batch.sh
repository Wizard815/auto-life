#!/bin/bash
# Runs many seeds of a world with simulated players, in parallel, and saves each run's data (tests/batch.gd).
#   bash tools/run_batch.sh                     10 runs of the continent, 3 years, 100 players, 4 at a time
#   RUNS=10 JOBS=4 DAYS=1095 PLAYERS=100 WORLD=continent OUT=runs/latest bash tools/run_batch.sh
# Then: python3 tools/batch_report.py runs/latest   (writes runs/latest/report.html, the graphs page)
set -e
REPO="$(cd "$(dirname "$0")/.." && pwd)"
RUNS=${RUNS:-10}; JOBS=${JOBS:-4}; DAYS=${DAYS:-1095}; PLAYERS=${PLAYERS:-100}; WORLD=${WORLD:-continent}
OUT="$(realpath -m "${OUT:-$REPO/runs/latest}")"
mkdir -p "$OUT"
bash "$REPO/test_local.sh" tests/batch.gd seeds=0 days=1 players=0 out=/tmp >/dev/null 2>&1 || true   # copy and import once
G=~/Applications/godot-4.7.2/Godot_v4.7.2-stable_linux.x86_64
cd ~/.cache/auto-life-local
BASE=$(( $(date +%s) % 100000 ))
for j in $(seq 0 $((JOBS - 1))); do
	SEEDS=""
	for i in $(seq $j $JOBS $((RUNS - 1))); do SEEDS="$SEEDS,$((BASE + i))"; done
	[ -n "$SEEDS" ] && "$G" --headless --path . -s tests/batch.gd -- world=$WORLD seeds=${SEEDS#,} days=$DAYS players=$PLAYERS out="$OUT" &
done
wait
echo "runs in $OUT"
