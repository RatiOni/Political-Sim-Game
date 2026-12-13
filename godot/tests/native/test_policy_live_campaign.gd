extends SceneTree

const T = preload("res://scripts/native/testing/test_support.gd")
const NativeGameScript = preload("res://scripts/native/native_game.gd")
const PolicyFixtures = preload("res://tests/native/test_policy_consequences.gd")

func _initialize() -> void:
	var t := T.new()
	var control: GameState = PolicyFixtures._state()
	var enacted: GameState = PolicyFixtures._state()
	PolicyFixtures._strength(control, 1.0)
	PolicyFixtures._strength(enacted, 1.0)
	enacted.player.political_capital = 100.0
	var proposed := LawActions.propose(enacted, "minimum_wage_act")
	t.truth(proposed.get("ok", false), "policy campaign proposes the real minimum wage bill")
	var vote := LawActions.vote(enacted)
	t.truth(vote.get("passed", false), "policy campaign passes the real minimum wage bill")
	for month in 144:
		NativeGameScript.close_month(control)
		NativeGameScript.close_month(enacted)
	var h: HouseholdGroupState = enacted.households["vashtera:urban_workers"]
	t.truth(is_finite(h.nominal_income_index) and h.nominal_income_index >= 0.45 and h.nominal_income_index <= 2.5, "twelve-year enacted household income remains finite and bounded")
	t.truth(StateValidator.validate(control).is_empty(), "twelve-year control remains valid")
	var errors := StateValidator.validate(enacted)
	t.truth(errors.is_empty(), "twelve-year policy campaign remains valid: %s" % str(errors))
	t.truth(enacted.election_history.size() >= 3 and control.election_history.size() >= 3, "both campaigns reach three elections")
	quit(t.finish())
