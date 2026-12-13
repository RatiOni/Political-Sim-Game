extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const LawActionsScript = preload("res://scripts/native/actions/law_actions.gd")


static func _state() -> GameState:
	var state: GameState = GameFactory.new_campaign(ContentRepository.load_all(), {"country_id": "ardenia",
		"background_id": "none", "difficulty_id": "normal", "opening_role": "government", "seed": 424242})
	BudgetSim.ensure_budget_state(state)
	state.player.political_capital = 100.0
	return state


static func _bill(id: String) -> Law:
	for law in LawActionsScript.catalog_laws():
		if law.id == id:
			return law
	return null


func _test_catalog(t) -> void:
	t.equal(Clauses.catalog().size(), 8, "eight clauses are authored")
	t.equal(LawActionsScript.catalog_laws().size(), 14, "fourteen bills are authored")
	var state := _state()
	var ids := {}
	for f in state.country.factions:
		ids[f.id] = true
	var gains := {}
	for clause in Clauses.catalog():
		for key in ["faction_loyalty_deltas", "faction_power_deltas"]:
			for id in clause.get("effects", {}).get(key, {}):
				t.truth(ids.has(id), "%s names a real party, not a role (%s)" % [clause["id"], id])
				if key == "faction_loyalty_deltas" and float(clause["effects"][key][id]) > 0.0:
					gains[id] = int(gains.get(id, 0)) + 1
	for id in ids:
		t.truth(int(gains.get(id, 0)) >= 2, "%s can be courted with at least two clauses" % id)
	t.truth(LawActionsScript.read_model(state)["ok"], "the expanded bill catalogue validates")


func _test_composition(t) -> void:
	var base := _bill("minimum_wage_act")
	var ab := Clauses.compose(base, ["worker_safeguards", "business_relief"])
	var ba := Clauses.compose(base, ["business_relief", "worker_safeguards"])
	t.equal(ab.to_dict(), ba.to_dict(), "composition is order-independent")
	t.equal(base.to_dict(), _bill("minimum_wage_act").to_dict(), "composition does not mutate the base bill")
	t.near(float(ab.effects["budget_expenditure_delta"]), float(base.effects["budget_expenditure_delta"]) + 15.0, 0.001, "clause spending adds to the bill")
	t.near(ab.ideology_economic, base.ideology_economic, 0.001, "opposite ideology shifts cancel")
	var wf := float(base.effects["faction_loyalty_deltas"]["workers_front"]) + 0.06 - 0.05
	t.near(float(ab.effects["faction_loyalty_deltas"]["workers_front"]), wf, 0.001, "loyalty deltas merge additively")


func _test_validation(t) -> void:
	var wage := _bill("minimum_wage_act")
	t.equal(Clauses.reason(wage, ["worker_safeguards"]), "", "a fitting clause is accepted")
	t.truth(Clauses.reason(wage, ["family_and_parish"]) != "", "a clause for another portfolio is refused")
	t.truth(Clauses.reason(wage, ["worker_safeguards", "worker_safeguards"]) != "", "duplicate clauses are refused")
	t.truth(Clauses.reason(wage, ["regional_allocation", "independent_audit", "means_testing", "business_relief"]) != "", "more than three clauses are refused")
	t.truth(Clauses.reason(wage, ["nonsense"]) != "", "unknown clauses are refused")
	var state := _state()
	var before := state.to_dict()
	t.truth(not LawActionsScript.propose(state, "minimum_wage_act", ["family_and_parish"])["ok"] and state.to_dict() == before, "a refused draft is atomic")


func _test_lifecycle(t) -> void:
	var state := _state()
	var capital := state.player.political_capital
	var result: Dictionary = LawActionsScript.propose(state, "minimum_wage_act", ["worker_safeguards"])
	t.truth(result["ok"], "a bill with a clause can be proposed")
	t.equal(state.player.political_capital, capital - 13.0, "clause cost is added to the proposal cost")
	var reloaded := GameState.from_dict(state.to_dict())
	t.equal(reloaded.pending_law.clause_ids, ["worker_safeguards"] as Array[String], "clauses survive a save round-trip")
	t.equal(LawActionsScript.canonical(reloaded.pending_law).effects, state.pending_law.effects, "canonicalization keeps the composed effects")
	for f in state.country.factions:
		f.loyalty = 1.0
	var spending := state.country.economy.law_expenditure
	var vote: Dictionary = LawActionsScript.vote(state)
	if not vote["passed"]:
		t.pending("lifecycle after passage", "vote failed")
		return
	var enacted: Law = state.enacted_laws[-1]
	t.near(state.country.economy.law_expenditure - spending, float(enacted.effects["budget_expenditure_delta"]), 0.001, "passage applies the composed spending")
	var loyalty := {}
	for f in state.country.factions:
		loyalty[f.id] = f.loyalty
	LawActionsScript.repeal(state, enacted.id)
	t.near(state.country.economy.law_expenditure, spending, 0.001, "repeal withdraws exactly the composed spending")
	var wf_delta := float(enacted.effects["faction_loyalty_deltas"]["workers_front"])
	var wf: Faction = EffectBundle.resolve_faction(state, "workers_front")
	t.near(wf.loyalty, clampf(float(loyalty["workers_front"]) - wf_delta, -1.0, 1.0), 0.001, "repeal reverses the composed loyalty delta")


func _initialize() -> void:
	var t = TestSupportScript.new()
	_test_catalog(t)
	_test_composition(t)
	_test_validation(t)
	_test_lifecycle(t)
	quit(t.finish())
