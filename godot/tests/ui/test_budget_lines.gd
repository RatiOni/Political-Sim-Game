extends SceneTree

## The live budget's rows, against the plan's snapshot contract.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")

var dragged: Array = []
var released: Array = []
var locks: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _money(v: Variant) -> String:
	return "%d" % roundi(float(v))


func _line(i: int, extra: Dictionary = {}) -> Dictionary:
	var line := {"id": "line_%d" % i, "name": "Line %d" % i, "body": "What it pays for", "portfolio": "Finance",
		"target_share": 0.08, "actual_share": 0.08, "target_money": 1000.0, "actual_money": 1000.0, "trend": "", "months_left": 0, "locked": false}
	line.merge(extra, true)
	return line


func _lines() -> Array:
	var out: Array = []
	for i in 12:
		out.append(_line(i))
	return out


func _handlers() -> Dictionary:
	return {"dragged": func(v: float, id: String) -> void: dragged.append([v, id]),
		"released": func(c: bool, id: String, _bar: Variant) -> void: released.append([c, id]),
		"locked": func(on: bool, id: String) -> void: locks.append([on, id])}


func _run() -> void:
	var t = TestSupportScript.new()
	var rows := VBoxContainer.new()
	rows.size = Vector2(760, 400)
	root.add_child(rows)
	BudgetLines.sync(rows, _lines(), true, "", _money, _handlers())
	await process_frame
	await process_frame
	t.equal(rows.get_child_count(), 12, "a row per line")
	var first: Control = rows.get_child(0)
	var before := first.size
	var bar: BudgetLineBar = first.find_child("Target_line_0", true, false)
	t.truth(is_equal_approx(bar.value, 0.08), "the bar holds the target")
	t.equal(String((first.find_child("LineReadout", true, false) as Label).text), "", "a settled line does not say one figure twice")
	var target: Label = first.find_child("LineTarget", true, false)
	t.equal(target.text, "8.0%", "it says where its money is and stays")
	t.equal(target.get_theme_color("font_color"), UiPalette.TEXT_DIM, "dimly, so a moving line stands out")
	t.equal((first.find_child("LineName", true, false) as Label).get_theme_color("font_color"), UiPalette.TEXT_DIM, "its name too")

	var moving := _lines()
	moving[0] = _line(0, {"target_share": 0.12, "target_money": 1500.0, "actual_share": 0.09, "actual_money": 1100.0, "trend": "up", "months_left": 3})
	BudgetLines.sync(rows, moving, true, "", _money, _handlers())
	await process_frame
	await process_frame
	t.truth(rows.get_child(0) == first, "a new snapshot keeps the rows, so a drag survives")
	t.equal(first.size, before, "and a moving line does not change the row's size")
	var figure: Label = first.find_child("LineReadout", true, false)
	t.equal(String(figure.text), "9.0% →", "a moving line says where its money is now")
	t.equal(target.text, "12.0%", "and where it is heading")
	t.equal(target.get_theme_color("font_color"), UiPalette.GOLD, "in the accent while it moves")
	t.equal((first.find_child("LineName", true, false) as Label).get_theme_color("font_color"), UiPalette.TEXT, "with its name bright")
	t.truth(not CellFit.elided(figure) and not CellFit.elided(target), "both read whole")
	t.truth(figure.tooltip_text.contains("reaches 12.0% (1500 M) in 3 months"), "and the hover tells the whole story (%s)" % figure.tooltip_text)

	bar.value_changed.emit(0.2)
	bar.drag_ended.emit(true)
	var toggle: CellToggle = first.find_child("LockToggle_line_0", true, false)
	toggle.toggled.emit(true)
	t.equal(dragged, [[0.2, "line_0"]], "a drag names its line")
	t.equal(released, [[true, "line_0"]], "and so does letting go")
	t.equal(locks, [[true, "line_0"]], "and the lock")

	var locked := _lines()
	locked[0] = _line(0, {"locked": true})
	BudgetLines.sync(rows, locked, true, "", _money, _handlers())
	t.truth(not bar.editable and toggle.button_pressed, "a locked line cannot be dragged")
	t.truth(not toggle.disabled, "but can be unlocked")
	BudgetLines.sync(rows, _lines(), false, "Only the government sets the budget.", _money, _handlers())
	t.truth(not bar.editable and toggle.disabled, "out of office nothing moves")
	t.truth(bar.tooltip_text.split("\n")[1] == "Only the government sets the budget.", "and the bar says why")
	BudgetLines.sync(rows, _lines().slice(0, 3), true, "", _money, _handlers())
	await process_frame
	t.equal(rows.get_child_count(), 3, "a change of lines rebuilds the rows")
	quit(t.finish())
