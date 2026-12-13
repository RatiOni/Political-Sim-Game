extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const ContentRepositoryScript = preload("res://scripts/native/content/content_repository.gd")
const GameFactoryScript = preload("res://scripts/native/state/game_factory.gd")
const BudgetActionsScript = preload("res://scripts/native/actions/budget_actions.gd")
const BudgetSimScript = preload("res://scripts/native/sim/budget_sim.gd")


static func _state(content: Dictionary, role: String = "contextual") -> GameState:
	var state: GameState = GameFactoryScript.new_campaign(content, {"country_id": "ardenia",
		"background_id": "none", "difficulty_id": "normal", "opening_role": role, "seed": 424242})
	BudgetSimScript.ensure_budget_state(state)
	return state


func _test_moving_a_line(t, content: Dictionary) -> void:
	var state := _state(content)
	var rng_before := state.rng.to_dict()
	var result := BudgetActionsScript.set_target(state, "healthcare", 0.18)
	t.truth(result.get("ok", false), "the government can move a line")
	t.near(float(state.active_budget.targets["healthcare"]), 0.18, 1e-9, "its target moves")
	t.near(float(state.active_budget.shares["healthcare"]), 0.13, 1e-9, "its actual share does not move at once")
	t.equal(int(state.campaign_meta["budget_edits"]), 1, "the edit is counted for the guide")
	t.equal(state.rng.to_dict(), rng_before, "no random numbers")
	var again := BudgetActionsScript.set_target(state, "healthcare", 0.18)
	t.truth(again.get("ok", false) and again.get("unchanged", false), "setting the same share is a quiet no-op")
	t.equal(int(state.campaign_meta["budget_edits"]), 1, "and is not counted")

	var before := state.to_dict()
	for bad in [{"id": "nope", "share": 0.1}, {"id": "police", "share": -0.1}, {"id": "police", "share": 1.5},
			{"id": "police", "share": NAN}]:
		t.truth(not BudgetActionsScript.set_target(state, bad["id"], bad["share"]).get("ok", true), "refused: %s" % [bad])
	t.equal(state.to_dict(), before, "refusals change nothing")

	BudgetActionsScript.set_lock(state, "defence", true)
	var locked_value := float(state.active_budget.targets["defence"])
	t.truth(not BudgetActionsScript.set_target(state, "defence", 0.2).get("ok", true), "a locked line cannot be moved")
	BudgetActionsScript.set_target(state, "police", 0.10)
	t.near(float(state.active_budget.targets["defence"]), locked_value, 1e-9, "and does not give way to another's move")
	t.truth(BudgetActionsScript.set_lock(state, "defence", false).get("ok", false), "it unlocks")
	BudgetActionsScript.set_target(state, "police", 0.05)
	t.truth(float(state.active_budget.targets["defence"]) != locked_value, "and gives way again once unlocked")

	var preview_state := _state(content)
	var snapshot := preview_state.to_dict()
	var preview := BudgetActionsScript.preview_target(preview_state, "education", 0.25)
	t.truth(preview.get("ok", false) and absf(float(preview["targets"]["education"]) - 0.25) < 1e-9, "a drag previews")
	t.equal(preview_state.to_dict(), snapshot, "and previewing changes nothing")

	var opposition := _state(content, "opposition")
	var opposition_before := opposition.to_dict()
	t.truth(not BudgetActionsScript.set_target(opposition, "police", 0.1).get("ok", true), "the opposition cannot move the government's budget")
	t.equal(opposition.to_dict(), opposition_before, "refused atomically")

func _test_setting_a_level(t, content: Dictionary) -> void:
	var state := _state(content)
	var level := state.active_budget.spending_level
	var actual := state.active_budget.level_actual
	var pc: float = state.player.political_capital
	var wanted := snappedf(level + 0.05, 0.01)
	var result := BudgetActionsScript.set_level(state, wanted)
	t.truth(result.get("ok", false), "the government sets a level")
	t.near(state.active_budget.spending_level, wanted, 1e-12, "it is the target at once")
	t.near(state.active_budget.level_actual, actual, 1e-12, "the money has not moved yet")
	t.near(state.player.political_capital, pc, 1e-12, "and it costs no political capital")
	BudgetSimScript.monthly(state)
	var eased := state.active_budget.level_actual
	t.truth(eased > actual and eased < wanted, "a month eases the actual level toward it (%.4f)" % eased)
	t.near(eased, BudgetSimScript.ease_toward(actual, wanted, BudgetSimScript.SNAP_LEVEL), 1e-12, "by the easing, not a vote")

	var big := _state(content)
	t.truth(BudgetActionsScript.set_level(big, level * 1.6).get("ok", false), "a large move is allowed: no per-vote cap")
	t.near(big.active_budget.spending_level, snappedf(level * 1.6, BudgetSimScript.LEVEL_STEP), 1e-9, "and lands where asked")
	var high := _state(content)
	BudgetActionsScript.set_level(high, BudgetSimScript.MAX_TOTAL_FACTOR + 1.0)
	t.near(high.active_budget.spending_level, BudgetSimScript.MAX_TOTAL_FACTOR, 1e-9, "above the range clamps to the top")
	var low := _state(content)
	BudgetActionsScript.set_level(low, 0.0)
	t.near(low.active_budget.spending_level, BudgetSimScript.MIN_TOTAL_FACTOR, 1e-9, "below it clamps to the bottom")

	var renewal := _state(content)
	var same := BudgetActionsScript.set_level(renewal, level)
	t.truth(same.get("ok", false) and same.get("unchanged", false), "today's level is a quiet no-op")
	t.equal(renewal.active_budget.spending_level, level, "exactly, not rounded to a step")

	var bad := _state(content)
	var bad_before := bad.to_dict()
	t.truth(not BudgetActionsScript.set_level(bad, NAN).get("ok", true), "a non-number is refused")
	t.equal(bad.to_dict(), bad_before, "atomically")
	var opposition := _state(content, "opposition")
	var opposition_before := opposition.to_dict()
	var refused := BudgetActionsScript.set_level(opposition, level + 0.05)
	t.equal(refused.get("error", ""), BudgetActionsScript.GOVERNMENT_ONLY, "the opposition cannot set it")
	t.equal(opposition.to_dict(), opposition_before, "refused atomically")

	var hover := _state(content)
	var hover_before := hover.to_dict()
	var preview := BudgetActionsScript.preview_level(hover, wanted)
	t.truth(preview.get("ok", false), "the level previews")
	t.near(float(preview["preview"]["level"]), wanted, 1e-12, "at the level asked")
	t.near(float(preview["preview"]["pool"]), BudgetSimScript.pool(hover, wanted), 1e-9, "with the pool it would divide")
	t.equal(hover.to_dict(), hover_before, "and previewing changes nothing")
	t.truth(not BudgetActionsScript.preview_level(opposition, wanted).get("ok", true), "the opposition gets no preview")


