#!/bin/bash
# A robot plays a new career, hidden and silent, with a save of its own, and lists all that a player would read.
# Usage: tools/play.sh [seconds, 60] [more=1]     more=1 goes on where the last robot stopped. See src/playtest.gd
cd "$(dirname "$0")/.."
. tools/one_copy.sh
o=$(mktemp)
run_one 60 "$o" godot --headless --path . --import
if grep -E "SCRIPT|Parse" -A2 "$o" | head -12 | grep .; then rm "$o"; exit 1; fi
run_one $((${1:-60} + 40)) "$o" godot --path . --resolution 1920x1080 -- life=${1:-60} at=coast weather=fair $2 $3
grep -aE "SCRIPT|^ERROR|STOPPED|^ *[0-9.]+ min|   at |^END" "$o" | grep -v "at exit" | cut -c1-240
rm "$o"
