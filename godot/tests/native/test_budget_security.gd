extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const ContentRepositoryScript = preload("res://scripts/native/content/content_repository.gd")
const GameFactoryScript = preload("res://scripts/native/state/game_factory.gd")
const BudgetSimScript = preload("res://scripts/native/sim/budget_sim.gd")
const NativeGameScript = preload("res://scripts/native/native_game.gd")


static func _state(content: Dictionary) -> GameState:
	var state: GameState = GameFactoryScript.new_campaign(content, {"country_id": "ardenia",
		"background_id": "none", "difficulty_id": "normal", "opening_role": "contextual", "seed": 424242})
	BudgetSimScript.ensure_budget_state(state)
	RegionsSim.ensure_region_states(state)
	return state


## A copy of the opening with the police and courts money scaled, run for a year of regions.
static func _year(content: Dictionary, factor: float) -> float:
	var state := _state(content)
	for id in ["police", "courts"]:
		state.active_budget.allocations[id] = float(state.active_budget.allocations[id]) * factor
	for i in 12:
		RegionsSim.simulate(state)
	var total := 0.0
	for r: RegionState in state.regions.values():
		total += r.pressure
	return total / float(state.regions.size())


func _initialize() -> void:
	var t = TestSupportScript.new()
	var content := ContentRepositoryScript.load_all()

	var opening := _state(content)
	t.near(BudgetEffects.security_ratio(opening), 1.0, 1e-9, "at the opening the security ratio is 1")
	t.equal(BudgetEffects.security_pressure(opening), 0.0, "and adds no pressure")
	var rng_state := opening.rng.to_dict()
	RegionsSim.simulate(opening)
	t.equal(opening.rng.to_dict(), rng_state, "no state.rng draw")

	var played := _state(content)
	for i in 12:
		NativeGameScript.close_month(played)
	t.near(BudgetEffects.security_ratio(played), 1.0, 1e-9, "hands-off for a year it stays 1")

	var base := _year(content, 1.0)
	t.truth(_year(content, 0.5) > base, "halving police and courts raises mean regional pressure after 12 months")
	t.truth(_year(content, 1.5) < base, "raising them lowers it")

	var thin := _state(content)
	for id in ["police", "courts"]:
		thin.active_budget.allocations[id] = 0.0
	t.truth(BudgetEffects.security_pressure(thin) <= BudgetEffects.SECURITY_CAP + 1e-12, "the term is capped")
	t.truth(BudgetEffects.security_pressure(thin) > 0.0, "but a gutted force still adds pressure")
	quit(t.finish())
