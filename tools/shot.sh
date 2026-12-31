#!/bin/bash
# Test pictures, one copy at a time. Usage: tools/shot.sh "shot=a fly=low alt=20" "shot=b alt=90000"
# Stops at the first error. Runs at 60 frames a second at most; add uncapped=1 to measure frame time.
cd "$(dirname "$0")/.."
. tools/one_copy.sh
bad=$(godot --headless --path . --import 2>&1 | grep -E "SCRIPT ERROR|SHADER ERROR|Parse Error|Compile Error" | head -8)
if [ -n "$bad" ]; then echo "$bad"; exit 1; fi
for a in "$@"; do
  out=$(mktemp)
  run_one "${MOST:-60}" "$out" godot --path . --resolution 1920x1080 --quit-after 1500 -- frames=170 $a
  grep -E "^without|median|drawing|ERROR|STOPPED|  at:" "$out" | head -24; rm "$out"
  sleep 2
done
