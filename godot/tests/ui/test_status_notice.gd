extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t = TestSupportScript.new()
	var header := Label.new()
	var footer := Label.new()
	root.add_child(header)
	root.add_child(footer)
	var notice := StatusNotice.new()
	root.add_child(notice)
	notice.bind(header, footer)
	notice.seconds = 0.1
	t.equal(header.text, "", "an idle header says nothing")
	# U21: the header shows a short form, the footer the full sentence.
	notice.say("Saved to Slot 1", false, "SAVED")
	t.equal(header.text, "SAVED", "the header shows the short form")
	t.equal(footer.text, "Saved to Slot 1", "and the footer the whole sentence")
	notice.say("Autosaved", false, "", false)
	t.equal([header.text, footer.text], ["Autosaved", "Saved to Slot 1"], "a header-only notice leaves the footer be")
	notice.say("Autosaved")
	t.equal(header.text, "Autosaved", "a notice inside the budget shows whole")
	notice.say("Refused: not enough political capital", true)
	t.equal(header.text, "REFUSED", "a long failure with no short form says REFUSED")
	t.equal(footer.text, "Refused: not enough political capital", "with the reason in the footer")
	notice.say("The cabinet reshuffle is complete")
	t.equal(header.text, "DONE", "a long success with no short form says DONE")
	notice.say("Saved to Slot 1", false, "SAVED")
	t.equal(header.get_theme_color("font_color"), UiPalette.GOOD, "a success is green")
	await create_timer(0.3).timeout
	t.equal(header.text, "", "and clears after a moment")
	t.truth(footer.text.contains("Saved to Slot 1"), "while the footer keeps the last notice")
	notice.say("Save failed: disk full", true)
	t.equal(header.get_theme_color("font_color"), UiPalette.BAD, "a failure is red")

	var h = AppHarness.new(self, "test_status_notice")
	var app: Node = await h.fresh()
	await h.tick(2)
	t.equal(app.find_child("PreviewStatus", true, false).text, "", "a day passing says nothing in the header")
	app._do_save()
	t.equal(app.find_child("PreviewStatus", true, false).text, "SAVED", "a save says so")

	# The budget is measured from the real font in the real slot at 1280x720.
	root.size = Vector2i(1280, 720)
	app._resize_layout()
	await h.frames(2)
	var slot: Label = app.find_child("PreviewStatus", true, false)
	var font := slot.get_theme_font("font")
	var font_size := slot.get_theme_font_size("font_size")
	var fits := 0
	while font.get_string_size("W".repeat(fits + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x <= slot.size.x:
		fits += 1
	print("HEADER NOTICE 720: %.0f px holds %d characters" % [slot.size.x, fits])
	t.truth(fits >= TextBudget.HEADER_NOTICE, "720: the slot holds the %d-character budget (%d)" % [TextBudget.HEADER_NOTICE, fits])
	t.truth(not TextBudget.fits("W".repeat(TextBudget.HEADER_NOTICE + 1), TextBudget.HEADER_NOTICE), "and one more is over it")
	h.finish()
	quit(t.finish())
