class_name InitiativesSection
extends VBoxContainer

## The Diplomacy desk's working part: the ministry's gauge, what is running, and
## (Task 13) what could be started with the chosen country. It builds no number of
## its own: everything is read from snapshot["initiatives"].

signal start_requested(kind: String, country_id: String, terms: String)
signal cancel_requested(initiative_id: String)

const ROW_HEIGHT := 36.0
const MARK_WIDTH := 34.0
const PROGRESS_WIDTH := 130.0
const CANCEL := Vector2(96, 28)

var _gauge := CapacityGauge.new()
var _note := Label.new()
var _running := VBoxContainer.new()
var _options := VBoxContainer.new()
var _held := VBoxContainer.new()
var _isf := VBoxContainer.new()
var _key := 0


func _init() -> void:
	name = "InitiativesSection"
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 8)
	add_child(_gauge)
	_note.name = "CapacityNote"
	_note.theme_type_variation = &"Muted"
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_note)
	# What you can do comes first: at 720 it is the decision, and it must be on screen.
	var options_heading := Label.new()
	options_heading.name = "OptionsHeading"
	options_heading.text = "What you can do"
	options_heading.theme_type_variation = &"Headline"
	add_child(options_heading)
	_options.name = "InitiativeOptions"
	_options.add_theme_constant_override("separation", 2)
	add_child(_options)
	var heading := Label.new()
	heading.text = "RUNNING"
	heading.theme_type_variation = &"Section"
	add_child(heading)
	_running.name = "RunningInitiatives"
	_running.add_theme_constant_override("separation", 4)
	add_child(_running)
	_isf.name = "IsfOption"
	add_child(_isf)
	var held_heading := Label.new()
	held_heading.text = "IN PLACE"
	held_heading.theme_type_variation = &"Section"
	add_child(held_heading)
	_held.name = "HeldSteps"
	_held.add_theme_constant_override("separation", 4)
	add_child(_held)


## The clock pushes a snapshot daily; only a changed model rebuilds the rows.
func refresh(model: Dictionary, country_id: String, held: Array = []) -> void:
	var key := [model, country_id, held].hash()
	if key == _key:
		return
	_key = key
	var capacity: Dictionary = model.get("capacity", {})
	_gauge.show_model(capacity)
	var note := String(model.get("note", ""))
	_note.text = note
	_note.visible = note != ""
	_clear(_running)
	for row in model.get("running", []):
		_running.add_child(_running_row(row))
	_rebuild_options(model, country_id)
	_clear(_isf)
	var isf: Dictionary = model.get("isf", {})
	if not isf.is_empty():
		var button := _option_button(isf)
		button.name = "IsfButton"
		_isf.add_child(button)
		_add_reason(_isf, isf)
	_clear(_held)
	for step in held:
		var label := Label.new()
		label.theme_type_variation = &"Muted"
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.text = "IN PLACE / %s" % str(step.get("label", ""))
		label.mouse_filter = Control.MOUSE_FILTER_STOP
		EffectTooltip.attach(label, str(step.get("label", "")), "In force.", step.get("effects_preview", []))
		_held.add_child(label)


static func _clear(box: Node) -> void:
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free()


func _running_row(row: Dictionary) -> Control:
	var box := HBoxContainer.new()
	box.name = "RunningRow_%s" % str(row["id"]).replace(":", "_")
	box.custom_minimum_size.y = ROW_HEIGHT
	box.add_theme_constant_override("separation", 8)
	var mark := _cell(InitiativeLook.mark(String(row["kind"])), MARK_WIDTH)
	mark.name = "RowMark"
	mark.add_theme_color_override("font_color", InitiativeLook.colour(String(row["kind"])))
	box.add_child(mark)
	var label := _cell("%s — %s" % [row["label"], row["country_name"]], 0.0)
	label.name = "RowLabel"
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(label)
	var progress := _cell("%d of %s" % [int(row["months"]) - int(row["months_left"]), OptionPreview.months(int(row["months"]))], PROGRESS_WIDTH)
	progress.name = "RowProgress"
	box.add_child(progress)
	var cancel := CellButton.new()
	cancel.name = "CancelButton"
	cancel.text = "Call off"
	cancel.custom_minimum_size = CANCEL
	cancel.pressed.connect(func() -> void: cancel_requested.emit(String(row["id"])))
	box.add_child(cancel)
	box.mouse_filter = Control.MOUSE_FILTER_STOP
	EffectTooltip.attach(box, String(row["label"]), "", row.get("effects_preview", []))
	return box


static func _cell(text: String, width: float) -> Label:
	var label := Label.new()
	label.text = text
	label.custom_minimum_size.x = width
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return label


func _rebuild_options(model: Dictionary, country_id: String) -> void:
	_clear(_options)
	var chosen: Dictionary = {}
	for c in model.get("targets", []) + model.get("countries", []):
		if str(c["id"]) == country_id and chosen.is_empty():
			chosen = c
	var group := ""
	for option in chosen.get("options", []):
		if String(option["group"]) != group:
			group = String(option["group"])
			var heading := Label.new()
			heading.text = group
			heading.theme_type_variation = &"Section"
			_options.add_child(heading)
		var button := _option_button(option)
		button.name = "Option_%s" % String(option["id"]).replace(":", "_")
		_options.add_child(button)
		_add_reason(_options, option)
	if chosen.has("kind") and chosen.get("options", []).is_empty():
		var none := Label.new()
		none.name = "NoOptions"
		none.theme_type_variation = &"Muted"
		none.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		none.text = "Nothing to start with %s now." % str(chosen["name"])
		_options.add_child(none)


## The first option that can be started: the target's next step.
func focus_next_step() -> void:
	for child in _options.get_children():
		if child is Button and not (child as Button).disabled:
			(child as Button).grab_focus()
			return


func _option_button(option: Dictionary) -> Button:
	var button := Button.new()
	button.custom_minimum_size = Vector2(0, 36)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# Words start at the left, over trade-off lines that do (review 18 Nov, U7).
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.text = CostLabel.with(String(option["label"]), option) + months_text(option)
	button.clip_text = true
	button.disabled = not bool(option["eligible"])
	# Clipped at a narrow width, so the hover always carries the whole label.
	EffectTooltip.attach(button, String(option["label"]), str(option["disabled_reason"]) if button.disabled else str(option["blurb"]), option.get("effects_preview", []))
	button.pressed.connect(func() -> void: start_requested.emit(String(option["kind"]), String(option["country_id"]), String(option["terms"])))
	return button


## ", 4 months" for a run that loads a ministry; "" for anything else.
static func months_text(option: Dictionary) -> String:
	var months := int(option.get("months", 0))
	if months <= 0 or float(option.get("added_load", 0.0)) <= 0.0:
		return ""
	return ", %d month%s" % [months, "" if months == 1 else "s"]


func _add_reason(box: VBoxContainer, option: Dictionary) -> void:
	var reason := String(option["disabled_reason"])
	if reason == "":
		return
	var why := Label.new()
	why.theme_type_variation = &"Muted"
	why.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	why.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	why.text = reason
	box.add_child(why)
