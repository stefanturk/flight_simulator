#!/bin/bash
# Empties macOS's store of the game's compiled graphics programs and fills it again with a few starts of the installed game.
# Only while nobody uses the Mac: waits for 10 minutes without mouse or keyboard and stops at once when somebody comes back.
# Stefan agreed to this on 2026-12-29. Usage: tools/refill.sh
cd "$(dirname "$0")/.."
idle() { ioreg -c IOHIDSystem | awk '/HIDIdleTime/ {print int($NF/1000000000); exit}'; }
playing() { pgrep -xiq godot || pgrep -fq "Flight Simulator.app/Contents/MacOS"; }
cache=$(getconf DARWIN_USER_CACHE_DIR)
[ -d "$cache" ] || { echo "no cache folder"; exit 1; }
store="${cache}local.flight.simulator/com.apple.metal"
app="/Applications/Flight Simulator.app/Contents/MacOS/Flight Simulator"
emptied=""; good=0
for try in 1 2 3 4 5 6 7 8 9 10 11 12; do
  while [ "$(idle)" -lt "${AWAY:-600}" ] || playing; do sleep 10; done
  if [ -z "$emptied" ] && [ -d "$store" ]; then rm -rf "$store"; emptied=1; echo "store emptied"; date; fi
  out=$(mktemp)
  ( . tools/one_copy.sh; WINDOWS=1 run_one 400 "$out" "$app" --resolution 1920x1080 -- title=saved window=1 timing=1 ) & job=$!
  back=""
  while kill -0 $job 2>/dev/null; do
    if [ "$(idle)" -lt 5 ]; then
      pkill -TERM -P $job; kill -TERM $job 2>/dev/null; back=1; echo "somebody is back: stopped"; date; break
    fi
    sleep 1
  done
  wait $job 2>/dev/null
  [ -n "$back" ] && continue
  took=$(awk '/first pictures of everything/ {print int($2)}' "$out")
  echo "start $try: ${took:-did not finish} ms"
  grep -E "SHADER ERROR|SCRIPT ERROR|ERROR:" "$out" | grep -v leaked | head -5
  if [ "${took:-999999}" -lt 6000 ]; then good=1; break; fi
done
find "$store" -name functions.data -exec stat -f "store now %z bytes" {} +
if [ $good = 1 ]; then echo "ready: starts are quick"; else echo "still slow to start"; fi
