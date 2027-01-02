extends SceneTree

## L1 (16-lessons-plan; placement spec 2026-11-18-people-and-causes-placement):
## the cause list. Its lines add up to its figure; the leftover lines show
## only when they hold something; an unchanged figure says so in one line.
## The list shows on hover, pins beside its figure on a click or Enter, stays
## inside the window at every anchor, and closes on Escape or a click
## elsewhere with the focus back on the figure.

const T = preload("res://scripts/native/testing/test_support.gd")
## Stand-ins for causes.json's "rows": the list prints the words it is given.
const WORDS := {"start": "At the start", "earlier": "Earlier causes", "drift": "Drift and small causes", "empty": "No change since the start"}
const FEW := {"start": {"value": 40, "day": "1993-03"}, "causes": [
	{"amount": 4, "day": "1994-03", "label": "You gave them Finance"},
	{"amount": -6, "day": "1994-01-15", "label": "You withdrew a bill"}],
	"drift": 0, "earlier": 0, "now": 38}


func _initialize() -> void:
	_run.call_deferred()


func _sum(rows: Array) -> int:
	var total := 0
	for row: Dictionary in rows:
		total += int(row["amount"])
	return total


func _kinds(rows: Array) -> Array:
	return rows.map(func(row: Dictionary) -> String: return String(row["kind"]))


func _press(keycode: Key) -> void:
	var down := InputEventKey.new()
	down.keycode = keycode
	down.physical_keycode = keycode
	down.pressed = true
	root.push_input(down)
	var up := down.duplicate() as InputEventKey
	up.pressed = false
	root.push_input(up)
	await process_frame


func _click() -> InputEventMouseButton:
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	return click


