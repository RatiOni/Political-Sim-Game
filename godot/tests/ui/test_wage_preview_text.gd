extends SceneTree

## QA plan item 3 (18 Nov review): on day one of a real campaign, with no
## seeding, the bill desk's on-screen preview for the wage bill reads a reach
## above zero, never "Up to 0%". Read from the label the player sees.

const T = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")
const LAW := "minimum_wage_act"


func _initialize() -> void:
	_run.call_deferred()


func _gets_line(app: Node) -> Label:
	var gets: Node = app.find_child("LegislationPanel", true, false).find_child("BillGetsIt", true, false)
	for line: Label in gets.get_children():
		if line.text.begins_with("Gets it:"):
			return line
	return null


func _run() -> void:
	var t = T.new()
	var h = AppHarness.new(self, "test_wage_preview_text")
	var app: Node = await h.fresh("government")
	var state: GameState = root.get_node("NativeGame")._state
	for size in [Vector2i(1920, 1080), Vector2i(1280, 720)]:
		root.size = size
		app._resize_layout()
		app._open_legislation()
		await h.frames(3)
		app._selected_bill_id = LAW
		app._refresh_legislation()
		await h.frames(3)
		var line := _gets_line(app)
		t.truth(line != null and line.is_visible_in_tree(), "%d: the wage bill shows who gets it" % size.y)
		if line == null:
			continue
		var reach := LawDelivery._pct(LawDelivery.ceiling(state, LAW))
		t.truth(LawDelivery.ceiling(state, LAW) > 0.0, "%d: sanity: day one has a real reach" % size.y)
		t.truth(line.text.contains("Up to %s" % reach), "%d: the line says the reach the model computes (%s)" % [size.y, line.text])
		t.truth(not line.text.contains("Up to 0%"), "%d: never up to 0%% (%s)" % [size.y, line.text])
		app._go_to_desk("map")
		await h.frames(2)
	h.finish()
	quit(t.finish())
