extends SceneTree

## Review S6: an opposition term is graded on its result at the polls, not on
## its electoral edge alone. A term that lost seats cannot grade A.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")


static func _state(role: String) -> GameState:
	var state: GameState = GameFactory.new_campaign(ContentRepository.load_all(), {"country_id": "ardenia",
		"background_id": "none", "difficulty_id": "normal", "opening_role": role, "seed": 424242})
	BudgetSim.ensure_budget_state(state)
	return state


func _initialize() -> void:
	var t = TestSupportScript.new()
	# A strong edge alone would grade A; losing seats caps it.
	var lost := _state("opposition")
	lost.opposition.credibility = 1.0
	LegacySim.record_term(lost, false)
	lost.campaign_meta["term_reports"][-1]["score"] = 0.5
	LegacySim.settle_result(lost, false, -6, 343)
	var r: Dictionary = lost.campaign_meta["term_reports"][-1]
	t.truth(String(r.grade) != "A", "a term that lost seats does not grade A (%s, %.3f)" % [r.grade, r.score])
	t.truth((r.reasons as Array).any(func(s): return String(s).contains("lost 6 seats")), "and says so: %s" % [r.reasons])
	# The other branch: the same edge with seats gained keeps its A.
	var won := _state("opposition")
	LegacySim.record_term(won, false)
	won.campaign_meta["term_reports"][-1]["score"] = 0.5
	LegacySim.settle_result(won, false, 20, 343)
	var w: Dictionary = won.campaign_meta["term_reports"][-1]
	t.equal(String(w.grade), "A", "a term that gained seats keeps its A")
	# Seats move the score: a middling edge with a big gain grades higher.
	var gain := _state("opposition")
	LegacySim.record_term(gain, false)
	gain.campaign_meta["term_reports"][-1]["score"] = 0.0
	LegacySim.settle_result(gain, false, 40, 343)
	t.truth("EDCBA".find(String(gain.campaign_meta["term_reports"][-1].grade)) > "EDCBA".find("C"),
		"forty seats gained lift a C edge (%s)" % gain.campaign_meta["term_reports"][-1].grade)
	# A government term is graded on its record, untouched by the seat count.
	var gov := _state("government")
	LegacySim.record_term(gov, true)
	var before: Dictionary = gov.campaign_meta["term_reports"][-1].duplicate(true)
	LegacySim.settle_result(gov, true, -30, 343)
	t.equal(gov.campaign_meta["term_reports"][-1], before, "a government report is unchanged")
	quit(t.finish())