func _test_the_read_model(t, content: Dictionary) -> void:
	var state := _state(content)
	var before := state.to_dict()
	var model := BudgetActionsScript.read_model(state)
	t.equal(state.to_dict(), before, "reading changes nothing")
	for key in ["ok", "year", "edits", "level", "money", "lines", "interest_line", "actions", "active", "history"]:
		t.truth(model.has(key), "the model has %s" % key)
	for key in ["pending", "pending_preview", "proposal_year", "lobby_factions", "vote"]:
		t.truth(not model.has(key), "the vote-era %s is gone" % key)
	for key in ["target", "actual", "trend"]:
		t.truth(model["level"].has(key), "level has %s" % key)
	t.equal((model["lines"] as Array).size(), 12, "twelve lines")
	var share_sum := 0.0
	for line: Dictionary in model["lines"]:
		share_sum += float(line["target_share"])
		for key in ["id", "name", "body", "portfolio", "target_share", "actual_share", "target_money", "actual_money", "trend", "months_left", "locked"]:
			t.truth(line.has(key), "%s has %s" % [line["id"], key])
	t.near(share_sum, 1.0, 1e-9, "targets in the model add to 100%")
	t.near(float(model["money"]["balance"]), state.country.economy.budget.revenue - state.country.economy.budget.expenditure, 1e-9,
		"the balance is the left panel's figure")
	t.equal(model["level"]["min"], BudgetSimScript.MIN_TOTAL_FACTOR, "the level range comes from the constants")
	(model["lines"] as Array).clear()
	t.equal(BudgetActionsScript.read_model(state)["lines"].size(), 12, "the model is detached from the state")
	var settled: Dictionary = BudgetActionsScript.read_model(state)["lines"][0]
	t.equal(settled["trend"], "", "a settled line shows no arrow")
	t.equal(settled["months_left"], 0, "and no months left")
	BudgetActionsScript.set_target(state, "healthcare", 0.18)
	var moving: Dictionary = (BudgetActionsScript.read_model(state)["lines"] as Array).filter(func(l): return l["id"] == "healthcare")[0]
	t.equal(moving["trend"], "up", "a raised line shows an up arrow")
	t.truth(int(moving["months_left"]) > 0, "with months left")
	t.near(float(moving["target_money"]), 0.18 * BudgetSimScript.pool(state, state.active_budget.spending_level), 1e-6, "target money is the target share of the pool at the target level")


func _test_the_oppositions_view(t, content: Dictionary) -> void:
	var state := _state(content, "opposition")
	var before := state.to_dict()
	var model := BudgetActionsScript.read_model(state)
	t.equal(state.to_dict(), before, "reading changes nothing")
	t.equal(model["government_budget"], false, "the opposition's budget is not its own")
	t.equal((model["lines"] as Array).size(), 12, "but the government's twelve lines are shown")
	t.truth(float(model["money"]["pool"]) > 0.0, "with the money")
	t.near(float(model["level"]["target"]), state.active_budget.spending_level, 1e-12, "and the government's level")
	for action in ["set_target", "set_lock", "set_level"]:
		t.equal(model["actions"][action]["eligible"], false, "%s is not open to the opposition" % action)
		t.equal(model["actions"][action]["disabled_reason"], BudgetActionsScript.GOVERNMENT_ONLY, "and says why")
	var governing := BudgetActionsScript.read_model(_state(content))
	for action in ["set_target", "set_lock", "set_level"]:
		t.equal(governing["actions"][action]["eligible"], true, "%s is open to the government" % action)


func _initialize() -> void:
	var t = TestSupportScript.new()
	var content := ContentRepositoryScript.load_all()
	_test_moving_a_line(t, content)
	_test_setting_a_level(t, content)
	_test_the_read_model(t, content)
	_test_the_oppositions_view(t, content)
	quit(t.finish())
