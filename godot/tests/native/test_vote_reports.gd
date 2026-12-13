extends SceneTree

## A bill with 82 votes was once reported as failed,
## then passed. Every division's dispatch must agree with its own count.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const NativeGameScript = preload("res://scripts/native/native_game.gd")
const Polls = preload("res://tests/native/test_polls.gd")


func _collect(state: GameState, seen: Dictionary, out: Array) -> void:
	for n in state.monthly_news:
		var key := String(n.get("key", ""))
		if key != "vote_passed" and key != "vote_failed":
			continue
		var id := "%d|%s" % [state.turn, String(n["text"])]
		if not seen.has(id):
			seen[id] = true
			out.append({"key": key, "fields": n["fields"]})


func _test_every_dispatch_matches_its_count(t) -> void:
	var rows: Array = []
	for seed in [11, 22, 33]:
		var state := Polls._state("government", seed)
		var seen := {}
		for _m in range(36):
			Polls.ordinary_programme(state)
			_collect(state, seen, rows)
			NativeGameScript.next_month(state)
	var passed := 0
	var failed := 0
	var wrong := 0
	for r in rows:
		var f: Dictionary = r["fields"]
		var carried := int(f["vfor"]) >= int(f["threshold"])
		if carried != (r["key"] == "vote_passed"):
			wrong += 1
		if r["key"] == "vote_passed":
			passed += 1
		else:
			failed += 1
	t.truth(passed > 0, "some divisions pass (%d)" % passed)
	t.truth(failed > 0, "some divisions fail (%d)" % failed)
	t.equal(wrong, 0, "no dispatch contradicts its own count")


func _initialize() -> void:
	var t = TestSupportScript.new()
	_test_every_dispatch_matches_its_count(t)
	quit(t.finish())
