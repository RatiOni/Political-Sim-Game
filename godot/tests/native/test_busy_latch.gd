extends SceneTree

## Review S2: an action that hits a script error must not leave NativeGame's
## in-flight latch set, while a genuinely in-flight operation still blocks.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const NativeGameScript = preload("res://scripts/native/native_game.gd")


func _initialize() -> void:
	var t = TestSupportScript.new()
	var game = NativeGameScript.new()
	game.new_campaign({"country_id": "ardenia", "background_id": "none", "difficulty_id": "normal",
		"opening_role": "contextual", "seed": 424242})
	# An action that returns no result: what a script error inside an action
	# hands back. Before the fix, assigning it to a typed Dictionary aborted
	# _guarded with the latch set; now it is a plain failed result, no error.
	var broken := func() -> Variant:
		return null
	var failed: Dictionary = game._guarded(broken, "a broken action")
	t.truth(not bool(failed.get("ok", true)), "an action with no result reports failure: %s" % failed)
	var next: Dictionary = game.set_budget_level(1.0)
	t.truth(not String(next.get("error", "")).contains("in flight"), "an action that errored does not block the next: %s" % next)
	t.truth(not game._busy, "and the latch is clear")

	game._busy = true
	game._busy_frame = Engine.get_process_frames()
	t.truth(String(game.set_budget_level(1.0).get("error", "")).contains("in flight"), "an operation in flight this frame still blocks")
	game._busy_frame = Engine.get_process_frames() - 1
	t.truth(not String(game.set_budget_level(1.0).get("error", "")).contains("in flight"), "a latch left from an earlier frame is stale")
	game.free()
	quit(t.finish())
