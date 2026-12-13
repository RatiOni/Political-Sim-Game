extends SceneTree

## The situation screen's lapse block shows every
## effect of the default, at one fixed height sized for the longest default.
## Every arrivable event, at 1280x720 and 1920x1080: the block shows every
## line it has, names each effect, and never changes height.

const T = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t = T.new()
	var h = AppHarness.new(self, "test_lapse_block")
	var app: Node = await h.fresh("government")
	var game: Node = root.get_node("NativeGame")
	var notes: Array[String] = []
	for event: Dictionary in EventsSim.catalog():
		if EventsSim.is_playable(event):
			EventsSim._arrive(game._state, event, "", notes)
	game.invalidate_snapshot()
	app.apply_snapshot(game.snapshot())
	await h.frames(2)
	var rows: Array = app.snapshot.get("situations", [])
	t.truth(rows.size() >= 60, "sanity: the arrivable events are waiting (%d)" % rows.size())
	var most := 0
	var none := 0
	for row: Dictionary in rows:
		for option: Dictionary in row.get("options", []):
			if option.get("is_default", false):
				most = maxi(most, (option.get("preview", []) as Array).size())
				none += 1 if (option.get("preview", []) as Array).is_empty() else 0
	t.truth(most >= 5, "sanity: a default with five effects is among them (%d)" % most)
	t.truth(none >= 1, "sanity: and one with none")
	for size in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		root.size = size
		app._resize_layout()
		await h.frames(2)
		var height := -1.0
		var tallest := 0
		for row: Dictionary in rows:
			var tag := "%d %s" % [size.y, row["event_id"]]
			app._close_all_desks()
			app._selected_event_id = String(row["event_id"])
			app._situation_open = true
			app._refresh_situation()
			app._resize_layout()
			await h.frames(2)
			var lapse: EffectText = app.find_child("SituationPanel", true, false).find_child("SituationDefault", true, false)
			tallest = maxi(tallest, lapse.get_line_count())
			t.truth(lapse.get_line_count() <= lapse.max_lines_visible, "%s: the block shows every line (%d of %d)" % [tag, lapse.get_line_count(), lapse.max_lines_visible])
			if height < 0.0:
				height = lapse.size.y
			t.equal(lapse.size.y, height, "%s: the block keeps its height" % tag)
			for option: Dictionary in row.get("options", []):
				if option.get("is_default", false):
					for effect in option.get("preview", []):
						var shown: String = String(effect) if size.y > 720 else app.situation_lapse({"label": "", "preview": [effect]}, true).get_slice("\n", 1)
						t.truth(lapse.plain().contains(shown), "%s: names %s" % [tag, shown])
		print("LAPSE %d: tallest default %d lines, block %d lines, %.0f px" % [size.y, tallest,
			(app.find_child("SituationDefault", true, false) as EffectText).max_lines_visible, height])
	h.finish()
	quit(t.finish())
