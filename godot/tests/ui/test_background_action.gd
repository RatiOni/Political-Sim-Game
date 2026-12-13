extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t = TestSupportScript.new()
	var h = AppHarness.new(self, "test_background_action")
	var app: Node = await h.fresh()
	var game: Node = root.get_node("NativeGame")
	var button: Button = app.find_child("BackgroundAction", true, false)
	t.truth(button != null and not button.visible, "a leader with no background has no ability card")

	game.new_campaign({"country_id": "ardenia", "background_id": "economist", "difficulty_id": "normal", "opening_role": "contextual", "seed": 5})
	game._state.player.political_capital = 60.0
	app.apply_snapshot(game.snapshot())
	await h.frames(2)
	var action: Dictionary = game.snapshot()["background_action"]
	# The ability is named on its own line (ui-fit 38de340); the button says what it costs.
	var name_line: Label = app.find_child("BackgroundActionName", true, false)
	t.truth(button.visible and name_line != null and name_line.visible and name_line.text.contains(String(action["label"])), "an economist's ability is on the rail, by name (%s)" % (name_line.text if name_line != null else "no name line"))
	t.truth(button.text.contains("PC"), "and its button says what it costs (%s)" % button.text)
	t.equal(button.disabled, not bool(action["eligible"]), "and is usable when it is eligible")
	var capital: float = game._state.player.political_capital
	button.pressed.emit()
	await h.frames(3)
	t.truth(game._state.player.political_capital < capital, "using it costs political capital")
	# The reason sits in the plain tooltip or, since 8bbc058, the coloured hover's body.
	var why := button.tooltip_text if button.tooltip_text != "" else String(button.get_meta("effect_hover", ["", ""])[1])
	t.truth(button.disabled and why != "", "then it rests, and says why")
	h.finish()
	quit(t.finish())
