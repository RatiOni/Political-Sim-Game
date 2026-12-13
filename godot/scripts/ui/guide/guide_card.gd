class_name GuideCard
extends CanvasLayer

## Cyrus Baran's card and the highlight. A layer above the desks so nothing
## clips the frame; it takes no input but its own buttons, so the dashboard
## stays live under it. Escape is not handled here: it never skips the guide.

signal continued
signal skip_requested

const WIDE := Vector2(420, 0)
const NARROW := Vector2(340, 0)
## At 720 the card docks in the monthly report's band, wide so it stays low.
const DOCKED := Vector2(860, 0)
const FIGURE_TALL := 48.0
const FIGURE_SHORT := 32.0
const MARGIN := 16.0
const PULSE := 1.2
## Baran: charcoal suit, white shirt front, dark tie, grey hair.
const SUIT := Color(0.22, 0.22, 0.24)
const SHIRT := Color(0.88, 0.87, 0.82)
const TIE := Color(0.10, 0.10, 0.12)
const HAIR := Color(0.62, 0.62, 0.60)
const SKIN := Color(0.84, 0.70, 0.60)

var _panel := PanelContainer.new()
var _figure := Control.new()
## Optional art, used when present: Baran's dossier portrait and the
## corner marks around the target. Without them the card draws its own.
const PORTRAIT_SCRIPT := "res://scripts/ui/ascii/dossier_portrait.gd"
const MARKS_SCRIPT := "res://scripts/ui/guide/guide_marks.gd"
const PORTRAIT := Vector2(64, 64)
const PORTRAIT_COMPACT := Vector2(48, 48)
var _portrait: Control
var _marks: Control
var _date := RichTextLabel.new()
var _body := Label.new()
var _continue := CellButton.new()
var _skip := CellButton.new()
## Below the text, or beside it when docked so the card fits the report band at 720.
var _buttons := BoxContainer.new()
var _row: HBoxContainer
var _text: VBoxContainer
var _margin: MarginContainer
var _frame := Control.new()
var _target: Control
var _figure_h := FIGURE_TALL
var _pointing := false
var _facing_left := false
var _clock := 0.0


func _init() -> void:
	layer = 50
	_frame.name = "GuideHighlight"
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame.visible = false
	_frame.draw.connect(_draw_frame)
	add_child(_frame)
	if ResourceLoader.exists(MARKS_SCRIPT):
		_marks = load(MARKS_SCRIPT).new()
		_marks.name = "GuideMarks"
		_marks.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_marks.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_marks)
	# A CanvasLayer breaks theme inheritance; the card wears the game's own.
	_panel.theme = load("res://theme/ardenia_theme.tres")
	_panel.name = "GuideCardPanel"
	_panel.visible = false
	_panel.custom_minimum_size = WIDE
	add_child(_panel)
	var margin := MarginContainer.new()
	_margin = margin
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 12)
	_panel.add_child(margin)
	var row := HBoxContainer.new()
	_row = row
	row.add_theme_constant_override("separation", 10)
	margin.add_child(row)
	_figure.name = "Baran"
	_figure.custom_minimum_size = Vector2(32, FIGURE_TALL + 4)
	_figure.size_flags_vertical = Control.SIZE_SHRINK_END
	_figure.draw.connect(_draw_baran)
	row.add_child(_figure)
	if ResourceLoader.exists(PORTRAIT_SCRIPT):
		_portrait = load(PORTRAIT_SCRIPT).new()
		_portrait.name = "BaranPortrait"
		_portrait.custom_minimum_size = PORTRAIT
		_portrait.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		# He holds no party card.
		_portrait.call("set_person", "baran", UiPalette.TEXT_DIM, "", "m")
		row.add_child(_portrait)
		row.move_child(_portrait, 0)
		_figure.visible = false
	_panel.set_meta("frame_text", "")
	var text := VBoxContainer.new()
	_text = text
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(text)
	_date.bbcode_enabled = true
	_date.fit_content = true
	_date.scroll_active = false
	_date.autowrap_mode = TextServer.AUTOWRAP_OFF
	text.add_child(_date)
	_body.name = "GuideBody"
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ReadingText.mark(_body)
	text.add_child(_body)
	var buttons := _buttons
	buttons.name = "GuideButtons"
	buttons.alignment = BoxContainer.ALIGNMENT_END
	_skip.name = "GuideSkip"
	_skip.text = "Skip the guide"
	_skip.custom_minimum_size = Vector2(170, 28)
	_skip.pressed.connect(func() -> void: skip_requested.emit())
	_continue.name = "GuideContinue"
	_continue.text = "Continue"
	_continue.custom_minimum_size = Vector2(140, 28)
	_continue.pressed.connect(func() -> void: continued.emit())
	buttons.add_child(_skip)
	buttons.add_child(_continue)
	text.add_child(buttons)


