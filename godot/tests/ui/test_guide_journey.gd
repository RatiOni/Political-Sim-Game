extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")


func _initialize() -> void:
	_run.call_deferred()


func _card_tests(t, app: Node) -> void:
	var card := GuideCard.new()
	app.add_child(card)
	var target: Control = app.find_child("BudgetButton", true, false)
	card.show_step("1 Mar 1993", "Open the Budget.", target, false)
	await process_frame
	await process_frame
	var panel: Control = card.find_child("GuideCardPanel", true, false)
	t.truth(panel.visible, "the card shows")
	t.equal(String((card.find_child("GuideBody", true, false) as Label).text), "Open the Budget.", "with Baran's words")
	t.truth(not (card.find_child("GuideContinue", true, false) as Control).visible, "a step that waits for an action has no Continue")
	var frame: Control = card.find_child("GuideHighlight", true, false)
	var marks: Control = card.find_child("GuideMarks", true, false)
	t.truth((frame.visible and frame.get_global_rect().grow(1).encloses(target.get_global_rect())) or (marks != null and not frame.visible),
		"the highlight frames its target")
	t.truth(not panel.get_global_rect().intersects(target.get_global_rect()), "the card never covers its target")
	var band: Control = app.find_child("WireBand", true, false)
	t.truth(not panel.get_global_rect().intersects(band.get_global_rect()), "nor the world ticker (%s vs %s)" % [panel.get_global_rect(), band.get_global_rect()])
	var ev := InputEventAction.new()
	ev.action = "back"
	ev.pressed = true
	Input.parse_input_event(ev)
	await process_frame
	t.truth(panel.visible, "Escape never skips the guide")
	card.show_step("1 Mar 1993", "Hello.", null, true)
	await process_frame
	t.truth(not frame.visible, "no target, no highlight")
	card.show_step("1 Mar 1993", "Open the Budget.", target, false, "Step 4 / 6")
	t.equal(String(panel.get_meta("frame_text", "")), "Step 4 / 6", "an opening step is numbered in the frame")
	card.queue_free()
	await process_frame
	# Escape may have opened the pause menu; put it away.
	for overlay in get_nodes_in_group(Overlay.GROUP):
		overlay.close()
	await process_frame


func _body(app: Node) -> String:
	return String((app.find_child("GuideBody", true, false) as Label).text)


func _continue(app: Node) -> void:
	(app.find_child("GuideContinue", true, false) as Button).pressed.emit()
	await process_frame


func _journey_tests(t, h) -> void:
	var settings: Node = root.get_node("Settings")
	settings.set_value("guide/default", true)
	settings.set_value("guide/completed_year", false)
	h.guided = true
	var app: Node = await h.fresh()
	var game: Node = root.get_node("NativeGame")
	t.truth(_body(app).begins_with("Shall I walk you through"), "a new campaign is offered the guide")
	t.truth(app._clock_held(), "the clock holds while it asks")
	await _continue(app)
	t.truth(_body(app).contains("you are prime minister") and not _body(app).contains("{"), "welcome fills live values: %s" % _body(app))
	await _continue(app)
	t.truth(_body(app).begins_with("Approval and stability"), "then the republic")
	await _continue(app)
	t.truth(_body(app).begins_with("Click a region"), "the map step waits for a region")
	t.truth(app._clock_held(), "the clock is held through the opening")
	app._select_region("zavost")
	await process_frame
	t.truth(_body(app).begins_with("Now open the Budget"), "selecting one moves on")
	t.truth(game.save(h.slot).get("ok", false), "a guided campaign saves")
	t.truth(app._load_from(h.slot), "and loads")
	await process_frame
	t.truth(_body(app).begins_with("Now open the Budget"), "and resumes at the same step (%s)" % _body(app))
	await app._go_to_desk("budget")
	await process_frame
	t.truth(_body(app).contains("Twelve lines"), "the budget tour follows the desk (%s | desk=%s | mode=%s step=%s)" % [_body(app), app._open_desk_name(), app._guide.mode(), app._guide._record.get("step")])
	await app._go_to_desk("budget")
	await process_frame
	t.truth(_body(app).begins_with("Start the clock"), "closing it moves to the clock")
	app._toggle_pause()
	await process_frame
	t.truth(not app._guide.holds_clock(), "starting the clock releases it")
	var rows: Array = app._decisions
	t.truth(rows.any(func(r): return String(r["tag"]) == "First year" and String(r["desk"]) == "budget"), "the agenda joins the desk rail, routed")
	app.ui_event.emit("diplomacy_acted", "")
	await process_frame
	rows = app._guide.agenda_rows(app.snapshot)
	t.truth(rows.any(func(r): return String(r["title"]).contains("diplomatic") and String(r["due_text"]) == "done"), "an item ticks itself off")
	app.apply_snapshot(app.snapshot)
	await process_frame
	app._open_decision_list()
	await process_frame
	var struck := false
	for row in app.find_child("DecisionItems", true, false).get_children():
		if (row as Button).text.contains("diplomatic") and bool(row.get_meta("struck", false)):
			struck = true
	t.truth(struck, "and reads struck through in the decision list")
	for overlay in get_nodes_in_group(Overlay.GROUP):
		overlay.close()
	await process_frame
	app._guide._on_skip()
	await process_frame
	var prompt: Array = get_nodes_in_group(Overlay.GROUP)
	t.truth(prompt.size() == 1, "skipping asks first")
	if prompt.size() == 1:
		prompt[0].chosen.emit("skip")
	await process_frame
	t.equal(String(game.snapshot()["guide"]["mode"]), "off", "and turns the guide off")
	for overlay in get_nodes_in_group(Overlay.GROUP):
		overlay.close()
	await process_frame


func _declined_tests(t, h) -> void:
	var settings: Node = root.get_node("Settings")
	settings.set_value("guide/completed_year", true)
	h.guided = true
	var app: Node = await h.fresh()
	await process_frame
	var focus: Control = app.get_viewport().gui_get_focus_owner()
	t.truth(focus != null and focus.name == "GuideSkip", "after a completed guided year, 'I know the job' is preselected")
	settings.set_value("guide/completed_year", false)
	h.guided = false


func _run() -> void:
	var t = TestSupportScript.new()
	var h = AppHarness.new(self, "test_guide_journey")
	var app: Node = await h.fresh()
	await _card_tests(t, app)
	await _journey_tests(t, h)
	await _declined_tests(t, h)
	h.finish()
	quit(t.finish())
