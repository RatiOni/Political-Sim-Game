extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const ContentRepositoryScript = preload("res://scripts/native/content/content_repository.gd")
const GameFactoryScript = preload("res://scripts/native/state/game_factory.gd")
const BudgetSimScript = preload("res://scripts/native/sim/budget_sim.gd")


func _initialize() -> void:
	var t = TestSupportScript.new()
	var content := ContentRepositoryScript.load_all()
	var state: GameState = GameFactoryScript.new_campaign(content, {"country_id": "ardenia",
		"background_id": "none", "difficulty_id": "normal", "opening_role": "opposition", "seed": 424242})
	BudgetSimScript.ensure_budget_state(state)
	t.truth(not state.player.in_government, "the player starts in opposition")
	var rng_before := state.rng.to_dict()
	var start := BudgetSimScript.start_shares()
	for ruling in state.country.factions:
		if ruling.id != state.ruling_faction_id:
			continue
		for economic in [0.5, -0.5, 0.0]:
			ruling.ideology.economic = economic
			ruling.ideology.social = -0.5
			var targets := BudgetSimScript.ai_targets(state)
			var total := 0.0
			for v in targets.values():
				total += float(v)
			t.near(total, 1.0, 1e-9, "the AI split adds to 100%% (economic %.1f)" % economic)
			for id in targets:
				t.truth(absf(float(targets[id]) - float(start[id])) <= 0.05, "%s stays within 5 points of the split it inherited" % id)
			if economic > 0.0:
				t.truth(float(targets["healthcare"]) < float(start["healthcare"]), "a market government trims healthcare")
			elif economic < 0.0:
				t.truth(float(targets["healthcare"]) > float(start["healthcare"]), "a left government feeds healthcare")
			else:
				t.near(float(targets["healthcare"]), float(start["healthcare"]), 1e-9, "a centrist government leaves it")
	# Tilting twice does not compound.
	for ruling in state.country.factions:
		if ruling.id == state.ruling_faction_id:
			ruling.ideology.economic = 0.5
	BudgetSimScript.enact_ai_budget(state)
	var once := state.active_budget.targets.duplicate()
	BudgetSimScript.enact_ai_budget(state)
	t.equal(state.active_budget.targets, once, "a second tilt reads the same inherited split")
	t.equal(state.active_budget.source, "government_ai", "and the budget says whose it is")
	# It never fails a vote and never costs the player anything.
	var approval: float = state.player.approval
	state.month = 1
	state.year += 1
	BudgetSimScript.process_fiscal_year(state)
	t.near(state.player.approval, approval, 1e-12, "the opposition player is not punished for the government's budget")
	t.equal(state.rng.to_dict(), rng_before, "no random numbers")
	quit(t.finish())
