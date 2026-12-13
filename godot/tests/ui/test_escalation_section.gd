extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t = TestSupportScript.new()
	t.equal(EscalationSection.gauge_text(0.0), "[......|...|....|....]", "the gauge marks routine, crisis and clash")
	t.truth(EscalationSection.gauge_text(0.55).begins_with("[######|###|") and EscalationSection.gauge_text(0.6).begins_with("[######|###|#"), "and fills to the tension")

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
	var choices: Node = section.find_child("EscalationChoices", true, false)
	t.equal(choices.get_child_count(), 4, "four ways to answer it")
	(section.find_child("Respond_de_escalate", true, false) as Button).pressed.emit()
	await h.frames(3)
	t.truth(game.snapshot()["escalation"]["incident"] == null, "answering closes the incident")
	t.truth(float(game.snapshot()["escalation"]["tension"]) < 0.45, "and de-escalating lowers tension")

	game._state.campaign_meta["escalation"] = {"tension": 0.8, "clash": true}
	app.apply_snapshot(game.snapshot())
	await h.frames(2)
	t.equal(choices.get_child_count(), 3, "a clash offers its three endings")
	h.finish()
	quit(t.finish())
