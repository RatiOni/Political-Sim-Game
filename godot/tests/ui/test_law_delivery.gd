extends SceneTree

const T = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")


func _initialize() -> void:
	_run.call_deferred()


func _enact(s: GameState, id: String, age: int) -> void:
	var law := LawActions.catalog_law(id)
	EffectBundle.apply(s, law.effects, law.name, law.id)
	law.status = "enacted"
	law.enacted_turn = s.turn
	s.enacted_laws.append(law)
	for m in s.modifiers:
		if m.source_id == id:
			m.age = age


func _rects(app: Node) -> Array:
	var out: Array = []
	for n in ["Header", "NationalPanel", "MonthlyReport"]:
		out.append((app.find_child(n, true, false) as Control).get_global_rect())
	return out


func _text(rows: Array, label: String) -> String:
	for r: Dictionary in rows:
		if String(r["label"]) == label:
			return String(r["text"])
	return ""


func _run() -> void:
	var t = T.new()
	var h = AppHarness.new(self, "test_law_delivery")
	var app: Node = await h.fresh("government")
	var game: Node = root.get_node("NativeGame")
	var state: GameState = game._state
	HouseholdsSim.ensure_households(state)

	# The readout, before and after passage.
	t.equal(LawDelivery.readout(state, "telecom_privatization_act", false), [], "a law with no delivery channel has no readout")
	t.truth(LawActions.catalog_law("telecom_privatization_act") != null, "sanity: that law exists")
	var bill := LawDelivery.readout(state, "minimum_wage_act", false)
	t.equal(bill.map(func(r: Dictionary) -> String: return String(r["label"])), ["Covers", "Gets it", "When"], "three lines: who is covered, who gets it, when")
	t.truth(_text(bill, "Covers").contains("urban wage earners 65%"), "it names the covered groups and their share (%s)" % _text(bill, "Covers"))
	t.equal(_text(bill, "Gets it"), "Nobody until it passes. Up to %s once it works." % LawDelivery._pct(LawDelivery.ceiling(state, "minimum_wage_act")), "a bill reaches nobody yet, and says how far it could reach")
	t.truth(LawDelivery.ceiling(state, "minimum_wage_act") > 0.0, "and that reach is a real figure, not zero")
	var channel := LawDelivery._channel("minimum_wage_act")
	t.equal(_text(bill, "When"), "Starts %s after it passes, complete %s after." % [LawDelivery._months(int(channel["onset_delay"])), LawDelivery._months(int(channel["onset_delay"]) + int(channel["ramp_duration"]))], "and when, from the catalogue's delay and ramp")

	t.equal(_text(LawDelivery.readout(state, "press_freedom_act", false), "When"), "Starts when it passes, complete %s after." % LawDelivery._months(int(LawDelivery._channel("press_freedom_act")["ramp_duration"])), "a law with no delay starts when it passes, not after 0 months")
	_enact(state, "minimum_wage_act", 0)
	var waiting := LawDelivery.readout(state, "minimum_wage_act", true)
	t.equal(_text(waiting, "When"), "Starts in %s." % LawDelivery._months(int(channel["onset_delay"])), "just passed: it says when it starts")
	t.truth(_text(waiting, "Gets it").begins_with("0%"), "and nobody has it yet (%s)" % _text(waiting, "Gets it"))
	for m in state.modifiers:
		if m.source_id == "minimum_wage_act":
			m.age = 24
	var running := LawDelivery.readout(state, "minimum_wage_act", true)
	t.equal(_text(running, "When"), "In full force.", "later it is in full force")
	t.truth(not _text(running, "Gets it").begins_with("0%") and _text(running, "Gets it").ends_with("of them get the higher wage now."), "and part of the covered workers get it (%s)" % _text(running, "Gets it"))

	# The law desk and its hovers, at 1080 and 720.
	for size in [Vector2i(1920, 1080), Vector2i(1280, 720)]:
		root.size = size
		app._resize_layout()
		game.invalidate_snapshot()
		app.apply_snapshot(game.snapshot())
		await h.frames(3)
		var before := _rects(app)
		app._open_legislation()
		await h.frames(4)
		var block: Control = app.find_child("Delivery_minimum_wage_act", true, false)
		t.truth(block != null and block.is_visible_in_tree(), "%d: the law desk shows the enacted law's delivery" % size.y)
		var lines := block.get_children()
		t.equal(lines.size(), 3, "%d: as three lines" % size.y)
		t.truth(lines.all(func(l: Label) -> bool: return l.custom_minimum_size.y == LegislationExtras.DELIVERY_LINE.y and l.text_overrun_behavior == TextServer.OVERRUN_TRIM_ELLIPSIS), "%d: each of fixed height, trimmed" % size.y)
		var hover: Array = block.get_meta("effect_hover", ["", "", []])[2]
		t.truth(hover.size() == 3 and String(hover[1]["text"]).begins_with("Gets it:"), "%d: the hover carries the whole readout" % size.y)
		t.equal(_rects(app), before, "%d: the delivery lines move nothing on the dashboard" % size.y)
		var height := block.size.y
		for m in state.modifiers:
			if m.source_id == "minimum_wage_act":
				m.age = 0
		game.invalidate_snapshot()
		app.apply_snapshot(game.snapshot())
		await h.frames(3)
		block = app.find_child("Delivery_minimum_wage_act", true, false)
		t.equal(block.size.y, height, "%d: a different state keeps the block's height" % size.y)
		for m in state.modifiers:
			if m.source_id == "minimum_wage_act":
				m.age = 24
		app._close_desk() if app.has_method("_close_desk") else app._go_to_desk("map")
		await h.frames(2)

	# A bill's hover says who it would cover and when.
	app._open_legislation()
	await h.frames(3)
	app._selected_bill_id = "land_reform_act"
	app._refresh_legislation()
	await h.frames(2)
	var choice_hover: Array = app.find_child("BillChoice", true, false).get_meta("effect_hover", ["", "", []])[2]
	var land_rows := choice_hover.filter(func(r: Dictionary) -> bool: return String(r["text"]).begins_with("Covers:") or String(r["text"]).begins_with("When:"))
	var hover_box := EffectTooltip.make("Land", "", choice_hover)
	root.add_child(hover_box)
	await h.frames(2)
	t.truth(hover_box.get_combined_minimum_size().x <= EffectTooltip.WRAP_WIDTH + 1.0, "the bill hover wraps inside the window (%.0f px)" % hover_box.get_combined_minimum_size().x)
	hover_box.queue_free()
	var short_box := EffectTooltip.make("", "", [{"text": "Growth +0.5 pts", "tone": 1}])
	root.add_child(short_box)
	await h.frames(2)
	t.truth(short_box.get_combined_minimum_size().x < EffectTooltip.WRAP_WIDTH * 0.5, "and a short hover stays narrow")
	short_box.queue_free()
	t.equal(land_rows.size(), 2, "the bill hover adds who it covers and when (%s)" % [choice_hover.map(func(r: Dictionary) -> String: return String(r["text"]))])
	h.finish()
	quit(t.finish())
