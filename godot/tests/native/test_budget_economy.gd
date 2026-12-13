extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const ContentRepositoryScript = preload("res://scripts/native/content/content_repository.gd")
const GameFactoryScript = preload("res://scripts/native/state/game_factory.gd")
const BudgetSimScript = preload("res://scripts/native/sim/budget_sim.gd")


static func _state(content: Dictionary) -> GameState:
	var state: GameState = GameFactoryScript.new_campaign(content, {"country_id": "ardenia",
		"background_id": "none", "difficulty_id": "normal", "opening_role": "contextual", "seed": 424242})
	BudgetSimScript.ensure_budget_state(state)
	return state


func _initialize() -> void:
	var t = TestSupportScript.new()
	var content := ContentRepositoryScript.load_all()

	var state := _state(content)
	var rng_before := state.rng.to_dict()
	BudgetSimScript.process_fiscal_year(state)
	EconomySim.update(state)
	t.near(state.country.economy.structural_expenditure, state.active_budget.expenditure(), 1e-6,
		"programme spending is the sum of the actual lines")
	t.near(state.country.economy.budget.expenditure,
		state.country.economy.structural_expenditure + state.country.economy.debt_service
			+ EconomySim._modifiers_sum(state, "budget_expenditure"), 1e-6, "books = lines + interest + measures")

	# A spending law reaches the lines and the books at once, and repeal undoes it.
	var econ := state.country.economy
	var spend_before := econ.budget.expenditure
	var pool_before := BudgetSimScript.pool(state, state.active_budget.level_actual)
	EffectBundle.apply(state, {"budget_expenditure_delta": 120.0}, "law", "test_law")
	t.near(econ.law_expenditure, 120.0, 1e-9, "a spending law adds to law spending, not to the lines' own total")
	t.near(econ.budget.expenditure, spend_before + 120.0, 1e-9, "and to the books at once")
	t.near(BudgetSimScript.pool(state, state.active_budget.level_actual), pool_before + 120.0, 1e-9, "and to what the lines divide")
	EffectBundle.reverse_structural(state, {"budget_expenditure_delta": 120.0})
	t.near(econ.law_expenditure, 0.0, 1e-9, "repeal takes it back")

	# More interest squeezes the lines instead of widening the deficit.
	var steady := _state(content)
	var a: float = steady.active_budget.expenditure()
	steady.country.economy.debt_service += 100.0
	steady.country.economy.budget.expenditure += 100.0
	for _i in 40:
		BudgetSimScript.monthly(steady)
	t.near(steady.active_budget.expenditure(), a - 100.0, 1.0, "100 M more interest means about 100 M less for departments")

	t.equal(state.rng.to_dict(), rng_before, "no random numbers were drawn")
	quit(t.finish())
