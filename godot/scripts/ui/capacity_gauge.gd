class_name CapacityGauge
extends Control

## Foreign Affairs' load at a glance: a bar that ends at 150% with a mark at
## 100%, one line of words on top, and the load by source on hover. Fixed height,
## so a change of load never moves what is under it.

const HEIGHT := 30.0
const BAR_ENDS_AT := 1.5
## The fill is a strip under the words, not behind them: behind, it read as a
## half-selected line (review 18 Nov, U7).
const BAR_HEIGHT := 6.0

var _model: Dictionary = {}
var _label := Label.new()


func _init() -> void:
	name = "CapacityGauge"
	custom_minimum_size = Vector2(0, HEIGHT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_label.name = "CapacityText"
	_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_label.clip_text = true
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_label.offset_left = 8.0
	_label.offset_right = -8.0
	_label.offset_bottom = -BAR_HEIGHT
	add_child(_label)


func _get_minimum_size() -> Vector2:
	return Vector2(0, HEIGHT)


## The hover: where the load comes from, then what is slowing it.
static func hover_rows(capacity: Dictionary) -> Array:
	var rows: Array = []
	for r in capacity.get("breakdown", []):
		rows.append({"text": "%s %.2f" % [r["label"], float(r["value"])], "tone": 0})
	rows.append({"text": "Capacity %.2f" % float(capacity.get("capacity", 0.0)), "tone": 0})
	rows.append({"text": "Funding %d%% of its usual" % roundi(float(capacity.get("funding_ratio", 1.0)) * 100.0), "tone": 0})
	if bool(capacity.get("overloaded", false)):
		rows.append({"text": "Every initiative runs at %d%%" % roundi(float(capacity.get("pace", 1.0)) * 100.0), "tone": -1})
	var note := String(capacity.get("loyalty_note", ""))
	if note != "":
		rows.append({"text": note, "tone": -1})
	return rows


func show_model(capacity: Dictionary) -> void:
	if capacity == _model:
		return
	_model = capacity.duplicate(true)
	_label.text = String(capacity.get("text", ""))
	EffectTooltip.attach(self, "Foreign Affairs", "How much the ministry has on, and how much it can take.", hover_rows(capacity))
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), UiPalette.PANEL)
	var ratio := float(_model.get("load", 0.0))
	var unit := size.x / BAR_ENDS_AT
	var bar := bar_rect()
	draw_rect(Rect2(0.0, bar.position.y, minf(ratio, 1.0) * unit, bar.size.y), UiPalette.GOLD_DARK)
	if ratio > 1.0:
		draw_rect(Rect2(unit, bar.position.y, (minf(ratio, BAR_ENDS_AT) - 1.0) * unit, bar.size.y), UiPalette.BAD.darkened(0.2))
	draw_line(Vector2(unit, bar.position.y - 3.0), Vector2(unit, size.y), UiPalette.EDGE, 2.0)


## The strip the fill runs along, in the gauge's own coordinates.
func bar_rect() -> Rect2:
	return Rect2(0.0, size.y - BAR_HEIGHT, size.x, BAR_HEIGHT)
