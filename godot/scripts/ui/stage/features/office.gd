extends RefCounted
## The office that fills up. The header's name block is its door; the room shows
## one object for each of the player's decisions (read by
## presentation/stage/office.gd) and glints the ones not seen before.

const Office = preload("res://scripts/native/presentation/stage/office.gd")
const Room = preload("res://scripts/ui/desk/room_office.gd")

var _stage: Node
var _door: Door


func setup(stage: Node) -> void:
	_stage = stage
	var block := stage.host.get_node_or_null("Margin/Layout/Header/Identity") as VBoxContainer
	if block == null:
		return
	block.set_script(Door)
	_door = block as Door
	_door.mouse_filter = Control.MOUSE_FILTER_STOP
	_door.focus_mode = Control.FOCUS_ALL
	_door.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_door.gui_input.connect(_on_door_input)
	_door.mouse_entered.connect(_light.bind(true))
	_door.mouse_exited.connect(_light.bind(false))
	_door.focus_entered.connect(_door.queue_redraw)
	_door.focus_exited.connect(_door.queue_redraw)
	_door.draw.connect(_draw_focus)


func on_snapshot(_stage_node: Node, _snapshot: Dictionary) -> void:
	if _door == null:
		return
	var office := _door.get_node_or_null("OfficeLabel") as Label
	var hint := Office.DOOR_HINT if office == null else "%s\n%s" % [office.tooltip_text, Office.DOOR_HINT]
	_door.tooltip_text = hint
	_door.set_meta("effect_hover", ["", hint, []])   # F1 reads it
	_door.queue_redraw()


func _on_door_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if event.is_action_pressed("ui_accept") or (click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT):
		_door.accept_event()
		_open()


## Over the name: gold letters (the hand and the hover are the door's own).
func _light(on: bool) -> void:
	for child in _door.get_children():
		if child is Label:
			if on:
				(child as Label).add_theme_color_override("font_color", UiPalette.GOLD)
			else:
				(child as Label).remove_theme_color_override("font_color")


func _draw_focus() -> void:
	if _door.has_focus():
		_door.draw_rect(Rect2(-4.0, -1.0, _door.reach() + 4.0, _door.size.y + 2.0), UiPalette.GOLD, false, 1.0)


## The room is read only now, and what it showed is noted without touching the
## dashboard: nothing is rebuilt and nothing looks unsaved.
func _open() -> void:
	var game := _stage.get_node_or_null("/root/NativeGame")
	# A moment waiting its turn (a ribbon while the map is away) is no reason to refuse.
	if game == null or Overlay.any_open(_stage.get_tree()):
		return
	var sfx := _stage.get_node_or_null("/root/UiSfx")
	if sfx != null:
		sfx.navigation()
	var data: Dictionary = game.stage_query("office")
	var screen := OfficeScreen.new(data)
	screen.finished.connect(func() -> void: _door.grab_focus.call_deferred(), CONNECT_ONE_SHOT)
	_stage.show_moment(screen)
	var ids: Array = data.get("objects", []).map(func(o: Dictionary) -> String: return o["id"])
	if ids.any(func(id: String) -> bool: return not id in data["seen"]):
		game.stage_note("office", "seen", {"ids": ids})


## The header's name block, answering the pointer only over the name: a click
## beside it neither opens the office nor takes the keyboard focus.
class Door extends VBoxContainer:
	## The name's own width, not the whole stretch of header beside it.
	func reach() -> float:
		var width := 0.0
		for child in get_children():
			var label := child as Label
			if label != null and label.visible:
				var text_width := label.get_theme_font("font").get_string_size(label.text,
					HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("font_size")).x
				width = maxf(width, minf(text_width, label.size.x))
		return width + 8.0

	func _has_point(point: Vector2) -> bool:
		return Rect2(0.0, 0.0, reach(), size.y).has_point(point)


## The room, a hover spot on each object, and the way out.
class OfficeScreen extends Control:
	signal finished

	## Ids that glint on this visit.
	var glint := {}
	var view := DeskView.new()

	func _init(data: Dictionary) -> void:
		name = "OfficeScreen"
		var objects: Array = data.get("objects", [])
		for o in objects:
			if not o["id"] in data.get("seen", []):
				glint[o["id"]] = true
		var slots: Array = Room.layout(objects)
		view.painter = Room.paint
		view.data = {"slots": slots, "glint": glint}
		view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		add_child(view)
		for slot in slots:
			var o: Dictionary = slot["object"]
			var spot := Spot.new()
			spot.name = "Object_%s" % String(o["id"]).validate_node_name()
			spot.tooltip_text = o["name"] if o["date"] == "" else "%s, %s" % [o["name"], o["date"]]
			spot.rect = slot["rect"]
			add_child(spot)
		var close := CellButton.new()
		close.name = "CloseOfficeButton"
		close.text = Office.CLOSE
		close.anchor_left = 1.0
		close.anchor_right = 1.0
		# Narrow, so it stays off the framed front pages at 720.
		close.custom_minimum_size = Vector2(104, 36)
		close.offset_left = -120.0
		close.offset_right = -16.0
		close.offset_top = 48.0  # clear of the painted cornice at 1080
		close.offset_bottom = 84.0
		close.pressed.connect(skip)
		add_child(close)

	func _ready() -> void:
		if Overlay.reduced_motion(self):
			glint.clear()
			view.set_process(false)

	## The spots follow the picture's fit.
	func _process(_delta: float) -> void:
		for child in get_children():
			if child is Spot:
				var spot := child as Spot
				spot.position = view.at(spot.rect.position)
				spot.size = view.at(spot.rect.end) - spot.position

	## Escape, or Close: an office is only looked at, so there is nothing to decide.
	func skip() -> void:
		finished.emit()


## One object's place: a hover and F1 name it, a gold edge marks it.
class Spot extends Control:
	## In the room's authoring space.
	var rect := Rect2()
	var _over := false

	func _init() -> void:
		focus_mode = Control.FOCUS_ALL
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_entered.connect(_hover.bind(true))
		mouse_exited.connect(_hover.bind(false))
		focus_entered.connect(queue_redraw)
		focus_exited.connect(queue_redraw)

	func _hover(on: bool) -> void:
		_over = on
		queue_redraw()

	func _draw() -> void:
		if _over or has_focus():
			draw_rect(Rect2(Vector2.ZERO, size), UiPalette.GOLD, false, 1.0)
