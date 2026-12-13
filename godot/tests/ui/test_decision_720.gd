extends SceneTree

const T = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")


func _initialize() -> void:
	_run.call_deferred()


## Visible: inside the window, inside every scroll it sits in, and clear of the guide card.
func _on_screen(app: Node, c: Control) -> bool:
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
	var card: Control = app._guide.card._panel
	return not (card.is_visible_in_tree() and card.get_global_rect().intersects(r))


func _run() -> void:
	var t = T.new()
	var h = AppHarness.new(self, "test_decision_720")
	var app: Node = await h.fresh("government")
	app._guide.card.show_step("1 MAR 1993", "Shall I walk you through the first year? I ran the handover, so I know where the problems are.", null, true)
	for size in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		var small: bool = size.y == 720
		root.size = size
		app._resize_layout()
		await h.frames(4)
		t.truth(app._guide.card._panel.is_visible_in_tree(), "%d: the guide is open" % size.y)

		app._selected_bill_id = "land_reform_act"
		app._open_legislation()
		await h.frames(4)
		app._refresh_legislation()
		await h.frames(4)
		var leg: Control = app.find_child("LegislationPanel", true, false)
		# The main consequence is the description and the cost line; the raw effects fold behind Details.
		for n in ["BillChoice", "BillDescription", "BillGetsIt", "BillCost", "BillProjection", "ProposeBillButton"]:
			t.truth(_on_screen(app, leg.find_child(n, true, false)), "%d: legislation shows %s without scrolling" % [size.y, n])
		t.truth((leg.find_child("ProposeBillButton", true, false) as Button).text.contains("PC"), "%d: and the action names its cost" % size.y)
		t.equal((leg.find_child("Intro", true, false) as Control).visible, not small, "%d: the intro shows only when there is room" % size.y)

		app._open_diplomacy()
		await h.frames(4)
		var options: Control = app.find_child("InitiativeOptions", true, false)
		var first: Button = options.find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return b.is_visible_in_tree()).front()
		t.truth(_on_screen(app, app.find_child("CountryChoice", true, false)) and _on_screen(app, first), "%d: diplomacy shows the country and its first step (%s)" % [size.y, first.text])
		t.truth(first.text.contains("of capacity"), "%d: with its cost" % size.y)

		app._open_budget()
		await h.frames(4)
		var budget: Control = app.find_child("BudgetPanel", true, false)
		t.truth(_on_screen(app, budget.find_child("BudgetRows", true, false).get_child(0)), "%d: the budget's first line is clear of the guide" % size.y)
		app._close_all_desks()
		app._resize_layout()
		await h.frames(3)

		var strip: SeatStrip = app._seat_strip()
		var scroll: Control = app.find_child("NationalPanel", true, false).find_child("Scroll", true, false)
		t.truth(strip.global_position.y + strip.verdict_bottom() <= scroll.get_global_rect().end.y, "%d: the assembly verdict line is on screen" % size.y)
		t.truth(strip.custom_minimum_size.y >= strip.verdict_bottom(), "%d: and the strip is tall enough for it" % size.y)
	t.equal(SeatStrip.verdict_text(56, 100), "56 of 100, 51 needed", "the verdict says what a majority takes")
	# Review 18 Nov U3: a 343-seat chamber read "192 OF 343 · 172 NEED." at 720.
	# The chamber is 177 since 19 Nov; the 343 line stays as the longest verdict seen.
	var strip_720: SeatStrip = app._seat_strip()
	root.size = Vector2i(1280, 720)
	app._resize_layout()
	await h.frames(3)
	for seats in [[192, 343], [99, 177], [56, 100]]:
		var words := SeatStrip.verdict_text(seats[0], seats[1]).to_upper()
		t.equal(strip_720._fit(words, strip_720.size.x), words, "720: the verdict reads whole (%s)" % words)
		t.truth(TextBudget.fits(words, TextBudget.VERDICT), "720: and is inside the %d-character budget" % TextBudget.VERDICT)
	var budget_words := "W".repeat(TextBudget.VERDICT)
	t.equal(strip_720._fit(budget_words, strip_720.size.x), budget_words, "720: a %d-character verdict reads whole" % TextBudget.VERDICT)
	h.finish()
	quit(t.finish())
