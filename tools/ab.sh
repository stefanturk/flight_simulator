#!/bin/bash
# Is a part worth its cost? One flight, with and without it every other second.
# Usage: tools/ab.sh strips "star=0 at=coast site=0 back=3000 alt=160 fly=level"
cd "$(dirname "$0")/.."
. tools/one_copy.sh
bad=$(godot --headless --path . --import 2>&1 | grep -E "SCRIPT ERROR|SHADER ERROR|Parse Error|Compile Error" | head -8)
if [ -n "$bad" ]; then echo "$bad"; exit 1; fi
out=$(mktemp)
run_one "${MOST:-50}" "$out" godot --path . --resolution 1920x1080 -- shot=ab frames=${FRAMES:-900} ab=$1 $2
grep -E "^ab|ERROR|STOPPED|  at:" "$out" | grep -v "leaked\|cleanup" | head -12; rm "$out"
