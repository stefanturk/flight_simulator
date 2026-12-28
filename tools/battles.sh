#!/bin/bash
# Battles without graphics, about 10 seconds. tools/battles.sh [log]
cd "$(dirname "$0")/.."
. tools/one_copy.sh
o=$(mktemp)
run_one 60 "$o" godot --headless --path . --import
if grep -E "ERROR|  at:" "$o" | head; [ "${PIPESTATUS[0]}" = 0 ]; then rm "$o"; exit 1; fi
run_one 90 "$o" godot --headless --path . -s "tests/${TEST:-test_war}.gd" -- "$@"
grep -vE "^$|^Godot|leaked at exit|still in use at exit|at: cleanup|at: clear" "$o" | head -"${LINES_MAX:-80}"; rm "$o"
