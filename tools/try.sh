#!/bin/bash
# Runs the game with test options, ONE copy at a time, at most 60 frames a second and 60 seconds each.
# tools/try.sh "options" ["options" ...]     For battles use tests/test_war.gd: it needs no graphics.
cd "$(dirname "$0")/.."
. tools/one_copy.sh
bad=$(godot --headless --path . --import 2>&1 | grep -E "ERROR|  at:" | head -8)
if [ -n "$bad" ]; then echo "$bad"; exit 1; fi
for a in "$@"; do
  out=$(mktemp)
  run_one "${MOST:-60}" "$out" godot --path . --resolution "${SIZE:-960x540}" -- shot=try $a
  echo "== $a"; grep -vE "^Godot|^Metal|^$|^OpenGL|^Vulkan" "$out" | head -"${LINES_MAX:-30}"; rm "$out"
  sleep 2
done
