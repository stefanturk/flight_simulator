# Used by the other scripts: makes sure only one copy of the game ever runs.
# Several copies at once most likely crashed the whole Mac twice on 2026-12-28 (GPU driver panic).
LOCK="${TMPDIR:-/tmp}/flight_simulator.lock"
if pgrep -xiq "godot" || pgrep -fq "Flight Simulator.app/Contents/MacOS"; then
  echo "REFUSED: the game or Godot is already running. Only one copy at a time."; exit 2
fi
if ! mkdir "$LOCK" 2>/dev/null; then
  old=$(cat "$LOCK/pid" 2>/dev/null)
  if [ -n "$old" ] && kill -0 "$old" 2>/dev/null; then echo "REFUSED: another test script is running (process $old)."; exit 2; fi
  rm -f "$LOCK/pid"
fi
echo $$ > "$LOCK/pid"
GAME_PID=""
finish() { [ -n "$GAME_PID" ] && kill "$GAME_PID" 2>/dev/null; rm -f "$LOCK/pid"; rmdir "$LOCK" 2>/dev/null; }
trap finish EXIT
trap 'exit 130' INT TERM

# run_one <seconds allowed> <output file> <command...>: waits, and stops it on an error or when time is up
run_one() {
  local most=$1 out=$2; shift 2
  "$@" > "$out" 2>&1 & GAME_PID=$!
  local ends=$((SECONDS + most))
  while kill -0 "$GAME_PID" 2>/dev/null; do
    if grep -q "ERROR" "$out"; then sleep 0.5; kill "$GAME_PID" 2>/dev/null; break; fi
    if [ $SECONDS -ge $ends ]; then echo "STOPPED after $most s" >> "$out"; kill "$GAME_PID" 2>/dev/null; break; fi
    sleep 0.3
  done
  wait "$GAME_PID" 2>/dev/null; GAME_PID=""
}
