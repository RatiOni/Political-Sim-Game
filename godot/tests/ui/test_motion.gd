extends SceneTree

## Smoothness: desks, maps, windows and buttons move softly,
## never block or delay, always end fully shown, and Reduced motion cuts.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")


func _initialize() -> void:
	_run.call_deferred()


func _settle() -> void:
	await create_timer(0.4).timeout


func _run() -> void:
	var t = TestSupportScript.new()
	var h = AppHarness.new(self, "test_motion")
	var app: Node = await h.fresh()
	var settings := root.get_node("Settings")
	t.truth(not bool(settings.get_value("display/reduced_motion")), "motion is on to start")
	var budget: Control = app.get_node("%BudgetPanel")
	var records: Control = app.get_node("%RecordsPanel")
	var map: Control = app.find_child("MapPanel", true, false)
	await _settle()
	t.truth(not map.has_meta("motion_tween"), "the dashboard opens without fading")

	var records_button: Button = app.get_node("%RecordsButton")
	records_button.grab_focus()
	app._go_to_desk("budget")
	t.truth(budget.visible and budget.modulate.a < 1.0, "a desk is there at once and eases in")
	t.truth(budget.modulate.a > 0.0, "it is already visible on the first frame")
	app._go_to_desk("records")  # a second choice during the fade takes over at once
	t.truth(records.visible and not budget.visible, "the newest desk wins")
	app._go_to_desk("budget")
	await _settle()
	t.truth(budget.visible and not records.visible, "after rapid switching, the last choice is shown")
	t.equal(budget.modulate.a, 1.0, "and fully")
	t.equal(root.gui_get_focus_owner(), records_button, "the fade leaves the focus where it was")

	app._go_to_desk("records")
	app._close_open_desk()  # Back during the fade
	t.truth(map.visible and not records.visible and map.modulate.a < 1.0, "Back during a fade returns to the map at once")
	await _settle()
	t.equal(map.modulate.a, 1.0, "and the map ends fully shown")

	var world: Control = app._world_map
	app._set_scope("world")
	t.truth(world.visible and world.modulate.a < 1.0, "the world map fades in")
	app._set_scope("ardenia")
	await _settle()
	t.equal([app.get_node("%ArdeniaMap").visible, app.get_node("%ArdeniaMap").modulate.a], [true, 1.0], "switching straight back ends on Ardenia")

	records_button.mouse_entered.emit()
	t.truth(records_button.modulate.a < 1.0, "a button eases in under the pointer")
	await _settle()
	records_button.button_down.emit()
	t.truth(records_button.modulate.a < 1.0, "and dips when pressed")
	await _settle()
	t.equal(records_button.modulate.a, 1.0, "and settles")

	# The tier rows and the ticker are empty buttons: their words are children.
	var ticker: Button = app._ticker
	ticker.mouse_entered.emit()
	t.truth(ticker.modulate.a < 1.0, "a row of words eases with them")

	var copied := records_button.duplicate() as Button  # ProgrammeButton is one
	app.add_child(copied)
	copied.mouse_entered.emit()
	t.truth(copied.modulate.a < 1.0, "a copied button eases too")
	copied.queue_free()

	var prompt := ConfirmPrompt.ask(app, "Smooth?", "The reveal is not stepped.", [["a", "A"]])
	t.truth(prompt._panel.self_modulate.a > 0.0, "a window is there on the first frame")
	prompt._set_reveal(0.73)
	t.near(prompt.body.modulate.a, 0.55, 0.001, "a window fades smoothly, not in quarter steps")
	prompt._set_reveal(0.2)
	t.near(prompt._panel.self_modulate.a, 0.5, 0.001, "and its box fades with it")
	prompt.close()
	await _settle()

	await _scene_changes(t, app)

	var was: Variant = settings.get_value("display/reduced_motion")
	settings.set_value("display/reduced_motion", true)
	app._go_to_desk("budget")
	t.equal([budget.visible, budget.modulate.a], [true, 1.0], "reduced motion: a desk simply appears")
	records_button.mouse_entered.emit()
	t.equal(records_button.modulate.a, 1.0, "and buttons do not move")
	settings.set_value("display/reduced_motion", was)
	h.finish()
	quit(t.finish())


## Two tiny scenes stand in for menu and campaign: the harness keeps the real
## app, so nothing here writes a save.
func _scene_changes(t, app: Node) -> void:
	var paths := ["user://motion_a.tscn", "user://motion_b.tscn"]
	for path: String in paths:
		var node := Control.new()
		node.name = path.get_file().get_basename()
		var packed := PackedScene.new()
		packed.pack(node)
		ResourceSaver.save(packed, path)
		node.free()
	Motion.change_scene(app, paths[0])
	Motion.change_scene(app, paths[1])  # the second choice replaces the first
	var curtain := root.get_node_or_null("SceneCurtain")
	t.truth(curtain != null, "a change of scene goes through dark")
	if curtain != null:
		t.equal((curtain.get_node("Shade") as Control).mouse_filter, Control.MOUSE_FILTER_IGNORE, "the dark takes no input")
	await create_timer(1.0).timeout
	t.equal(String(current_scene.scene_file_path) if current_scene != null else "", paths[1], "the newest scene wins")
	t.truth(root.get_node_or_null("SceneCurtain") == null, "and the curtain lifts and goes")

	Motion.change_scene(app, paths[0])
	t.truth(Motion.leaving(self), "a change is on its way")
	Motion.cancel_change(self)  # the menu does this for a choice that stays
	t.truth(not Motion.leaving(self), "a choice made in the fade calls it off")
	await create_timer(1.0).timeout
	t.equal(String(current_scene.scene_file_path) if current_scene != null else "", paths[1], "the scene stays")
	t.truth(root.get_node_or_null("SceneCurtain") == null, "and the dark lifts")

	var settings := root.get_node("Settings")
	var was: Variant = settings.get_value("display/reduced_motion")
	settings.set_value("display/reduced_motion", true)
	Motion.change_scene(app, paths[0])
	t.truth(root.get_node_or_null("SceneCurtain") == null, "reduced motion: no curtain")
	for _i in 3:
		await process_frame
	t.equal(String(current_scene.scene_file_path) if current_scene != null else "", paths[0], "the scene switches at once")
	settings.set_value("display/reduced_motion", was)
	current_scene.queue_free()
	for path: String in paths:
		DirAccess.remove_absolute(path)
