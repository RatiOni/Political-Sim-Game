extends SceneTree

## Hovering a decision, act or law shows its
## effects, good ones in one colour and bad in another. Each preview row
## carries a tone: 1 good for the player, -1 bad, 0 neutral.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const NativeGameScript = preload("res://scripts/native/native_game.gd")


func _state() -> GameState:
	return GameFactory.new_campaign(ContentRepository.load_all(), {"country_id": "ardenia",
		"background_id": "none", "difficulty_id": "normal", "opening_role": "government", "seed": 424242})


func _bill(id: String) -> Dictionary:
	for raw in ContentRepository.load_all()["catalogs"]["bills"]:
		if String(raw["id"]) == id:
			return raw
	return {}


func _row(rows: Array, prefix: String) -> Dictionary:
	for r in rows:
		if String(r["text"]).begins_with(prefix):
			return r
	return {}


func _test_tone_follows_what_is_good_for_you(t) -> void:
	var state := _state()
	var wage := _bill("minimum_wage_act")
	var fx: Dictionary = wage["effects"]
	var rows := OptionPreview.rows(state, wage, "")
	t.equal(_row(rows, "Spending"), {"text": "Spending %+.0f M" % float(fx["budget_expenditure_delta"]), "tone": -1}, "more spending is a cost")
	t.equal(int(_row(rows, "Unemployment")["tone"]), -1, "rising unemployment is bad news")
	for key in fx["faction_loyalty_deltas"]:
		var f := EffectBundle.resolve_faction(state, String(key))
		var r := _row(rows, "%s loyalty" % f.name)
		t.equal(int(r.get("tone", 99)), int(signf(float(fx["faction_loyalty_deltas"][key]))), "%s's loyalty is coloured by its direction" % f.name)
	var telecom := _bill("telecom_privatization_act")
	var trows := OptionPreview.rows(state, telecom, "")
	t.equal(int(_row(trows, "Revenue")["tone"]), 1, "more revenue is good news")
	t.equal(int(_row(trows, "Growth")["tone"]), 1, "more growth is good news")
	t.truth(trows.filter(func(r: Dictionary) -> bool: return String(r["text"]).contains(" influence ")).all(
		func(r: Dictionary) -> bool: return int(r["tone"]) == 0), "a party's influence is neutral: it depends on whose side it is on")
	var cut := {"effects": {"budget_expenditure_delta": -50.0, "inflation_delta": -0.01}}
	var crows := OptionPreview.rows(state, cut, "")
	t.equal(int(_row(crows, "Spending")["tone"]), 1, "a spending cut reads as good for the budget")
	t.equal(int(_row(crows, "Inflation")["tone"]), 1, "falling inflation reads as good news")


func _test_delayed_and_permanent_modifiers(t) -> void:
	var edu := _bill("education_modernisation_act")
	var rows := OptionPreview.rows(_state(), edu, "")
	var payoff: Dictionary = (edu["effects"]["modifiers"] as Array).filter(func(m: Dictionary) -> bool: return m["target"] == "workforce_quality")[0]
	t.equal(_row(rows, "Workforce skill"), {"text": "Workforce skill %+.1f pts, permanently, from %d months on" % [float(payoff["magnitude"]) * 100.0, int(payoff["onset_delay"])], "tone": 1},
		"a slow payoff says it is permanent and when it starts")
	t.equal(OptionPreview.lines(_state(), edu, ""), rows.map(func(r: Dictionary) -> String: return String(r["text"])), "the text lines and the toned rows agree")


func _test_rows_reach_the_snapshot(t) -> void:
	var state := _state()
	var snap: Dictionary = NativeGameScript._build_snapshot(state)
	var bills: Array = snap["legislation"]["bills"]
	t.truth(not bills.is_empty() and bills.all(func(b: Dictionary) -> bool: return b.has("effects_preview")), "every bill carries its effects")
	t.truth(bills.all(func(b: Dictionary) -> bool: return String(b["description"]) != ""), "and says what it does")
	var wage: Dictionary = bills.filter(func(b: Dictionary) -> bool: return b["id"] == "minimum_wage_act")[0]
	t.equal(wage["effects_preview"], OptionPreview.rows(state, _bill("minimum_wage_act"), ""), "the bill's rows are the preview's rows")
	t.truth(snap["legislation"]["clauses"].all(func(c: Dictionary) -> bool: return c.has("effects_preview")), "every clause carries its effects")
	t.truth(snap["background_action"].has("effects_preview"), "the background card carries its effects")
	t.equal(snap["situations"], [], "with no situation open there are no option rows")
	for event in EventsSim.catalog():
		if state.pending_situations.is_empty():
			EventsSim.arrive_beat(state, {"event_id": String(event.get("id", ""))})
	var open: Array = EventActions.read_model(state)
	t.truth(not open.is_empty(), "a situation opens for the check")
	var situation = state.pending_situations[0]
	var event := EventsSim.event_by_id(situation.event_id)
	for i in event["options"].size():
		t.equal(open[0]["options"][i]["effects_preview"], OptionPreview.rows(state, event["options"][i], situation.target_country_id),
			"option %s carries its toned effects" % String(event["options"][i]["id"]))
	var built := Relevance.build(state)
	var all_items: Array = built["needs"] + built["touches"] + built["world"]
	var sit_items := all_items.filter(func(i: Dictionary) -> bool: return i.get("route", {}).get("event_id", "") == situation.event_id)
	t.truth(not sit_items.is_empty(), "the open situation has a dashboard row")
	t.equal(sit_items[0].get("effects_preview"), EventsSim.lapse_rows(state, situation.event_id, situation.target_country_id),
		"its row previews what a lapse would cost, toned")
	t.equal(sit_items[0]["lapse_cost"], sit_items[0]["effects_preview"].map(func(r: Dictionary) -> String: return String(r["text"])),
		"and the lapse text is the same rows")
	t.truth(all_items.filter(func(i: Dictionary) -> bool: return i.get("source", "") == "world").all(
		func(i: Dictionary) -> bool: return not i.has("effects_preview")), "a world line has no effects to preview")


func _initialize() -> void:
	var t = TestSupportScript.new()
	_test_tone_follows_what_is_good_for_you(t)
	_test_delayed_and_permanent_modifiers(t)
	_test_rows_reach_the_snapshot(t)
	quit(t.finish())
