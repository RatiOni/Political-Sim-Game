#!/usr/bin/env bash
# Checks that run_tests.sh fails a run that was cut short instead of reporting "failed 0".
# From the repository root:  bash godot/tools/check_runner_counts.sh [RUNNER]
# A stand-in for Godot kills the shell that started it, as an out-of-memory kill or a
# failed fork does: that test gets no result line and xargs stops.
set -u
RUNNER="${1:-godot/tools/run_tests.sh}"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT

cat > "$T/fake_godot.sh" <<'EOF'
#!/usr/bin/env bash
case " $* " in *" --import "*) exit 0 ;; esac
kill -9 $PPID
EOF
chmod +x "$T/fake_godot.sh"

out=$(GODOT="$T/fake_godot.sh" bash "$RUNNER" -f 'test_scripts_compile\.gd$' -o "$T/out" 2>&1); rc=$?
if [ $rc -ne 0 ] && grep -q '^ran 0, failed 0, NO RESULT for 1;' <<< "$out" && grep -q '^  godot/.*test_scripts_compile\.gd$' <<< "$out"; then
	echo "ok   a test with no result fails the run and is named"
else
	echo "FAIL a test with no result was not reported (exit $rc)"; echo "$out"; exit 1
fi
