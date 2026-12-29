#!/bin/bash
# Builds the game and puts it in Applications. Usage: tools/install.sh [planet|sunset|emblem|fire]
# With a name, the app also changes to that icon (painted by tools/icon/icons.py).
cd "$(dirname "$0")/.."
. tools/one_copy.sh
app="Flight Simulator.app"; to="/Applications/$app"
if pgrep -f "Contents/MacOS/Flight Sim" >/dev/null; then echo "The game is open: quit it first"; exit 1; fi
if [ -n "$1" ]; then
  set_dir=$(mktemp -d)/icon.iconset; mkdir "$set_dir"
  for z in 16 32 128 256 512; do
    sips -z $z $z "tools/icon/icon_$1.png" --out "$set_dir/icon_${z}x$z.png" >/dev/null || exit 1
    sips -z $((z*2)) $((z*2)) "tools/icon/icon_$1.png" --out "$set_dir/icon_${z}x$z@2x.png" >/dev/null || exit 1
  done
  iconutil -c icns "$set_dir" -o assets/icon/icon.icns || exit 1
fi
out=$(mktemp)
run_one 110 "$out" godot --headless --path . --export-release Mac
grep -E "ERROR|STOPPED" "$out" | grep -v leaked | head -5
codesign -v "build/$app" || exit 1
rm -rf "$to.new"; ditto "build/$app" "$to.new" && codesign -v "$to.new" || exit 1
rm -rf "$to"; mv "$to.new" "$to" && touch "$to" && echo "installed: $to"
