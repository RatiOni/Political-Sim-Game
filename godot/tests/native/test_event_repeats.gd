extends SceneTree

## Regression: "the same issues for 3 years".

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const Polls = preload("res://tests/native/test_polls.gd")


func _test_ordinary_story_waits_out_the_floor(t) -> void:
	var state := Polls._state("government", 11)
	state.turn = 100
	var event := EventsSim.event_by_id("bumper_harvest")
	state.event_fire_history["bumper_harvest"] = state.turn - EventsSim.REPEAT_FLOOR_MONTHS + 1
	t.truth(not EventsSim._eligible(state, event), "a story fired inside the floor stays away")
	state.event_fire_history["bumper_harvest"] = state.turn - EventsSim.REPEAT_FLOOR_MONTHS
	t.truth(EventsSim._eligible(state, event), "a story past the floor may return")


func _test_one_off_story_never_returns(t) -> void:
	var state := Polls._state("government", 11)
	state.turn = 100
	var event := EventsSim.event_by_id("faith_and_state")
	t.truth(EventsSim._eligible(state, event), "a one-off story can happen once")
	state.event_fire_history["faith_and_state"] = 0
	t.truth(not EventsSim._eligible(state, event), "and not again, however long after")


func _initialize() -> void:
	var t = TestSupportScript.new()
	_test_ordinary_story_waits_out_the_floor(t)
	_test_one_off_story_never_returns(t)
	quit(t.finish())
