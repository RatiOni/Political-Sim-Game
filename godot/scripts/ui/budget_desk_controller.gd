class_name BudgetDeskController
extends RefCounted

## The budget desk (U2): wires the scene's BudgetPanel to the game and draws
## it from the snapshot. The app keeps when the desk is open; this keeps the
## spending-level draft and everything the desk shows.

const STATUS := "Money moves over the coming months, and cuts arrive first."

## Below zero: no draft.
var level_draft := -1.0
var level_preview: Dictionary = {}
## The last drawn view; 0 redraws on the next refresh.
var view_key := 0
var _ledger_key := -1  # no economy hashes to -1, so the first draw always runs

var _app: Node
var _panel: Control


func _init(app: Node, panel: Control) -> void:
	_app = app
	_panel = panel


## The level slider and the chart choice are built here; the close button
## stays the app's.
func build() -> void:
	# The tabs are found by their node names; what they say is in sentence case.
	var tabs: TabContainer = _panel.find_child("BudgetTabs")
	for i in tabs.get_tab_count():
		tabs.set_tab_title(i, String(tabs.get_tab_control(i).name).to_lower().capitalize().replace(" Time", " time"))
	var level_slider := CellSlider.new()
	level_slider.name = "LevelSlider"
	level_slider.show_readout = false
	level_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	level_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	level_slider.value_changed.connect(_on_level_changed)
	level_slider.drag_ended.connect(func(changed: bool) -> void:
		if changed:
			_commit_level(level_slider.value))
	var level_row: Node = _panel.find_child("LevelRow")
	level_row.add_child(level_slider)
	level_row.move_child(level_slider, 1)
	var chart_choice: OptionButton = _panel.find_child("ChartTypeChoice")
	for chart_name: String in BudgetChart.MODE_NAMES:
		chart_choice.add_item(chart_name)
	chart_choice.item_selected.connect(_on_chart_type)


func has_draft() -> bool:
	return level_draft >= 0.0


func reset_draft() -> void:
	level_draft = -1.0
	level_preview = {}


func set_status(message: String) -> void:
	_panel.find_child("BudgetActionStatus").text = message


func refresh(snapshot: Dictionary) -> void:
	var model: Dictionary = snapshot.get("budget", {})
	var economy: Dictionary = snapshot.get("economy", {})
	var key := [model, level_draft, level_preview, economy].hash()
	if key == view_key:
		return
	view_key = key
	_show_ledger(economy)
	var actions: Dictionary = model.get("actions", {})
	var rows: VBoxContainer = _panel.find_child("BudgetRows")
	if not model.get("ok", false):
		for child in rows.get_children():
			rows.remove_child(child)
			child.queue_free()
		var unavailable := Label.new()
		unavailable.text = str(model.get("error", "Budget data is unavailable."))
		unavailable.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		rows.add_child(unavailable)
		set_status(unavailable.text)
		return
	var edit: Dictionary = actions.get("set_target", {})
	BudgetLines.sync(rows, model.get("lines", []), bool(edit.get("eligible", false)), str(edit.get("disabled_reason", "")), _app._money,
		{"dragged": _on_line_dragged, "released": _on_line_released, "locked": _on_lock_toggled})
	_display_income(model)
	# history.budget_shares may be absent; the chart is then empty.
	(_panel.find_child("ShareChart") as BudgetShareChart).set_series(snapshot.get("history", {}).get("budget_shares", []))
	_display_money(model)
	_sync_level_control(model)
	(_panel.find_child("Heading") as Label).text = "BUDGET" if bool(model.get("government_budget", true)) else "GOVERNMENT BUDGET"
	# Live, no vote; each line shows now → where it goes.
	set_status(STATUS)


## Nothing is committed until the release; the other bars show where they would go.
func _on_line_dragged(value: float, line_id: String) -> void:
	var result: Dictionary = _app._game.preview_budget_target(line_id, value)
	if not result.get("ok", false):
		return
	var rows: VBoxContainer = _panel.find_child("BudgetRows")
	for id: String in result["targets"]:
		if id != line_id:
			(rows.find_child("Target_%s" % id, true, false) as Range).set_value_no_signal(float(result["targets"][id]))


