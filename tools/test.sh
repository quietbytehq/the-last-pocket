#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
test_dir=$(mktemp -d)
trap 'rm -rf "$test_dir"' EXIT HUP INT TERM
export XDG_CONFIG_HOME="$test_dir/config"
XDG_DATA_HOME="$test_dir/import" "${GODOT:-godot}" --headless --editor --path . --import --quit > "$test_dir/import.log" 2>&1
cat "$test_dir/import.log"
if grep -Eq "SCRIPT ERROR|Parse Error|Compile Error" "$test_dir/import.log"; then exit 1; fi
for test_file in tests/test_*.gd; do
  test_name=$(basename "$test_file" .gd)
  test_status=0
  XDG_DATA_HOME="$test_dir/$test_name" timeout 180s "${GODOT:-godot}" --headless --path . --script "$test_file" > "$test_dir/$test_name.log" 2>&1 || test_status=$?
  cat "$test_dir/$test_name.log"
  if [ "$test_status" -ne 0 ] || grep -Eq "SCRIPT ERROR|Parse Error|Compile Error" "$test_dir/$test_name.log"; then exit 1; fi
done
