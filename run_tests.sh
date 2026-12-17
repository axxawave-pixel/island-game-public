#!/bin/sh
# Runs every rules test in Godot without a window. Fails on any FAIL line or any script error,
# because GDScript can't catch an error inside a test.
# Usage: GODOT=/path/to/godot ./run_tests.sh
GODOT="${GODOT:-godot}"
cd "$(dirname "$0")"
"$GODOT" --headless --path . --import >/dev/null 2>&1
"$GODOT" --headless --path . -s res://tests/run_all.gd 2>&1 | tee test_log.txt
"$GODOT" --headless --path . --fixed-fps 120 -s res://tests/play_first_fight.gd 2>&1 | tee -a test_log.txt
"$GODOT" --headless --path . --fixed-fps 120 -s res://tests/settings_test.gd 2>&1 | tee -a test_log.txt
"$GODOT" --headless --path . --fixed-fps 120 -s res://tests/hero_look_test.gd 2>&1 | tee -a test_log.txt
"$GODOT" --headless --path . --fixed-fps 120 -s res://tests/island_test.gd 2>&1 | tee -a test_log.txt
"$GODOT" --headless --path . --fixed-fps 120 -s res://tests/play_mobs.gd 2>&1 | tee -a test_log.txt
if grep -q -E "^FAIL|SCRIPT ERROR|Parse Error" test_log.txt; then echo "TESTS FAILED"; exit 1; fi
echo "ALL TESTS PASSED"
