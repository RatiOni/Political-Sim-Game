extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t = TestSupportScript.new()

	var h = AppHarness.new(self, "test_escalation_section")
	var app: Node = await h.fresh()
	var game: Node = root.get_node("NativeGame")
	game._state.player.political_capital = 60.0
	game._state.campaign_meta["escalation"] = {"tension": 0.45, "incident": {"actor": "krasova", "actor_name": "Krasova", "move": "border_drill", "turn": game._state.turn}}
	app.apply_snapshot(game.snapshot())
	app._open_diplomacy()
	await h.frames(3)
	var section: Node = app.find_child("EscalationSection", true, false)
	t.truth(section != null and (section as Control).is_visible_in_tree(), "the diplomacy desk shows tension")
	t.truth(String((section.find_child("IncidentLine", true, false) as Label).text).contains("Krasova"), "the open incident is named")
	var gauge: StatBar = section.find_child("TensionGauge", true, false)
	t.truth(is_equal_approx(gauge.value, 0.45) and gauge.figure_text == "Routine friction 45%", "the gauge fills to the tension and names it (%s)" % gauge.figure_text)
	t.equal([gauge.gauge_cells(), gauge.marks], [20, [0.3, 0.5, 0.75]], "with every cell, and a mark at routine, crisis and clash")
	t.equal(section.find_child("IncidentLine", true, false).theme_type_variation, &"Headline", "an open incident leads the desk")
	# At 720 the calm gauge gives the top to the initiatives; an incident never does.
	root.size = Vector2i(1280, 720)
	app._resize_layout()
	await h.frames(3)
	t.equal(section.get_index(), 0, "at 720 too")
	var choices: Node = section.find_child("EscalationChoices", true, false)
	t.equal(choices.get_child_count(), 4, "four ways to answer it")
	(section.find_child("Respond_de_escalate", true, false) as Button).pressed.emit()
	await h.frames(3)
	t.truth(game.snapshot()["escalation"]["incident"] == null, "answering closes the incident")
	t.truth(float(game.snapshot()["escalation"]["tension"]) < 0.45, "and de-escalating lowers tension")
	t.equal(section.find_child("IncidentLine", true, false).theme_type_variation, &"Muted", "with nothing to answer the line goes quiet")
	app._refresh_diplomacy()
	t.equal(section.get_index(), 1, "and the initiatives take the top at 720")

	game._state.campaign_meta["escalation"] = {"tension": 0.8, "clash": true}
	app.apply_snapshot(game.snapshot())
	await h.frames(2)
	t.equal(choices.get_child_count(), 3, "a clash offers its three endings")
	h.finish()
	quit(t.finish())
