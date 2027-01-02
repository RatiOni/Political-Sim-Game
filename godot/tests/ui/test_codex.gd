extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t = TestSupportScript.new()
	var h = AppHarness.new(self, "test_codex")
	var app: Node = await h.fresh()
	await h.frames(2)
	var button: Button = app.find_child("CodexButton", true, false)
	t.truth(button != null and button.is_visible_in_tree(), "the dashboard offers the codex")
	button.pressed.emit()
	await h.frames(2)
	var open: Array = get_nodes_in_group(Overlay.GROUP)
	t.truth(open.size() == 1 and open[0] is Codex, "it opens the codex")
	var codex: Codex = open[0]
	t.truth(app._clock_held(), "the clock holds while reading")
	var title: Label = codex.find_child("EntryTitle", true, false)
	t.truth(title.text.contains("TERZHAN"), "it opens on the first entry of history (%s)" % title.text)
	# No entry's title is cut, in any section, at either size.
	for size in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		codex.close()
		root.size = size
		app._resize_layout()
		await h.frames(20)
		button.pressed.emit()
		await h.frames(3)
		codex = get_nodes_in_group(Overlay.GROUP)[0]
		for s in codex._sections.size():
			codex.show_section(s)
			await h.frames(2)
			for row: CellButton in codex._entry_list.get_children():
				var words := row.label_text()
				var width := row.get_theme_font("font", "Label").get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, row.get_theme_font_size("font_size", "Label")).x
				t.truth(width <= row.size.x - 16.0, "%d: '%s' reads whole (%.0f of %.0f)" % [size.y, row.text, width, row.size.x - 16.0])
		var pane: Control = codex.find_child("EntryBody", true, false)
		t.truth(pane.size.x >= 380.0 and pane.get_global_rect().end.x <= codex.find_child("Columns", true, false).get_global_rect().end.x, "%d: and the reading pane keeps its room (%.0f px)" % [size.y, pane.size.x])
	(codex.find_child("Section_6", true, false) as Button).pressed.emit()
	await h.frames(1)
	t.truth(bool((codex.find_child("Section_6", true, false) as Button).get_meta("active")), "choosing a section marks it")
	t.truth(not bool((codex.find_child("Section_0", true, false) as Button).get_meta("active")), "and unmarks the last")
	(codex.find_child("Entry_1", true, false) as Button).pressed.emit()
	await h.frames(1)
	t.truth(String((codex.find_child("EntryBody", true, false) as Label).text).length() > 20, "an entry reads")
	var body: Label = codex.find_child("EntryBody", true, false)
	t.truth(body.size.x <= 900.0, "the reading line stays near seventy characters (%.0f px)" % body.size.x)
	(codex.find_child("CloseCodexButton", true, false) as Button).pressed.emit()
	await h.frames(2)
	t.truth(not Overlay.any_open(self), "close puts it away")
	h.finish()
	quit(t.finish())
