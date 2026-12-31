extends SceneTree

## The screens read the engine's own snapshot sections (no deep copy, U4), so no
## screen may write into them: a fresh build is applied, every desk, map and
## window is opened, and each of the engine's builds must come out as it went in.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t = TestSupportScript.new()
	var h = AppHarness.new(self, "test_snapshot_untouched")
	for role in ["contextual", "opposition"]:
		var app: Node = await h.fresh(role)
		var first_month := int(app.snapshot.get("date", {}).get("turn", 0))
		for _day in 70:  # past a month close, with its beats and reports
			if int(app.snapshot.get("date", {}).get("turn", 0)) > first_month:
				break
			await _close_windows(h)
			app._close_all_desks()
			await h.tick(1)
		t.truth(int(app.snapshot.get("date", {}).get("turn", 0)) > first_month, "%s: a month closed" % role)
		await _close_windows(h)
		app._paused = true  # no day passes while the screens are open
		var builds: Array = []  # [the engine's dictionary, its deep copy] per build
		var keep := func(snap: Dictionary) -> void: builds.append([snap, snap.duplicate(true)])
		app._game.state_changed.connect(keep)
		var held: Dictionary = app._game.snapshot()  # a fresh build no screen has read
		keep.call(held)
		app._reset_desks()  # so every painter runs again on it
		app.apply_snapshot(held)
		t.truth(is_same(app.snapshot.get("factions"), held.get("factions")), "%s: the screens read the engine's own sections" % role)
		await _open_everything(app, h)
		app._game.state_changed.disconnect(keep)
		var written: Array = []
		for pair: Array in builds:
			var engine: Dictionary = pair[0]
			var copy: Dictionary = pair[1]
			written.append_array(copy.keys().filter(func(key: Variant) -> bool: return copy[key] != engine.get(key)))
			written.append_array(engine.keys().filter(func(key: Variant) -> bool: return not copy.has(key)))
		t.equal(written, [], "%s: no screen wrote into a section (%d builds)" % [role, builds.size()])
	# The comparison would see a write, even a reorder.
	var sample := {"rows": [1, 2]}
	var untouched := sample.duplicate(true)
	(sample["rows"] as Array).reverse()
	t.truth(sample != untouched, "the comparison catches a reorder")
	h.finish()
	quit(t.finish())


func _close_windows(h) -> void:
	for window in get_nodes_in_group(Overlay.GROUP):
		window.close()
	await h.frames(2)


func _open_everything(app: Node, h) -> void:
	for desk in ["budget", "legislation", "diplomacy", "records", "world", "cabinet"]:
		await app._go_to_desk(desk)
		await h.frames()
		for choice: OptionButton in app.find_children("*", "OptionButton", true, false):
			if choice.is_visible_in_tree() and choice.item_count > 1 and not choice.disabled:
				choice.select(1)
				choice.item_selected.emit(1)
				await h.frames(1)
		app._budget.reset_draft()  # a draft would make the next desk change ask first
		await _close_windows(h)
	for row: Dictionary in app.snapshot.get("situations", []):
		app._open_situation(String(row.get("event_id", "")))
		await h.frames()
		app._close_situation()
	await app._go_to_desk("records")
	for view in app._records_view.item_count:
		app._records_view.select(view)
		app._show_records_view()
		app._refresh_records()
		await h.frames(1)
	app._close_open_desk()
	for button: Button in app._map_modes.find_children("*", "Button", true, false):
		button.pressed.emit()
		await h.frames(1)
	var region := String((app.snapshot.get("regions", []) as Array)[0].get("id", ""))
	app._select_region(region)
	app._open_region_panel()
	await h.frames()
	app._close_region_panel()
	app._set_scope("world")
	await h.frames()
	app._show_country(String((app.snapshot.get("diplomacy", []) as Array)[0].get("id", "")))
	await h.frames()
	app._set_scope("ardenia")
	for window in ["_open_find", "_open_codex", "_open_reforms", "_open_wire", "_open_decision_list", "_open_politics", "_open_front_page"]:
		app.call(window)
		await h.frames()
		await _close_windows(h)
