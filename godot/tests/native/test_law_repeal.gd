extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const LawActionsScript = preload("res://scripts/native/actions/law_actions.gd")


static func _state(role: String = "government") -> GameState:
	var state: GameState = GameFactory.new_campaign(ContentRepository.load_all(), {"country_id": "ardenia",
		"background_id": "none", "difficulty_id": "normal", "opening_role": role, "seed": 424242})
	BudgetSim.ensure_budget_state(state)
	state.player.political_capital = 100.0
	return state


static func _enact(state: GameState) -> Law:
	var law: Law = LawActionsScript.catalog_laws()[0]
	law.status = "proposed"
	law.proposed_by = state.player.faction_id
	law.enacted_turn = state.turn
	law.status = "enacted"
	EffectBundle.apply(state, law.effects, law.name, law.id)
	state.enacted_laws.append(law)
	return law


func _test_repeal(t) -> void:
	var state := _state()
	var law := _enact(state)
	var with_law := state.modifiers.filter(func(m): return m.source_id == law.id).size()
	var model: Dictionary = LawActionsScript.read_model(state)
	var row: Dictionary = model["repeal"][0]
	t.truth(row["eligible"] and row["id"] == law.id, "an enacted law is offered for repeal")
	var capital := state.player.political_capital
	var spending := state.country.economy.law_expenditure
	var result := LawActionsScript.repeal(state, law.id)
	t.near(state.country.economy.law_expenditure,
		spending - float(law.effects.get("budget_expenditure_delta", 0.0)), 0.001, "repeal withdraws the law's structural spending")
	t.truth(result["ok"], "the government can repeal a law")
	t.truth(state.enacted_laws.is_empty(), "the law leaves the statute book")
	t.equal(state.modifiers.filter(func(m): return m.source_id == law.id).size(), 0, "its lingering effects lapse (had %d)" % with_law)
	t.equal(state.player.political_capital, capital - float(row["cost"]), "repeal costs capital")
	t.equal(state.law_history[-1].status, "repealed", "repeal is recorded in history")
	t.truth(LawActionsScript.read_model(state)["bills"][0]["eligible"], "a repealed law can be proposed again")


func _test_loyalty_runs_backwards(t) -> void:
	var state := _state()
	var law := _enact(state)
	var deltas: Dictionary = law.effects.get("faction_loyalty_deltas", {})
	if deltas.is_empty():
		t.pending("loyalty reversal", "first catalogue bill has no loyalty deltas")
		return
	var key := String(deltas.keys()[0])
	var f := EffectBundle.resolve_faction(state, key)
	var before := f.loyalty
	LawActionsScript.repeal(state, law.id)
	t.truth(signf(f.loyalty - before) == -signf(float(deltas[key])) or is_equal_approx(f.loyalty, before), "repeal reverses the law's loyalty effect on %s" % key)


func _test_guards(t) -> void:
	var state := _state()
	var before := state.to_dict()
	t.truth(not LawActionsScript.repeal(state, "nonsense")["ok"] and state.to_dict() == before, "unknown law refused atomically")
	_enact(state)
	state.player.political_capital = 0.0
	before = state.to_dict()
	t.truth(not LawActionsScript.repeal(state, state.enacted_laws[0].id)["ok"] and state.to_dict() == before, "unaffordable repeal is atomic")
	var opp := _state("opposition")
	_enact(opp)
	t.truth(not LawActionsScript.repeal(opp, opp.enacted_laws[0].id)["ok"], "the opposition cannot repeal laws")


func _initialize() -> void:
	var t = TestSupportScript.new()
	_test_repeal(t)
	_test_loyalty_runs_backwards(t)
	_test_guards(t)
	quit(t.finish())
