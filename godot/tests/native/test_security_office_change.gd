extends SceneTree
## A change of government ends a running Vetrenka operation at once.

const T = preload("res://scripts/native/testing/test_support.gd")

func _state() -> GameState:
	var s := GameFactory.new_campaign(ContentRepository.load_all(), {"country_id": "ardenia", "background_id": "none", "difficulty_id": "normal", "seed": 73})
	BudgetSim.ensure_budget_state(s)
	MinistriesSim.ensure_ministries(s)
	s.campaign_meta["vetrenka_status"] = "talks_failed"
	s.security.readiness = 0.85
	return s

func _running(s: GameState) -> String:
	SecurityActions.act(s, "talks", {})
	return s.security.operation.id

func _costed(s: GameState, id: String) -> bool:
	return s.modifiers.any(func(m): return m.source_id == id)

func _initialize() -> void:
	var t := T.new()
	var left := _state()
	var left_id := _running(left)
	OppositionSim.leave_office(left)
	t.truth(left.security.operation == null, "leaving office ends the running operation")
	t.truth(not _costed(left, left_id), "leaving office stops its cost at once")
	t.equal(String(left.security.reports.back().outcome), "cancelled", "the report says it was cancelled")

	var handed := _state()
	var handed_id := _running(handed)
	OppositionSim.hand_over(handed)
	t.truth(handed.security.operation == null, "a handover ends the running operation")
	t.truth(not _costed(handed, handed_id), "a handover stops its cost at once")

	var stays := _state()
	var stays_id := _running(stays)
	OppositionSim.renew_mandate(stays)
	t.truth(stays.security.operation != null and stays.security.operation.id == stays_id, "a renewed mandate keeps the operation")
	t.truth(_costed(stays, stays_id), "a renewed mandate keeps its cost")
	quit(t.finish())
