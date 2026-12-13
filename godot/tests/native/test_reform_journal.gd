extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const NativeGameScript = preload("res://scripts/native/native_game.gd")


static func _state(role: String = "government") -> GameState:
	var state: GameState = GameFactory.new_campaign(ContentRepository.load_all(), {"country_id": "ardenia",
		"background_id": "none", "difficulty_id": "normal", "opening_role": role, "seed": 424242})
	BudgetSim.ensure_budget_state(state)
	state.player.political_capital = 100.0
	return state


func _test_diagnosis(t) -> void:
	var state := _state()
	var signals := ReformSim.signals(state)
	for key in signals:
		t.truth(float(signals[key]) >= 0.0 and float(signals[key]) <= 1.0, "signal %s is normalized" % key)
	var ranked := ReformSim.ranked(state)
	t.equal(ranked.size(), 7, "all seven objectives are ranked")
	t.truth(float(ranked[0]["score"]) >= float(ranked[-1]["score"]), "ranking is by score")
	var before := float(ReformSim.diagnose(state, "restore_purchasing_power")["score"])
	state.country.economy.inflation += 0.10
	t.truth(float(ReformSim.diagnose(state, "restore_purchasing_power")["score"]) > before, "an inflation shock raises purchasing-power urgency")


func _test_adopt(t) -> void:
	var state := _state()
	t.truth(not ReformSim.adopt(state, "nonsense")["ok"], "unknown objective refused")
	var capital := state.player.political_capital
	t.truth(ReformSim.adopt(state, "restore_fiscal_room")["ok"], "objective adopted")
	t.equal(state.player.political_capital, capital, "adoption costs no political capital")
	t.truth(not ReformSim.adopt(state, "restore_fiscal_room")["ok"], "same objective cannot be re-adopted")
	t.truth(ReformSim.adopt(state, "secure_work_and_wages")["ok"], "objective can be replaced")
	var meta: Dictionary = state.campaign_meta["reform"]
	t.equal(meta["history"][0]["outcome"], "replaced", "replaced objective is journaled")
	MinistryGate.commit(state, "Finance", 5.0, 12)
	var snapshot := state.to_dict()
	t.truth(not ReformSim.adopt(state, "restore_fiscal_room")["ok"] and state.to_dict() == snapshot, "an overloaded Finance ministry refuses adoption atomically")
	t.truth(ReformSim.adopt(_state("opposition"), "restore_fiscal_room")["ok"], "opposition can adopt a programme")


func _test_achievement(t) -> void:
	var state := _state()
	state.country.economy.inflation = 0.20
	ReformSim.adopt(state, "restore_purchasing_power")
	t.equal(ReformSim.review(state).size(), 0, "no verdict before the minimum period")
	state.turn += ReformSim.MIN_MONTHS
	state.country.economy.inflation = 0.02
	for h in state.households.values():
		(h as HouseholdGroupState).real_income_index = 1.0
		(h as HouseholdGroupState).hardship = 0.1
	var capital := state.player.political_capital
	t.truth(ReformSim.review(state).size() == 1, "a resolved problem is reported achieved")
	t.truth(state.campaign_meta["reform"]["active"] == null, "achieved objective closes")
	t.equal(state.campaign_meta["reform"]["history"][-1]["outcome"], "achieved", "achievement is journaled")
	t.truth(state.player.political_capital > capital, "achievement rewards capital")
	var snap := NativeGameScript._build_snapshot(GameState.from_dict(state.to_dict()))
	t.truth(snap["reform"]["objectives"].size() == 7 and snap["reform"]["history"].size() == 1, "snapshot exposes the journal after a save round-trip")


func _initialize() -> void:
	var t = TestSupportScript.new()
	_test_diagnosis(t)
	_test_adopt(t)
	_test_achievement(t)
	quit(t.finish())
