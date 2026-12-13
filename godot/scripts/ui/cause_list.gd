class_name CauseList
extends RefCounted

## Why a loyalty or support figure stands where it does (the
## cause ledger). One list everywhere: the figure as the title, where it
## started, up to six dated causes, then what is left over; the lines add up
## to the figure. Pointing at the figure shows the list; a click, or Enter on
## the focused figure, pins it beside the figure until Escape or a click
## elsewhere. Nothing under it moves.
##
## `explain` is CauseLedger.explain(): {start: {value, day}, causes:
## [{amount, day, label}], drift, earlier, now}, whole points that already sum
## to `now`. `words` are the row labels from causes.json ("rows":
## start, earlier, drift, empty); this file holds none of them.

const AMOUNT_CHARS := 4
const DATE_CHARS := 6
const GAP := "  "
## The row's width in characters: amount, label, date.
const WIDTH := AMOUNT_CHARS + 2 + TextBudget.CAUSE_LABEL + 2 + DATE_CHARS
## The engine sends six causes at most; more would fold into the earlier line.
const MAX_CAUSES := 6
const MONTHS := ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
const THEME := "res://theme/ardenia_theme.tres"
## The pinned list sits this far from its figure and from the window's edge.
const BESIDE := 8.0
const EDGE := 4.0
const HOVER_LAYER := 128
## A lead's wrapping second line: two lines at most, about the list's width.
const LEAD_LINES := 2
const LEAD_WIDTH := 380.0
const PIN_LAYER := 127


## "Loyalty 42": the figure is the list's last line, so it is not printed twice.
static func title(figure: String, explain: Dictionary) -> String:
	return "%s %d" % [figure, int(explain.get("now", 0))]


## The lines under the title, as [{text, tone, kind, amount}]: tone 1 green,
## -1 red, 0 plain; the amounts sum to `now`. With no cause and nothing left
## over there is one plain line and no start line.
static func rows(explain: Dictionary, words: Dictionary) -> Array[Dictionary]:
	var causes: Array = explain.get("causes", [])
	var earlier := int(explain.get("earlier", 0))
	var drift := int(explain.get("drift", 0))
	for extra: Dictionary in causes.slice(MAX_CAUSES):
		earlier += int(extra.get("amount", 0))
	causes = causes.slice(0, MAX_CAUSES)
	var start: Dictionary = explain.get("start", {})
	var opening := int(start.get("value", 0))
	if causes.is_empty() and earlier == 0 and drift == 0:
		return [{"text": _word(words, "empty"), "tone": 0, "kind": "empty", "amount": opening}]
	var out: Array[Dictionary] = [_row(str(opening), _word(words, "start"), String(start.get("day", "")), 0, "start", opening)]
	for cause: Dictionary in causes:
		var amount := int(cause.get("amount", 0))
		out.append(_row(signed(amount), String(cause.get("label", "")), String(cause.get("day", "")), signi(amount), "cause", amount))
	if earlier != 0:
		out.append(_row(signed(earlier), _word(words, "earlier"), "", signi(earlier), "earlier", earlier))
	if drift != 0:
		out.append(_row(signed(drift), _word(words, "drift"), "", signi(drift), "drift", drift))
	return out


## "+4", "−6": the sign is always printed, so the line reads without colour.
static func signed(amount: int) -> String:
	return ("+%d" % amount) if amount > 0 else (("−%d" % -amount) if amount < 0 else "0")


## "1994-03" (or a full ISO date) reads "Mar 94"; anything else is kept as sent.
static func date_text(day: String) -> String:
	var parts := day.split("-")
	if parts.size() >= 2 and parts[0].length() == 4 and parts[0].is_valid_int() and parts[1].is_valid_int():
		var month := int(parts[1])
		if month >= 1 and month <= 12:
			return "%s %s" % [MONTHS[month - 1], parts[0].substr(2)]
	return day.substr(0, DATE_CHARS)


## The list as a column of labels: the title in gold, an optional line under
## it (L2: who leads the bloc), then one label per row, inked by its tone.
static func make(figure: String, explain: Dictionary, words: Dictionary, lead: String = "") -> Control:
	return make_lines(title(figure, explain), rows(explain, words), lead)


## The same column for ready-made rows [{text, tone}] under any title
## (L5: what moved a bearing).
static func make_lines(heading: String, list: Array, lead: String = "") -> Control:
	var box := VBoxContainer.new()
	box.name = "CauseList"
	box.add_theme_constant_override("separation", 2)
	_label(box, "Title", heading, UiPalette.GOLD)
	# The lead's first line is cut to the list's width; a second line (a
	# leader's stance) wraps under it, two lines at most.
	if lead != "":
		var parts := lead.split("\n", true, 1)
		_label(box, "Lead", _fit(parts[0], WIDTH), UiPalette.TEXT)
		if parts.size() > 1 and parts[1] != "":
			var more := _label(box, "LeadMore", parts[1], UiPalette.TEXT_DIM)
			more.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			more.max_lines_visible = LEAD_LINES
			more.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			more.custom_minimum_size.x = LEAD_WIDTH
	for i in list.size():
		var tone := int(list[i]["tone"])
		_label(box, "Row%d" % i, String(list[i]["text"]), UiPalette.GOOD if tone > 0 else (UiPalette.BAD if tone < 0 else UiPalette.TEXT))
	return box


