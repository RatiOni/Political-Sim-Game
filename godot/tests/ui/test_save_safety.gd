extends SceneTree

## Regressions from the review of the UX defect pass: a quick save that lands
## on another campaign's slot, a failed load that leaves the slot aimed at the
## broken save, N throwing away a budget draft, a held clock that reads as
## running, and save notices hidden at 1280x720.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")
const OTHER := "zz_safety_other"
const EMPTY := "zz_safety_empty"
const BROKEN := "zz_safety_broken"


func _initialize() -> void:
	_run.call_deferred()


func _wipe() -> void:
	for slot in [OTHER, EMPTY, BROKEN]:
		for suffix in ["", ".tmp", ".bak"]:
			var path := "user://saves/%s.json%s" % [slot, suffix]
			if FileAccess.file_exists(path):
				DirAccess.remove_absolute(path)


func _newest_overlay() -> Node:
	var open := get_nodes_in_group(Overlay.GROUP)
	return open[-1] if not open.is_empty() else null


func _run() -> void:
	var t = TestSupportScript.new()
	_wipe()
	var h = AppHarness.new(self, OTHER)
	var app: Node = await h.fresh()

	# Campaign A saves into OTHER; then a new campaign starts with the slot
	# still pointing there, as it does after "New campaign" from the menu.
	app._do_save()
	t.truth(FileAccess.file_exists("user://saves/%s.json" % OTHER), "campaign A is saved")
	app._do_new_campaign()
	var empty_only: Array[String] = [EMPTY]
	var other_only: Array[String] = [OTHER]
	var chosen: String = await app._quick_save_slot(empty_only)
	t.equal(chosen, EMPTY, "a new campaign's quick save takes an empty slot, not campaign A's")
	app.save_slot = EMPTY
	app._do_save()
	chosen = await app._quick_save_slot(other_only)
	t.equal(chosen, EMPTY, "once it has saved, quick save keeps to its own slot")

	# A load that fails leaves the slot where it was.
	DirAccess.make_dir_recursive_absolute("user://saves")
	var file := FileAccess.open("user://saves/%s.json" % BROKEN, FileAccess.WRITE)
	file.store_string("not a save")
	file.close()
	t.truth(not app._load_from(BROKEN), "a broken save does not load")
	t.equal(app.save_slot, EMPTY, "and the campaign still saves where it did")

	# N with an untabled budget draft asks before leaving the desk.
	await app._go_to_desk("budget")
	app._budget_level_draft = 1.0
	app._decisions = [{"event_id": "zz_not_an_event"}]
	app._next_decision()
	await h.frames()
	var prompt := _newest_overlay()
	t.truth(prompt is ConfirmPrompt, "the next-decision key asks before discarding a draft")
	if prompt != null:
		(prompt.find_child("Choice_stay", true, false) as Button).pressed.emit()
	await h.frames()
	t.truth(app._budget_open and app._budget_level_draft >= 0.0, "keeping it stays on the budget with the draft")

	# The clock held by the draft reads as stopped, even though play was pressed.
	app._paused = false
	app._refresh_controls()
	var date: Label = app.find_child("DateLabel", true, false)
	t.truth(date.text.to_upper().contains("HELD") and not date.text.to_upper().contains("SPEED"), "a held clock says it is held, not running (%s)" % date.text)

	# Notices stay in the header at 1280x720.
	root.size = Vector2i(1280, 720)
	app._resize_layout()
	await h.frames(3)
	t.truth(app.find_child("PreviewStatus", true, false).visible, "the header notice survives the compact layout")

	h.finish()
	_wipe()
	quit(t.finish())
