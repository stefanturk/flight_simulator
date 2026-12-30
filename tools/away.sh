#!/bin/bash
# Takes test pictures only while nobody uses the Mac: waits for 10 minutes without mouse or keyboard, and stops the test
# at once when somebody comes back, then waits again. Usage: tools/away.sh "shot=a star=0 ..." "shot=b ..."
cd "$(dirname "$0")/.."
idle() { ioreg -c IOHIDSystem | awk '/HIDIdleTime/ {print int($NF/1000000000); exit}'; }
playing() { pgrep -xiq godot || pgrep -fq "Flight Simulator.app/Contents/MacOS"; }
for what in "$@"; do
  for try in 1 2 3; do
    while [ "$(idle)" -lt "${AWAY:-600}" ] || playing; do sleep 10; done
    WINDOWS=1 tools/shot.sh "$what" & job=$!
    back=""
    while kill -0 $job 2>/dev/null; do
      if [ "$(idle)" -lt 5 ]; then pkill -TERM -P $job; kill -TERM $job; back=1; echo "somebody is back: stopped"; break; fi
      sleep 1
    done
    wait $job
    [ -z "$back" ] && break
  done
done
echo "all pictures done"
