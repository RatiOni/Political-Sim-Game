extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const NativeGameScript = preload("res://scripts/native/native_game.gd")
const LawActionsScript = preload("res://scripts/native/actions/law_actions.gd")
const BILL := "infrastructure_investment_act"


static func _game() -> Variant:
	var game = NativeGameScript.new()
	game.new_campaign({"country_id": "ardenia", "background_id": "none", "difficulty_id": "normal",
		"opening_role": "government", "seed": 424242})
	game._state.player.political_capital = 100.0
	return game


func _test_the_vote_waits_one_to_two_weeks(t) -> void:
	var delay: int = LawActionsScript.vote_delay_days(BILL)
	t.truth(delay >= 7 and delay <= 14, "the delay is one to two weeks (%d days)" % delay)
	var game = _game()
	var tabled_day: int = game._state.day_index
	t.truth(game.propose_law(BILL).get("ok", false), "the bill is tabled")
	var pending: Dictionary = game.snapshot()["legislation"]["pending"]
	t.equal(int(pending["vote_day_index"]), tabled_day + delay, "the snapshot shows the vote day")
	var early: Dictionary = game.call_law_vote()
	t.truth(not early.get("ok", true) and String(early["error"]).contains("vote is set for"), "it cannot be called early: %s" % early.get("error", ""))
	var voted_on := -1
	var votes := 0
	for i in 20:
		var r: Dictionary = game.advance_day()
		if r.has("vote"):
			votes += 1
			voted_on = game._state.day_index
	t.equal(votes, 1, "the vote is held exactly once")
	t.equal(voted_on, tabled_day + delay, "on its day, not before")
	t.truth(game.snapshot()["legislation"]["pending"] == null, "and the bill leaves the order paper")
	game.free()


func _test_partners_speak_after_a_week(t) -> void:
	var game = _game()
	var tabled_day: int = game._state.day_index
	game.propose_law(BILL)
	var before := (game._state.campaign_meta.get("reactions", []) as Array).size()
	for i in 6:
		game.advance_day()
	t.equal((game._state.campaign_meta.get("reactions", []) as Array).size(), before, "no verdicts in the first week")
	game.advance_day()
	var verdicts: Array = game.snapshot()["legislation"]["pending"]["partner_verdicts"]
	t.truth(game._state.day_index == tabled_day + 7 and not verdicts.is_empty(), "partners give their verdict a week after tabling")
	t.truth(verdicts.all(func(v): return v["stance"] in ["support", "oppose"]), "each verdict is support or oppose")
	game.free()


func _test_withdrawal_cancels_the_vote(t) -> void:
	var game = _game()
	game.propose_law(BILL)
	t.truth(game.withdraw_law().get("ok", false), "the bill is withdrawn")
	var votes := 0
	for i in 20:
		if game.advance_day().has("vote"):
			votes += 1
	t.equal(votes, 0, "and no vote is held")
	game.free()


func _test_the_schedule_survives_a_save(t) -> void:
	var game = _game()
	game.propose_law(BILL)
	var copy := GameState.from_dict(game._state.to_dict())
	t.equal(copy.campaign_meta["agenda"], game._state.campaign_meta["agenda"], "a pending vote round-trips through a save")
	game.free()


func _initialize() -> void:
	var t = TestSupportScript.new()
	_test_the_vote_waits_one_to_two_weeks(t)
	_test_partners_speak_after_a_week(t)
	_test_withdrawal_cancels_the_vote(t)
	_test_the_schedule_survives_a_save(t)
	quit(t.finish())
