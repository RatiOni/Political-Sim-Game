extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")


func _initialize() -> void:
	_run.call_deferred()


func _key(app: Node, code: Key) -> void:
	var key := InputEventKey.new()
	key.physical_keycode = code
	key.pressed = true
	app._unhandled_key_input(key)
	await process_frame


func _run() -> void:
	var t = TestSupportScript.new()
	var h = AppHarness.new(self, "test_world_scope")
	var app: Node = await h.fresh()
	var ardenia: Control = app.find_child("ArdeniaMap", true, false)
	var world: Control = app.find_child("WorldMap", true, false)
	var scope: Control = app.find_child("ScopeToggle", true, false)
	t.truth(world != null and scope != null, "the map panel offers Ardenia and the world")
	t.truth(not scope is OptionButton and scope.get_child_count() == 2, "as a two-button toggle, not a dropdown")
	t.equal([String(scope.get_child(0).name), String(scope.get_child(1).name)], ["Scope_world", "Scope_ardenia"], "WORLD on the left, ARDENIA on the right")
	t.equal(scope.get_index(), 0, "at the far left of the map bar")
	t.truth(bool(scope.get_child(1).get_meta("active")) and not bool(scope.get_child(0).get_meta("active")), "ARDENIA is lit at the start")
	t.truth(ardenia.visible and not world.visible, "it opens on Ardenia")
	var before: Vector2 = ardenia.size
	var toggle_at: Vector2 = scope.global_position
	await _key(app, KEY_W)
	await h.frames(2)
	t.truth(world.visible and not ardenia.visible, "W shows the world")
	t.equal(scope.global_position, toggle_at, "the toggle stays in one place on both maps")
	t.truth(world.size.is_equal_approx(before), "in the same place, so nothing reflows (%s vs %s)" % [world.size, before])
	t.truth(bool(scope.get_child(0).get_meta("active")) and not bool(scope.get_child(1).get_meta("active")), "the toggle lights WORLD")
	t.equal(String(app.find_child("MapHeader", true, false).find_child("Title").text), "", "and the header carries no title text")
	t.truth(app.find_child("WorldViewCycle", true, false).visible and not app.find_child("MapModeBar", true, false).visible, "the world's own views replace Ardenia's lenses")
	await _key(app, KEY_M)
	t.equal(String(world.get("view")), "physical", "M reaches the world's physical terrain in one step")
	world.country_selected.emit("krasova")
	await h.frames(2)
	var brief: Control = app.find_child("CountryBrief", true, false)
	t.truth(brief.visible and not app.find_child("RegionBrief", true, false).visible, "a country selected shows its brief")
	t.truth(world.size.is_equal_approx(before), "and its brief moves nothing either (%s)" % world.size)
	(brief.find_child("OpenInDiplomacy", true, false) as Button).pressed.emit()
	await h.frames(3)
	t.equal(app._open_desk_name(), "diplomacy", "the brief opens the Diplomacy desk")
	t.equal(app._selected_country_id, "krasova", "on that country")
	await app._go_to_desk("diplomacy")
	await h.frames(2)
	world.region_clicked.emit("vetrenka")
	await h.frames(2)
	t.truth(ardenia.visible and not world.visible, "Vetrenka on the world map returns to Ardenia")
	(scope.get_child(0) as Button).pressed.emit()
	await h.frames(2)
	t.truth(world.visible, "clicking WORLD shows the world")
	(scope.get_child(1) as Button).pressed.emit()
	await h.frames(2)
	t.truth(ardenia.visible and not world.visible, "and ARDENIA brings Ardenia back")
	t.equal(app.selected_region_id, "vetrenka", "with Vetrenka selected")
	h.finish()
	quit(t.finish())
