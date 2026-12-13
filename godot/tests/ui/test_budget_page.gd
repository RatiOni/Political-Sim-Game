extends SceneTree

## The live budget page against the real game: lines, locks and the level.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")


func _initialize() -> void:
	_run.call_deferred()


func _bar(app: Node, id: String) -> BudgetLineBar:
	return app.find_child("Target_%s" % id, true, false)


func _drag(app: Node, id: String, share: float) -> void:
	var bar := _bar(app, id)
	bar.set_value_no_signal(share)
	bar.drag_ended.emit(true)


func _run() -> void:
	var t = TestSupportScript.new()
	var h = AppHarness.new(self, "test_budget_page")
	var app: Node = await h.fresh()
	var state = app._game._state
	root.size = Vector2i(1920, 1080)
	app._resize_layout()
	await h.frames(2)
	await app._go_to_desk("budget")
	await h.frames(8)

	var rows: Array = app.find_child("BudgetRows", true, false).get_children()
	t.equal(rows.size(), 12, "the budget has twelve lines")
	var sizes: Array = rows.map(func(r: Control) -> Vector2: return r.size)

	var before: float = state.active_budget.targets["healthcare"]
	_drag(app, "healthcare", before + 0.03)
	await h.frames(2)
	t.truth(is_equal_approx(state.active_budget.targets["healthcare"], before + 0.03), "letting go of a line moves its target")
	var total := 0.0
	for row: Control in rows:
		total += (row.find_child("Target_*", true, false) as Range).value
	t.truth(absf(total - 1.0) <= 0.002, "the twelve targets still add up to the whole (%.4f)" % total)
	t.equal(rows.map(func(r: Control) -> Vector2: return r.size), sizes, "a move changes no row's size")

	# Ported from the old "every envelope moves": each line takes a dragged value.
	for row: Control in rows:
		var id := String(row.get_meta("line_id"))
		if id == "healthcare":
			continue
		var was: float = state.active_budget.targets[id]
		_drag(app, id, was + 0.005)
		await h.frames(1)
		t.truth(not is_equal_approx(state.active_budget.targets[id], was), "%s accepts a dragged value" % id)

	var unchanged: Dictionary = state.active_budget.targets.duplicate()
	var bar_unmoved := _bar(app, "education")
	bar_unmoved.set_value_no_signal(bar_unmoved.value)
	bar_unmoved.drag_ended.emit(false)
	await h.frames(1)
	t.equal(state.active_budget.targets, unchanged, "a click that moved nothing changes nothing")

	var lock: CellToggle = app.find_child("LockToggle_defence", true, false)
	lock.toggled.emit(true)
	await h.frames(2)
	var defence: float = state.active_budget.targets["defence"]
	t.truth(not _bar(app, "defence").editable, "a locked line cannot be dragged")
	_drag(app, "education", state.active_budget.targets["education"] + 0.02)
	await h.frames(2)
	t.truth(is_equal_approx(state.active_budget.targets["defence"], defence), "and another line's move leaves it alone")
	lock.toggled.emit(false)
	await h.frames(2)
	t.truth(_bar(app, "defence").editable, "unlocked it moves again")

	# There is no vote: the page is sliders, the level and the numbers.
	for gone in ["ProposeBudgetButton", "VoteBudgetButton", "WithdrawBudgetButton", "LobbyChoice", "LobbyButton", "SupplementButton", "BudgetProjection"]:
		t.truth(app.find_child("BudgetPanel", true, false).find_child(gone, true, false) == null, "no %s on the budget page" % gone)
	var level: CellSlider = app.find_child("LevelSlider", true, false)
	var model: Dictionary = app.snapshot["budget"]["level"]
	t.truth(is_equal_approx(level.min_value, float(model["min"])) and is_equal_approx(level.max_value, float(model["max"])), "the level slider spans the engine's range")
	t.truth(not app._clock_held(), "with no level draft the clock runs")
	var current := float(model["target"])
	# A drag previews, and sets the level only when it is let go.
	level._dragging = true
	level.value = current + 0.05
	await h.frames(2)
	t.truth(app._clock_held(), "a level mid-drag holds the clock")
	t.truth(String(app.find_child("BudgetSummary", true, false).text).contains("balance of"), "and says where the books settle")
	t.truth(is_equal_approx(float(app._game.snapshot()["budget"]["level"]["target"]), current), "nothing is set while dragging")
	level._dragging = false
	level.drag_ended.emit(true)
	await h.frames(2)
	t.truth(absf(float(app.snapshot["budget"]["level"]["target"]) - (current + 0.05)) <= float(model["step"]), "letting go sets the level, to the engine's step, with no vote")
	t.truth(not app._clock_held(), "and clears the draft")
	t.truth(String(app.find_child("BudgetActionStatus", true, false).text).contains("Spending is now set"), "the page says it is set")
	# A key or a click sets it at once.
	level.value = current
	await h.frames(2)
	t.truth(absf(float(app.snapshot["budget"]["level"]["target"]) - current) <= float(model["step"]), "a step without a drag sets it straight away")
	var status: Label = app.find_child("BudgetActionStatus", true, false)
	var snap: Dictionary = app._game.snapshot()
	snap["budget"]["government_budget"] = false
	for action: String in snap["budget"]["actions"]:
		snap["budget"]["actions"][action] = {"eligible": false, "disabled_reason": "Only the government sets the budget."}
	app.apply_snapshot(snap.duplicate(true))
	await h.frames(2)
	t.equal(String(app.find_child("BudgetPanel", true, false).find_child("Heading", true, false).text), "GOVERNMENT BUDGET", "in opposition the page says whose budget it is")
	t.equal(rows.size(), 12, "and still shows the twelve lines")
	t.truth(not _bar(app, "defence").editable and not level.editable, "with nothing to move")
	t.equal(level.tooltip_text, "Only the government sets the budget.", "and the level says why")
	app.apply_snapshot(app._game.snapshot())
	await h.frames(2)
	# Slice 3: the line's hover, from the engine's own words and from a moved line.
	var real: Dictionary = app._game.snapshot()["budget"]["lines"][0]
	var plain: Control = _bar(app, str(real["id"]))
	app.apply_snapshot(app._game.snapshot())
	await h.frames(2)
	t.truth(plain.tooltip_text.contains(str(real["hover"]["does"])), "an unmoved line's hover says what the line does")
	EffectTooltip._show(plain)
	t.truth(EffectTooltip.shown() == null, "an unmoved line has no effect rows")
	var moved: Dictionary = app._game.snapshot()
	moved["budget"]["lines"][0]["hover"] = {"does": "Pays for it.", "reaches": ["Pensioners"], "annoys": ["The Line"], "effects": [
		{"label": "Pensioners", "text": "100 people, income +1.0%", "tone": "good"},
		{"label": "Teachers", "text": "50 people", "tone": "bad"}]}
	app.apply_snapshot(moved)
	await h.frames(2)
	EffectTooltip._show(plain)
	var shown: Control = EffectTooltip.shown()
	t.truth(shown != null, "a moved line's hover opens")
	if shown != null:
		var good: Label = shown.find_child("Effect0", true, false)
		var bad: Label = shown.find_child("Effect1", true, false)
		t.equal(good.text, "Pensioners: 100 people, income +1.0%", "the row names the group and the number")
		t.equal(good.get_theme_color("font_color"), UiPalette.GOOD, "a gain is green")
		t.equal(bad.get_theme_color("font_color"), UiPalette.BAD, "a loss is red")
		t.truth(BudgetLines.hover_body(moved["budget"]["lines"][0], app._money).contains("Cutting it annoys: The Line"), "the hover names who minds")
	EffectTooltip._hide(null)
	# U4.1: a third tab draws the shares over time and moves nothing.
	var tabs: TabContainer = app.find_child("BudgetTabs", true, false)
	var desk_size: Vector2 = app.find_child("BudgetPanel", true, false).size
	t.equal(tabs.get_tab_title(2), "OVER TIME", "a third tab shows the budget over time")
	var share_chart: BudgetShareChart = app.find_child("ShareChart", true, false)
	var history: Dictionary = app._game.snapshot()
	var year_rows: Array = []
	for y in 3:
		year_rows.append({"year": 1993 + y, "month": 1, "shares": {"defence": 0.1 + 0.01 * y, "healthcare": 0.2}})
	history["history"]["budget_shares"] = year_rows
	app.apply_snapshot(history)
	tabs.current_tab = 2
	await h.frames(2)
	t.equal(share_chart.ids, ["defence", "healthcare"], "the chart gets one series per line")
	t.equal(share_chart.years.size(), 3, "and one column per year")
	t.equal(app.find_child("BudgetPanel", true, false).size, desk_size, "the desk keeps its size")
	tabs.current_tab = 0
	# U4.2: the guide's {deficit} is the desk's balance, not a figure of its own.
	var one: Dictionary = app._game.snapshot()
	var desk_balance := float(one["budget"]["money"]["balance"])
	t.equal(GuideRules.fill("{deficit}", one), "%.0f M" % maxf(0.0, -desk_balance), "the guide's deficit is the desk's balance")
	one["economy"]["revenue"] = float(one["economy"]["expenditure"]) + 100.0
	t.equal(GuideRules.fill("{deficit}", one), "0 M", "and a surplus is no deficit")
	# Three views, full size, at both sizes; the desk never moves.
	var choice: OptionButton = app.find_child("ChartTypeChoice", true, false)
	t.equal(choice.item_count, 3, "the chart choice offers bars, a stacked bar and a pie")
	var split: BudgetChart = app.find_child("SplitChart", true, false)
	for view_size in [Vector2i(1920, 1080), Vector2i(1280, 720)]:
		root.size = view_size
		await h.frames(4)
		var desk: Vector2 = app.find_child("BudgetPanel", true, false).size
		for index in 3:
			choice.select(index)
			choice.item_selected.emit(index)
			await h.frames(2)
			t.truth(split.is_visible_in_tree() and split.mode == index, "%s shows on the CHART tab at %d" % [BudgetChart.MODE_NAMES[index], view_size.y])
			t.truth(split.size.y >= 240.0 and split.size.x >= 600.0, "and fills it (%s)" % split.size)
			t.equal(app.find_child("BudgetPanel", true, false).size, desk, "without moving the desk")
		t.truth(split._get_tooltip(split.size * 0.5 + Vector2(4, 4)).contains(" M, "), "the pie's hover gives money and share")
	choice.select(0)
	choice.item_selected.emit(0)
	tabs.current_tab = 0
	var strip: BudgetChart = app.find_child("SpendingChart", true, false)
	t.equal(strip.mode, BudgetChart.Mode.STACKED, "the strip above the lines is one stacked bar")
	h.finish()
	quit(t.finish())
