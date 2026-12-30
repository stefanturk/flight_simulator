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
# Test windows stay off the screen, silent, and never take the keyboard. SHOW=1 lets you see and hear one.
QUIET="$PWD/.godot/quiet.dylib"
if [ -z "$SHOW" ] && [ tools/quiet.m -nt "$QUIET" ]; then
  mkdir -p .godot; clang -dynamiclib -fobjc-arc -framework Cocoa -framework ApplicationServices -Wno-deprecated-declarations -o "$QUIET" tools/quiet.m || echo "no quiet.dylib: the test window will take the keyboard"
fi
[ -n "$SHOW" ] && QUIET=""
GAME_PID=""
finish() { [ -n "$GAME_PID" ] && kill "$GAME_PID" 2>/dev/null; rm -f "$LOCK/pid"; rmdir "$LOCK" 2>/dev/null; }
trap finish EXIT
trap 'exit 130' INT TERM

# run_one <seconds allowed> <output file> <command...>: waits, and stops it on an error or when time is up
run_one() {
  local most=$1 out=$2; shift 2
  # Windows meant to be hidden were seen on 2026-12-29: nothing that draws may start unless WINDOWS=1 (only when Stefan agrees)
  if [ -z "$WINDOWS" ] && [[ " $* " != *" --headless "* ]]; then echo "REFUSED: this would open a window (WINDOWS=1 allows it)" | tee "$out"; return 1; fi
  if [ "$1" = godot ] && [ -f "$QUIET" ]; then
    shift; DYLD_INSERT_LIBRARIES="$QUIET" "$(which godot)" --audio-driver Dummy --position 9000,9000 "$@" > "$out" 2>&1 & GAME_PID=$!
  elif [ -f "$QUIET" ] && [[ "$1" == *"Flight Simulator.app"* ]]; then
    DYLD_INSERT_LIBRARIES="$QUIET" "$@" --audio-driver Dummy --position 9000,9000 > "$out" 2>&1 & GAME_PID=$!
  else
    "$@" > "$out" 2>&1 & GAME_PID=$!
  fi
  local ends=$((SECONDS + most))
  while kill -0 "$GAME_PID" 2>/dev/null; do
    # messages about things left over at exit are harmless, and stopping there would lose the result
    if grep "ERROR" "$out" | grep -qvE "at exit|leaked|Parse JSON"; then sleep 0.5; kill "$GAME_PID" 2>/dev/null; break; fi
    if [ $SECONDS -ge $ends ]; then echo "STOPPED after $most s" >> "$out"; kill "$GAME_PID" 2>/dev/null; break; fi
    sleep 0.3
  done
  wait "$GAME_PID" 2>/dev/null; GAME_PID=""
}
