#!/usr/bin/env bash
# The project's one test gate. Run from the repository root:
#   bash godot/tools/run_tests.sh            # every test except the long simulations
#   bash godot/tools/run_tests.sh --long     # only the long simulations
#   bash godot/tools/run_tests.sh --all      # both
#   options: -j N (parallel Godots, default 1), -o DIR (logs), -t SECS (per-test limit),
#            -f REGEX (only test paths matching it)
# The limit is time awake: while the machine sleeps a test stands still, so that
# time is left out (and listed at the end). godot/tools/check_runner_sleep.sh checks it.
# A test fails on a non-zero exit, a timeout, "SCRIPT ERROR" / "Parse Error",
# an engine "ERROR:" nobody raised on purpose, no summary line, or a summary
# with nothing passed. APPDATA points at a scratch folder so no run
# touches the player's settings or saves. Exit status is 1 if anything failed.
set -u
GODOT="${GODOT:-godot}"
MODE=short JOBS=1 LIMIT=600 OUT="" ONLY=""
while [ $# -gt 0 ]; do
	case "$1" in
		--long) MODE=long ;; --all) MODE=all ;;
		-j) JOBS="$2"; shift ;; -o) OUT="$2"; shift ;; -t) LIMIT="$2"; shift ;; -f) ONLY="$2"; shift ;;
		*) echo "unknown option $1" >&2; exit 2 ;;
	esac
	shift
done
cd "$(git rev-parse --show-toplevel)" || exit 2
OUT="${OUT:-$(mktemp -d)}"; mkdir -p "$OUT/appdata"; : > "$OUT/results.txt"; : > "$OUT/sleeps.txt"
APPDATA="$(cygpath -w "$OUT/appdata" 2>/dev/null || echo "$OUT/appdata")"
LOCALAPPDATA="$APPDATA"
# Each test watches the runner and whatever started it: stopping a background
# run kills only its shell, and the runner and its Godot used to carry on alone.
RUNNER_PID=$$ RUNNER_PARENT=$PPID
export GODOT LIMIT OUT APPDATA LOCALAPPDATA RUNNER_PID RUNNER_PARENT

# Simulations that take minutes each; run with --long or --all.
LONG="test_beat_pacing|test_election_steady|test_election_strong|test_election_austerity|test_foreign_situation_journeys|test_polls|test_long_play_soak|test_budget_outcomes"

all_tests() {
	find godot/tests godot/scripts/tests -path godot/tests/scratch -prune -o \
		\( -name 'test_*.gd' -o -name '*_test.gd' -o -name 'run_contract_tests.gd' \) -print | sort
}
case "$MODE" in
	short) LIST=$(all_tests | grep -Ev "/($LONG)\.gd$") ;;
	long) LIST=$(all_tests | grep -E "/($LONG)\.gd$") ;;
	all) LIST=$(all_tests) ;;
esac
[ -n "$ONLY" ] && LIST=$(echo "$LIST" | grep -E "$ONLY")

kill_tree() {
	local winpid
	winpid=$(cat "/proc/$1/winpid" 2>/dev/null)
	if [ -n "$winpid" ]; then taskkill //F //T //PID "$winpid" > /dev/null 2>&1; fi
	kill -9 "$1" 2>/dev/null
}
export -f kill_tree