func _on_line_released(changed: bool, line_id: String, bar: Variant) -> void:
	if not changed:
		return
	var result: Dictionary = _app._game.set_budget_target(line_id, bar.value)
	_app._flush_snapshot()
	if not result.get("ok", false):
		set_status(str(result.get("error", "That move was refused.")))
	_app._sfx_result(result)


func _on_lock_toggled(on: bool, line_id: String) -> void:
	var result: Dictionary = _app._game.set_budget_lock(line_id, on)
	_app._flush_snapshot()
	if not result.get("ok", false):
		set_status(str(result.get("error", "That lock was refused.")))
	_app._sfx_result(result)


## The balance is the desk's answer: first and large. What it is made of follows, dim.
## Called when the money changes and when the window does.
func rank_figures() -> void:
	var lead: Label = _panel.find_child("FreeFigure")
	# At 720 the row of figures is hidden for room, so the balance stands beside the desk's name.
	var row: Node = _panel.find_child("FiscalHeader")
	var home: Node = _panel.find_child("Heading").get_parent() if _app._is_compact() else row
	if lead.get_parent() != home:
		lead.reparent(home, false)
	home.move_child(lead, 1 if home != row else 0)
	lead.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	lead.theme_type_variation = &"BigFigure"
	lead.add_theme_font_size_override("font_size", 20 if _app._is_compact() else 28)
	lead.size_flags_stretch_ratio = 1.7
	for figure: Label in row.get_children():
		if figure != lead:
			figure.add_theme_color_override("font_color", UiPalette.TEXT_DIM)
			figure.size_flags_vertical = Control.SIZE_SHRINK_CENTER


func _display_money(model: Dictionary) -> void:
	var money: Dictionary = model.get("money", {})
	var fmt: Callable = _app._money
	_panel.find_child("RevenueFigure").text = "Revenue %s M" % fmt.call(money.get("forecast_revenue", 0.0))
	_panel.find_child("SpendFigure").text = "Spending %s M" % fmt.call(money.get("spending", 0.0))
	var balance := float(money.get("balance", 0.0))
	var free_label: Label = _panel.find_child("FreeFigure")
	rank_figures()
	free_label.text = ("Surplus +%s M" if balance >= 0.0 else "Deficit %s M") % fmt.call(balance)
	free_label.add_theme_color_override("font_color", UiPalette.GOOD if balance >= 0.0 else UiPalette.BAD)
	free_label.tooltip_text = "Revenue %s M, less spending %s M, which includes %s M of debt interest." % [
		fmt.call(money.get("forecast_revenue", 0.0)), fmt.call(money.get("spending", 0.0)), fmt.call(money.get("interest", 0.0))]
	free_label.mouse_filter = Control.MOUSE_FILTER_PASS
	var debt: Label = _panel.find_child("DebtFigure")
	debt.text = "Debt %.0f%%" % (float(money.get("debt_pct", 0.0)) * 100.0)
	debt.tooltip_text = "Public debt is %.0f%% of the economy's yearly output." % (float(money.get("debt_pct", 0.0)) * 100.0)
	debt.mouse_filter = Control.MOUSE_FILTER_PASS
	var interest: Label = _panel.find_child("InterestFigure")
	interest.text = "Interest %s M" % fmt.call(money.get("interest", 0.0))
	interest.tooltip_text = "Debt interest takes %.0f%% of spending. It is paid before any department, so more debt leaves less for all of them." % (float(money.get("interest_share", 0.0)) * 100.0)
	interest.mouse_filter = Control.MOUSE_FILTER_PASS
	# One colour per line on every chart: the share chart's, by sorted id.
	var lines: Array = model.get("lines", [])
	var ids: Array = lines.map(func(l: Dictionary) -> String: return str(l.get("id", "")))
	ids.sort()
	var chart_rows: Array = []
	for line: Dictionary in lines:
		chart_rows.append({"name": line.get("name", ""), "value": line.get("actual_money", 0.0),
			"colour": BudgetShareChart.COLOURS[ids.find(str(line.get("id", ""))) % BudgetShareChart.COLOURS.size()]})
	var strip := _panel.find_child("SpendingChart") as BudgetChart
	strip.mode = BudgetChart.Mode.STACKED
	strip.set_items(chart_rows)
	(_panel.find_child("SplitChart") as BudgetChart).set_items(chart_rows)


