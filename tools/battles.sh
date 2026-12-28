#!/bin/bash
# Battles without graphics. TEST="test_war test_net" tools/battles.sh [log]     TEST=all runs every one.
# Imports once, then runs the tests one after another (never two copies at once).
cd "$(dirname "$0")/.."
. tools/one_copy.sh
o=$(mktemp)
run_one 60 "$o" godot --headless --path . --import
if grep -E "ERROR|  at:" "$o" | head; [ "${PIPESTATUS[0]}" = 0 ]; then rm "$o"; exit 1; fi
list=${TEST:-test_war}
[ "$list" = all ] && list=$(cd tests && ls test_*.gd | sed 's/\.gd//')
for t in $list; do
  from=$SECONDS
  run_one 90 "$o" godot --headless --path . -s "tests/$t.gd" -- "$@"
  [ "$list" != "$t" ] && echo "== $t ($((SECONDS - from)) s)"
  grep -vE "^$|^Godot|leaked at exit|still in use at exit|at: cleanup|at: clear" "$o" | { [ "$list" != "$t" ] && grep -E "FAIL|PASS|ERROR|STOPPED" || cat; } | head -"${LINES_MAX:-80}"
done
rm "$o"