## The reasons a snapshot row carries for `field` (`why: {loyalty, support}`,
## each an explain()); empty when the row has none.
static func reasons(row: Dictionary, field: String = "loyalty") -> Dictionary:
	var why: Variant = row.get("why", {})
	var explain: Variant = (why as Dictionary).get(field, {}) if why is Dictionary else {}
	return explain if explain is Dictionary else {}


## Attaches the list for `field` of a snapshot row to its figure on screen.
## A row without reasons leaves the figure as it was; true when attached.
static func attach_row(control: Control, figure: String, row: Dictionary, field: String = "loyalty", lead: String = "") -> bool:
	var explain := reasons(row, field)
	if explain.is_empty():
		return false
	attach(control, figure, explain, row_words(), lead)
	return true


## Gives `control` the list: pointing at it shows the list, a click or Enter
## (the control becomes a focus stop) pins it. Call again to change what it
## shows. Not for a button with its own press.
static func attach(control: Control, figure: String, explain: Dictionary, words: Dictionary, lead: String = "") -> void:
	set_lines(control, title(figure, explain), rows(explain, words), lead)
	control.tooltip_text = ""
	if control.has_meta("cause_list_wired"):
		return
	control.set_meta("cause_list_wired", true)
	if control.mouse_filter == Control.MOUSE_FILTER_IGNORE:
		control.mouse_filter = Control.MOUSE_FILTER_STOP
	control.focus_mode = Control.FOCUS_ALL
	control.mouse_entered.connect(func() -> void: _show_hover(control))
	control.mouse_exited.connect(func() -> void: _hide_hover(control))
	control.tree_exiting.connect(func() -> void:
		_hide_hover(control)
		if is_instance_valid(_pin) and _pin.anchor == control:
			_pin.close(false))
	control.gui_input.connect(func(event: InputEvent) -> void:
		var button := event as InputEventMouseButton
		var click: bool = button != null and button.pressed and button.button_index == MOUSE_BUTTON_LEFT
		if click or event.is_action_pressed("ui_accept"):
			control.accept_event()
			pin(control))
	# The focused figure shows where the keyboard is.
	control.focus_entered.connect(control.queue_redraw)
	control.focus_exited.connect(control.queue_redraw)
	control.draw.connect(func() -> void:
		if control.has_focus():
			control.draw_rect(Rect2(Vector2.ZERO, control.size), UiPalette.GOLD, false, 1.0))


## Stores a ready-made list on `control` without wiring it: for a button whose
## own press pins it (`pressed.connect(CauseList.pin.bind(button))`).
static func set_lines(control: Control, heading: String, list: Array, lead: String = "") -> void:
	control.set_meta("cause_list", {"title": heading, "rows": list, "lead": lead})


## Where a list of `size` goes beside `anchor` in a window of `view`: to the
## right, or to the left when the right has no room; level with the figure, or
## moved up when the bottom has no room. Always inside the window.
static func place(size: Vector2, anchor: Rect2, view: Vector2) -> Vector2:
	var x := anchor.end.x + BESIDE
	if x + size.x > view.x - EDGE:
		x = anchor.position.x - BESIDE - size.x
	var y := anchor.position.y
	if y + size.y > view.y - EDGE:
		y = anchor.end.y - size.y
	return Vector2(clampf(x, EDGE, maxf(EDGE, view.x - size.x - EDGE)), clampf(y, EDGE, maxf(EDGE, view.y - size.y - EDGE)))


## Pins `control`'s list beside it. While it is pinned the clock holds, as
## under any overlay, and Escape or a click anywhere else closes it.
static func pin(control: Control) -> void:
	var spec: Dictionary = control.get_meta("cause_list", {})
	if spec.is_empty() or not control.is_inside_tree():
		return
	_hide_hover(null)
	if is_instance_valid(_pin):
		_pin.close()
	var layer := CanvasLayer.new()
	layer.name = "CausePin"
	layer.layer = PIN_LAYER
	_pin = Pin.new()
	_pin.anchor = control
	var panel := _frame(spec)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_pin.add_child(panel)
	layer.add_child(_pin)
	control.get_tree().root.add_child(layer)
	panel.reset_size()
	_pin.place_panel()


## The row labels from catalogs/causes.json ("rows"); none while
## the catalogue is absent, and a line then shows its own key.
static func row_words() -> Dictionary:
	var content := ContentRepository.load_all()
	if content.has("error"):
		return {}
	return content.get("catalogs", {}).get("causes", {}).get("rows", {})