## The LEDGER tab (Awaiting 10a): the economy's unseen figures, there once the engine writes them.
func _show_ledger(economy: Dictionary) -> void:
	# Its own key: a spending draft redraws the desk, not the ledger.
	if economy.hash() == _ledger_key:
		return
	_ledger_key = economy.hash()
	var sections := LedgerText.sections(economy, _app._money)
	var tabs: TabContainer = _panel.find_child("BudgetTabs")
	var tab := tabs.get_tab_idx_from_control(_panel.find_child("LEDGER"))
	# Leave the tab before it goes: a hidden current tab would land on whichever the engine picks.
	if sections.is_empty() and tabs.current_tab == tab:
		tabs.current_tab = 0
	tabs.set_tab_hidden(tab, sections.is_empty())
	LedgerView.fill(_panel.find_child("LedgerBody"), sections)


func _sync_level_control(model: Dictionary) -> void:
	var level: Dictionary = model.get("level", {})
	var propose: Dictionary = model.get("actions", {}).get("set_level", {})
	var slider: CellSlider = _panel.find_child("LevelSlider", true, false)
	var shown := level_draft if has_draft() else float(level.get("current", 1.0))
	slider.set_block_signals(true)  # moving the range clamps the value, which is not the player's draft
	slider.min_value = float(level.get("min", 0.15))
	slider.max_value = float(level.get("max", 3.0))
	slider.step = float(level.get("step", 0.01))
	if not slider._dragging:
		slider.value = shown
	slider.set_block_signals(false)
	slider.editable = bool(propose.get("eligible", false))
	var reason := str(propose.get("disabled_reason", ""))
	slider.tooltip_text = reason if reason != "" else "How much the state spends, as a share of revenue. A change arrives over the coming months."
	_panel.find_child("LevelReadout").text = "%.1f%% of revenue" % (shown * 100.0)
	var settled: Variant = level_preview.get("balance_at_level", null)
	if settled != null:
		_panel.find_child("BudgetSummary").text = "At %.0f%% of revenue, the year would end with a balance of %s M." % [shown * 100.0, _app._money(settled)]
		return
	_panel.find_child("BudgetSummary").text = "Spending is set at %.1f%% of revenue and is running at %.1f%%." % [
		float(level.get("target", level.get("current", 1.0))) * 100.0, float(level.get("actual", 1.0)) * 100.0]


func _on_level_changed(value: float) -> void:
	var result: Dictionary = _app._game.preview_budget_level(value)
	level_draft = value
	level_preview = result["preview"].duplicate(true) if result.get("ok", false) else {}
	view_key = 0
	refresh(_app.snapshot)
	if not result.get("ok", false):
		set_status(str(result.get("error", "That level could not be previewed.")))
	elif not (_panel.find_child("LevelSlider", true, false) as CellSlider)._dragging:
		_commit_level(value)  # keys and clicks set it at once; a drag sets it on release


func _commit_level(value: float) -> void:
	var result: Dictionary = _app._game.set_budget_level(value)
	reset_draft()
	_app._flush_snapshot()
	set_status(str(result.get("message", result.get("error", "That level was refused."))))
	_app._sfx_result(result)


func _on_chart_type(index: int) -> void:
	_app._sfx_cue("selection")
	for chart_name in ["SplitChart", "IncomeChart"]:
		(_panel.find_child(chart_name) as BudgetChart).mode = index as BudgetChart.Mode
	# The chosen view is drawn full size on the CHART tab; INCOME keeps its own.
	var tabs: TabContainer = _panel.find_child("BudgetTabs")
	if tabs.current_tab != 1:
		tabs.current_tab = 3


## Income tab: the read-only `revenue_sources` split from the snapshot.
func _display_income(model: Dictionary) -> void:
	var sources: Array = model.get("revenue_sources", [])
	(_panel.find_child("IncomeChart") as BudgetChart).set_items(sources)
	var total := 0.0
	for source: Dictionary in sources:
		total += float(source.get("value", 0.0))
	var lines: Array[String] = []
	for source: Dictionary in sources:
		var value := float(source.get("value", 0.0))
		lines.append("%s  %+.0f M  %.1f%%" % [str(source.get("name", "")), value,
			100.0 * value / total if total > 0.0 else 0.0])
	lines.append("Total revenue  %.0f M" % total)
	lines.append("Debt interest, paid first  %.0f M" % float(model.get("debt_service", 0.0)))
	_panel.find_child("IncomeRows").text = "\n".join(lines)
