class_name BudgetLines
extends RefCounted

## The live budget's twelve rows, from snapshot["budget"]["lines"]. Rows stay
## alive across snapshots, because rebuilding mid-drag would drop the drag;
## only a change of line ids rebuilds them. Every row has one fixed height.

const ROW_HEIGHT := 26.0
## Names whole: "STATE ADMINISTRATION" was cut at 150 (review of 8294f68).
const NAME_WIDTH := 196.0
## Live form: each line reads
## "18.0% → 19.5%", where its money is now and where the slider sends it, the
## second in gold while the money is still moving. Both whole at "100.0%".
const READOUT_WIDTH := 84.0
const TARGET_WIDTH := 56.0
## "[ ] LOCK" whole: at 44 the box said nothing.
const LOCK_WIDTH := 100.0


## `money` formats a figure. `handlers` holds Callables: "dragged"(value, id),
## "released"(changed, id, bar), "locked"(on, id). They are bound once, on build.
static func sync(rows: VBoxContainer, lines: Array, editable: bool, reason: String, money: Callable, handlers: Dictionary) -> void:
	var ids: Array = lines.map(func(l: Dictionary) -> String: return str(l.get("id", "")))
	var existing: Array = rows.get_children().map(func(c: Node) -> String: return String(c.get_meta("line_id", "")))
	if existing != ids:
		for child in rows.get_children():
			rows.remove_child(child)
			child.queue_free()
		for line: Dictionary in lines:
			rows.add_child(_row(line, handlers))
	for line: Dictionary in lines:
		_update(rows, line, editable, reason, money)


## Where the line's money is now, then (in its own gold cell) where it goes.
## A settled line says one figure; only a moving one shows both.
static func readout(line: Dictionary) -> String:
	return "%.1f%% →" % (float(line.get("actual_share", 0.0)) * 100.0) if moving(line) else ""


static func target_text(line: Dictionary) -> String:
	return "%.1f%%" % (float(line.get("target_share", 0.0)) * 100.0)


## Moving: the engine still has money to move on this line.
static func moving(line: Dictionary) -> bool:
	return str(line.get("trend", "")) != ""


## The whole story in a sentence, for the hover.
static func sentence(line: Dictionary, money: Callable) -> String:
	var now := "%s gets %s M now, %.1f%% of the budget." % [str(line.get("name", "")), money.call(line.get("actual_money", 0.0)), float(line.get("actual_share", 0.0)) * 100.0]
	var months := int(line.get("months_left", 0))
	if str(line.get("trend", "")) == "" or months <= 0:
		return now
	return "%s It reaches %.1f%% (%s M) in %d month%s." % [now, float(line.get("target_share", 0.0)) * 100.0,
		money.call(line.get("target_money", 0.0)), months, "" if months == 1 else "s"]


## The hover's prose: what the line does, its money, who it reaches, who minds.
static func hover_body(line: Dictionary, money: Callable) -> String:
	var hover: Dictionary = line.get("hover", {})
	var parts := PackedStringArray([str(hover.get("does", line.get("body", ""))), sentence(line, money)])
	for pair: Array in [["Reaches", hover.get("reaches", [])], ["Cutting it annoys", hover.get("annoys", [])]]:
		if not (pair[1] as Array).is_empty():
			parts.append("%s: %s" % [pair[0], ", ".join(PackedStringArray(pair[1]))])
	return "\n".join(parts)


## The engine's effects as EffectTooltip rows. Its tone here is "good" or "bad",
## where EffectTooltip takes 1 or -1.
static func hover_rows(line: Dictionary) -> Array:
	return line.get("hover", {}).get("effects", []).map(func(e: Dictionary) -> Dictionary:
		return {"text": "%s: %s" % [e.get("label", ""), e.get("text", "")], "tone": 1 if e.get("tone") == "good" else -1})


static func _update(rows: VBoxContainer, line: Dictionary, editable: bool, reason: String, money: Callable) -> void:
	var id := str(line.get("id", ""))
	var row := rows.find_child("BudgetRow_%s" % id, false, false)
	var bar: BudgetLineBar = row.find_child("Target_%s" % id, true, false)
	if not bar._dragging:  # a snapshot arriving mid-drag must not yank the bar back
		bar.set_value_no_signal(float(line.get("target_share", 0.0)))
	bar.actual = float(line.get("actual_share", 0.0))
	bar.trend = str(line.get("trend", ""))
	var locked := bool(line.get("locked", false))
	bar.editable = editable and not locked
	var title := str(line.get("name", ""))
	var body := hover_body(line, money)
	var effects := hover_rows(line)
	EffectTooltip.attach(bar, title, reason + "\n" + body if reason != "" else body, effects)
	var figure: Label = row.find_child("LineReadout", true, false)
	figure.text = readout(line)
	EffectTooltip.attach(figure, title, body, effects)
	var target: Label = row.find_child("LineTarget", true, false)
	target.text = target_text(line)
	target.add_theme_color_override("font_color", UiPalette.GOLD if moving(line) else UiPalette.TEXT_DIM)
	(row.find_child("LineName", true, false) as Label).add_theme_color_override("font_color", UiPalette.TEXT if moving(line) else UiPalette.TEXT_DIM)
	EffectTooltip.attach(target, title, body, effects)
	EffectTooltip.attach(row.find_child("LineName", true, false), title, body, effects)
	var lock: CellToggle = row.find_child("LockToggle_%s" % id, true, false)
	lock.set_pressed_no_signal(locked)
	lock.disabled = not editable


static func _row(line: Dictionary, handlers: Dictionary) -> HBoxContainer:
	var id := str(line.get("id", ""))
	var row := HBoxContainer.new()
	row.name = "BudgetRow_%s" % id
	row.set_meta("line_id", id)
	row.custom_minimum_size = Vector2(0, ROW_HEIGHT)
	row.add_theme_constant_override("separation", 10)
	var label := _label("LineName", str(line.get("name", id)), NAME_WIDTH)
	row.add_child(label)
	var bar := BudgetLineBar.new()
	bar.name = "Target_%s" % id
	bar.hue = BudgetShareChart.colour_for(id, 0)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.value_changed.connect(func(value: float) -> void: handlers["dragged"].call(value, id))
	bar.drag_ended.connect(func(changed: bool) -> void: handlers["released"].call(changed, id, bar))
	row.add_child(bar)
	var figure := _label("LineReadout", "", READOUT_WIDTH)
	figure.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(figure)
	var target := _label("LineTarget", "", TARGET_WIDTH)
	target.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(target)
	var lock := CellToggle.new()
	lock.name = "LockToggle_%s" % id
	lock.text = "Lock"
	lock.set_meta("quiet", true)
	lock.custom_minimum_size = Vector2(LOCK_WIDTH, 0)
	lock.tooltip_text = "Lock this line so other moves leave it alone."
	lock.toggled.connect(func(on: bool) -> void: handlers["locked"].call(on, id))
	row.add_child(lock)
	return row


static func _label(node_name: String, text: String, width: float) -> Label:
	var label := Label.new()
	label.name = node_name
	label.text = text
	label.custom_minimum_size = Vector2(width, 0)
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	return label
