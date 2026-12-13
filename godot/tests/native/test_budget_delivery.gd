extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const ContentRepositoryScript = preload("res://scripts/native/content/content_repository.gd")
const GameFactoryScript = preload("res://scripts/native/state/game_factory.gd")
const BudgetSimScript = preload("res://scripts/native/sim/budget_sim.gd")


static func _state(content: Dictionary) -> GameState:
	var state: GameState = GameFactoryScript.new_campaign(content, {"country_id": "ardenia",
		"background_id": "none", "difficulty_id": "normal", "opening_role": "contextual", "seed": 424242})
	BudgetSimScript.ensure_budget_state(state)
	MinistriesSim.simulate(state)
	HouseholdsSim.ensure_households(state)
	return state


func _initialize() -> void:
	var t = TestSupportScript.new()
	var content := ContentRepositoryScript.load_all()
	var state := _state(content)

	# Ministries follow the actual funding, summed over their lines.
	var b := state.active_budget
	t.near(MinistriesSim.portfolio_funding(state, "Justice"), float(b.allocations["courts"]) + float(b.allocations["police"]), 1e-9, "Justice is courts plus police")
	t.near(MinistriesSim.portfolio_funding(state, "Economy"),
		float(b.allocations["infrastructure"]) + float(b.allocations["industry_and_jobs"]) + float(b.allocations["regional_development"]), 1e-9,
		"Economy is infrastructure, industry and regional development")
	t.near(MinistriesSim.portfolio_funding(state, "Finance"),
		float(b.allocations["education"]) + float(b.allocations["healthcare"]) + float(b.allocations["pensions"]) + float(b.allocations["social_support"]), 1e-9,
		"Finance is education and the three people lines")
	var funding_before := MinistriesSim.portfolio_funding(state, "Defense")
	b.allocations["defence"] = float(b.allocations["defence"]) * 0.5
	t.near(MinistriesSim.portfolio_funding(state, "Defense"), funding_before * 0.5, 1e-9, "halving defence halves the Defense ministry's money")
	t.truth(not (MinistriesSim.workload_breakdown(state, "Finance") as Dictionary).has("emergency budget rules"), "no emergency workload any more")

	# Households follow the people lines, and only those.
	var base := _state(content)
	var welfare := HouseholdsSim.welfare_delivery(base)
	var education := HouseholdsSim.education_delivery(base)
	for id in ["healthcare", "pensions", "social_support"]:
		base.active_budget.allocations[id] = float(base.active_budget.allocations[id]) * 0.5
	t.truth(HouseholdsSim.welfare_delivery(base) < welfare * 0.6, "halving the three people lines halves welfare delivery")
	t.near(HouseholdsSim.education_delivery(base), education, 1e-9, "and leaves education alone")
	var more_defence := _state(content)
	more_defence.active_budget.allocations["defence"] = float(more_defence.active_budget.allocations["defence"]) * 2.0
	t.near(HouseholdsSim.welfare_delivery(more_defence), welfare, 1e-9, "defence spending reaches no household directly")

	# At the opening the two deliveries are what the old envelopes gave.
	var norm := state.country.economy.expected_primary_spending()
	var admin: float = 0.4 * state.ministries["Finance"].delivery + 0.6 * state.ministries["Interior"].delivery
	t.near(HouseholdsSim.welfare_delivery(state), clampf(
		_ratio(state, ["healthcare", "pensions", "social_support"], 0.29, norm) * admin, 0.10, 1.25), 1e-6,
		"welfare delivery is the people lines against their old combined norm")
	quit(t.finish())


static func _ratio(state: GameState, ids: Array, norm_share: float, norm_total: float) -> float:
	var actual := 0.0
	for id in ids:
		actual += float(state.active_budget.allocations[id])
	return clampf(actual / maxf(1.0, norm_total * norm_share), HouseholdsSim.ENVELOPE_RATIO_MIN, HouseholdsSim.ENVELOPE_RATIO_MAX)
