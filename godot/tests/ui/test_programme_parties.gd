extends SceneTree

## The region brief names the parties the programme
## in view helps and costs; the dossier does the same for a running programme and
## for a finished one. At both window sizes the brief keeps its size however long
## the sentence, and the full layout keeps the floor it had (it starts at 850).

const T = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")


func _initialize() -> void:
	_run.call_deferred()


## The parties `program` moves in `region`, read from the catalogue's deltas and
## the snapshot's names, not from ProgrammeParties.
func _expected(program: String, region: Dictionary, factions: Array) -> Dictionary:
	var deltas: Dictionary = RegionsSim._program_definitions()[program].get("regional_support_deltas", {})
	var out := {"helps": [], "costs": []}
	for faction: Dictionary in factions:
		var move := float(deltas.get(faction["id"], 0.0))
		if move != 0.0 and (region["party_support"] as Dictionary).has(faction["id"]):
			(out["helps"] if move > 0.0 else out["costs"]).append(String(faction["short_name"]))
	return out


func _texts(app: Node) -> Array:
	var out: Array = []
	for child in app.find_child("RegionBody", true, false).get_children():
		if child is Label:
			out.append((child as Label).text)
	return out


func _run() -> void:
	var t = T.new()
	var h = AppHarness.new(self, "test_programme_parties")
	var app: Node = await h.fresh("government")
	var brief: Control = app.find_child("RegionBrief", true, false)
	var choice: OptionButton = brief.find_child("ProgramChoice", true, false)
	var label: Label = brief.find_child("ProgrammeParties", true, false)
	var box: Control = label.get_parent()
	var factions: Array = app.snapshot["factions"]
	t.truth(not factions.is_empty(), "sanity: the snapshot names the parties")

	for size in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		var window := "%d" % size.y
		root.size = size
		app._resize_layout()
		await h.frames(3)
		app._select_region("anera")
		await h.frames(3)
		var region: Dictionary = app._selected_region_row()
		var brief_size := brief.size
		var options: Array = region["program_options"]
		t.truth(options.size() >= 3, "%s: sanity: Anera offers programmes (%d)" % [window, options.size()])
		var saw_cost := false
		var saw_kind := false
		var saw_refused := false
		for i in options.size():
			choice.select(i)
			choice.item_selected.emit(i)
			await h.frames(2)
			var id := String(options[i]["id"])
			t.equal(app._selected_program_id, id, "%s: sanity: option %d is %s" % [window, i, id])
			var want := _expected(id, region, factions)
			var text := label.text
			# At 720 a refusal's own reason (up to five lines) takes the line's place.
			var refused: bool = not bool(options[i].get("eligible", false))
			var shown: bool = not (app._is_compact() and refused)
			saw_refused = saw_refused or refused
			if not shown:
				t.equal(text, "", "%s: %s: refused, the reason has the room, not the parties" % [window, id])
				t.equal(box.size.y, 0.0, "%s: %s: and the box gives it up" % [window, id])
			else:
				for name: String in want["helps"]:
					t.truth(text.contains(name) and text.begins_with("Helps "), "%s: %s: helped %s is named first (%s)" % [window, id, name, text])
				for name: String in want["costs"]:
					t.truth(text.contains(name) and text.find(name) > text.find("Costs "), "%s: %s: the rival %s comes after Costs (%s)" % [window, id, name, text])
				t.equal(text.contains("Costs "), not (want["costs"] as Array).is_empty(), "%s: %s: a cost clause only when it costs someone" % [window, id])
				t.equal(text == "", (want["helps"] as Array).is_empty() and (want["costs"] as Array).is_empty(), "%s: %s: no line only when it moves no party" % [window, id])
				t.equal(box.tooltip_text.begins_with(text) and text != "", text != "", "%s: %s: the whole line is the box's hover" % [window, id])
				saw_cost = saw_cost or text.contains("Costs ")
				saw_kind = saw_kind or (text != "" and not text.contains("Costs "))
				# Every sentence fits the box whole (three lines).
				t.equal(box.size.y, 54.0, "%s: %s: the box is three lines tall" % [window, id])
				t.truth(label.get_minimum_size().y <= box.size.y + 0.5, "%s: %s: the line fits its box (%.0f of %.0f)" % [window, id, label.get_minimum_size().y, box.size.y])
			t.equal(brief.size, brief_size, "%s: %s: the brief keeps its size" % [window, id])
		t.truth(saw_cost and saw_kind, "%s: sanity: Anera shows both a programme that costs a rival and one that costs none" % window)
		t.truth(saw_refused, "%s: sanity: Anera has a programme the state cannot run now" % window)
		var floor_limit := float(app.COMPACT_MAX_HEIGHT) if size.y >= 1000 else float(size.y)
		t.truth(app.get_combined_minimum_size().y <= floor_limit, "%s: the layout's floor stays under %.0f (%.0f)" % [window, floor_limit, app.get_combined_minimum_size().y])

		# Nothing selected, a held region: no line, and no hover on an empty box.
		app._select_region("vetrenka")
		await h.frames(3)
		t.equal(label.text, "", "%s: a held region names no parties" % window)
		t.equal(box.tooltip_text, "", "%s: and has no hover on the empty box" % window)
		t.equal(brief.size, brief_size, "%s: the brief keeps its size there too" % window)

	# A running programme: the brief and the dossier both say whom it moves.
	root.size = Vector2i(1280, 720)
	app._resize_layout()
	await h.frames(3)
	var result: Dictionary = app._game.start_regional_program("anera", "public_works")
	t.truth(bool(result.get("ok", false)), "a programme starts in Anera (%s)" % result.get("error", ""))
	app._flush_snapshot()
	app._select_region("anera")
	await h.frames(3)
	var running: Dictionary = app._selected_region_row()
	# At 720 its three lines keep pressure and jobless, each whole.
	var status: Label = app.find_child("RegionBrief", true, false).find_child("ProgrammeStatus")
	var status_lines := status.text.split("\n")
	t.truth(status_lines.size() == 3 and status_lines[0].begins_with("Pressure ") and status_lines[0].contains("Jobless "), "720: a running programme still shows pressure and jobless (%s)" % status.text)
	for status_line in status_lines:
		t.truth(status.get_theme_font("font").get_string_size(status_line, HORIZONTAL_ALIGNMENT_LEFT, -1, status.get_theme_font_size("font_size")).x <= status.size.x + 1.0, "720: and '%s' is whole" % status_line)
	var want := _expected("public_works", running, app.snapshot["factions"])
	t.truth(not (want["helps"] as Array).is_empty() and not (want["costs"] as Array).is_empty(), "sanity: public works helps parties and costs a rival")
	for name: String in want["helps"] + want["costs"]:
		t.truth(label.text.contains(name), "the brief of a running programme names %s (%s)" % [name, label.text])
	app._open_region_panel()
	await h.frames(3)
	var note := _texts(app).filter(func(s: String) -> bool: return s.contains(" — month "))
	t.equal(note.size(), 1, "the dossier has one running-programme note (%s)" % [note])
	if note.size() == 1:
		for name: String in want["helps"] + want["costs"]:
			t.truth(String(note[0]).contains(name), "the dossier note names %s (%s)" % [name, note[0]])
	t.truth(app.get_combined_minimum_size().y <= 720.0, "and still fits 720 high (%.0f)" % app.get_combined_minimum_size().y)

	# Finished: the dated line goes on to say who gained and who lost.
	var duration: int = running["active_program"]["duration"]
	for i in duration:
		app._game._state.turn += 1
		RegionsSim.simulate(app._game._state)
	app._game.invalidate_snapshot()
	app.apply_snapshot(app._game.snapshot())
	await h.frames(3)
	var finished := _texts(app).filter(func(s: String) -> bool: return s.contains(" finished in "))
	t.equal(finished.size(), 1, "the dossier lists the finished programme (%s)" % [_texts(app)])
	if finished.size() == 1:
		t.truth(String(finished[0]).contains("Raised support for ") and String(finished[0]).contains(" lost ground"), "and who gained and lost (%s)" % finished[0])
	h.finish()
	quit(t.finish())
