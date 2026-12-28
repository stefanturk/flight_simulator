#!/bin/bash
# Runs the game with test options and stops at the first error. tools/try.sh "options" ["options" ...]
# Several option sets run at the same time: only for checks that do not measure frame time.
cd "$(dirname "$0")/.."
bad=$(godot --headless --path . --import 2>&1 | grep -E "ERROR|  at:" | head -8)
if [ -n "$bad" ]; then echo "$bad"; exit 1; fi
one() {
  out=$(mktemp)
  godot --path . --resolution ${SIZE:-960x540} --quit-after 9000 -- shot=try $1 > "$out" 2>&1 & pid=$!
  while kill -0 $pid 2>/dev/null; do
    if grep -q "ERROR" "$out"; then sleep 0.3; kill $pid 2>/dev/null; break; fi
    sleep 0.3
  done
  echo "== $1"; grep -vE "^Godot|^Metal|^$|^OpenGL|^Vulkan" "$out" | head -${LINES_MAX:-30}; rm "$out"
}
for a in "$@"; do one "$a" & done; wait
