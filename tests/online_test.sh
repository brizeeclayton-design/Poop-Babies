#!/bin/sh
# Needs a room server running: cd server && npx wrangler dev --port 8787
# Usage: GODOT=/path/to/godot tests/online_test.sh [stage 0-2]
code=$(mktemp -u)
for role in host Amy Bob; do
  timeout 60 "${GODOT:-godot}" --headless --path "$(dirname "$0")/.." res://tests/online_test.tscn -- \
    --server=ws://localhost:8787 --role=$role --code="$code" --stage="${1:-2}" 2>&1 | grep -vE '^$|Godot Engine|ObjectDB|cleanup|clear|in use' &
done
wait
