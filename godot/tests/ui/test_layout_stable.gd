extends SceneTree

## After long play the dashboard slid ~45 px left.
## Long play and the longest texts must never widen the root past the window.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")
const LONG := "FOREIGN AFFAIRS AT 106% LOAD AND A VERY LONG TITLE INDEED, LONGER THAN ANY ROW"


func _initialize() -> void:
	_run.call_deferred()


func _widest(node: Node, out: Dictionary) -> void:
	if node is Control and (node as Control).is_visible_in_tree():
		out[String((node as Control).get_path())] = (node as Control).get_combined_minimum_size().x
		for child in node.get_children():
			_widest(child, out)


func _check(t, app: Control, base: Dictionary, label: String) -> void:
	var now := {}
	_widest(app, now)
	t.truth(app.position.is_equal_approx(base["_pos"]) and app.size.is_equal_approx(base["_size"]),
		"%s: root stays put (%s %s) via %s" % [label, app.position, app.size, _chain(app, base, now)])


## The path of containers that carried the growth up to the root.
func _chain(node: Node, base: Dictionary, now: Dictionary) -> Array:
	var out := []
	while node is Container:
		var best: Node = null
		var most := 0.5
		for child in node.get_children():
			var k := String(child.get_path()) if child is Control else ""
			if base.has(k) and now.has(k) and now[k] - base[k] > most:
				most = now[k] - base[k]
				best = child
		if best == null:
			break
		out.append("%s +%.0f" % [best.name, most])
		node = best
	return out


func _run() -> void:
	var t = TestSupportScript.new()
	var h = AppHarness.new(self, "test_layout_stable")
	for window in [Vector2i(1920, 1080), Vector2i(1280, 720)]:
		var app: Control = await h.fresh()
		root.size = window
		app._resize_layout()
		await h.frames(4)
		var base := {}
		_widest(app, base)
		base["_pos"] = app.position
		base["_size"] = app.size
		for month in (40 if window.x == 1920 else 14):
			for _d in 30:
				app._game.advance_day()
			app._flush_snapshot()
			await h.frames(1)
			_check(t, app, base, "%s month %d" % [window, month])
		var snap: Dictionary = app.snapshot.duplicate(true)
		var tiers: Dictionary = snap.get("tiers", {})
		var need := {"title": LONG, "detail": LONG, "due_text": "in 30 days", "lapse_text": LONG, "route": {}}
		app._needs.show_items([need, need, need, need], 99)
		app._touches.show_items([{"title": LONG, "tag": "RELATIONS +0.06"}])
		app._this_month.show_items([{"id": "a", "label": LONG, "currency": "ministry", "portfolio": "INTERIOR", "added_load": 2.0}])
		await h.frames(3)
		_check(t, app, base, "%s long titles" % window)
	h.finish()
	quit(t.finish())
