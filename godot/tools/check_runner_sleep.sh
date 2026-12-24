#!/usr/bin/env bash
# Checks that run_tests.sh leaves a machine sleep out of a test's time limit.
# From the repository root:  bash godot/tools/check_runner_sleep.sh [RUNNER]
# A stand-in for Godot runs one real test file. Part way through, the clock the
# runner reads jumps three hours, as it does when a machine sleeps and wakes.
#   1. A test that carries on after the jump passes, and the sleep is listed.
#   2. A test that hangs after the jump is still stopped when its own limit runs out.
# Before the fix, 1 failed with "timed out" and 2 was stopped at the jump.
set -u
RUNNER="${1:-godot/tools/run_tests.sh}"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export T

cat > "$T/fake_godot.sh" <<'EOF'
#!/usr/bin/env bash
case " $* " in *" --import "*) exit 0 ;; esac
sleep 2; touch "$T/slept"
[ -e "$T/hang" ] && sleep 60
sleep 2; echo "NATIVE TESTS: 1 passed, 0 failed"
EOF
chmod +x "$T/fake_godot.sh"

# The runner reads the time with `date +%s`; once the stand-in has "slept" it reads 3 h later.
date() {
	if [ "${1:-}" = "+%s" ]; then echo $(( $(command date +%s) + $([ -e "$T/slept" ] && echo 10800 || echo 0) ))
	else command date "$@"; fi
}
export -f date
run() { rm -f "$T/slept"; GODOT="$T/fake_godot.sh" bash "$RUNNER" -t "$1" -f 'test_scripts_compile\.gd$' -o "$T/out" 2>&1; }

fail=0
rm -f "$T/hang"
out=$(run 20)
if grep -q '^ok .*test_scripts_compile' <<< "$out" && grep -q 'the machine slept' <<< "$out"; then
	echo "ok   a sleep is not counted against the limit"
else
	echo "FAIL a sleep was counted against the limit"; echo "$out"; fail=1
fi

touch "$T/hang"; SECONDS=0
out=$(run 6); took=$SECONDS
# Two seconds before the jump plus six awake seconds after it; far short of the 60 s hang.
if grep -q 'timed out after 6s' <<< "$out" && [ "$took" -ge 8 ] && [ "$took" -lt 40 ]; then
	echo "ok   a hang after a sleep is still stopped at its limit (${took}s)"
else
	echo "FAIL a hang after a sleep was not stopped at its limit (took ${took}s)"; echo "$out"; fail=1
fi
exit $fail
