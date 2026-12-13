extends SceneTree

## Review S5: out of office, every term of approval reads the government's
## record from the other side. A worse economy helps the opposition, just as
## worse household mood and services already do; in office it hurts.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")


static func _state(role: String) -> GameState:
	var state: GameState = GameFactory.new_campaign(ContentRepository.load_all(), {"country_id": "ardenia",
		"background_id": "none", "difficulty_id": "normal", "opening_role": role, "seed": 424242})
	BudgetSim.ensure_budget_state(state)
	return state


static func _economy_term(role: String, unemployment: float) -> float:
	var s := _state(role)
	s.country.economy.unemployment = unemployment
	return float(StabilitySim.approval_breakdown(s)["The economy"])


func _initialize() -> void:
	var t = TestSupportScript.new()
	var gov_good := _economy_term("government", 0.05)
	var gov_bad := _economy_term("government", 0.20)
	t.truth(gov_bad < gov_good, "in office, more jobless lowers approval (%.4f < %.4f)" % [gov_bad, gov_good])
	var opp_good := _economy_term("opposition", 0.05)
	var opp_bad := _economy_term("opposition", 0.20)
	t.truth(opp_bad > opp_good, "in opposition, more jobless raises it (%.4f > %.4f)" % [opp_bad, opp_good])
	var s := _state("opposition")
	t.near(float(StabilitySim.approval_breakdown(s)["The economy"]), -StabilitySim.economic_signal(s) * 0.25, 1e-9,
		"the opposition's economic term is the government's, negated")
	quit(t.finish())
