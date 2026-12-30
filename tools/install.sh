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
  sips -z 512 512 "tools/icon/icon_$1.png" --out assets/icon/icon.png >/dev/null
fi
out=$(mktemp)
run_one 110 "$out" godot --headless --path . --export-release Mac
grep -E "ERROR|STOPPED" "$out" | grep -v leaked | head -5
codesign -v "build/$app" || exit 1
rm -rf "$to.new"; ditto "build/$app" "$to.new" && codesign -v "$to.new" || exit 1
rm -rf "$to"; mv "$to.new" "$to" && touch "$to" && echo "installed: $to" || exit 1

# The starts below open the game. They are meant to be hidden, but Stefan saw them on 2026-12-29, so they only run with STARTS=1.
[ -z "$STARTS" ] && { echo "not started: the first start may be slow"; exit 0; }

# macOS turns the game's graphics programs into chip code when they are first used, and keeps the result per app.
# That store stops keeping new ones when it is full (seen stuck just under 64 MB, after dozens of builds: 50 seconds
# at every start). So it is emptied in good time, and filled here, hidden, instead of while you wait.
store="$(getconf DARWIN_USER_CACHE_DIR)local.flight.simulator/com.apple.metal"
big=$(find "$store" -name functions.data -exec stat -f %z {} + 2>/dev/null | sort -n | tail -1)
if [ "${big:-0}" -gt 45000000 ]; then echo "the store of graphics programs was nearly full: starting a new one (takes about 5 minutes)"; rm -rf "$store"; fi
for try in 1 2 3 4 5; do
  run_one 400 "$out" "$to/Contents/MacOS/Flight Simulator" --resolution 1920x1080 -- title=saved window=1 timing=1
  took=$(grep "first pictures of everything" "$out" | awk '{print $2}')
  echo "start $try: ${took:-did not finish} ms"
  [ "${took:-999999}" -lt 6000 ] && { echo "ready to play"; exit 0; }
done
echo "still slow to start"; exit 1