## At 720 the card sits in `band` (the monthly report), right-aligned, and
## `spacer` (a fixed-width column inside the report) shows while it is up, so
## the report's text reflows beside the card instead of under it. Pass nulls to undock.
func dock(band: Control, spacer: Control) -> void:
	_dock_band = band
	_dock_spacer = spacer
	if spacer != null:
		spacer.custom_minimum_size.x = DOCKED.x + MARGIN
	_sync_spacer()


func is_docked() -> bool:
	return _dock_band != null and is_instance_valid(_dock_band) and _dock_band.is_visible_in_tree()


func _sync_spacer() -> void:
	if _dock_spacer != null and is_instance_valid(_dock_spacer):
		_dock_spacer.visible = _panel.visible and visible and is_docked()


func set_compact(compact: bool) -> void:
	_panel.custom_minimum_size = NARROW if compact else WIDE
	_figure_h = FIGURE_SHORT if compact else FIGURE_TALL
	_figure.custom_minimum_size.y = _figure_h + 4
	if _portrait != null:
		_portrait.custom_minimum_size = PORTRAIT_COMPACT if compact else PORTRAIT


func _ready() -> void:
	TerminalFrame.adopt_all(self)


## `title` is cut into the card's top frame line ("STEP 2 / 6"); "" for none.
func show_step(date_text: String, body: String, target: Control, can_continue: bool, title: String = "") -> void:
	_panel.set_meta("frame_text", title)
	_panel.queue_redraw()
	# The name in TEXT, the date dim.
	_date.text = "[color=#%s]CYRUS BARAN[/color] [color=#%s]· %s[/color]" % [UiPalette.TEXT.to_html(false),
		UiPalette.TEXT_DIM.to_html(false), date_text.to_upper()]
	_body.text = body
	_continue.visible = can_continue
	_target = target if is_instance_valid(target) and target.is_visible_in_tree() else null
	_frame.visible = _target != null
	_panel.visible = true
	_place()
	if can_continue:
		_continue.grab_focus.call_deferred()


func hide_card() -> void:
	_panel.visible = false
	_frame.visible = false
	_target = null
	_sync_spacer()


func is_showing() -> bool:
	return _panel.visible


func _process(delta: float) -> void:
	# A modal overlay (pause menu, load dialog) covers the card, never the reverse.
	visible = not Overlay.any_open(get_tree())
	_sync_spacer()
	if not _panel.visible:
		return
	if not Overlay.reduced_motion(_panel):
		_clock += delta
	_place()
	_frame.queue_redraw()


var _band: Control
## Controls the card must never cover (the budget's vote buttons at 720).
var keep_clear: Array = []
var _dock_band: Control
var _dock_spacer: Control


## Bottom-right, or bottom-left when the target lies beneath the card.
func _place() -> void:
	var view := _panel.get_viewport_rect().size
	_panel.reset_size()
	var size := _panel.get_combined_minimum_size()
	# Sit above the world ticker, never on it: the band is the bottom line.
	var floor_y := view.y
	if (_band == null or not is_instance_valid(_band)) and is_inside_tree():
		_band = get_tree().root.find_child("WireBand", true, false) as Control
	if _band != null and is_instance_valid(_band) and _band.is_visible_in_tree():
		floor_y = minf(floor_y, _band.get_global_rect().position.y)
	var right := Vector2(view.x - size.x - MARGIN, maxf(MARGIN, floor_y - size.y - MARGIN))
	var docked := is_docked()
	_lay_out(docked)
	if docked:
		_panel.custom_minimum_size = DOCKED
		_panel.reset_size()
		size = _panel.get_combined_minimum_size()
		var slot := _dock_band.get_global_rect()
		right = Vector2(slot.end.x - size.x - 4.0, maxf(MARGIN, slot.end.y - size.y - 4.0))
	var at := right
	_pointing = false
	if _target != null and is_instance_valid(_target) and _target.is_visible_in_tree():
		var rect := _target.get_global_rect()
		# Docked, it never moves over the report text; elsewhere it steps aside.
		if not docked and Rect2(right, size).intersects(rect):
			at = Vector2(MARGIN, right.y)
		_pointing = true
		_facing_left = rect.get_center().x < at.x
		_frame.position = rect.position - Vector2(4, 4)
		_frame.size = rect.size + Vector2(8, 8)
		_frame.visible = _marks == null
		if _marks != null:
			_marks.call("set_target", rect)
	else:
		_frame.visible = false
		if _marks != null:
			_marks.call("set_target", Rect2())
	_panel.position = _clear_of(at, size, floor_y)
	_figure.queue_redraw()


