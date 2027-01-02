class_name Overlay
extends Control

## A framed panel over a scrim. While any overlay is open the clock holds and
## the dashboard ignores its own keys; Escape belongs to the newest overlay.
## The title is cut into the frame's top line (`┌─ PAUSED ───┐`). Opening
## fades the box in while the frame draws out from the corners, then the content;
## closing runs it back.
## Reduced motion makes both a cut.

signal closed

const GROUP := &"overlay"
const OPEN_S := 0.18
const OPEN_FROM := 0.1  # already visible on the first frame
const CLOSE_S := 0.12

var body := VBoxContainer.new()
## The frame never grows past the window: a body taller than that scrolls inside
## it (Options at 720 ran off the top and bottom, review of 8294f68).
var _frame_scroll := ScrollContainer.new()
var _margin: MarginContainer
const WINDOW_GAP := 48.0
## While this returns true the back key is swallowed and the overlay stays open.
var back_blocked := Callable()
var _title := Label.new()
var _panel := PanelContainer.new()
var _scrim := ColorRect.new()
var _reveal := 0.0  # 0 hidden .. 1 fully drawn
var _tween: Tween


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_to_group(GROUP)
	_scrim.color = Color(UiPalette.WINDOW, 0.78)
	_scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_scrim)
	var centre := CenterContainer.new()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(centre)
	_panel.custom_minimum_size = Vector2(440, 0)
	var glass := StyleBoxFlat.new()
	glass.bg_color = UiPalette.WINDOW
	_panel.add_theme_stylebox_override("panel", glass)  # frame is drawn, not styled
	centre.add_child(_panel)
	var margin := MarginContainer.new()
	for side in ["left", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 20)
	margin.add_theme_constant_override("margin_top", 26)
	_margin = margin
	_frame_scroll.name = "OverlayScroll"
	_frame_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_panel.add_child(_frame_scroll)
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_frame_scroll.add_child(margin)
	margin.minimum_size_changed.connect(_fit_height)
	body.add_theme_constant_override("separation", 10)
	margin.add_child(body)
	_title.name = "OverlayTitle"
	_title.visible = false
	body.add_child(_title)
	_panel.draw.connect(_draw_frame)


## Keeps the keyboard focus on screen. Turned on only once the panel has laid
## out: on the opening grab it scrolls against a zero-height frame.
func _follow_the_focus() -> void:
	for i in 2:
		await get_tree().process_frame
	_frame_scroll.follow_focus = true


func _ready() -> void:
	_follow_the_focus()
	get_viewport().size_changed.connect(_fit_height)
	_fit_height.call_deferred()
	_uppercase_labels(body)
	if reduced_motion(self):
		_set_reveal(1.0)
		return
	_set_reveal(OPEN_FROM)
	_tween = create_tween()
	_tween.tween_method(_set_reveal, OPEN_FROM, 1.0, OPEN_S) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tween.finished.connect(_set_reveal.bind(1.0))


func set_title(text: String) -> void:
	_title.text = text
	_panel.queue_redraw()


func _set_reveal(v: float) -> void:
	_reveal = v
	_panel.self_modulate.a = clampf(v / 0.4, 0.0, 1.0)  # the box and its lines, not the content
	body.modulate.a = clampf((v - 0.4) / 0.6, 0.0, 1.0)  # after the frame is under way
	_scrim.modulate.a = v
	_panel.queue_redraw()


func _draw_frame() -> void:
	var r := Rect2(Vector2.ZERO, _panel.size)
	# Lines grow out from the four corners toward the middle of each edge.
	var full := _reveal >= 0.999
	var hx := r.size.x * 0.5 * (1.0 if full else _reveal)
	var hy := r.size.y * 0.5 * (1.0 if full else _reveal)
	var c := UiPalette.EDGE
	for corner in [Vector2(0, 0), Vector2(r.size.x, 0), Vector2(0, r.size.y), r.size]:
		var sx := 1.0 if corner.x == 0.0 else -1.0
		var sy := 1.0 if corner.y == 0.0 else -1.0
		_panel.draw_line(corner, corner + Vector2(hx * sx, 0), c, 1.0)
		_panel.draw_line(corner, corner + Vector2(0, hy * sy), c, 1.0)
	if _reveal < 0.999 or _title.text.is_empty():
		return
	var font := _panel.get_theme_font("font", "Label")
	var px := _panel.get_theme_font_size("font_size", "Label")
	var text := _title.text.to_upper()
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	_panel.draw_rect(Rect2(14 - 6, -2, w + 12, 4), UiPalette.WINDOW, true)
	_panel.draw_string(font, Vector2(14, font.get_ascent(px) * 0.5 - 1), text,
		HORIZONTAL_ALIGNMENT_LEFT, -1, px, UiPalette.TEXT)


## The scroll is as tall as the body, up to the window less WINDOW_GAP.
func _fit_height() -> void:
	if not is_inside_tree():
		return
	var want := _margin.get_combined_minimum_size()
	var cap := get_viewport_rect().size.y - WINDOW_GAP
	_frame_scroll.custom_minimum_size = Vector2(want.x, minf(want.y, cap))


func _input(event: InputEvent) -> void:
	if not is_in_group(GROUP):
		return  # already closing
	if event.is_action_pressed("back"):
		get_viewport().set_input_as_handled()
		_on_back()
	elif event.is_action_pressed("ui_focus_next") or event.is_action_pressed("ui_focus_prev"):
		# An open overlay keeps the focus until it closes (U21); only the topmost does.
		var open := get_tree().get_nodes_in_group(GROUP)
		if open.is_empty() or open[-1] != self:
			return
		get_viewport().set_input_as_handled()
		FocusRing.step(self, not event.is_action_pressed("ui_focus_prev"), true)
	elif event.is_action_pressed("ui_accept"):
		# Focus can stay on a button behind (F1, the codex); Enter must not fire it.
		var open := get_tree().get_nodes_in_group(GROUP)
		var focus := get_viewport().gui_get_focus_owner()
		if open[-1] == self and focus != null and not is_ancestor_of(focus):
			get_viewport().set_input_as_handled()


func _on_back() -> void:
	if back_blocked.is_valid() and bool(back_blocked.call()):
		return
	close()


func close() -> void:
	if not is_in_group(GROUP):
		return
	remove_from_group(GROUP)
	if get_viewport() != null:
		var f := get_viewport().gui_get_focus_owner()
		if f and is_ancestor_of(f):
			f.release_focus()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process_input(false)
	for c in find_children("*", "Control", true, false):
		(c as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _tween != null:
		_tween.kill()
	closed.emit()
	if not is_inside_tree() or reduced_motion(self):
		queue_free()
		return
	var tween := create_tween()
	tween.tween_method(_set_reveal, _reveal, 0.0, CLOSE_S).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.finished.connect(queue_free)


static func reduced_motion(node: Node) -> bool:
	var settings := node.get_node_or_null("/root/Settings")
	return settings != null and bool(settings.get_value("display/reduced_motion"))


static func any_open(tree: SceneTree) -> bool:
	return not tree.get_nodes_in_group(GROUP).is_empty()


## Headings read in capitals, as on the dashboard; everything else keeps its case. Display only: the text stays as written.
func _uppercase_labels(node: Node) -> void:
	for child in node.get_children():
		if child is Label and UiPalette.is_heading(child as Label):
			(child as Label).uppercase = true
		_uppercase_labels(child)