func _run() -> void:
	var t = T.new()

	# The lines and their sum.
	var rows: Array = CauseList.rows(FEW, WORDS)
	t.equal(_kinds(rows), ["start", "cause", "cause"], "a start line, then the causes; no leftover line at zero")
	t.equal(_sum(rows), int(FEW["now"]), "the lines add up to the figure")
	t.equal(CauseList.title("Loyalty", FEW), "Loyalty 38", "the title is the figure")
	var start_text := String(rows[0]["text"])
	t.equal(start_text.length(), CauseList.WIDTH, "a dated line is the list's full width (%d)" % CauseList.WIDTH)
	t.equal(start_text.substr(0, CauseList.AMOUNT_CHARS).strip_edges(), "40", "the start line carries the opening value")
	t.equal(start_text.substr(CauseList.AMOUNT_CHARS + 2, TextBudget.CAUSE_LABEL).strip_edges(), WORDS["start"], "in the words it was given")
	t.equal(start_text.substr(CauseList.WIDTH - CauseList.DATE_CHARS), "Mar 93", "and its month")
	t.equal(int(rows[0]["tone"]), 0, "the start line is plain")
	t.truth(String(rows[1]["text"]).strip_edges().begins_with("+4") and int(rows[1]["tone"]) == 1, "a gain prints its plus sign and inks good (%s)" % rows[1]["text"])
	t.truth(String(rows[2]["text"]).strip_edges().begins_with("−6") and int(rows[2]["tone"]) == -1, "a loss prints its minus sign and inks bad (%s)" % rows[2]["text"])
	t.truth(String(rows[2]["text"]).ends_with("Jan 94"), "a full date reads as its month too")
	t.equal(CauseList.signed(4), "+4", "signed: a gain")
	t.equal(CauseList.signed(-6), "−6", "signed: a loss")
	t.equal(CauseList.date_text("1994-12-01"), "Dec 94", "December reads Dec")
	t.equal(CauseList.date_text("soon"), "soon", "a date that is no date is kept as sent")

	# Leftover lines: shown only when they hold something.
	var both: Array = CauseList.rows(FEW.merged({"earlier": 3, "drift": -1, "now": 40}, true), WORDS)
	t.equal(_kinds(both), ["start", "cause", "cause", "earlier", "drift"], "non-zero earlier and drift lines show, in that order")
	t.equal(_sum(both), 40, "and the lines still add up")
	t.truth(String(both[3]["text"]).contains(WORDS["earlier"]) and String(both[3]["text"]).strip_edges().begins_with("+3"), "the earlier line carries its amount (%s)" % both[3]["text"])
	t.truth(String(both[4]["text"]).contains(WORDS["drift"]) and String(both[4]["text"]).strip_edges().begins_with("−1"), "and the drift line its own (%s)" % both[4]["text"])
	t.equal(_kinds(CauseList.rows(FEW.merged({"earlier": 3, "now": 41}, true), WORDS)), ["start", "cause", "cause", "earlier"], "earlier alone: no drift line")
	t.equal(_kinds(CauseList.rows(FEW.merged({"drift": -1, "now": 37}, true), WORDS)), ["start", "cause", "cause", "drift"], "drift alone: no earlier line")

	# The bound: six causes at most; anything past it folds into the earlier line.
	var many: Array = []
	for i in 8:
		many.append({"amount": i + 1, "day": "1995-%02d" % (i + 1), "label": "Cause %d" % i})
	var folded: Array = CauseList.rows({"start": {"value": 10, "day": "1993-01"}, "causes": many, "drift": -2, "earlier": 5, "now": 10 + 36 - 2 + 5}, WORDS)
	t.equal(folded.size(), 9, "never more than nine lines: start, six causes, earlier, drift")
	t.equal(_sum(folded), 49, "and with rows folded the lines still add up")
	t.equal(int(folded[7]["amount"]), 5 + 7 + 8, "the causes past six join the earlier line")
	var six: Array = CauseList.rows({"start": {"value": 10, "day": "1993-01"}, "causes": many.slice(0, 6), "drift": 0, "earlier": 0, "now": 31}, WORDS)
	t.equal(_kinds(six).count("earlier"), 0, "six causes fold nothing")

	# The empty case.
	var unchanged := {"start": {"value": 50, "day": "1993-01"}, "causes": [], "drift": 0, "earlier": 0, "now": 50}
	var empty: Array = CauseList.rows(unchanged, WORDS)
	t.equal(empty.size(), 1, "an unchanged figure has one line")
	t.equal(String(empty[0]["text"]), WORDS["empty"], "saying so, in the words given, in place of the start line")
	t.equal(_sum(empty), 50, "and it still accounts for the figure")
	t.equal(_kinds(CauseList.rows(unchanged.merged({"drift": 1, "now": 51}, true), WORDS)), ["start", "drift"], "drift alone is a change: the start line returns")

	# Labels fit their budget.
	var long_label := "W".repeat(TextBudget.CAUSE_LABEL + 1)
	var cut: Array = CauseList.rows({"start": {"value": 1, "day": "1993-01"}, "causes": [{"amount": 1, "day": "1993-02", "label": long_label},
		{"amount": 1, "day": "1993-03", "label": "W".repeat(TextBudget.CAUSE_LABEL)}], "drift": 0, "earlier": 0, "now": 3}, WORDS)
	t.truth(String(cut[1]["label"]).length() == TextBudget.CAUSE_LABEL and String(cut[1]["label"]).ends_with("…"), "a label past the budget is cut to it")
	t.equal(String(cut[2]["label"]), "W".repeat(TextBudget.CAUSE_LABEL), "a label at the budget reads whole")
	for row: Dictionary in rows + both + folded + cut:
		t.truth(String(row["text"]).length() <= CauseList.WIDTH, "no line is wider than the list (%d)" % String(row["text"]).length())

	# The list as drawn: title, optional lead, inked rows.
	var plain := CauseList.make("Loyalty", FEW, WORDS)
	t.equal((plain.get_child(0) as Label).text, "Loyalty 38", "the title line")
	t.equal((plain.get_child(0) as Label).get_theme_color("font_color"), UiPalette.TEXT, "in plain ink: a title is not a highlight")
	t.truth(plain.find_child("Lead", false, false) == null, "no lead line unless one is given")
	t.equal(plain.find_children("Row*", "Label", false, false).map(func(l: Label) -> Color: return l.get_theme_color("font_color")),
		[UiPalette.TEXT, UiPalette.GOOD, UiPalette.BAD], "rows ink plain, good, bad")
	plain.free()
	var stance_82 := "W".repeat(82)
	var led := CauseList.make("Loyalty", FEW, WORDS, "Led by Mara Veska\n" + stance_82)
	t.equal((led.find_child("Lead", false, false) as Label).text, "Led by Mara Veska", "a bloc's lead line sits under the title")
	var more: Label = led.find_child("LeadMore", false, false)
	t.truth(more != null and more.text == stance_82 and more.autowrap_mode != TextServer.AUTOWRAP_OFF and more.max_lines_visible == CauseList.LEAD_LINES, "the stance wraps whole on its own lines, two at most")
	t.truth(CauseList.make("Loyalty", FEW, WORDS, "Led by A").find_child("LeadMore", false, false) == null, "a lead without a second line has none")
	led.free()
	var bare := CauseList.make("Support", unchanged, WORDS)
	t.equal(bare.get_child_count(), 2, "the empty case draws the title and one line")
	bare.free()

	# Where the pinned list goes: beside the figure, inside the window, at every anchor.
	var list_size := Vector2(380, 230)
	for view in [Vector2(1280, 720), Vector2(1920, 1080)]:
		var anchors := {"top left": Rect2(20, 20, 200, 20), "middle": Rect2(view.x * 0.5, view.y * 0.5, 120, 20),
			"right edge": Rect2(view.x - 130, 200, 120, 20), "bottom edge": Rect2(300, view.y - 30, 200, 20),
			"bottom right": Rect2(view.x - 130, view.y - 30, 120, 20), "left edge": Rect2(0, 300, 60, 20)}
		for where: String in anchors:
			var anchor: Rect2 = anchors[where]
			var placed := Rect2(CauseList.place(list_size, anchor, view), list_size)
			t.truth(Rect2(Vector2.ZERO, view).encloses(placed), "%d %s: the list is inside the window (%s)" % [view.y, where, placed])
			t.truth(not placed.intersects(anchor), "%d %s: and beside its figure, not over it" % [view.y, where])
		t.truth(CauseList.place(list_size, anchors["middle"], view).x >= (anchors["middle"] as Rect2).end.x, "%d: to the right where there is room" % view.y)
		t.truth(CauseList.place(list_size, anchors["right edge"], view).x + list_size.x <= (anchors["right edge"] as Rect2).position.x, "%d: flipped left at the right edge" % view.y)
		t.truth(CauseList.place(list_size, anchors["bottom edge"], view).y < (anchors["bottom edge"] as Rect2).position.y, "%d: moved up at the bottom edge" % view.y)

	# On a figure: hover shows, leaving hides; Enter pins; Escape closes.
	root.size = Vector2i(1280, 720)
	# As the app does (app.gd sets the content scale to the window), so the
	# window the list must stay inside is the one the player sees.
	root.content_scale_size = root.size
	var figure := Label.new()
	figure.text = "Wary · loyalty 38%"
	figure.position = Vector2(900, 640)
	var bystander := Button.new()
	bystander.text = "Next"
	bystander.position = Vector2(40, 40)
	root.add_child(figure)
	root.add_child(bystander)
	await process_frame
	CauseList.attach(figure, "Loyalty", FEW, WORDS)
	t.equal(figure.focus_mode, Control.FOCUS_ALL, "the figure becomes a focus stop")
	t.truth(CauseList.shown() == null and CauseList.pinned() == null, "nothing shows until asked")
	figure.mouse_entered.emit()
	var hover := CauseList.shown()
	t.truth(hover != null, "pointing at the figure shows the list")
	if hover != null:
		t.equal((hover.find_child("Title", true, false) as Label).text, "Loyalty 38", "with its title")
		var row_label: Label = hover.find_child("Row0", true, false)
		var font := row_label.get_theme_font("font")
		var font_size := row_label.get_theme_font_size("font_size")
		t.equal(font.get_string_size("iiii", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x, font.get_string_size("WWWW", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x,
			"in the game's fixed-width type, so the columns line up")
		print("CAUSE LIST: a full line is %.0f px wide" % font.get_string_size("W".repeat(CauseList.WIDTH), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x)
	figure.mouse_exited.emit()
	await process_frame
	t.truth(CauseList.shown() == null, "and leaving hides it")

	var bystander_rect := bystander.get_global_rect()
	figure.grab_focus()
	await _press(KEY_ENTER)
	var pinned := CauseList.pinned()
	t.truth(pinned != null, "Enter on the focused figure pins the list")
	t.truth(Overlay.any_open(self), "a pinned list holds the clock, as any overlay does")
	if pinned != null:
		await process_frame
		await process_frame
		var rect := pinned.get_global_rect()
		t.truth(Rect2(Vector2.ZERO, Vector2(root.size)).encloses(rect), "the pinned list is inside the window (%s)" % rect)
		t.truth(not rect.intersects(figure.get_global_rect()), "beside its figure")
		t.equal(pinned.find_children("Row*", "Label", true, false).size(), rows.size(), "with every line")
	t.equal(bystander.get_global_rect(), bystander_rect, "and nothing else moved")
	figure.mouse_entered.emit()
	t.truth(CauseList.shown() == null, "no hover opens over a pinned list")
	await _press(KEY_TAB)
	t.equal(root.gui_get_focus_owner(), figure, "Tab stays on the figure while the list is pinned")
	await _press(KEY_ESCAPE)
	await process_frame
	t.truth(CauseList.pinned() == null and not Overlay.any_open(self), "Escape closes it")
	t.equal(root.gui_get_focus_owner(), figure, "and the focus is back on the figure")

	# A click pins too; a click anywhere else closes.
	figure.gui_input.emit(_click())
	t.truth(CauseList.pinned() != null, "a click on the figure pins the list")
	var catcher: Control = CauseList.pinned().get_parent()
	catcher._gui_input(_click())
	await process_frame
	t.truth(CauseList.pinned() == null and not Overlay.any_open(self), "a click elsewhere closes it")

	# Attaching again changes what it shows; a figure that leaves takes its list along.
	CauseList.attach(figure, "Support", FEW.merged({"now": 39, "drift": 1}, true), WORDS)
	CauseList.pin(figure)
	t.equal((CauseList.pinned().find_child("Title", true, false) as Label).text, "Support 39", "attaching again changes the list")
	figure.queue_free()
	await process_frame
	await process_frame
	t.truth(CauseList.pinned() == null and not Overlay.any_open(self), "a figure that leaves the screen closes its list")
	bystander.queue_free()
	quit(t.finish())
