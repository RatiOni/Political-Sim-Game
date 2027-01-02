extends SceneTree

## The "Reading text" size
## reaches the desks. At the largest size, at 1280x720 and 1920x1080, every
## desk keeps its size; its prose grows, and only inside the desk's scroll.
## Fixed rows (figures, buttons, the cabinet table) keep their size by rule.

const T = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")
const SettingsScript = preload("res://scripts/settings.gd")
const OWN_SETTINGS := "user://test_desk_text_size.cfg"
## Desks whose prose must follow the setting.
const PROSE_DESKS := ["legislation", "diplomacy", "situation"]

var h
var app: Node


func _initialize() -> void:
	_run.call_deferred()


func _panel(desk: String) -> Control:
	var names := {"budget": "BudgetPanel", "legislation": "LegislationPanel", "diplomacy": "DiplomacyPanel",
		"records": "RecordsPanel", "world": "WorldPanel", "cabinet": "CabinetPanel", "situation": "SituationPanel"}
	return app.find_child(names[desk], true, false)


func _open(desk: String) -> void:
	app._close_all_desks()
	if desk == "situation":
		app._open_situation(String(app.snapshot["situations"][0]["event_id"]))
	else:
		await app._go_to_desk(desk)
	app._resize_layout()
	await h.frames(3)


func _in_scroll(node: Node, stop: Node) -> bool:
	var p := node.get_parent()
	while p != null and p != stop:
		if p is ScrollContainer:
			return true
		p = p.get_parent()
	return false


func _reading(panel: Node) -> Array:
	return get_nodes_in_group(ReadingText.GROUP).filter(func(n: Node) -> bool: return panel.is_ancestor_of(n) and (n as Control).is_visible_in_tree())


func _run() -> void:
	var t = T.new()
	h = AppHarness.new(self, "test_desk_text_size")
	h.allow(600.0)
	app = await h.fresh("government")
	var settings: Node = root.get_node("Settings")
	settings.path = OWN_SETTINGS  # the shared harness settings never see the large size
	var game: Node = root.get_node("NativeGame")
	var notes: Array[String] = []
	EventsSim._arrive(game._state, EventsSim.event_by_id("vetrenka_friction"), "", notes)
	game.invalidate_snapshot()
	app.apply_snapshot(game.snapshot())
	await h.frames(2)
	var largest: float = SettingsScript.TEXT_SIZES[-1]
	for size in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		root.size = size
		for desk: String in ["budget", "legislation", "diplomacy", "records", "world", "cabinet", "situation"]:
			var tag := "%d %s" % [size.y, desk]
			settings.set_value("display/text_size", 1.0)
			await _open(desk)
			var panel := _panel(desk)
			t.truth(panel != null and panel.is_visible_in_tree(), "%s: the desk opens" % tag)
			if panel == null:
				continue
			var rect := panel.get_global_rect()
			var base := {}
			for label: Label in _reading(panel):
				base[label] = label.get_theme_font_size("font_size")
			settings.set_value("display/text_size", largest)
			await h.frames(3)
			t.truth(panel.get_global_rect().is_equal_approx(rect), "%s: the desk keeps its size at %d%% (%s -> %s)" % [tag, roundi(largest * 100.0), rect, panel.get_global_rect()])
			var grown := _reading(panel)
			if desk in PROSE_DESKS:
				t.truth(not grown.is_empty(), "%s: its prose follows the setting" % tag)
			for label: Label in grown:
				t.equal(label.get_theme_font_size("font_size"), roundi(int(base.get(label, label.get_meta("reading_base"))) * largest), "%s: %s grows" % [tag, label.name])
				t.truth(_in_scroll(label, panel), "%s: %s grows inside the desk's scroll" % [tag, label.name])
			# Opened again at the large size, a desk keeps it (the desks that set their
			# own sizes used to drop the setting).
			if desk in PROSE_DESKS:
				var sizes := grown.map(func(l: Label) -> Array: return [l.name, l.get_theme_font_size("font_size")])
				await _open(desk)
				t.equal(_reading(panel).map(func(l: Label) -> Array: return [l.name, l.get_theme_font_size("font_size")]), sizes, "%s: and it opens at that size too" % tag)
	settings.set_value("display/text_size", 1.0)
	DirAccess.remove_absolute(OWN_SETTINGS)
	h.finish()
	quit(t.finish())

