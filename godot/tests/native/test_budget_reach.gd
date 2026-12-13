extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const ContentRepositoryScript = preload("res://scripts/native/content/content_repository.gd")
const GameFactoryScript = preload("res://scripts/native/state/game_factory.gd")
const BudgetSimScript = preload("res://scripts/native/sim/budget_sim.gd")
const HouseholdsSimScript = preload("res://scripts/native/sim/households_sim.gd")
const NativeGameScript = preload("res://scripts/native/native_game.gd")

const GROUPS := ["urban_workers", "salaried_middle", "small_business", "rural_households", "pensioners", "insecure_households"]


static func _state(content: Dictionary) -> GameState:
	var state: GameState = GameFactoryScript.new_campaign(content, {"country_id": "ardenia",
		"background_id": "none", "difficulty_id": "normal", "opening_role": "contextual", "seed": 424242})
	BudgetSimScript.ensure_budget_state(state)
	MinistriesSim.simulate(state)
	HouseholdsSim.ensure_households(state)
	return state


## A copy of the opening with one line's money scaled, run for `months` of household steps.
static func _run(content: Dictionary, line_id: String, factor: float, months: int) -> GameState:
	var state := _state(content)
	if line_id != "":
		state.active_budget.allocations[line_id] = float(state.active_budget.allocations[line_id]) * factor
	for i in months:
		HouseholdsSim.simulate(state)
	return state


static func _mean(state: GameState, group_id: String, attr: String) -> float:
	var total := 0.0
	var n := 0
	for h: HouseholdGroupState in state.households.values():
		if h.group_id == group_id:
			total += float(h.get(attr))
			n += 1
	return total / maxf(1.0, float(n))


func _initialize() -> void:
	var t = TestSupportScript.new()
	var content := ContentRepositoryScript.load_all()
	var reach: Dictionary = content["catalogs"]["budget"].get("reach", {})

	# The table: nine reaching lines; none for defence or foreign affairs.
	t.equal(reach.size(), 9, "nine lines reach households")
	t.truth(not reach.has("defence") and not reach.has("foreign_affairs"), "defence and foreign affairs reach no one")
	for g in GROUPS:
		var sum := 0.0
		for id in ["healthcare", "pensions", "social_support"]:
			sum += float(reach[id][g])
		t.near(sum, 1.0, 1e-9, "welfare weights of %s sum to 1" % g)

	# The opening game is numerically unchanged: every ratio is 1 and every group sees the old aggregate.
	var opening := _state(content)
	var catalogs: Dictionary = content["catalogs"]
	for g in GROUPS:
		t.near(HouseholdsSim.group_ratio(opening, g, HouseholdsSim.WELFARE_LINES, catalogs),
			HouseholdsSim._lines_ratio(opening, HouseholdsSim.WELFARE_LINES, catalogs), 1e-9, "opening welfare ratio of %s is the old aggregate" % g)
		t.near(HouseholdsSim.local_ratio(opening, g, "", catalogs), 1.0, 1e-9, "opening local ratio of %s is 1" % g)
	t.near(HouseholdsSim.local_ratio(opening, "", "regional_development", catalogs), 1.0, 1e-9, "opening regional ratio is 1")

	var base := _run(content, "", 1.0, 24)
	var rng_before := opening.rng.to_dict()
	HouseholdsSim.simulate(opening)
	t.equal(opening.rng.to_dict(), rng_before, "household steps draw no state.rng")

	# Halving pensions hurts pensioners more than urban workers (both branches).
	var no_pensions := _run(content, "pensions", 0.5, 24)
	var pen_income := _mean(base, "pensioners", "real_income_index") - _mean(no_pensions, "pensioners", "real_income_index")
	var urb_income := _mean(base, "urban_workers", "real_income_index") - _mean(no_pensions, "urban_workers", "real_income_index")
	t.truth(pen_income > 0.0 and pen_income > urb_income, "halving pensions lowers pensioners' real income more than urban workers'")
	var pen_conf := _mean(base, "pensioners", "confidence") - _mean(no_pensions, "pensioners", "confidence")
	var urb_conf := _mean(base, "urban_workers", "confidence") - _mean(no_pensions, "urban_workers", "confidence")
	t.truth(pen_conf > 0.0 and pen_conf > urb_conf, "and their confidence more")
	var more_pensions := _run(content, "pensions", 1.5, 24)
	t.truth(_mean(more_pensions, "pensioners", "real_income_index") > _mean(base, "pensioners", "real_income_index"), "raising pensions raises pensioners' real income")

	# Halving healthcare lowers pensioners' service access more than small business'.
	var no_health := _run(content, "healthcare", 0.5, 24)
	var pen_access := _mean(base, "pensioners", "service_access") - _mean(no_health, "pensioners", "service_access")
	var biz_access := _mean(base, "small_business", "service_access") - _mean(no_health, "small_business", "service_access")
	t.truth(biz_access > 0.0 and pen_access > biz_access, "halving healthcare lowers pensioners' service access more than small business'")

	# Local works feed employment security, both ways.
	var more_roads := _run(content, "infrastructure", 1.5, 24)
	var less_roads := _run(content, "infrastructure", 0.5, 24)
	t.truth(_mean(more_roads, "rural_households", "employment_security") > _mean(base, "rural_households", "employment_security"), "raising infrastructure raises employment security")
	t.truth(_mean(less_roads, "rural_households", "employment_security") < _mean(base, "rural_households", "employment_security"), "cutting infrastructure lowers it")

	# Defence changes no household figure.
	var more_guns := _run(content, "defence", 2.0, 24)
	t.equal(more_guns.households.keys().map(func(k): return more_guns.households[k].to_dict()),
		base.households.keys().map(func(k): return base.households[k].to_dict()), "defence changes no household figure")
	# Hands-off for a year: the economy moves every ratio, but local works stay level with the rest.
	var played := _state(content)
	for i in 12:
		NativeGameScript.close_month(played)
	for g in GROUPS:
		t.near(HouseholdsSim.local_ratio(played, g, "", catalogs), 1.0, 1e-9, "hands-off local ratio of %s stays 1" % g)
	quit(t.finish())
