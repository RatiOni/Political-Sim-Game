extends SceneTree

const T = preload("res://scripts/native/testing/test_support.gd")
const NativeGameScript = preload("res://scripts/native/native_game.gd")

func _initialize() -> void:
	var t := T.new()
	var game = NativeGameScript.new()
	root.add_child(game)
	var started: Dictionary = game.new_campaign({"country_id": "ardenia", "background_id": "none", "difficulty_id": "normal", "opening_role": "government", "seed": 619, "interactive_elections": true})
	t.truth(started.get("ok", false), "interactive campaign starts")
	var state: GameState = game._state
	t.truth(state.domestic.interactive_elections, "player campaign enables coalition choice")
	Elections.hold(state, false)
	var day := state.day_index
	var blocked: Dictionary = game.advance_day()
	t.truth(not blocked.get("ok", true), "unsettled election blocks time")
	t.equal(state.day_index, day, "blocked time does not change date")
	var bad: Dictionary = game.domestic_action("priority", {"bill_id": "minimum_wage_act"})
	t.truth(not bad.get("ok", true), "unsettled election blocks other domestic actions")
	var result: Dictionary = game.domestic_action("decline", {})
	t.truth(result.get("ok", false), "declining office settles the pending election")
	t.truth(state.domestic.pending_formation.is_empty(), "settlement clears pending election")
	t.truth(not state.player.in_government, "declining office leaves the player in opposition")
	t.equal(String(state.front_page.get("lead", {}).get("key", "")), "election", "the election appears in the current front page")
	t.truth(not state.monthly_news.any(func(item): return String(item.get("key", "")) == "election"), "the settled election is not carried into the following paper")
	t.truth(game.advance_day().get("ok", false), "time resumes after settlement")
	game.queue_free()
	quit(t.finish())
