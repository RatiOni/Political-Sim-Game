extends SceneTree

## The bill desk in decision order. What the law does, who
## gets it and when, what it costs, who votes for it; raw effects behind Details.

const T = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")
const ORDER := ["BillDescription", "BillGetsIt", "BillCost", "BillProjection", "BillDetailsToggle", "BillEffects"]


func _initialize() -> void:
	_run.call_deferred()


func _show(app: Node, h, id: String) -> void:
	app._selected_bill_id = id
	app._open_legislation()
	await h.frames(3)
	app._refresh_legislation()
	await h.frames(3)


func _run() -> void:
	var t = T.new()
	var h = AppHarness.new(self, "test_bill_order")
	var app: Node = await h.fresh("government")
	var game: Node = root.get_node("NativeGame")
	for size in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		var tag := "%d" % size.y
		root.size = size
		app._resize_layout()
		await h.frames(2)
		await _show(app, h, "minimum_wage_act")
		var body: Node = app.find_child("BillBody", true, false)
		var at := ORDER.map(func(n: String) -> int: return body.find_child(n, false, false).get_index())
		var sorted := at.duplicate()
		sorted.sort()
		t.equal(at, sorted, "%s: does, gets it, costs, votes, then details (%s)" % [tag, at])
		var gets: Control = body.find_child("BillGetsIt", false, false)
		var said := ""
		for line in gets.get_children():
			said += (line as Label).text + "\n"
			t.equal((line as Label).text_overrun_behavior, TextServer.OVERRUN_TRIM_ELLIPSIS, "%s: one trimmed line each" % tag)
			t.equal((line as Label).tooltip_text, (line as Label).text, "%s: whole on hover" % tag)
		t.truth(gets.visible and said.contains("Covers:") and said.contains("Gets it:") and said.contains("When:"), "%s: who gets the wage law and when" % tag)
		for line in gets.get_children():
			t.truth((line as Label).size.y >= 14.0, "%s: %s is on screen" % [tag, (line as Label).text.left(9)])
		var preview: Dictionary = game.preview_bill("minimum_wage_act", [])["preview"]
		var cost: Label = body.find_child("BillCost", false, false)
		t.equal(cost.text, LegislationDeskController.cost_text(preview), "%s: the cost line is read from the preview" % tag)
		t.truth(cost.text.contains("%.0f political capital" % float(preview["political_capital_cost"])) and cost.text.contains("Spending +120 M a year"), "%s: capital and money (%s)" % [tag, cost.text])
		var effects: Control = body.find_child("BillEffects", false, false)
		var toggle: Button = body.find_child("BillDetailsToggle", false, false)
		t.truth(not effects.visible and not toggle.button_pressed, "%s: the raw effects start folded" % tag)
		toggle.button_pressed = true
		await h.frames(2)
		t.truth(effects.is_visible_in_tree(), "%s: Details opens them" % tag)
		# Item 2: the engine's toned rows, each in its colour on its own line, in sentence case (14 Nov ruling); the sign kept.
		var rows := LegislationDeskController.toned_effects(preview, app.snapshot["legislation"])
		var spending: Array = rows.filter(func(r: Dictionary) -> bool: return String(r["text"]).begins_with("Spending +120 M"))
		t.truth(spending.size() == 1 and int(spending[0]["tone"]) == -1, "%s: sanity: the wage law's spending is a cost (%s)" % [tag, rows])
		var told := (effects as EffectText).plain()
		t.truth(told.begins_with("CONSEQUENCES\n") and told.contains("\nSpending +120 M") and not told.contains("SPENDING"), "%s: the consequences in sentence case (%s)" % [tag, told])
		t.equal(told.split("\n").size(), rows.size() + 1, "%s: the heading, then one line per effect" % tag)
		t.truth(effects.text.contains(EffectText.part_code({"text": "Spending +120 M", "tone": -1}).trim_suffix("[/color]")), "%s: a cost is drawn in red" % tag)
		t.truth(effects.get_line_count() >= 1 and effects.size.y >= effects.get_content_height() - 0.5, "%s: and every line shows (%d lines)" % [tag, effects.get_line_count()])
		toggle.button_pressed = false
		await h.frames(2)
		t.truth(not effects.visible, "%s: and closes them" % tag)

		await _show(app, h, "telecom_privatization_act")
		t.truth(not (body.find_child("BillGetsIt", false, false) as Control).visible, "%s: a law with no delivery has no gets-it lines" % tag)
		await app._go_to_desk("legislation")
		await h.frames(2)
	t.equal(LegislationDeskController.cost_text({"political_capital_cost": 10.0, "effects": [{"key": "budget_revenue", "value": 500.0}, {"key": "one_time_debt_pct_delta", "value": 0.025}]}),
		"To table it: 10 political capital. Revenue +500 M a year. Debt +2.5% of GDP, once.", "revenue and one-off debt are named too")
	var legislation := {"bills": [{"id": "b", "effects_preview": [{"text": "Growth +0.5 pts", "tone": 1}]}],
		"clauses": [{"id": "c", "effects_preview": [{"text": "Spending +30 M", "tone": -1}]}, {"id": "d", "effects_preview": [{"text": "Unused", "tone": 0}]}]}
	t.equal(LegislationDeskController.toned_effects({"bill": {"id": "b", "clause_ids": ["c"]}}, legislation),
		[{"text": "Growth +0.5 pts", "tone": 1}, {"text": "Spending +30 M", "tone": -1}], "a bill's rows, then its clauses'")
	t.equal(LegislationDeskController.toned_effects({"bill": {"id": "b", "clause_ids": []}}, legislation),
		[{"text": "Growth +0.5 pts", "tone": 1}], "no clause, only the bill's")
	t.equal(LegislationDeskController.toned_effects({"bill": {"id": "x"}}, legislation), [], "an unknown bill has none")
	h.finish()
	quit(t.finish())
