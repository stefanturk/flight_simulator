#!/bin/bash
# Test pictures. Usage: tools/shot.sh "shot=a fly=low alt=20" "shot=b alt=90000"
# Stops at the first script or shader error, and every run quits by itself.
cd "$(dirname "$0")/.."
bad=$(godot --headless --path . --import 2>&1 | grep -E "SCRIPT ERROR|SHADER ERROR|Parse Error|Compile Error" | head -8)
if [ -n "$bad" ]; then echo "$bad"; exit 1; fi
for a in "$@"; do
  godot --path . --resolution 1920x1080 --quit-after 1500 -- frames=170 $a 2>&1 | grep -E "median|ERROR|rror:|  at:" | head -8
done
