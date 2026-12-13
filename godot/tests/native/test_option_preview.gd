extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const OptionPreviewScript = preload("res://scripts/native/presentation/option_preview.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t = TestSupportScript.new()
	var game: Node = root.get_node("NativeGame")
	game.new_campaign({"country_id": "ardenia", "background_id": "none", "difficulty_id": "normal", "opening_role": "contextual", "seed": 424242})
	var state: GameState = game._state

	var lines: Array = OptionPreviewScript.lines(state, {
		"effects": {"budget_expenditure_delta": 180.0, "gdp_growth_delta": -0.005,
			"faction_loyalty_deltas": {"@labour": 0.1, "liberal_democrats": -0.05},
			"modifiers": [{"target": "approval_bias", "magnitude": 0.01, "ramp_duration": 1, "hold_duration": 4, "decay_duration": 2}],
			"one_time_debt_pct_delta": 0.02},
		"relation_deltas": {"krasova": -0.1},
		"follow_up": {"event_id": "general_strike", "delay": 3, "chance": 0.6},
	}, "")
	var all := "\n".join(lines)
	t.truth(all.contains("Spending +180 M"), "spending is shown in money: %s" % all)
	t.truth(all.contains("Growth -0.5 pts"), "growth in points")
	t.truth(all.contains("Workers' Front loyalty +10") or all.contains("loyalty +10"), "a role resolves to a named party")
	t.truth(all.contains("Liberal Democrats loyalty -5"), "a literal party is named")
	t.truth(all.contains("Approval +1.0 pts for 7 months"), "a modifier says how long it lasts")
	t.truth(all.contains("Debt +2.0% of GDP"), "one-time debt")
	t.truth(all.contains("Krasova relations -10"), "relations name the country")
	var strike := String(EventsSim.event_by_id("general_strike")["title"])
	t.truth(all.contains("60%% chance of \"%s\" in 3 months" % strike), "a follow-up names the consequence, its odds and its delay")
	t.truth(not all.contains("may have consequences later"), "never a vague hint")
	t.truth(OptionPreviewScript.lines(state, {"follow_up": {"event_id": "general_strike", "delay": 1}}, "")[0] == "Leads to \"%s\" in 1 month" % strike, "a certain follow-up says so")
	var schemer: String = OptionPreviewScript.lines(state, {"follow_up": {"event_id": "a_schemer_moves", "delay": 3}}, "")[0]
	var moves_title := String(EventsSim.event_by_id("a_schemer_moves").get("title", ""))
	t.truth(moves_title != "" and not schemer.contains(moves_title), "the schemer's next scene is hinted, not named")
	t.truth(schemer.contains("3 months") and schemer.begins_with("The minister is not finished"), "the schemer hint still says when")
	var maybe: String = OptionPreviewScript.lines(state, {"follow_up": {"event_id": "a_schemer_moves", "delay": 1, "chance": 0.5}}, "")[0]
	t.truth(maybe.begins_with("The minister may not be finished") and maybe.contains("1 month."), "an uncertain one says it may not come (%s)" % maybe)
	t.truth(not all.contains("@") and not all.contains("__") and not all.contains("_"), "no ids leak")

	var forever := "\n".join(OptionPreviewScript.lines(state, {"effects": {"modifiers": [
		{"target": "approval_bias", "magnitude": 0.02, "ramp_duration": 3, "hold_duration": null, "decay_duration": 0}]}}, ""))
	t.truth(forever.contains("Approval +2.0 pts, permanently"), "a modifier that holds forever says so instead of crashing: %s" % forever)
	var raw: Variant = ContentRepository.load_all()["catalogs"]["events"]
	var catalogue: Array = raw if raw is Array else raw.get("events", [])
	var previewed := 0
	for ev in catalogue:
		for option in ev.get("options", []):
			OptionPreviewScript.lines(state, option, "")
			previewed += 1
	t.truth(previewed > 100, "every authored option in the catalogue previews without error (%d)" % previewed)

	t.equal(OptionPreviewScript.lines(state, {"effects": {"gdp_growth_delta": 0.0}, "relation_deltas": {}}, ""), [],
		"an option with no measurable effect previews nothing")

	var rows: Array = game.snapshot().get("situations", [])
	for row in rows:
		for option in row.get("options", []):
			t.truth(option.has("preview"), "every situation option carries a preview")
	quit(t.finish())