## The pointer's list, or null; for tests.
static func shown() -> Control:
	return _hover.get_child(0) if is_instance_valid(_hover) else null


## The pinned list's panel, or null; for tests.
static func pinned() -> Control:
	return _pin.get_child(0) if is_instance_valid(_pin) and _pin.is_in_group(Overlay.GROUP) else null


## Closes the pinned list, if any.
static func unpin() -> void:
	if is_instance_valid(_pin):
		_pin.close()


static var _hover: CanvasLayer
static var _hover_owner: Control
static var _pin: Pin


## The catcher under a pinned list: the whole window, so a click anywhere
## else closes the list; in the overlay group, so the clock holds and the
## dashboard leaves the keys alone.
class Pin extends Control:
	var anchor: Control

	## Beside the figure, inside the window. Run every frame: the labels
	## measure their font only once laid out, and the window can change.
	func place_panel() -> void:
		if get_child_count() == 0 or not is_instance_valid(anchor) or not anchor.is_inside_tree():
			return
		var panel := get_child(0) as Control
		panel.position = CauseList.place(panel.size, anchor.get_global_rect(), get_viewport_rect().size)

	func _process(_delta: float) -> void:
		place_panel()

	func _init() -> void:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_STOP
		add_to_group(Overlay.GROUP)

	func _gui_input(event: InputEvent) -> void:
		var button := event as InputEventMouseButton
		if button != null and button.pressed:
			accept_event()
			close()

	func _input(event: InputEvent) -> void:
		if not is_in_group(Overlay.GROUP):
			return
		if event.is_action_pressed("back"):
			get_viewport().set_input_as_handled()
			close()
		elif event.is_action_pressed("ui_focus_next") or event.is_action_pressed("ui_focus_prev"):
			get_viewport().set_input_as_handled()  # the list keeps the focus on its figure

	## The focus goes back to the figure, unless the figure itself is leaving.
	func close(refocus: bool = true) -> void:
		if not is_in_group(Overlay.GROUP):
			return
		remove_from_group(Overlay.GROUP)
		if refocus and is_instance_valid(anchor) and anchor.is_inside_tree() and anchor.is_visible_in_tree():
			anchor.grab_focus()
		get_parent().queue_free()


static func _show_hover(control: Control) -> void:
	var spec: Dictionary = control.get_meta("cause_list", {})
	if spec.is_empty() or is_instance_valid(_pin) and _pin.is_in_group(Overlay.GROUP):
		return
	_hide_hover(null)
	_hover = CanvasLayer.new()
	_hover.name = "CauseHover"
	_hover.layer = HOVER_LAYER
	var panel := _frame(spec)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hover.add_child(panel)
	control.get_tree().root.add_child(_hover)
	_hover_owner = control
	var view := control.get_viewport_rect().size
	var at := control.get_global_mouse_position() + Vector2(16, 20)
	var put := func() -> void:
		var size := panel.size
		panel.position = Vector2(clampf(at.x, EDGE, maxf(EDGE, view.x - size.x - EDGE)), clampf(at.y, EDGE, maxf(EDGE, view.y - size.y - EDGE)))
	panel.resized.connect(put)
	panel.reset_size()
	put.call()


static func _hide_hover(control: Control) -> void:
	if control != null and control != _hover_owner:
		return
	if is_instance_valid(_hover):
		_hover.queue_free()
	_hover = null
	_hover_owner = null


## The framed list, in the game's own type: the layer sits outside the app,
## so the theme is set here.
static func _frame(spec: Dictionary) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.theme = load(THEME)
	var frame := StyleBoxFlat.new()
	frame.bg_color = UiPalette.PANEL
	frame.border_color = UiPalette.EDGE
	frame.set_border_width_all(1)
	frame.set_content_margin_all(8)
	panel.add_theme_stylebox_override("panel", frame)
	var box := make_lines(String(spec["title"]), spec["rows"], String(spec["lead"]))
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(box)
	return panel


static func _row(amount: String, label: String, day: String, tone: int, kind: String, value: int) -> Dictionary:
	var date := date_text(day) if day != "" else ""
	var text := amount.lpad(AMOUNT_CHARS) + GAP + _fit(label, TextBudget.CAUSE_LABEL).rpad(TextBudget.CAUSE_LABEL) + GAP + date.lpad(DATE_CHARS)
	return {"text": text.rstrip(" "), "tone": tone, "kind": kind, "amount": value, "label": _fit(label, TextBudget.CAUSE_LABEL)}


static func _word(words: Dictionary, key: String) -> String:
	return String(words.get(key, key))


static func _fit(text: String, chars: int) -> String:
	return text if text.length() <= chars else text.substr(0, chars - 1) + "…"


static func _label(box: Control, name: String, text: String, colour: Color) -> Label:
	var label := Label.new()
	label.name = name
	label.text = text
	label.add_theme_color_override("font_color", colour)
	box.add_child(label)
	return label
