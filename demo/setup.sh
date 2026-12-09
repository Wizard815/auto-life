#!/bin/bash
# Builds the runnable demo project on a local copy (never on the NAS share), then runs it or a check script.
#   bash demo/setup.sh                       # build ~/.cache/auto-life-demo and open the demo window
#   bash demo/setup.sh check                 # build and run the headless check (demo/check_bridges.gd)
#   bash demo/setup.sh build                 # only build it
# It copies in: this repo's add-ons and the continent world, and the third-party add-ons LimboAI, Limbo Console and Dialogue
# Manager from the owner's AssetLibrary (MIT; not part of this repo, never committed). Set ASSETS=/path to use another copy.
set -e
HERE="$(cd "$(dirname "$0")" && pwd)"
REPO="$(dirname "$HERE")"
ASSETS="${ASSETS:-$REPO/../AssetLibrary}"
G="${GODOT:-$HOME/Applications/godot-4.7.2/Godot_v4.7.2-stable_linux.x86_64}"
D="$HOME/.cache/auto-life-demo"
mkdir -p "$D/addons" "$D/worlds"
rsync -a --delete --exclude .godot --exclude setup.sh "$HERE/" "$D/" --exclude addons --exclude worlds
rsync -a --delete "$REPO/addons/auto_life_world" "$REPO/addons/auto_life_world_limbo" "$REPO/addons/auto_life_world_console" "$REPO/addons/auto_life_world_dialogue" "$D/addons/"
rsync -a --delete "$REPO/worlds/continent" "$D/worlds/"
if [ -d "$ASSETS/limboai/addons/limboai" ]; then
	# Only the desktop builds this machine can run (the full add-on is 88 MB).
	rsync -a --delete --exclude 'bin/*android*' --exclude 'bin/*ios*' --exclude 'bin/*web*' --exclude 'bin/*macos*' \
		"$ASSETS/limboai/addons/limboai" "$D/addons/"
fi
if [ -d "$ASSETS/limbo-console/addons/limbo_console" ]; then
	rsync -a --delete "$ASSETS/limbo-console/addons/limbo_console" "$D/addons/"
fi
DM="$(ls -d "$ASSETS"/dialogue-manager/files/godot_dialogue_manager-*/addons/dialogue_manager 2>/dev/null | tail -1)"
if [ -n "$DM" ]; then
	rsync -a --delete "$DM" "$D/addons/"
fi
cd "$D"
"$G" --headless --path . --import >/dev/null 2>&1 || true
case "${1:-run}" in
	build) echo "built $D" ;;
	check) "$G" --headless --path . -s check_bridges.gd ;;
	*) "$G" --path . ;;
esac
