class_name PlanCourseView
extends VBoxContainer

## L5 on the Record desk, behind its dropdown (placement spec section 4): the
## government's programme (the active objective and the two last closed, each
## labelled by its state) and the country's course on three bearings. A
## bearing is a fixed line with its poles at the ends and one mark, its
## reading beside it, and a [ WHY ] button that pins what moved it. Not a
## slider: the line takes no focus. The view keeps no state of its own.
##
## Reads snapshot.plan_course = {plan: [{objective_id, name, state ("active",
## the outcome, or "platform" in opposition), score_start, score_now, serving:
## [{kind, id, name, status}]}], course: [{id, name, p, lean, pole, reading,
## movers: [{label, amount, share}]}]} (share is a whole
## percent), and the bearing names from bearings.json.

const BEARING_HEIGHT := 52.0
const PLAN_ROW := 28.0
const SERVING_ROW := 22.0
const MAX_SERVING := 6
const LINE_WIDTH := 320.0
const WHY_SIZE := Vector2(88, 28)

var _key := 0


func _init() -> void:
	name = "PlanCourse"
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 6)


func refresh(snapshot: Dictionary) -> void:
	var model: Dictionary = snapshot.get("plan_course", {})
	var plan: Array = model.get("plan", [])
	var course: Array = model.get("course", [])
	var key := [plan, course].hash()
	if key == _key:
		return
	_key = key
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_heading("Your programme")
	if plan.is_empty():
		_plain("No objective yet.")
	for objective: Dictionary in plan.slice(0, 3):
		add_child(_plan_row(objective))
		for item: Dictionary in (objective.get("serving", []) as Array).slice(0, MAX_SERVING):
			add_child(_serving_row(item))
	_heading("The country's course")
	var names := bearing_names()
	for bearing: Dictionary in course.slice(0, 3):
		add_child(_bearing_row(bearing, names))


## Bearing id -> {name, low, high} from bearings.json; empty while it is absent.
static func bearing_names() -> Dictionary:
	var content := ContentRepository.load_all()
	if content.has("error"):
		return {}
	var out := {}
	for row: Dictionary in content.get("catalogs", {}).get("bearings", {}).get("bearings", []):
		out[String(row.get("id", ""))] = row
	return out


## "Active" or the outcome, so a closed objective never reads as a priority.
static func state_word(state: String) -> String:
	return "Active" if state == "active" else state.replace("_", " ").capitalize()


## What moved a bearing as cause-list rows: "+35%  Telecom privatisation".
static func mover_rows(movers: Array) -> Array:
	var out: Array = []
	for m: Dictionary in movers:
		var amount := float(m.get("amount", 0.0))
		var share := "%d%%" % roundi(float(m.get("share", 0.0)))
		var sign := "+" if amount > 0.0 else ("−" if amount < 0.0 else "")
		out.append({"text": (sign + share).lpad(CauseList.AMOUNT_CHARS + 1) + CauseList.GAP + CauseList._fit(String(m.get("label", "")), TextBudget.CAUSE_LABEL),
			"tone": 0})
	return out


func _plan_row(objective: Dictionary) -> Control:
	var row := HBoxContainer.new()
	row.name = "Plan_%s" % String(objective.get("objective_id", ""))
	row.custom_minimum_size.y = PLAN_ROW
	row.add_theme_constant_override("separation", 12)
	var state := String(objective.get("state", ""))
	var word := _cell(state_word(state), 96.0)
	word.name = "PlanState"
	word.add_theme_color_override("font_color", UiPalette.GOLD if state == "active" else UiPalette.TEXT_DIM)
	row.add_child(word)
	var title := _cell(String(objective.get("name", "")), 0.0)
	title.name = "PlanName"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(title)
	return row


func _serving_row(item: Dictionary) -> Control:
	var row := HBoxContainer.new()
	row.name = "Serving_%s" % String(item.get("id", ""))
	row.custom_minimum_size.y = SERVING_ROW
	row.add_theme_constant_override("separation", 8)
	var indent := Control.new()
	indent.custom_minimum_size.x = 96.0
	row.add_child(indent)
	var status := String(item.get("status", ""))
	row.add_child(TrailRow.mark(status))
	var name_label := _cell(String(item.get("name", "")), 0.0)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(name_label)
	var word := _cell(status.replace("_", " "), TrailRow.STATUS_WIDTH)
	word.name = "ServingStatus"
	word.add_theme_color_override("font_color", TrailRow.colour(status))
	row.add_child(word)
	return row


func _bearing_row(bearing: Dictionary, names: Dictionary) -> Control:
	var id := String(bearing.get("id", ""))
	var words: Dictionary = names.get(id, {})
	var box := VBoxContainer.new()
	box.name = "Bearing_%s" % id
	box.custom_minimum_size.y = BEARING_HEIGHT
	box.add_theme_constant_override("separation", 0)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	var title := _cell(String(words.get("name", bearing.get("name", id))), 0.0)
	title.name = "BearingName"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	var figure := _cell(String(bearing.get("reading", "")), 0.0)
	figure.name = "BearingReading"
	top.add_child(figure)
	var why := CellButton.new()
	why.name = "BearingWhy"
	why.text = "Why"
	why.custom_minimum_size = WHY_SIZE
	CauseList.set_lines(why, String(words.get("name", id)), mover_rows(bearing.get("movers", [])))
	why.pressed.connect(func() -> void: CauseList.pin(why))
	why.disabled = (bearing.get("movers", []) as Array).is_empty()
	top.add_child(why)
	box.add_child(top)
	var line := Bearing.new()
	line.name = "BearingLine"
	line.p = clampf(float(bearing.get("p", 50.0)), 0.0, 100.0)
	line.low = String(words.get("low", ""))
	line.high = String(words.get("high", ""))
	line.custom_minimum_size = Vector2(LINE_WIDTH, 20)
	box.add_child(line)
	return box


## The fixed line: pole names at the ends, one mark at p. It takes no focus
## and no input: it is a reading, not a control.
class Bearing extends Control:
	var p := 50.0
	var low := ""
	var high := ""

	func _init() -> void:
		focus_mode = Control.FOCUS_NONE
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func mark_x() -> float:
		return size.x * p / 100.0

	func _draw() -> void:
		var font := get_theme_font("font", "Label")
		var px := get_theme_font_size("font_size", "Label") - 2
		var mid := size.y * 0.5
		draw_line(Vector2(0, mid), Vector2(size.x, mid), UiPalette.EDGE, 1.0)
		draw_line(Vector2(size.x * 0.5, mid - 3), Vector2(size.x * 0.5, mid + 3), UiPalette.EDGE, 1.0)
		draw_rect(Rect2(mark_x() - 2, mid - 6, 4, 12), UiPalette.GOLD, true)
		draw_string(font, Vector2(0, size.y), low, HORIZONTAL_ALIGNMENT_LEFT, -1, px, UiPalette.TEXT_DIM)
		var w := font.get_string_size(high, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		draw_string(font, Vector2(size.x - w, size.y), high, HORIZONTAL_ALIGNMENT_LEFT, -1, px, UiPalette.TEXT_DIM)


func _heading(text: String) -> void:
	var label := Label.new()
	label.text = text
	label.theme_type_variation = &"Section"
	add_child(label)


func _plain(text: String) -> void:
	var label := Label.new()
	label.name = "PlanEmpty"
	label.text = text
	label.theme_type_variation = &"Muted"
	add_child(label)


static func _cell(text: String, width: float) -> Label:
	var label := Label.new()
	label.text = text
	label.custom_minimum_size.x = width
	label.clip_text = width > 0.0
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.tooltip_text = text
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return label
