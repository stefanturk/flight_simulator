#!/bin/bash
# Lists slow frames of one flight. Usage: tools/hitch.sh "shot=h star=0 at=coast site=0 back=1100 alt=160 fly=level"
cd "$(dirname "$0")/.."
. tools/one_copy.sh
bad=$(godot --headless --path . --import 2>&1 | grep -E "SCRIPT ERROR|SHADER ERROR|Parse Error|Compile Error" | head -8)
if [ -n "$bad" ]; then echo "$bad"; exit 1; fi
out=$(mktemp)
load() { ioreg -r -d 1 -c IOAccelerator | grep -oE '"Device Utilization %"=[0-9]+' | head -1 | cut -d= -f2; }
echo "graphics chip already busy with other apps: $(load)% $(sleep 1; load)%"
run_one "${MOST:-45}" "$out" godot --path . --resolution 1920x1080 -- frames=400 hitch=1 $1
echo "slow frames: $(grep -c "^hitch" "$out"), over 50 ms: $(grep "^hitch" "$out" | awk '$3>50' | wc -l)"
grep -E "^hitch" "$out" | sort -t' ' -k3 -n -r | head -${SHOW_MAX:-12}
grep "^list" "$out" | sort -k5 -n -r | head -4; echo "lists over 3 ms: $(grep -c "^list" "$out")"
grep -E "median|drawing [0-9]|ERROR|STOPPED|  at:" "$out" | grep -v "leaked\|cleanup" | head -12; rm "$out"
