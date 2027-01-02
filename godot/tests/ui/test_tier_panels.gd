extends SceneTree

## Layout C's right column: NEEDS YOU caps at four rows plus `+N more`,
## TOUCHES YOU shows its tags, rows route, a clicked region takes the column
## until Back, and nothing overflows its rect at either window size.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")


func _initialize() -> void:
	_run.call_deferred()


func _need(i: int) -> Dictionary:
	return {"title": "Decision %d" % i, "detail": "in %d days" % (i * 5), "tag_name": "Situation", "route": {"desk": "budget"}}


func _title(row: Control) -> String:
	return (row.find_child("Title", true, false) as Label).text


func _run() -> void:
	var t = TestSupportScript.new()
	var h = AppHarness.new(self, "test_tier_panels")
	var app: Node = await h.fresh()
	var needs: NeedsPanel = app.find_child("NeedsPanel", true, false)
	var touches: TouchesPanel = app.find_child("TouchesPanel", true, false)
	t.truth(needs != null and touches != null and needs.is_visible_in_tree() and touches.is_visible_in_tree(), "the right column is NEEDS YOU over TOUCHES YOU")
	t.truth(app.find_child("DecisionRail", true, false) == null, "the decision rail band is gone")
	var size_before: Vector2 = needs.size

	# Ten decisions: four rows and `+6 more`.
	var snap: Dictionary = app.snapshot.duplicate(true)
	snap["decisions"] = []
	snap["tiers"] = {"needs": range(4).map(_need), "needs_more": 6,
		"touches": [{"title": "Workers' Front loyalty", "tag": "loyalty −3", "route": {"desk": "cabinet"}}], "world": []}
	app.apply_snapshot(snap)
	await h.frames(2)
	t.equal(_title(needs._rows[3]), "Decision 3", "the fourth decision has a row")
	t.equal(String(needs.find_child("More", true, false).text), "+6 more", "the rest are counted, not drawn")
	t.truth(needs.size.is_equal_approx(size_before), "and the panel keeps its size (%s -> %s)" % [size_before, needs.size])
	t.equal((touches._rows[0].find_child("Tag", true, false) as Label).text, "loyalty −3", "a touch shows its figure tag")
	t.equal((touches._rows[0].find_child("Title", true, false) as Label).text, "Workers' Front loyalty", "a touch without a known effect keeps its bare title")

	# A touch says why it matters and opens what it names.
	touches.show_items([{"title": "Political capital", "tag": "PC −6.6", "effects": {"pc": -6.6}, "route": {}},
		{"title": "Pressure in Anera", "tag": "pressure +0.4", "effects": {"region": 0.4}, "route": {"region_id": "anera"}}])
	await h.frames(2)
	var capital: Label = touches._rows[0].find_child("Title", true, false)
	var wide_text := "Political capital: %s" % TouchesPanel.WHY["pc"][0]
	t.equal(capital.text, "Political capital" if app._is_compact() else wide_text, "the row says why political capital matters where it has room")
	touches.set_wide(false)
	t.equal(capital.text, "Political capital", "at 720 the row keeps the title alone, so it is not cut")
	touches.set_wide(true)
	t.equal(capital.text, wide_text, "and a tall window adds the reason back")
	touches.set_wide(not app._is_compact())
	t.truth(touches._rows[0].tooltip_text.contains(TouchesPanel.WHY["pc"][1]), "and the hover gives the full reason")
	var tag: Label = touches._rows[0].find_child("Tag", true, false)
	var need := tag.get_theme_font("font").get_string_size(tag.text, HORIZONTAL_ALIGNMENT_LEFT, -1, tag.get_theme_font_size("font_size")).x
	t.truth(tag.size.x + 0.5 >= need, "the figure tag is shown whole (%.0f of %.0f)" % [tag.size.x, need])
	t.equal(touches._routes[0], {"desk": TouchesPanel.WHY["pc"][2]}, "a figure with no route of its own opens the desk that shows it")
	t.equal(touches._routes[1], {"region_id": "anera"}, "a touch with its own route keeps it")
	t.truth(not touches._rows[0].disabled and touches._rows[2].disabled, "a filled row is clickable, a blank one is not")
	t.equal(touches._heading.tooltip_text, TouchesPanel.HINT, "the heading's hover says what the panel is")

	# Paradox-style hover: effects in colour, good green, bad red.
	var tip: Control = touches._rows[0]._make_custom_tooltip(touches._rows[0].tooltip_text)
	var lines := tip.find_children("Effect*", "Label", true, false)
	t.equal(lines.size(), 1, "the capital touch hovers one effect line")
	t.equal((lines[0] as Label).get_theme_color("font_color"), UiPalette.BAD, "a fall in capital inks bad")
	tip.free()
	var pressure: Control = touches._rows[1]._make_custom_tooltip(touches._rows[1].tooltip_text)
	t.equal((pressure.find_children("Effect*", "Label", true, false)[0] as Label).get_theme_color("font_color"), UiPalette.BAD, "rising regional pressure inks bad too")
	pressure.free()
	t.equal(EffectTooltip.ink({"text": "Approval", "value": 2.0, "good": true}), UiPalette.GOOD, "an engine-marked good line inks good")
	t.equal(EffectTooltip.ink({"text": "Inflation", "value": 1.0}), UiPalette.TEXT, "an unmarked line stays neutral")
	t.equal(EffectTooltip.line_text({"text": "Approval", "value": 2.0, "unit": "pts"}), "+2 pts  Approval", "a line reads sign, number, unit, name")
	t.equal(EffectTooltip.ink({"text": "Unemployment +1 pts", "tone": -1}), UiPalette.BAD, "an engine tone of -1 inks bad whatever the sign")
	t.equal(EffectTooltip.ink({"text": "A story beat", "tone": 0}), UiPalette.TEXT, "tone 0 stays neutral")
	t.equal(EffectTooltip.line_text({"text": "Growth +0.5 pts", "tone": 1}), "Growth +0.5 pts", "an engine line reads as sent")
	t.truth(touches._rows[2]._make_custom_tooltip("") == null, "a row without effects keeps the plain hover")

	# A need that lapses at a cost says so on its row; the detail moves to the hover.
	var lapsing: Array = range(4).map(_need)
	lapsing[0]["lapse_text"] = "Lapse: DS -10, stability -3"
	lapsing[0]["lapse_cost"] = ["DS -10", "Stability -3.0 pts, permanently"]
	snap["tiers"]["needs"] = lapsing
	app.apply_snapshot(snap)
	await h.frames(2)
	var lapse_row: Control = null
	var plain_row: Control = null
	for row in needs._rows:
		if _title(row) == "Decision 0":
			lapse_row = row
		elif _title(row) == "Decision 1":
			plain_row = row
	t.equal((lapse_row.find_child("Detail", true, false) as Label).text, "Lapse: DS -10, stability -3", "a lapsing need shows its cost")
	t.truth(lapse_row.tooltip_text.contains("Stability -3.0 pts, permanently") and lapse_row.tooltip_text.contains("Situation"), "and keeps its detail in the hover (%s)" % lapse_row.tooltip_text)
	lapsing[0]["days_left"] = 12
	lapsing[0]["decision"] = true
	snap["tiers"]["needs"] = lapsing
	app.apply_snapshot(snap)
	await h.frames(2)
	for row in needs._rows:
		if _title(row) == "Decision 0":
			t.equal((row.find_child("Due", true, false) as Label).text, "12 days:", "with a countdown, the days lead")
			t.truth((row.find_child("Detail", true, false) as Label).text.begins_with("DS -10"), "and what they bring follows")
	t.equal((plain_row.find_child("Detail", true, false) as Label).text, "in 5 days", "a need without one says its own words")
	t.truth(needs.size.is_equal_approx(size_before), "and the panel keeps its size")
	snap["tiers"]["needs"] = range(4).map(_need)

	# Countdowns in days: dim with time to spare, red at three days or fewer.
	var counting: Array = range(4).map(_need)
	counting[0]["days_left"] = 5
	counting[0]["decision"] = true
	counting[1]["days_left"] = 3
	counting[1]["decision"] = true
	# Not a situation: a ministry overload row carries days_left 0 from the alerts.
	counting[2]["days_left"] = 0
	counting[2]["decision"] = false
	counting[2]["detail"] = "Ministry overloaded"
	snap["tiers"]["needs"] = counting
	app.apply_snapshot(snap)
	await h.frames(2)
	var five: Label = null
	var three: Label = null
	var overload: Label = null
	var plain: Label = null
	for row in needs._rows:
		if _title(row) == "Decision 0":
			five = row.find_child("Due", true, false)
		elif _title(row) == "Decision 1":
			three = row.find_child("Due", true, false)
		elif _title(row) == "Decision 2":
			overload = row.find_child("Detail", true, false)
			t.equal((row.find_child("Due", true, false) as Label).text, "", "a row that is not a situation shows no countdown")
		elif _title(row) == "Decision 3":
			plain = row.find_child("Detail", true, false)
	t.equal(five.text, "5 days left", "a need shows its days left")
	t.equal(five.get_theme_color("font_color"), UiPalette.WARN, "in amber: a deadline wants the player")
	t.equal(three.get_theme_color("font_color"), UiPalette.BAD, "three days or fewer is red")
	t.equal(overload.text, "Ministry overloaded", "a row that is not a situation keeps its own wording, not a day count")
	t.equal(overload.get_theme_color("font_color"), UiPalette.TEXT_DIM, "and is not red for a days_left it does not mean")
	t.equal(plain.get_theme_color("font_color"), UiPalette.TEXT_DIM, "a row with no countdown at all stays dim")
	t.truth(needs.size.is_equal_approx(size_before), "and the panel keeps its size")
	snap["tiers"]["needs"] = range(4).map(_need)

	# A taken move keeps its row: first its report date, then its result, dimmed.
	var month_panel: ThisMonthPanel = app.find_child("ThisMonthPanel", true, false)
	var offered := [{"id": "prefects", "label": "Lean on the prefects", "body": "b", "currency": "pc", "cost": 12.0}]
	month_panel.show_items(offered, "", [{"label": "Tour the hardest-hit region", "report_date": "9 Mar", "result": ""}])
	t.equal(_title(month_panel._rows[0]), "Tour the hardest-hit region · reports 9 Mar", "a taken move shows when it reports")
	t.truth(month_panel._rows[0].disabled, "and cannot be taken again")
	t.equal(_title(month_panel._rows[1]), "Lean on the prefects", "offered moves follow it")
	month_panel.show_items([], "Moves resting; next in 2 mo.", [{"label": "Tour the hardest-hit region", "report_date": "9 Mar", "result": "pressure eased in Zavost"}])
	t.equal(_title(month_panel._rows[0]), "Tour the hardest-hit region · pressure eased in Zavost", "then what came of it")
	t.equal((month_panel._rows[0].find_child("Title", true, false) as Label).get_theme_color("font_color"), UiPalette.TEXT_DIM, "dimmed once done")
	t.equal(_title(month_panel._rows[1]), "", "a taken move holds the reason line back")

	# An empty panel is quiet: a short mixed-case dim line, no lit frame.
	needs.show_items([], 0)
	touches.show_items([])
	# A row that showed a figure tag gives the title its width back on the next layout pass.
	await h.frames(2)
	for panel in [needs, touches]:
		var title: Label = panel._rows[0].find_child("Title", true, false)
		t.truth(not title.uppercase and title.get_theme_color("font_color") == UiPalette.TEXT_DIM, "%s says it is empty in a dim mixed-case line" % panel.name)
		t.truth(title.get_minimum_size().x <= 0.0 or title.get_combined_minimum_size().x <= title.size.x, "%s's line is clipped to its row" % panel.name)
		t.truth(title.get_theme_font("font").get_string_size(title.text, HORIZONTAL_ALIGNMENT_LEFT, -1, title.get_theme_font_size("font_size")).x <= title.size.x, "%s's empty line fits without truncating (%s)" % [panel.name, title.text])
		t.truth(panel._frame.border_color.get_luminance() < panel._colour.get_luminance() * 0.6, "%s's frame is not lit when empty" % panel.name)
	needs.show_items(range(2).map(_need), 0)
	t.equal(needs._frame.border_color, UiPalette.BAD, "and lights red again with something in it")
	t.equal(needs._band.bg_color, UiPalette.BAD, "its heading is a solid red bar")
	t.equal(needs._heading.get_theme_color("font_color"), UiPalette.WINDOW, "with dark words on it")
	for other: TierFrame in [touches, month_panel]:
		t.truth(other._band.bg_color != needs._band.bg_color, "%s is another colour: red is Needs You's alone" % other.name)
	needs.show_items([_need(0).merged({"days_left": 2, "due_text": "2 days left"}, true)], 0)
	t.equal(needs._frame.border_color, UiPalette.BAD, "and stays red with a deadline two days off")
	needs.show_items(range(2).map(_need), 0)
	t.equal((needs._rows[0].find_child("Title", true, false) as Label).theme_type_variation, &"Headline", "with its headline back")

	# The situation desk counts its deadline in days once the engine does.
	t.equal(app._deadline_words({"days_left": 6}), "decide within 6 days", "a situation's deadline reads in days")
	t.equal(app._deadline_words({"days_left": 0}), "decide today or it is decided for you", "and today at zero")
	t.equal(app._deadline_words({"months_left": 2}), "decide within 2 months", "an older row still reads in months")

	# Prices are capital or a ministry's workload; standing is gone.
	t.equal(CostLabel.text({"currency": "ministry", "portfolio": "Foreign Affairs", "added_load": 0.10}), "Foreign Affairs workload +10%", "a workload price names the ministry")
	t.equal(ThisMonthPanel.cost_text({"currency": "ministry", "portfolio": "Interior", "added_load": 0.12}), "Interior work +12%", "a move's workload reads as a share of the ministry")
	t.equal(ThisMonthPanel.cost_text({"currency": "ministry", "portfolio": "Interior", "added_load": 2.0}), "Interior work +200%", "and a heavy one too")

	# THIS MONTH: moves with their cost; an empty month is blank, same size.
	var month: ThisMonthPanel = app.find_child("ThisMonthPanel", true, false)
	t.truth(month != null and month.is_visible_in_tree(), "THIS MONTH sits in the right column")
	t.equal(touches.shown_rows(), TouchesPanel.ROWS if app._is_compact() else TouchesPanel.WIDE_ROWS, "TOUCHES YOU shows its rows for the window's size")
	var month_size: Vector2 = month.size
	snap["this_month"] = [{"id": "prefects", "label": "Lean on the prefects", "body": "Why it helps", "currency": "pc", "cost": 12.0},
		{"id": "review", "label": "Spending review", "body": "b", "currency": "ministry", "portfolio": "Finance", "added_load": 0.12}]
	app.apply_snapshot(snap)
	await h.frames(2)
	t.equal(_title(month._rows[0]), "Lean on the prefects", "a move shows its label")
	t.equal((month._rows[0].find_child("Cost", true, false) as Label).text, "12 PC", "and its cost")
	t.equal((month._rows[1].find_child("Cost", true, false) as Label).text, "Finance work +12%", "a ministry move shows the load it adds to its ministry")
	t.equal(month._rows[0].tooltip_text, "Lean on the prefects\nWhy it helps", "the hover names the move in full, then why it helps")
	t.truth(month._rows[2].disabled and _title(month._rows[2]) == "", "a third blank row does nothing")
	var asked: Array = []
	month.move_requested.connect(func(id: String) -> void: asked.append(id))
	month._rows[0].pressed.emit()
	await h.frames(2)
	t.equal(asked, ["prefects"], "a click asks for the move by id")
	# The click opens a preview; nothing is taken until Do it.
	# By type among open overlays, not by name (a renamed second preview was missed).
	var preview: Node = null
	for node in get_nodes_in_group(Overlay.GROUP):
		if node is MovePreview:
			preview = node
	t.truth(preview != null and preview.is_in_group(Overlay.GROUP), "and opens its preview first")
	if preview != null:
		(preview.find_child("NotNow", true, false) as Button).pressed.emit()
		for _i in 300:
			if not Overlay.any_open(self):
				break
			await process_frame
	snap["this_month"] = []
	snap["this_month_reason"] = "No capital left; moves return next month."
	app.apply_snapshot(snap)
	await h.frames(2)
	t.equal(_title(month._rows[0]), "No capital left; moves return next month.", "an empty month says why")
	t.truth(month._rows.all(func(r) -> bool: return r.disabled), "and offers nothing to click")
	t.equal(_title(month._rows[1]), "", "on one line")
	snap.erase("this_month_reason")
	app.apply_snapshot(snap)
	await h.frames(2)
	t.equal(_title(month._rows[0]), ThisMonthPanel.EMPTY_TEXT, "without an engine reason, the standing line")
	t.truth(month.size.is_equal_approx(month_size), "and keeps its size")

	# `+N more` opens the full list.
	(needs.find_child("More", true, false) as Button).pressed.emit()
	await h.frames(2)
	t.truth(app.find_child("DecisionList", true, false) != null, "+N more opens the decision list")
	for overlay in get_nodes_in_group(Overlay.GROUP):
		overlay.close()
	await h.frames(12)

	# One decision: one row, no `+N`.
	snap["tiers"] = {"needs": [_need(1)], "needs_more": 0, "touches": [], "world": []}
	app.apply_snapshot(snap)
	await h.frames(2)
	t.equal(_title(needs._rows[0]), "Decision 1", "one decision fills one row")
	t.equal(_title(needs._rows[1]), "", "the others are blank")
	t.truth(needs._rows[1].disabled, "and do nothing")
	t.equal(String(needs.find_child("More", true, false).text).strip_edges(), "", "and there is no +N")

	# A row routes.
	needs._rows[0].pressed.emit()
	await h.frames(3)
	t.equal(app._open_desk_name(), "budget", "a NEEDS row opens what it names")
	await app._go_to_desk("budget")
	await h.frames(2)

	# A clicked region takes the column; Back returns it.
	app._select_region("kelvet")
	await h.frames(2)
	t.truth(app.find_child("RegionBrief", true, false).is_visible_in_tree() and not needs.is_visible_in_tree(), "a clicked region shows its brief")
	(app.find_child("BriefBack", true, false) as Button).pressed.emit()
	await h.frames(2)
	t.truth(needs.is_visible_in_tree() and not app.find_child("RegionBrief", true, false).is_visible_in_tree(), "Back returns NEEDS and TOUCHES")

	# Overflow sweep: no unclipped label is wider than its rect.
	for window in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		root.size = window
		app._resize_layout()
		await h.frames(4)
		var over: Array = []
		_sweep(app, over)
		t.truth(over.is_empty(), "nothing overflows at %s %s" % [window, over.slice(0, 4)])
		var column: Control = app.find_child("TierColumn", true, false)
		var foot := (app.find_child("TouchesPanel", true, false) as Control).get_global_rect().end.y
		t.truth(absf(foot - column.get_global_rect().end.y) <= 1.0, "the boxes fill the column to its foot at %s (%.0f of %.0f)" % [window, foot, column.get_global_rect().end.y])
		t.truth(app.get_combined_minimum_size().x <= window.x and app.get_combined_minimum_size().y <= window.y, "the dashboard fits %s (%s)" % [window, app.get_combined_minimum_size()])
	for window in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		root.size = window
		app._resize_layout()
		await h.frames(4)
		# The opening invitation: only where "Nothing needs you." would be, one line, same size.
		var invite := {"region_id": "anera", "issue_id": "industrial_reckoning", "figure": {"label": "unemployment", "value": 0.17},
			"text": "100% in Vashtera are jobless. What do the market towns lack?"}
		var first: Button = needs._rows[0]
		var head: Label = first.find_child("Title", true, false)
		var box_size := needs.size
		needs.show_items([], 0, {})
		t.truth(head.text == NeedsPanel.EMPTY_TEXT and first.disabled, "%s: no invitation: nothing needs you, nothing to click" % window)
		needs.show_items([], 0, invite)
		await h.frames(2)
		t.truth(head.text + " " + (first.find_child("Detail", true, false) as Label).text == invite["text"] and not first.disabled and needs._routes[0] == {"region_id": "anera"}, "%s: the invitation takes the empty line and opens its region" % window)
		t.truth(head.clip_text and head.text_overrun_behavior == TextServer.OVERRUN_TRIM_ELLIPSIS and head.size.y <= NeedsPanel.ROW_HEIGHT, "%s: the figure on one line" % window)
		var ask: Label = first.find_child("Detail", true, false)
		t.truth(_whole(head) and _whole(ask), "%s: and the question reads whole on the second (%s / %s)" % [window, head.text, ask.text])
		t.truth(needs.size.is_equal_approx(box_size), "%s: and NEEDS YOU keeps its size (%s -> %s)" % [window, box_size, needs.size])
		if app._is_compact():
			needs.show_items([], 0, invite.merged({"text": "17% of Anera is out of work. Who there would notice if the state did more?"}, true))
			await h.frames(2)
			t.truth(not _whole(ask), "720: a question past one line's budget is caught as cut (shorten it)")
			t.truth(needs.size.is_equal_approx(box_size), "720: and still nothing changes size")
			needs.show_items([], 0, invite)
			await h.frames(2)
		if app._is_compact():
			# U21: the published NEEDS YOU detail budget fits its line at 720, and one more character does not.
			needs.show_items([{"title": "Budget", "detail": "W".repeat(TextBudget.NEEDS_DETAIL), "route": {"desk": "budget"}}], 0, {})
			await h.frames(2)
			t.truth(_whole(ask), "720: a %d-character detail reads whole" % TextBudget.NEEDS_DETAIL)
			t.truth(not TextBudget.fits("W".repeat(TextBudget.NEEDS_DETAIL + 1), TextBudget.NEEDS_DETAIL), "720: and the budget refuses one more")
		needs.show_items([{"title": "Vote on the budget", "detail": "", "route": {"desk": "budget"}}], 0, invite)
		t.truth(head.text == "Vote on the budget" and (first.find_child("Detail", true, false) as Label).text == "" and needs._routes[0] == {"desk": "budget"}, "%s: a real item wins over the invitation" % window)
		# On the dashboard: shown with real items present, hidden; with none, shown and clickable.
		app.snapshot["invitation"] = invite
		app._show_tiers()
		await h.frames(2)
		var real_rows: bool = not app.snapshot.get("tiers", {}).get("needs", []).is_empty() or not app._guide.agenda_rows(app.snapshot).is_empty()
		t.truth(real_rows and not invite["text"].begins_with(head.text), "%s: with real items the dashboard leaves it out" % window)
		var tiers_before: Dictionary = app.snapshot.get("tiers", {})
		var guide_mode: Variant = app._guide._record.get("mode", "off")
		app.snapshot["tiers"] = tiers_before.merged({"needs": [], "needs_more": 0}, true)
		app._guide._record["mode"] = "off"
		app._show_tiers()
		await h.frames(2)
		t.truth(invite["text"].begins_with(head.text) and head.text != "", "%s: with none it shows the invitation" % window)
		t.truth(needs.size.is_equal_approx(box_size), "%s: and the block keeps its size on the dashboard" % window)
		first.pressed.emit()
		await h.frames(3)
		t.equal(app.selected_region_id, "anera", "%s: clicking it opens the region" % window)
		(app.find_child("BriefBack", true, false) as Button).pressed.emit()
		await h.frames(2)
		app.snapshot["tiers"] = tiers_before
		app._guide._record["mode"] = guide_mode
		app.snapshot.erase("invitation")
		app._show_tiers()
	h.finish()
	quit(t.finish())


## A label shows all its text: within its lines when it wraps, within its width when it does not.
func _whole(label: Label) -> bool:
	if label.autowrap_mode != TextServer.AUTOWRAP_OFF:
		return label.get_line_count() <= maxi(1, label.max_lines_visible) and label.get_line_count() * label.get_line_height() <= label.size.y + 1.0
	var font := label.get_theme_font("font")
	return font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("font_size")).x <= label.size.x + 0.5


func _sweep(node: Node, out: Array) -> void:
	if node is Control and not (node as Control).is_visible_in_tree():
		return
	if node is Label:
		var label := node as Label
		if not label.clip_text and label.autowrap_mode == TextServer.AUTOWRAP_OFF and label.text_overrun_behavior == TextServer.OVERRUN_NO_TRIMMING \
				and label.get_minimum_size().x > label.size.x + 1.0:
			out.append(String(label.get_path()).get_file())
	for child in node.get_children():
		_sweep(child, out)
