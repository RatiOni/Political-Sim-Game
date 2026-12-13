extends SceneTree

## The brief for a region the
## separatists hold (Vetrenka) leads with who holds it and what that blocks,
## offers what the government can still do there, and keeps the programme it
## cannot run to one muted line. Another region's brief is unchanged, and the
## brief keeps its size either way.

const T = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t = T.new()
	var h = AppHarness.new(self, "test_held_region_brief")
	var app: Node = await h.fresh("government")
	var game: Node = root.get_node("NativeGame")
	var brief: Control = app.find_child("RegionBrief", true, false)
	var choice: OptionButton = brief.find_child("ProgramChoice", true, false)
	var action: Button = brief.find_child("RegionAction", true, false)
	for size in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		root.size = size
		app._resize_layout()
		await h.frames(3)
		app._select_region("kostrel")
		await h.frames(3)
		var brief_size := brief.size
		t.equal(String(app._selected_region_row().get("control", "")) != "separatist", true, "%d: sanity: the state holds Kostrel" % size.y)
		t.equal(brief.find_child("RegionId", true, false).theme_type_variation, &"Muted", "%d: a held region's standing stays muted" % size.y)
		t.truth(action.text.begins_with("Launch") or action.text == "Launch programme", "%d: and its brief launches programmes (%s)" % [size.y, action.text])

		app._select_region("vetrenka")
		await h.frames(3)
		var row: Dictionary = app._selected_region_row()
		t.equal(String(row.get("control", "")), "separatist", "%d: sanity: Vetrenka is held by separatists" % size.y)
		var name_label: Label = brief.find_child("RegionName", true, false)
		t.truth(name_label.text == "Vetrenka" and name_label.theme_type_variation == &"Headline", "%d: the serif heading names it" % size.y)
		var standing: Label = brief.find_child("RegionId", true, false)
		t.equal(standing.text, "Held by separatists. The state governs none of it.", "%d: who holds it comes first" % size.y)
		t.equal(standing.theme_type_variation, &"", "%d: in full ink, not muted" % size.y)
		var blocks := String((brief.find_child("RegionMetrics", true, false) as Label).text)
		var any_programme: bool = (row.get("program_options", []) as Array).any(func(o: Dictionary) -> bool: return bool(o.get("eligible", false)))
		t.truth(blocks.begins_with("Blocked here: "), "%d: then what that blocks (%s)" % [size.y, blocks])
		t.equal(blocks.contains("new programmes"), not any_programme, "%d: programmes are named blocked only when none can run" % size.y)
		t.truth(blocks.contains("What you can do:"), "%d: then what you can do" % size.y)
		var options: Array = app.snapshot.get("security", {}).get("options", [])
		t.truth(not options.is_empty(), "%d: sanity: the security model offers actions" % size.y)
		t.equal(choice.item_count, options.size(), "%d: the dropdown offers each of them" % size.y)
		t.truth(choice.get_item_text(0).begins_with(String(options[0]["label"])), "%d: by name (%s)" % [size.y, choice.get_item_text(0)])
		t.equal(action.text, String(options[0]["label"]), "%d: and the button does the one chosen" % size.y)
		t.equal(action.disabled, not bool(options[0].get("enabled", false)), "%d: when the model allows it" % size.y)
		t.equal((brief.find_child("ProgrammeStatus", true, false) as Label).text, app.HELD_PROGRAMME_LINE, "%d: the programme is one muted line" % size.y)
		t.equal(brief.size, brief_size, "%d: and the brief keeps its size" % size.y)

	# At the start every action waits on the original talks (a reason on
	# hover, the button off). Once the talks have failed, they open.
	t.truth(action.disabled and action.tooltip_text != "", "while the talks run the action is off and says why (%s)" % action.tooltip_text)
	game._state.campaign_meta["vetrenka_status"] = "talks_failed"
	game.invalidate_snapshot()
	app.apply_snapshot(game.snapshot())
	await h.frames(3)
	var enabled := -1
	var options: Array = app.snapshot.get("security", {}).get("options", [])
	for i in options.size():
		if bool(options[i].get("enabled", false)):
			enabled = i
			break
	t.truth(enabled >= 0, "sanity: after failed talks an action is open")
	if enabled >= 0:
		choice.select(enabled)
		choice.item_selected.emit(enabled)
		await h.frames(2)
		t.equal(action.text, String(options[enabled]["label"]), "choosing another action changes the button")
		var before: int = game.snapshot().get("security", {}).hash()
		action.pressed.emit()
		await h.frames(3)
		t.truth(game.snapshot().get("security", {}).hash() != before, "and pressing it acts through the security model")
	app._select_region("kostrel")
	await h.frames(3)
	t.equal(app._security_kind, "", "leaving Vetrenka puts the programmes back")
	t.truth((brief.find_child("ProgrammeStatus", true, false) as Label).text != app.HELD_PROGRAMME_LINE, "with their own status line")
	h.finish()
	quit(t.finish())
