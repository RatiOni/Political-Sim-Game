extends SceneTree

## UI review of 31 Dec 2026: with one decision waiting
## the NEEDS YOU box was nine tenths bare. The soonest decision now fills the
## room the other rows leave: what is asked, the choices and their price. The
## panel itself never changes size, and four decisions still fit.

const T = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")
const LEAD := {"text": "The owner of the country's largest media group offers the government 'a fairer hearing'. In return he wants a broadcasting rule relaxed.",
	"choices": [["Take his friendly coverage", "5 PC"], ["Decline", ""]]}
const DATES := {"text": "", "choices": [["15 Mar  Mid-month moves", ""], ["1 Apr  Monthly report", ""]]}


func _initialize() -> void:
	_run.call_deferred()


func _need(i: int, lead := {}) -> Dictionary:
	return {"title": "Decision %d" % i, "detail": "Political", "due_text": "%d days left" % (i + 5), "days_left": i + 5, "tag_name": "Political", "route": {"desk": "budget"}, "lead": lead}


## The label shows every character it holds: nothing trimmed, no wrapped line hidden.
func _whole(label: Label) -> bool:
	if label.autowrap_mode != TextServer.AUTOWRAP_OFF:
		return label.get_line_count() <= label.get_visible_line_count()
	return label.get_theme_font("font").get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("font_size")).x <= label.size.x + 1.0


func _shown(panel: NeedsPanel) -> Array:
	return panel._lead.get_children().filter(func(c: Control) -> bool: return c.visible)


## Every row as it is drawn: which show, and where each line and its words sit.
func _drawn(panel: NeedsPanel) -> Array:
	var out: Array = [panel.get_global_rect()]
	for row: Button in panel._rows:
		out.append(row.get_global_rect() if row.visible else null)
		if row.visible:
			for part in ["Title", "Due", "Detail"]:
				var label: Label = row.find_child(part, true, false)
				out.append([label.text, label.get_global_rect(), label.get_visible_line_count()])
	return out + _shown(panel).map(func(l: Label) -> Array: return [l.text, l.get_global_rect()])


## Lines that print over each other or are not drawn at all: "" when every row reads.
func _clash(panel: NeedsPanel, closed_up := false) -> String:
	for i in panel._rows.size():
		var row: Button = panel._rows[i]
		if not row.visible:
			continue
		var title: Label = row.find_child("Title", true, false)
		var detail: Label = row.find_child("Detail", true, false)
		var slack := 5.0 if closed_up else 0.0
		if detail.text != "" and detail.size.y < detail.get_line_height():
			return "row %d's '%s' is %.0f px high" % [i, detail.text, detail.size.y]
		if title.get_global_rect().end.y > detail.global_position.y + slack:
			return "row %d's title runs into '%s'" % [i, detail.text]
		if detail.get_global_rect().end.y > row.get_global_rect().end.y + 2.0:
			return "row %d's '%s' runs %.0f px past its row" % [i, detail.text, detail.get_global_rect().end.y - row.get_global_rect().end.y]
	return ""


