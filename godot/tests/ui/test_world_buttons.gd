extends SceneTree

## The header's desk and the map's
## scope were both "World". Now the desk is "World affairs" and the scope is
## "World map", each read whole at 1280x720 and 1920x1080.

const T = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t = T.new()
	var h = AppHarness.new(self, "test_world_buttons")
	var app: Node = await h.fresh("government")
	for size in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		root.size = size
		app._resize_layout()
		await h.frames(4)
		var desk: Button = app.find_child("WorldButton", true, false)
		var scope: Button = app.find_child("Scope_world", true, false)
		var home: Button = app.find_child("Scope_ardenia", true, false)
		t.equal(CellFit.full_text(desk), "[ WORLD AFFAIRS ]", "%d: the header opens World affairs" % size.y)
		t.equal(CellFit.full_text(scope), "[ WORLD MAP ]", "%d: the map switches to the World map" % size.y)
		t.equal(CellFit.full_text(home), "[ ARDENIA ]", "%d: and back to Ardenia" % size.y)
		for button in [desk, scope, home]:
			t.truth(button.is_visible_in_tree() and not CellFit.elided(button), "%d: %s reads whole" % [size.y, CellFit.full_text(button)])
		t.truth(app.get_combined_minimum_size().x <= float(size.x), "%d: the dashboard still fits the window (%.0f)" % [size.y, app.get_combined_minimum_size().x])
		t.truth(desk.get_global_rect().end.x <= float(size.x) and scope.get_global_rect().end.x <= float(size.x), "%d: both on screen" % size.y)
	# The two still do different things.
	app.find_child("WorldButton", true, false).pressed.emit()
	await h.frames(4)
	t.truth(app.find_child("WorldPanel", true, false).is_visible_in_tree(), "World affairs opens the desk")
	t.equal(app._scope, "ardenia", "without switching the map")
	app._go_to_desk("world")
	await h.frames(2)
	(app.find_child("Scope_world", true, false) as Button).pressed.emit()
	await h.frames(4)
	t.equal(app._scope, "world", "World map switches the map")
	t.truth(not app.find_child("WorldPanel", true, false).is_visible_in_tree(), "without opening the desk")
	h.finish()
	quit(t.finish())
