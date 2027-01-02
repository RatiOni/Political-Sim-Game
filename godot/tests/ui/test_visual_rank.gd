extends SceneTree

## No screen may give everything equal room with no hierarchy.
## Each panel has one lead, larger than all else
## in it. The main action is a solid block and "where you are" is a tint with an
## underline, so the two differ by weight even where both are amber.

const T = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")


func _initialize() -> void:
	_run.call_deferred()


func _px(c: Control) -> int:
	return c.get_theme_font_size("font_size")


## `lead` is larger than every other visible label under `panel`, but for the named ones.
func _leads(t, tag: String, panel: Node, lead: Control, but: Array = []) -> void:
	var rival := ""
	for label: Label in panel.find_children("*", "Label", true, false):
		if label != lead and label.is_visible_in_tree() and label.text.strip_edges() != "" and not String(label.name) in but and _px(label) >= _px(lead):
			rival = "%s '%s' %d px" % [label.name, label.text, _px(label)]
	t.truth(lead.is_visible_in_tree() and rival == "", "%s leads its panel at %d px (%s)" % [tag, _px(lead), rival])


func _run() -> void:
	var t = T.new()
	var block := UiPalette.WARN.srgb_to_linear().get_luminance() + 0.05
	var tint := UiPalette.hue("PRIMARY").srgb_to_linear().get_luminance() + 0.05
	t.truth(block / tint >= 3.0, "the main action's block stands clear of the tint for where you are (%.1f:1)" % (block / tint))
	var h = AppHarness.new(self, "test_visual_rank")
	var app: Node = await h.fresh("government")
	var game: Node = root.get_node("NativeGame")
	# A quiet month: its line is the largest in the box, and the dates ahead stand under it.
	root.size = Vector2i(1920, 1080)
	app._resize_layout()
	app._show_tiers()
	await h.frames(5)
	var quiet: NeedsPanel = app.find_child("NeedsPanel", true, false)
	if String(app.snapshot.get("invitation", {}).get("text", "")) != "":
		_leads(t, "the quiet month's line", quiet, quiet._rows[0].find_child("Title", true, false))
		var question: Label = quiet._rows[0].find_child("Detail", true, false)
		t.truth(question.text != "" and question.size.y >= question.get_line_height() - 1.0 and question.get_visible_line_count() >= 1, "and its question is on screen above the dates (%s, %.0f px)" % [question.text, question.size.y])
	var close := String(app.snapshot["agenda"]["next"]["date_text"])
	t.truth(quiet._lead.get_children().any(func(l: Label) -> bool: return l.is_visible_in_tree() and l.text.begins_with(close)), "a quiet month names the next date (%s)" % close)
	var notes: Array[String] = []
	EventsSim._arrive(game._state, EventsSim.event_by_id("media_empire"), "", notes)
	game.invalidate_snapshot()
	app.apply_snapshot(game.snapshot())
	for size in [Vector2i(1920, 1080), Vector2i(1280, 720)]:
		var at := "%d" % size.y
		root.size = size
		app._resize_layout()
		await h.frames(5)
		# The dashboard.
		_leads(t, "%s: the republic's word" % at, app.find_child("NationalPanel", true, false), app.find_child("StabilityLabel", true, false))
		for key in ["stability", "approval", "balance"]:
			t.truth(app._vital_row(key).rank == StatBar.Rank.LEAD and app._vital_row(key)._figure_px() > app._vital_row("growth")._figure_px(), "%s: %s is larger than the figures around it" % [at, key])
		t.equal(app._vital_row("revenue").rank, StatBar.Rank.QUIET, "%s: what feeds the balance steps back" % at)
		var report: Node = app.find_child("MonthlyReport", true, false).find_child("Lead")
		_leads(t, "%s: what changed" % at, report, report.find_child("Changed").find_child("Value"))
		var needs: NeedsPanel = app.find_child("NeedsPanel", true, false)
		var title: Label = needs._rows[0].find_child("Title", true, false)
		_leads(t, "%s: the waiting decision" % at, needs, title)
		t.equal((needs._rows[0].find_child("Due", true, false) as Label).get_theme_color("font_color"), UiPalette.WARN, "%s: its deadline is amber" % at)
		t.equal(needs._frame.border_color, UiPalette.BAD, "%s: and its box is red" % at)
		for plain in ["ThisMonthPanel", "TouchesPanel"]:
			t.truth(not (app.find_child(plain, true, false) as TierFrame)._frame.border_color in [UiPalette.WARN, UiPalette.GOLD, UiPalette.BAD], "%s: %s is not framed as if it wanted an answer" % [at, plain])
		t.equal((app.find_child("DateLabel", true, false) as Label).get_theme_color("font_color"), UiPalette.TEXT, "%s: the date is plain ink" % at)

		# Legislation: the bill's name, the verdict in its colour, one amber block.
		app._open_legislation()
		await h.frames(5)
		var desk: Node = app.find_child("LegislationPanel", true, false)
		var bill: OptionButton = desk.find_child("BillChoice", true, false)
		var verdict: Label = desk.find_child("BillProjection", true, false)
		t.truth(_px(bill) >= _px(verdict) and _px(verdict) > _px(desk.find_child("BillCost", true, false)), "%s: the bill's name, then the verdict, then the detail" % at)
		t.truth(not (desk.find_child("BillTitle", true, false) as Control).visible, "%s: the name is not said twice" % at)
		var blocks := desk.find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return b.is_visible_in_tree() and ButtonSkin.is_main(b))
		t.equal(blocks.map(func(b: Button) -> String: return b.name), ["ProposeBillButton"], "%s: the desk has one solid button" % at)
		t.equal(ButtonSkin.ink(blocks[0]), UiPalette.WINDOW, "%s: in dark ink on amber" % at)
		var here: Button = app.find_child("LegislationButton", true, false)
		t.truth(ButtonSkin.is_here(here) and ButtonSkin.ink(here) == UiPalette.hue("LAW"), "%s: the open desk is marked in its own colour" % at)
		t.equal(desk.find_child("Heading", true, false).get_theme_color("font_color"), UiPalette.hue("LAW"), "%s: and its heading wears the same one" % at)
		t.truth(not ButtonSkin.is_here(app.find_child("BudgetButton", true, false)), "%s: and only the open one" % at)

		# Budget: the balance leads; what is not moving steps back.
		await app._go_to_desk("budget")
		await h.frames(5)
		var budget: Node = app.find_child("BudgetPanel", true, false)
		var balance: Label = budget.find_child("FreeFigure", true, false)
		t.truth(balance.is_visible_in_tree() and not CellFit.elided(balance), "%s: the balance shows, whole (%s)" % [at, balance.text])
		t.truth(_px(balance) > _px(budget.find_child("LineName", true, false)), "%s: larger than the lines" % at)
		var row: Node = (budget.find_child("BudgetRows", true, false) as Node).get_child(0)
		t.equal((row.find_child("LineReadout", true, false) as Label).text, "", "%s: a settled line says one figure" % at)
		t.equal((row.find_child("LineName", true, false) as Label).get_theme_color("font_color"), UiPalette.TEXT_DIM, "%s: dimly" % at)
		await app._go_to_desk("budget")
		await h.frames(3)

	# The decision: its name, then the question, then the answers; the deadline in amber.
	for size in [Vector2i(1920, 1080), Vector2i(1280, 720)]:
		var at := "%d" % size.y
		root.size = size
		app._resize_layout()
		await h.frames(3)
		app._open_situation("media_empire")
		await h.frames(6)
		var screen: Node = app.find_child("SituationPanel", true, false)
		_leads(t, "%s: the story's name" % at, screen, screen.find_child("SituationTitle", true, false))
		t.equal((screen.find_child("SituationMeta", true, false) as Label).get_theme_color("font_color"), UiPalette.WARN, "%s: the deadline is amber" % at)
		var cards := screen.find_child("Options", true, false).get_children()
		t.truth(cards.size() >= 2, "%s: sanity: it has answers" % at)
		var view := (screen.find_child("SituationScroll", true, false) as Control).get_global_rect()
		for card: PanelContainer in cards:
			var answer: Button = card.find_child("OptionButton", true, false)
			t.truth(ButtonSkin.face_px(answer) > answer.get_theme_font_size("font_size", "Label") and not ButtonSkin.label_text(answer).begins_with("["), "%s: '%s' is set as an answer, not a menu line" % [at, answer.text])
			t.truth(not CellFit.elided(answer) and view.grow(1.0).encloses(card.get_global_rect()), "%s: whole, with its frame (%s in %s)" % [at, card.get_global_rect(), view])
		var first: Button = cards[0].find_child("OptionButton", true, false)
		var edge := cards[0].get_theme_stylebox("panel") as StyleBoxFlat
		t.equal(edge.border_color, UiPalette.EDGE, "%s: an answer rests in a plain frame" % at)
		first.focus_entered.emit()
		t.equal(edge.border_color, UiPalette.WARN, "%s: and lights when it is the one about to be given" % at)
		first.focus_exited.emit()
		t.equal(edge.border_color, UiPalette.EDGE, "%s: then rests again" % at)
		app._close_situation()
		await h.frames(3)

	# Play is amber only while the game waits on the player.
	var play: Button = app.find_child("PlayButton", true, false)
	play.set_meta("wants", true)
	t.equal(ButtonSkin.ink(play), UiPalette.WARN, "Play asks for the player while the clock is stopped")
	play.set_meta("wants", false)
	t.equal(ButtonSkin.ink(play), UiPalette.TEXT, "and is plain while it runs")
	h.finish()
	quit(t.finish())