run_one() {
	local f="$1" log="$OUT/$(echo "$1" | tr '/' '_').log" start rc why=""
	# Its own user data: 41 files use user://, and parallel tests would share it.
	mkdir -p "$log.appdata"; export APPDATA="$(cygpath -w "$log.appdata")" LOCALAPPDATA="$(cygpath -w "$log.appdata")"
	start=$(date +%s)
	"$GODOT" --headless --path godot --script "res://${f#godot/}" > "$log" 2>&1 &
	local pid=$! errat=0 now last=$start gap
	# Kill the whole tree (the console wrapper starts a second Godot) when the
	# limit passes, 5 s after a script error (a test that errors before quit()
	# would otherwise hang to the limit), or when this runner is interrupted.
	trap 'kill_tree '"$pid"'; exit 130' INT TERM HUP
	rc=""
	while kill -0 "$pid" 2>/dev/null; do
		sleep 1; now=$(date +%s)
		# The polls are a second apart. A far longer gap is the machine asleep: the
		# test stood still while the clock ran, so that time is not spent against it.
		if [ $(( now - last )) -gt 10 ]; then
			gap=$(( now - last - 1 )); start=$(( start + gap ))
			[ "$errat" -ne 0 ] && errat=$(( errat + gap ))
			echo "$f: the machine slept ${gap}s" >> "$OUT/sleeps.txt"
		fi
		last=$now
		if ! kill -0 "$RUNNER_PID" 2>/dev/null || ! kill -0 "$RUNNER_PARENT" 2>/dev/null; then
			kill_tree "$pid"; kill -9 "$RUNNER_PID" 2>/dev/null; exit 130
		fi
		if [ "$errat" -eq 0 ] && grep -qE 'SCRIPT ERROR|Parse Error' "$log"; then errat=$now; fi
		if [ $(( now - start )) -ge "$LIMIT" ]; then kill_tree "$pid"; rc=124; break; fi
		if [ "$errat" -ne 0 ] && [ $(( now - errat )) -ge 5 ]; then kill_tree "$pid"; rc=125; break; fi
	done
	[ -z "$rc" ] && { wait "$pid"; rc=$?; }
	trap - INT TERM HUP
	# Summary lines. Four files still print their own (fix plan C2); drop a
	# pattern here once its file prints the NATIVE TESTS line.
	local ok='^NATIVE TESTS: [1-9][0-9]* passed, 0 failed'
	case "$f" in
		*/test_ambience.gd) ok='^AMBIENCE: [0-9]+ assertions / 0 FAIL' ;;
		*/test_ui_sfx.gd) ok='^UI SFX: [0-9]+ assertions / 0 FAIL' ;;
		*/test_flags.gd) ok='^[0-9]+ passed, 0 failed' ;;
		*/vertical_slice_test.gd) ok='^PASS: menu drives GameFlow' ;;
	esac
	if [ $rc -eq 124 ]; then why="timed out after ${LIMIT}s"
	elif [ $rc -eq 125 ]; then why="script error (stopped)"
	elif [ $rc -ne 0 ]; then why="exit $rc"
	elif grep -qE 'SCRIPT ERROR|Parse Error' "$log"; then why="script error"
	# Godot exits 0 after engine errors too (a value dropped from a typed array, a
	# missing resource). push_error and get_var are how tests feed it bad data.
	elif awk '/^ERROR:/ { m = $0; if ((getline at) > 0 && at !~ /at: (push_error|get_var) / && m !~ /leaked at exit|still in use at exit/) bad = 1 } END { exit !bad }' "$log"; then why="engine error"
	elif ! grep -qE "$ok" "$log"; then why="no summary line"
	fi
	local secs=$(( $(date +%s) - start ))
	if [ -n "$why" ]; then
		printf 'FAIL %4ss %s (%s)\n' "$secs" "$f" "$why" >> "$OUT/results.txt"
		grep -E 'FAIL|SCRIPT ERROR|Parse Error|^ERROR:' "$log" | head -3 | sed 's/^/     /' >> "$OUT/results.txt"
	else
		printf 'ok   %4ss %s\n' "$secs" "$f" >> "$OUT/results.txt"
	fi
}
export -f run_one

"$GODOT" --headless --path godot --import > "$OUT/import.log" 2>&1
echo "$LIST" | xargs -P "$JOBS" -I{} bash -c 'run_one "$1"' _ {}

sort -k3 "$OUT/results.txt"
[ -s "$OUT/sleeps.txt" ] && { echo "not counted against any limit (timings in these tests are not valid):"; sed 's/^/  /' "$OUT/sleeps.txt"; }
# A run cut short (out of memory, a failed fork) leaves tests with no line at all,
# so count the lines written, not the tests planned.
planned=$(grep -c . <<< "$LIST"); ran=$(grep -cE '^(ok|FAIL) ' "$OUT/results.txt"); failed=$(grep -c '^FAIL' "$OUT/results.txt")
missing=$(( planned - ran )); note=""
if [ "$missing" -ne 0 ]; then
	note=", NO RESULT for $missing"
	echo "no result (the run was cut short):"
	comm -23 <(sort <<< "$LIST") <(awk '/^(ok|FAIL) /{print $3}' "$OUT/results.txt" | sort) | sed 's/^/  /'
fi
echo "ran $ran, failed $failed$note; logs in $OUT"
[ "$planned" -gt 0 ] && [ "$missing" -eq 0 ] && [ "$failed" -eq 0 ]