## Docked, the buttons stand beside the text and the margins close up, so the
## card is no taller than the report band and never covers a desk's actions.
func _lay_out(docked: bool) -> void:
	if _buttons.vertical == docked:
		return
	_buttons.vertical = docked
	_buttons.get_parent().remove_child(_buttons)
	(_row if docked else _text).add_child(_buttons)
	_buttons.size_flags_vertical = Control.SIZE_SHRINK_CENTER if docked else Control.SIZE_FILL
	for side in ["left", "right", "top", "bottom"]:
		_margin.add_theme_constant_override("margin_" + side, 6 if docked else 12)


## Below a control it would cover if there is room above the ticker, otherwise above it.
func _clear_of(at: Vector2, size: Vector2, floor_y: float) -> Vector2:
	for control in keep_clear:
		if not (control is Control and is_instance_valid(control) and (control as Control).is_visible_in_tree()):
			continue
		var rect := (control as Control).get_global_rect()
		if Rect2(at, size).intersects(rect):
			at.y = rect.end.y + 4.0 if rect.end.y + 4.0 + size.y <= floor_y - MARGIN else maxf(0.0, rect.position.y - size.y - 4.0)
	return at


func _draw_frame() -> void:
	# Four steps, like the overlay ramp, not a smooth fade.
	var wave := 0.5 + 0.5 * sin(_clock * TAU / PULSE)
	var alpha := 0.55 + 0.45 * floorf(wave * 3.999) / 3.0
	_frame.draw_rect(Rect2(Vector2.ZERO, _frame.size), Color(UiPalette.GOLD, alpha), false, 2.0)


## The desk scenes' proportions (DeskView.figure) at card scale, drawn
## directly: through the ASCII converter a 48 px figure would not read.
func _draw_baran() -> void:
	var u := _figure_h / 18.0
	var foot := _figure.size.y
	var x := (_figure.size.x - 4.0 * u) * 0.5
	var y := foot - _figure_h
	var arm_side := -1.0 if _facing_left else 1.0
	var r := func(px: float, py: float, w: float, hh: float, c: Color) -> void:
		_figure.draw_rect(Rect2(Vector2(x + px * u, y + py * u), Vector2(w * u, hh * u)), c)
	r.call(0.0, 0.0, 4.0, 4.0, SKIN)          # head
	r.call(0.0, 0.0, 4.0, 1.3, HAIR)          # grey hair
	r.call(-2.5, 5.0, 9.0, 2.0, SUIT)         # shoulders
	r.call(-1.0, 7.0, 6.0, 5.0, SUIT)         # jacket
	r.call(1.0, 5.0, 2.0, 4.0, SHIRT)         # shirt front
	r.call(1.6, 5.4, 0.8, 4.2, TIE)           # tie
	r.call(-0.5, 12.0, 2.2, 6.0, SUIT.darkened(0.38))  # legs, a gap between
	r.call(2.3, 12.0, 2.2, 6.0, SUIT.darkened(0.38))
	if _pointing:
		var reach := 6.5 if arm_side > 0.0 else -6.5
		r.call(2.0 + reach * 0.5 if arm_side > 0.0 else 2.0 + reach, 5.4, 6.5, 1.4, SUIT)   # the pointing arm
	else:
		r.call(-2.5, 7.0, 1.5, 5.0, SUIT)
		r.call(5.0, 7.0, 1.5, 5.0, SUIT)
