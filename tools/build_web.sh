#!/usr/bin/env bash
# Builds the phone/browser version into build/web (index.html + pck + wasm).
#
# The desktop game ships 1-2K VRAM-compressed textures in two GPU formats,
# about 220 MB: too big for a phone and over GitHub Pages' 100 MB file limit.
# This copies the project to build/web-src and re-imports every texture there
# capped at 512 px (the sky at 2048) and WebP-compressed, without touching the
# desktop project's import settings. The game itself switches to its Lite mode
# (lighter world, touch controls, 120 Hz physics) on the web feature tag.
#
# Usage: tools/build_web.sh   (runs Godot through ~/.agents/bin/gt)
set -euo pipefail
cd "$(dirname "$0")/.."
root=$(pwd)
src="$root/build/web-src"
out="$root/build/web"
gt="$HOME/.agents/bin/gt"

mkdir -p "$src" "$out"
touch "$root/build/.gdignore"  # keep the desktop editor from importing the copy
rsync -a --delete --exclude .godot --exclude .git --exclude build --exclude screenshots \
	--exclude tests --exclude tools "$root/" "$src/"

# Cap texture size and use lossy WebP: small download, and the same file works
# on every phone and desktop browser (no per-GPU compressed formats).
find "$src/assets" \( -name '*.jpg.import' -o -name '*.png.import' -o -name '*.jpeg.import' \) -print0 |
	xargs -0 perl -pi -e 's/^compress\/mode=.*/compress\/mode=1/; s/^compress\/lossy_quality=.*/compress\/lossy_quality=0.8/; s/^process\/size_limit=.*/process\/size_limit=512/'
find "$src/assets" -name '*.hdr.import' -print0 |
	xargs -0 perl -pi -e 's/^process\/size_limit=.*/process\/size_limit=2048/'

"$gt" godot "$src" --no-cache --timeout 1200 -- --headless --import
rm -rf "$out"/index.*
"$gt" godot "$src" --no-cache --timeout 900 -- --headless --export-release Web "$out/index.html"
ls -la "$out"
