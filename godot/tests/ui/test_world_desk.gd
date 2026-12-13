extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")


func _initialize() -> void:
	_run.call_deferred()


func _rects(app: Node) -> Array:
	var out: Array = []
	for n in ["Header", "NationalPanel", "MonthlyReport"]:
		out.append((app.find_child(n, true, false) as Control).get_global_rect())
	return out


func _run() -> void:
	var t = TestSupportScript.new()
	var h = AppHarness.new(self, "test_world_desk")
	var app: Node = await h.fresh()
	root.size = Vector2i(1920, 1080)
	app._resize_layout()
	await h.frames(4)
	var header: Control = app.find_child("Header", true, false)
	t.truth(header.get_combined_minimum_size().x <= header.size.x, "the header still fits at 1920 (%.0f of %.0f)" % [header.get_combined_minimum_size().x, header.size.x])

	var desk: WorldDesk = app.find_child("WorldPanel", true, false)
	t.truth(not desk.visible, "the World page starts closed")
	var before := _rects(app)
	await app._go_to_desk("world")
	await h.frames(4)
	t.truth(desk.visible, "the nav entry opens it")
	t.equal(app._open_desk_name(), "world", "and the app knows which desk is open")
	t.equal(_rects(app), before, "opening it moves nothing else")

	var rows := desk.find_child("SphereRows", true, false)
	t.equal(rows.get_child_count(), SphereSim.POWERS.size(), "one row per power")
	var bar: WorldDesk.SphereBar = desk.find_child("SphereBar", true, false)
	t.equal(bar.segments.size(), SphereSim.POWERS.size() + 1, "the bar has every segment")
	var regional: WorldDesk.SphereBar = desk.find_child("RegionalBar", true, false)
	t.equal(regional.segments.size(), SphereSim.POWERS.size() + 1, "the regional bar has every segment")
	var bar_height := regional.get_combined_minimum_size().y
	var unseeded: Dictionary = app.snapshot["spheres"].duplicate(true)
	unseeded["regional_balance"] = []
	desk.refresh(unseeded)
	t.equal(regional.segments, [], "an unseeded region draws nothing")
	t.equal(regional.get_combined_minimum_size().y, bar_height, "and keeps its height")
	desk.refresh(app.snapshot["spheres"])
	t.truth(String((desk.find_child("PlayerLine", true, false) as Label).text).contains("contested"), "Ardenia's position is stated")

	var first := rows.get_child(0)
	var model: Dictionary = app.snapshot["spheres"].duplicate(true)
	desk.refresh(model)
	t.truth(rows.get_child(0) == first, "an unchanged day rebuilds nothing")
	model["powers"][0]["share"] = 0.99
	desk.refresh(model)
	t.truth(rows.get_child(0) != first, "a changed month does")

	await app._go_to_desk("world")
	await h.frames(2)
	t.truth(not desk.visible, "the same entry closes it")
	t.equal(_rects(app), before, "and closing it moves nothing either")

	root.size = Vector2i(1280, 720)
	app._resize_layout()
	await h.frames(4)
	t.truth(app.get_combined_minimum_size().x <= 1280.0, "the dashboard still fits 1280 wide")
	t.truth(app.get_combined_minimum_size().y <= 720.0, "and 720 high")
	await app._go_to_desk("world")
	await h.frames(4)
	t.truth(app.get_combined_minimum_size().y <= 720.0, "with the World page open too")

	var contested := {"status": "contested", "sphere": "concert", "rival": "krasova", "shares": []}
	var aligned := {"status": "aligned", "sphere": "krasova", "rival": "", "shares": []}
	t.truth(WorldDesk.player_line(contested).contains("contested"), "the line says contested when it is")
	t.truth(WorldDesk.player_line(aligned).contains("Krasova") and not WorldDesk.player_line(aligned).contains("contested"), "and names the power when aligned")
	h.finish()
	quit(t.finish())
