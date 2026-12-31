extends SceneTree

## Programmes and reforms must say what they do.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")

const ROWS := [{"text": "Finance workload +0.10 for 6 months", "tone": -1}, {"text": "Political capital +10", "tone": 1}]


func _initialize() -> void:
	_run.call_deferred()


func _objective(rows: Array) -> Dictionary:
	return {"id": "a", "name": "Audit", "urgency": "Pressing", "score": 0.5, "body": "Text", "portfolio": "Interior", "leading": [], "effects_preview": rows}


func _run() -> void:
	var t = TestSupportScript.new()
	var h = AppHarness.new(self, "test_programme_reform_hover")
	var app: Node = await h.fresh()

	var journal := ReformJournal.open(root, {"objectives": [_objective(ROWS)]})
	await h.frames(2)
	var row: Control = journal.find_child("Objective_0", true, false)
	t.equal((row.get_meta("effect_hover", ["", "", []])[2] as Array).size(), 2, "an objective hovers its numbers")
	var body := String((journal.find_child("Fact_what", true, false) as Label).text)
	t.truth(body.contains("nothing by itself") and body.contains("adds Finance workload"), "and says plainly what it does (%s)" % body)
	journal.show_model({"objectives": [_objective([ROWS[1]])]})
	await h.frames(1)
	body = String((journal.find_child("Fact_what", true, false) as Label).text)
	t.truth(body.contains("may pay %d political capital" % roundi(ReformSim.ACHIEVED_CAPITAL)) and not body.contains("workload"), "out of government there is no workload to mention")
	journal.queue_free()

	var region: Dictionary = (app.snapshot["regions"] as Array).filter(func(r: Dictionary) -> bool: return not (r.get("program_options", []) as Array).is_empty())[0]
	app.selected_region_id = String(region["id"])
	app._refresh_programmes() if app.has_method("_refresh_programmes") else app.apply_snapshot(root.get_node("NativeGame").snapshot())
	await h.frames(3)
	var choice: OptionButton = app.find_child("ProgramChoice", true, false)
	t.truth(choice.item_count > 0, "the dropdown lists programmes")
	var expected := String(region["program_options"][0]["effects_preview"][0]["text"])
	t.truth(choice.get_item_tooltip(0).contains(expected), "a dropdown row says what it does (%s)" % choice.get_item_tooltip(0))
	var option: Dictionary = app._selected_program_option
	if not option.is_empty():
		t.equal(choice.get_meta("effect_hover", ["", "", []])[2], option["effects_preview"] + [option["record_rule"]], "and the chosen one hovers its coloured numbers, then how Records will judge it")
	var metrics: Label = app.find_child("RegionMetrics", true, false)
	t.truth(metrics.tooltip_text.contains("State reach is") and metrics.mouse_filter != Control.MOUSE_FILTER_IGNORE, "the region figures explain themselves on hover")
	var programme_line: Label = app.find_child("ProgrammeStatus", true, false)
	var status := programme_line.text.to_lower().replace("\n", " ")
	if not option.is_empty() and String(option.get("disabled_reason", "")) == "":
		for said: String in programme_line.text.split("\n"):
			t.truth(said.length() <= 31, "a line of the brief is never cut (%s)" % said)
		t.truth(status.contains("ministry for" if not app._is_compact() else "runs ") and status.contains(" months, ") and status.contains("a month") and not status.contains("m/month"), "the programme reads as a sentence (%s)" % status)
	h.finish()
	quit(t.finish())
