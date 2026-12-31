extends Control
## The square: a movement's crowd outside the Assembly, and what you can do
## about it. Waiting, Escape and skip change nothing.

signal finished

const Square = preload("res://scripts/native/presentation/stage/square.gd")
const Picture = preload("res://scripts/ui/stage/square_picture.gd")

var movement_id := ""
var view: DeskView
var _row: Dictionary = {}
var _spoke := false
var _title := Label.new()
var _demand := Label.new()
var _reason := Label.new()
var _speak := Button.new()
var _concede := Button.new()
var _wait := Button.new()


func _init() -> void:
	name = "SquareMoment"
	mouse_filter = Control.MOUSE_FILTER_STOP


## The movement's read-model row; empty once it is over.
func show_row(row: Dictionary) -> void:
	if row.is_empty():
		_row = _row.merged({"speak_reason": Square.TEXT.not_live, "concede_reason": Square.TEXT.not_live}, true)
	else:
		_row = row
		movement_id = String(row.id)
	if is_node_ready():
		_fill()


func skip() -> void:
	finished.emit()


func _ready() -> void:
	var back := ColorRect.new()
	back.color = UiPalette.WINDOW
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(back)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 24)
	add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	margin.add_child(column)
	view = DeskView.new()
	view.name = "SquarePicture"
	view.painter = Picture.paint
	view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for label: Label in [_title, _demand, _reason]:
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		label.clip_text = true
	_title.name = "SquareTitle"
	_demand.name = "SquareDemand"
	_reason.name = "SquareReason"
	# Sentences keep their case; only the movement's name reads as a heading.
	_demand.set_meta("keep_case", true)
	_reason.set_meta("keep_case", true)
	_title.add_theme_font_size_override("font_size", 24)
	_reason.add_theme_color_override("font_color", UiPalette.TEXT_DIM)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 16)
	_speak.name = "SpeakButton"
	_concede.name = "ConcedeButton"
	_wait.name = "WaitButton"
	_speak.pressed.connect(_on_speak)
	_concede.pressed.connect(_on_concede)
	_wait.pressed.connect(skip)
	for button: Button in [_speak, _concede, _wait]:
		buttons.add_child(button)
	for node: Control in [_title, view, _demand, buttons, _reason]:
		column.add_child(node)
	_fill()


func _fill() -> void:
	_title.text = String(_row.get("name", ""))
	_demand.text = String(_row.get("demand", ""))
	_speak.text = CostLabel.with(Square.TEXT.speak, {"cost": Square.SPEAK_COST})
	_concede.text = Square.TEXT.concede
	_wait.text = Square.TEXT.leave if _spoke else Square.TEXT.wait
	for button: Button in [_speak, _concede, _wait]:
		CellFit.fit(button)  # it draws as "[ TEXT ]" in capitals, wider than the words
	var reasons := PackedStringArray()
	for pair in [[_speak, "speak_reason"], [_concede, "concede_reason"]]:
		var reason := String(_row.get(pair[1], ""))
		(pair[0] as Button).disabled = reason != ""
		(pair[0] as Button).tooltip_text = reason
		if reason != "" and not reason in reasons:
			reasons.append(reason)
	_reason.text = "  ".join(reasons)
	view.data = {"heads": Square.heads(float(_row.get("shown", 0.0))), "banner": String(_row.get("banner", "")),
		"daylight": DayCycle.daylight(), "still": Overlay.reduced_motion(self), "speaking": _spoke,
		"spoken": bool(_row.get("spoken", false))}


func _on_speak() -> void:
	if _act("speak"):
		_spoke = true
		_fill()


func _on_concede() -> void:
	if _act("concede"):
		finished.emit()


func _act(kind: String) -> bool:
	var result: Dictionary = get_node("/root/NativeGame").stage_action("square", kind, {"movement_id": movement_id})
	var ok := bool(result.get("ok", false))
	var sfx := get_node_or_null("/root/UiSfx")
	if sfx != null:
		sfx.call("confirm" if ok else "deny")
	return ok