func _run() -> void:
	var t = T.new()
	var h = AppHarness.new(self, "test_needs_lead")
	var app: Node = await h.fresh("government")
	var needs: NeedsPanel = app.find_child("NeedsPanel", true, false)
	for size in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		root.size = size
		app._resize_layout()
		await h.frames(3)
		needs.show_items([], 0)
		await h.frames(3)
		var rect := needs.get_global_rect()
		for count in [1, 2, 3, 4]:
			var tag := "%d with %d waiting" % [size.y, count]
			needs.show_items(range(count).map(func(i: int) -> Dictionary: return _need(i, LEAD if i == 0 else {})), 2 if count == 4 else 0)
			await h.frames(4)
			t.equal(needs.get_global_rect(), rect, "%s: the panel keeps its size" % tag)
			for i in count:
				var row: Button = needs._rows[i]
				t.truth(row.visible and rect.encloses(row.get_global_rect()), "%s: row %d is inside the panel" % [tag, i])
				for part in ["Title", "Due"]:
					t.truth(row.get_global_rect().grow(1.0).encloses((row.find_child(part, true, false) as Control).get_global_rect()), "%s: row %d's %s is inside its row" % [tag, i, part])
			for label: Control in _shown(needs):
				t.truth((needs._rows[0] as Control).get_global_rect().grow(1.0).encloses(label.get_global_rect()), "%s: '%s' is inside the lead row" % [tag, label.get("text")])
		needs.show_items([_need(0, LEAD)], 0)
		await h.frames(4)
		var texts := _shown(needs).map(func(l: Label) -> String: return l.text)
		t.equal(texts[0], LEAD["text"], "%d: one decision says what is asked" % size.y)
		t.truth(texts.has("Take his friendly coverage") and texts.has("Decline"), "%d: and lists the choices with their price (%s)" % [size.y, texts])
		var price: Label = needs._lead.get_child(2)
		t.truth(price.text == "5 PC" and price.is_visible_in_tree() and rect.encloses(price.get_global_rect()), "%d: the price whole, at the right edge (%s)" % [size.y, price.get_global_rect()])
		t.truth(needs._lead.get_child(1).get_global_rect().end.x <= price.get_global_rect().position.x, "%d: clear of the choice's name" % size.y)
		var asked: Label = needs._lead.get_child(0)
		t.truth(asked.get_visible_line_count() >= asked.get_line_count(), "%d: the question reads whole (%d of %d lines)" % [size.y, asked.get_visible_line_count(), asked.get_line_count()])
		needs.show_items([_need(0)], 0)
		await h.frames(3)
		t.equal(_shown(needs).size(), 0, "%d: a need with nothing to add adds nothing" % size.y)
		# What lapsing costs is shown whole or not at all: no cost is ever cut (the rule for 1280x720).
		var long := {"lapse_text": "Lapse: Foreign Affairs workload +10%, growth -0.5 pts", "lapse_lines": ["Foreign Affairs workload +10%: for six months", "Growth -0.5 pts"]}
		var short := {"lapse_text": "Lapse: DS -10", "lapse_lines": ["DS -10"]}
		needs.show_items([_need(0, LEAD).merged(long)], 0)
		await h.frames(4)
		var cost: Label = needs._rows[0].find_child("Detail", true, false)
		t.truth(cost.text.contains("Foreign Affairs workload +10%") and _whole(cost), "%d: the soonest decision's lapse cost reads whole (%s, %d of %d lines)" % [size.y, cost.text, cost.get_visible_line_count(), cost.get_line_count()])
		t.equal((needs._rows[0].find_child("Due", true, false) as Label).text, "5 days:", "%d: after its days" % size.y)
		t.truth((needs._rows[0] as Control).get_global_rect().grow(1.0).encloses(cost.get_global_rect()) and needs.get_global_rect() == rect, "%d: inside its row, the panel the same size" % size.y)
		needs.show_items(range(3).map(func(i: int) -> Dictionary: return _need(i, LEAD if i == 0 else {}).merged(long if i < 2 else short)), 0)
		await h.frames(4)
		var tight: Label = needs._rows[1].find_child("Detail", true, false)
		t.truth(tight.text == "Political" and _whole(tight), "%d: a row with one line shows no cut cost (%s)" % [size.y, tight.text])
		t.equal((needs._rows[1].find_child("Due", true, false) as Label).text, "6 days left", "%d: and keeps its deadline in words" % size.y)
		var fits: Label = needs._rows[2].find_child("Detail", true, false)
		t.truth(fits.text == "DS -10" and _whole(fits), "%d: a short cost shows on one line (%s)" % [size.y, fits.text])
		t.equal((needs._rows[2].find_child("Due", true, false) as Label).text, "7 days:", "%d: after its days too" % size.y)
		# Nothing waiting: the next dates, quietly.
		needs.show_items([], 0, {}, DATES)
		await h.frames(4)
		t.truth(_shown(needs).map(func(l: Label) -> String: return l.text).has("15 Mar  Mid-month moves"), "%d: with nothing waiting it says what comes next" % size.y)
		t.equal(needs.get_global_rect(), rect, "%d: at the same size" % size.y)
		# No line prints over another and none vanishes:
		# the rows close up only with four waiting and more behind them.
		for count in [1, 2, 3, 4]:
			for lapse in [{}, long]:
				for more in ([0, 3] if count == 4 else [0]):
					needs.show_items(range(count).map(func(i: int) -> Dictionary: return _need(i, LEAD if i == 0 else {}).merged(lapse)), more)
					await h.frames(4)
					var tag := "%d, %d waiting, +%d, %s" % [size.y, count, more, "a long cost" if not lapse.is_empty() else "no cost"]
					t.equal(_clash(needs, size.y == 720 and more > 0), "", "%s: every line is clear" % tag)
					t.equal(needs.get_global_rect(), rect, "%s: the panel the same size" % tag)
		# A first row with no question under it keeps its deadline right below its title.
		needs.show_items([_need(0, {}), _need(1, {})], 0)
		await h.frames(4)
		for part in ["Due", "Detail"]:
			t.equal((needs._rows[0].find_child(part, true, false) as Label).vertical_alignment, VERTICAL_ALIGNMENT_TOP, "%d: its %s sits at the top" % [size.y, part.to_lower()])
		# The largest title is no use cut: a long one gives up size or takes a second
		# line, and the next short one is large again (Krasova's was cut).
		var short_px := 0
		for case: Array in [["Decision 0", 1], ["Krasova provokes a border incident", 1], ["Krasova provokes a border incident", 2], ["Decision 0", 1]]:
			needs.show_items(range(case[1]).map(func(i: int) -> Dictionary: return _need(i, LEAD if i == 0 else {}).merged({"title": case[0]} if i == 0 else {}, true)), 0)
			await h.frames(4)
			var head: Label = needs._rows[0].find_child("Title", true, false)
			var px := head.get_theme_font_size("font_size")
			short_px = px if short_px == 0 else short_px
			var tag := "%d, '%s', %d waiting (%d px)" % [size.y, case[0], case[1], px]
			t.truth(_whole(head) and head.size.y + 1.0 >= head.get_line_height() * head.get_line_count(), "%s: the title reads whole" % tag)
			t.equal(_clash(needs), "", "%s: over its own line" % tag)
			t.equal(needs.get_global_rect(), rect, "%s: the panel the same size" % tag)
			if case[0] == "Decision 0":
				t.equal([px, head.get_line_count()], [short_px, 1], "%s: a short title is at full size on one line" % tag)
		needs.show_items([], 0, {"region_id": "anera", "text": "100% in Vashtera are jobless. What do the market towns lack?"}, DATES)
		await h.frames(4)
		t.equal(_clash(needs), "", "%d: the invitation's question stays over the dates" % size.y)
		t.truth(_shown(needs).size() > 0, "%d: and the dates show" % size.y)
		# Opening and closing a desk lays the page out again: nothing here may move
		# (31 Dec 2026: at 720 the invitation's two lines printed over each other
		# until the next day, and the blank rows took the lead's room back).
		var contents := {
			"the invitation": [[], 0, {"region_id": "anera", "text": "100% in Vashtera are jobless. What do the market towns lack?"}],
			"one decision": [[_need(0, LEAD).merged(long)], 0],
			"four decisions": [range(4).map(func(i: int) -> Dictionary: return _need(i, LEAD if i == 0 else {})), 2],
			"the dates ahead": [[], 0, {}, DATES],
		}
		for name: String in contents:
			needs.callv("show_items", contents[name])
			await h.frames(4)
			var before := _drawn(needs)
			await app._go_to_desk("budget")
			await h.frames(3)
			t.truth(app._open_desk_name() == "budget" and not needs.is_visible_in_tree(), "%d: sanity: a desk opened over %s" % [size.y, name])
			await app._go_to_desk("budget")
			await h.frames(4)
			t.truth(needs.is_visible_in_tree(), "%d: sanity: and closed" % size.y)
			t.equal(_drawn(needs), before, "%d: %s reads the same after a desk closes" % [size.y, name])
			if name == "the invitation":
				var head: Label = needs._rows[0].find_child("Title", true, false)
				var ask: Label = needs._rows[0].find_child("Detail", true, false)
				t.truth(head.get_global_rect().end.y <= ask.get_global_rect().position.y, "%d: its two lines are apart (%s, %s)" % [size.y, head.get_global_rect(), ask.get_global_rect()])

	# The way it was found: the invitation drawn at 1920x1080, then the window made smaller.
	needs.show_items([], 0, {"region_id": "anera", "text": "100% in Vashtera are jobless. What do the market towns lack?"})
	await h.frames(3)
	root.size = Vector2i(1280, 720)
	app._resize_layout()
	await h.frames(4)
	var resized := _drawn(needs)
	needs.callv("show_items", [[], 0, {"region_id": "anera", "text": "100% in Vashtera are jobless. What do the market towns lack?"}])
	await h.frames(4)
	t.equal(resized, _drawn(needs), "a window made smaller draws the invitation as if it had opened at 720")
	root.size = Vector2i(1920, 1080)
	app._resize_layout()
	await h.frames(3)

	t.equal(NeedsPanel._lapse_words("Lapse: DS -10, stability -3", ["DS -10", "Stability -3.0 pts, permanently"], 21), "DS -10, stability -3", "a lapse line that fits is shown as written")
	t.equal(NeedsPanel._lapse_words("Lapse: growth -0.5 pts, Workers' Front loyalty -8", ["Growth -0.5 pts: the banks", "Workers' Front loyalty -8"], 21), "Growth -0.5 pts …", "one too long keeps its whole costs and marks the rest")
	t.equal(NeedsPanel._lapse_words("Lapse: Foreign Affairs workload +10%", ["Foreign Affairs workload +10%"], 21), "", "and a cost that cannot fit is not shown cut")

	# The app fills it from the engine's own situation.
	var game: Node = root.get_node("NativeGame")
	var notes: Array[String] = []
	EventsSim._arrive(game._state, EventsSim.event_by_id("media_empire"), "", notes)
	game.invalidate_snapshot()
	app._guide.turn_off()
	app.apply_snapshot(game.snapshot())
	await h.frames(4)
	var shown := _shown(needs).map(func(l: Label) -> String: return l.text)
	t.truth(shown.any(func(s: String) -> bool: return s.begins_with("The owner of the country's largest media group")), "the lead decision's own words are on the dashboard (%s)" % [shown])
	t.truth((needs._lead.get_child(2) as Label).text.ends_with("PC"), "with what a choice costs")
	h.finish()
	quit(t.finish())
