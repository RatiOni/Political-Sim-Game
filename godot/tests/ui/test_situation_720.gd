extends SceneTree

## Event audit: at 1280x720 the Situation desk must show the deadline
## and what happens if you do nothing in a fixed block with every effect,
## the first option whole on screen and the rest (verb, cost
## and main trade-off) in the options' scroll. Real events: Vetrenka's
## three-way friction, a two-way trade demand with a face, a schemer warning.

const T = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")
const EVENTS := [["vetrenka_friction", ""], ["approach_trade_demand", "krasova"], ["a_schemer_stirs", ""]]


func _initialize() -> void:
	_run.call_deferred()


func _on_screen(c: Control) -> bool:
	if c == null or not c.is_visible_in_tree():
		return false
	var r := c.get_global_rect()
	if not Rect2(Vector2.ZERO, Vector2(root.size)).encloses(r):
		return false
	var p := c.get_parent()
	while p != null:
		if p is ScrollContainer and not (p as Control).get_global_rect().grow(1.0).encloses(r):
			return false
		p = p.get_parent()
	return true


func _run() -> void:
	var t = T.new()
	var h = AppHarness.new(self, "test_situation_720")
	var app: Node = await h.fresh("government")
	t.equal(app.situation_trade_off({"label": "Refuse", "preview": ["Growth -0.1 pts", "Krasova relations -5", "third"]}, true),
		"Refuse. Growth -0.1 pts · Krasova relations -5", "the gist is the first two effects, named")
	t.equal(app.situation_trade_off({"label": "Wait", "preview": [], "description": "Say nothing."}, false), "Say nothing.", "or the description when there are none")
	t.equal(app.situation_trade_off({"label": "Buy", "preview": ["x"], "disabled_reason": "Needs 8 PC."}, false), "Needs 8 PC.", "a refused option says why")

	# The lapse block: the default's name on its own
	# line, then every effect, at both sizes; the schemer hint short at 720.
	var five := {"label": "Refuse", "preview": ["Growth -0.1 pts", "Krasova relations -5", "c", "d", "e"]}
	t.equal(app.situation_lapse(five, true), "If you do nothing, your answer is \"Refuse\".\nGrowth -0.1 pts · Krasova relations -5 · c · d · e", "at 720 the block keeps every effect")
	t.equal(app.situation_lapse(five, false), "If you do nothing, your answer is \"Refuse\".\nGrowth -0.1 pts · Krasova relations -5 · c · d · e", "and at 1080")
	t.equal(app.situation_lapse({"label": "Decline", "preview": [], "description": "Turn the offer down."}, true), "If you do nothing, your answer is \"Decline\".\nTurn the offer down.", "no effects: the description")
	var sure := {"label": "Let it play out", "preview": ["The minister is not finished. Expect to hear from them again in 12 months."]}
	t.equal(app.situation_lapse(sure, true), "If you do nothing, your answer is \"Let it play out\".\nThe minister returns in 12 months.", "the schemer hint is short at 720")
	t.truth(app.situation_lapse(sure, false).contains("not finished"), "and whole at 1080")
	var maybe := {"label": "Let it play out", "preview": ["The minister may not be finished. You could hear from them again in 1 month."]}
	t.equal(app.situation_lapse(maybe, true), "If you do nothing, your answer is \"Let it play out\".\nMinister may return in 1 month.", "the uncertain hint too")
	# Item 2: good effects green, bad red, neutral in the line's colour; signs kept.
	t.truth(EffectText.part_code({"text": "Growth +0.5 pts", "tone": 1}) == "[color=#%s]Growth +0.5 pts[/color]" % UiPalette.GOOD.to_html(false), "a good effect is green")
	t.truth(EffectText.part_code({"text": "Debt +1.0% of GDP", "tone": -1}).contains(UiPalette.BAD.to_html(false)), "a bad one red")
	t.equal(EffectText.part_code({"text": "Follow-up", "tone": 0}), "Follow-up", "a neutral one plain")
	t.equal(EffectText.part_code({"text": "[x]", "tone": 0}), "[lb]x]", "brackets in a line are not read as markup")
	var toned := {"label": "Refuse", "preview": ["Growth -0.1 pts", "Krasova relations +5"], "effects_preview": [{"text": "Growth -0.1 pts", "tone": -1}, {"text": "Krasova relations +5", "tone": 1}]}
	t.equal(app.situation_lapse_parts(toned, false), {"head": "If you do nothing, your answer is \"Refuse\".\n", "parts": [{"text": "Growth -0.1 pts", "tone": -1}, {"text": "Krasova relations +5", "tone": 1}]}, "the lapse block takes the engine's tones")
	t.equal(app.situation_trade_off_parts(toned), [{"text": "Growth -0.1 pts", "tone": -1}, {"text": "Krasova relations +5", "tone": 1}], "and so does the trade-off line")
	t.equal(app.situation_trade_off_parts({"label": "Wait", "preview": [], "description": "Say nothing."}), [{"text": "Say nothing.", "tone": 0}], "a line without effects is plain")
	var three := {"label": "Accept", "preview": ["Revenue -23 M a year: the duty is halved", "Loyalty -4: their firms enter", "Growth -0.1 pts"]}
	t.equal(app.situation_trade_off_parts(three, false).size(), 3, "with room, an answer lists every effect")
	t.equal(app.situation_trade_off_parts(three).size(), 2, "on one line, the first two")
	var tight := EffectText.new()
	tight.one_line = true
	tight.size = Vector2(400, 22)
	root.add_child(tight)
	tight.show_effects("", app.situation_trade_off_parts(three))
	t.equal(tight.shown(), "Revenue -23 M a year · Loyalty -4", "a line too long drops its explanations before any figure")
	tight.size = Vector2(300, 22)
	tight.show_effects("", app.situation_trade_off_parts({"label": "Promise", "preview": ["Trust +2: they wait", "Met: hardship -3 for 12 months"]}))
	t.truth(tight.shown().begins_with("Trust +2 · Met: hardship -3"), "a figure after the colon is not dropped with it (%s)" % tight.shown())
	tight.show_effects("", app.situation_trade_off_parts(three))
	t.equal(app.record_lead([]), "The record starts with your first month.", "the empty Record's line suits an opposition too")
	tight.size = Vector2(900, 22)
	await h.frames(1)
	t.equal(tight.shown(), tight.plain(), "and keeps them when they fit")
	tight.queue_free()
	var game: Node = root.get_node("NativeGame")
	var notes: Array[String] = []
	for pair in EVENTS:
		EventsSim._arrive(game._state, EventsSim.event_by_id(pair[0]), pair[1], notes)
	game.invalidate_snapshot()
	app.apply_snapshot(game.snapshot())
	await h.frames(2)
	var rows: Array = app.snapshot.get("situations", [])
	t.equal(rows.size(), EVENTS.size(), "sanity: the three situations are waiting")

	for size in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		root.size = size
		app._resize_layout()
		await h.frames(2)
		var block_height := -1.0
		for row in rows:
			var tag := "%d %s" % [size.y, row["event_id"]]
			app._close_all_desks()
			app._selected_event_id = String(row["event_id"])
			app._situation_open = true
			app._refresh_situation()
			app._resize_layout()
			await h.frames(4)
			var panel: Control = app.find_child("SituationPanel", true, false)
			var lapse: EffectText = panel.find_child("SituationDefault", true, false)
			var default_label := ""
			for option in row["options"]:
				if option.get("is_default", false):
					default_label = String(option["label"])
			t.truth(_on_screen(panel.find_child("SituationMeta", true, false)) and String(panel.find_child("SituationMeta", true, false).text).contains("within"), "%s: the deadline is on screen" % tag)
			t.truth(_on_screen(lapse) and lapse.plain().begins_with("If you do nothing, your answer is \"%s\"." % default_label), "%s: and what doing nothing means (%s)" % [tag, lapse.plain()])
			var title: Label = panel.find_child("SituationTitle", true, false)
			t.truth(_on_screen(title) and title.text == String(row["title"]) and title.get_theme_font_size("font_size") > 20, "%s: the story's name heads the screen" % tag)
			t.truth(lapse.get_global_rect().position.y >= (panel.find_child("SituationScroll", true, false) as Control).get_global_rect().end.y, "%s: under the answers" % tag)
			var font := lapse.get_theme_font("normal_font")
			var px := lapse.get_theme_font_size("normal_font_size")
			var head := lapse.plain().get_slice("\n", 0)
			t.truth(font.get_string_size(head, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x <= lapse.size.x, "%s: the default's name fits its own line (%s)" % [tag, head])
			t.truth(font.get_string_size(lapse.plain(), HORIZONTAL_ALIGNMENT_LEFT, -1, px).x <= lapse.size.x * lapse.max_lines_visible, "%s: and it reads whole (%s)" % [tag, lapse.plain()])
			# Item 2: every effect with a tone is drawn in its colour, its sign kept.
			for option in row["options"]:
				if option.get("is_default", false):
					for part: Dictionary in app.situation_lapse_parts(option, size.y <= 720)["parts"]:
						if int(part["tone"]) != 0:
							t.truth(lapse.text.contains(EffectText.part_code(part)), "%s: %s is drawn in its colour" % [tag, part["text"]])
			t.truth(lapse.get_line_count() <= lapse.max_lines_visible, "%s: every line of the block shows (%d of %d)" % [tag, lapse.get_line_count(), lapse.max_lines_visible])
			if block_height < 0.0:
				block_height = lapse.size.y
			t.equal(lapse.size.y, block_height, "%s: the block keeps one height whatever the default says" % tag)
			var in_scroll := false
			var p := lapse.get_parent()
			while p != null:
				in_scroll = in_scroll or p is ScrollContainer
				p = p.get_parent()
			t.truth(not in_scroll, "%s: in the fixed header, not the scroll" % tag)
			var cards: Array = panel.find_child("Options", true, false).get_children()
			t.equal(cards.size(), (row["options"] as Array).size(), "%s: a card per option" % tag)
			# The options give the block its room and scroll: the
			# first is whole on screen, the rest are in the scroll.
			var options_scroll: ScrollContainer = null
			var q: Node = panel.find_child("Options", true, false)
			while q != null and options_scroll == null:
				if q is ScrollContainer:
					options_scroll = q
				q = q.get_parent()
			t.truth(options_scroll != null, "%s: the options scroll" % tag)
			for card in cards:
				var button: Control = card.find_child("OptionButton", true, false)
				var line: EffectText = card.find_child("OptionTradeOff", true, false)
				if card == cards[0]:
					t.truth(_on_screen(button) and _on_screen(line), "%s: option %s is on screen with its trade-off" % [tag, (button as Button).text])
				else:
					t.truth(button.is_visible_in_tree() and line.is_visible_in_tree(), "%s: option %s is in the scroll with its trade-off" % [tag, (button as Button).text])
				if size.y > 720:
					t.truth(not line.one_line and line.get_line_count() <= line.max_lines_visible and line.shown() == line.plain(), "%s: every effect reads whole (%d of %d lines)" % [tag, line.get_line_count(), line.max_lines_visible])
					continue
				t.truth(line.one_line and line.get_line_count() <= 1 and line.tooltip_text.length() >= line.shown().length(), "%s: one trimmed line, the rest on hover (%s)" % [tag, line.shown()])
				var font2 := line.get_theme_font("normal_font")
				t.truth(font2.get_string_size(line.shown(), HORIZONTAL_ALIGNMENT_LEFT, -1, line.get_theme_font_size("normal_font_size")).x <= line.size.x + 0.5, "%s: and it fits its width (%s)" % [tag, line.shown()])
				# Real answers whose figure follows a colon, on a real card.
				if card == cards[0]:
					for rows2: Array in [MovementsSim.preview_rows(game._state, "movement_meet", {}), RegionDecisions.preview_rows(game._state, "haldovo_winter", {"id": "x"})]:
						line.show_effects("", rows2.slice(0, 2))
						t.truth(line.shown().contains(": hardship -"), "%s: the figure after the colon shows (%s)" % [tag, line.shown()])
	h.finish()
	quit(t.finish())
