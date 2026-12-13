#!/bin/bash
# Copies what a Lite game needs into its addons folder (docs/15-lite.md):
#   bash tools/export_lite.sh <game>/addons
# makes <game>/addons/auto_life_world: the whole engine folder (LifeWorld makes every module, so a slim copy of only
# some files would not load), its licence files, the Lite doc, and a VERSION file naming the commit it came from.
# Files the game's Godot made there (*.uid) are kept; engine files that no longer exist are removed. Nothing else
# in the target is touched. Work on a local copy of the game, then write back as that game does.
set -e
REPO="$(cd "$(dirname "$0")/.." && pwd)"
TARGET="${1:?usage: export_lite.sh <target addons dir>}"
[ "$(basename "$(realpath -m "$TARGET")")" = "addons" ] || { echo "the target must be an addons folder: $TARGET"; exit 1; }
DEST="$(realpath -m "$TARGET")/auto_life_world"
mkdir -p "$DEST"
rsync -a --delete --exclude '*.uid' --exclude 'VERSION' --exclude 'LICENSE' --exclude 'LICENSING.md' --exclude 'LITE.md' \
	"$REPO/addons/auto_life_world/" "$DEST/"
cp "$REPO/LICENSE" "$REPO/LICENSING.md" "$DEST/"
cp "$REPO/docs/15-lite.md" "$DEST/LITE.md"
{
	echo "Auto-Life, exported for a Lite game by tools/export_lite.sh"
	echo "commit $(git -C "$REPO" rev-parse --short HEAD 2>/dev/null || echo unknown)$(git -C "$REPO" diff --quiet 2>/dev/null || echo ' (with local changes)')"
	echo "date $(date -u +%Y-%m-%d)"
} > "$DEST/VERSION"
echo "exported to $DEST ($(ls "$DEST"/*.gd | wc -l) scripts)"
