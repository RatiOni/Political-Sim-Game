extends SceneTree

const T = preload("res://scripts/native/testing/test_support.gd")
const Game = preload("res://scripts/native/native_game.gd")

func _initialize() -> void:
	var t := T.new()
	var s := GameFactory.new_campaign(ContentRepository.load_all(), {"country_id": "ardenia", "background_id": "none", "difficulty_id": "normal", "seed": 73})
	BudgetSim.ensure_budget_state(s)
	s.campaign_meta["vetrenka_status"] = "talks_failed"
	t.truth(SecurityActions.act(s, "talks", {}).get("ok", false), "talks begin through the real action")
	var id := s.security.operation.id
	for key in MinistriesSim.envelope_ids("Foreign Affairs"):
		s.active_budget.allocations[key] = 0.0
	var finished := false
	for month in 12:
		Game.close_month(s)
		if s.security.operation == null:
			finished = true
			break
	t.truth(finished, "talks reach an outcome in the monthly close")
	var last_report: String = String(s.security.reports.back().text)
	t.truth(s.monthly_digest.has(last_report), "completion report survives monthly digest rebuilding: %s" % last_report)
	t.truth(not s.modifiers.any(func(m): return m.source_id == id), "completed operation cost is removed after the accounts close")
	t.truth(StateValidator.validate(s).is_empty(), "campaign remains valid after operation ends")
	quit(t.finish())
