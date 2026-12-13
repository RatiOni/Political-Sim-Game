class_name TrailRow
extends PanelContainer

## One commitment in the Record desk: status mark, title, status, share.
## Fixed height; long text trims, the whole of it is on hover. At 1080 a
## second line carries the claim and the review date.

signal picked(id: int)

const ROW_HEIGHT := 44.0
const ROW_HEIGHT_COMPACT := 28.0
const STATUS_WIDTH := 120.0
const SHARE_WIDTH := 72.0  # "NOT YET" whole
const MARK := Vector2(12, 12)

var id := 0


func setup(row: Dictionary, compact: bool) -> void:
	id = int(row["id"])
	name = "TrailRow%d" % id
	custom_minimum_size.y = ROW_HEIGHT_COMPACT if compact else ROW_HEIGHT
	size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	clip_contents = true
	# No panel frame: its margins would push the row past its fixed height.
	var flat := StyleBoxEmpty.new()
	flat.set_content_margin_all(2)
	add_theme_stylebox_override("panel", flat)
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var lines := VBoxContainer.new()
	lines.add_theme_constant_override("separation", 0)
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(lines)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 8)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.add_child(line)
	line.add_child(mark(String(row["status"])))
	var title := _cell(String(row["title"]), 0.0)
	title.name = "TrailTitle"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(title)
	var status := _cell(String(row["status_label"]), STATUS_WIDTH)
	status.name = "TrailStatus"
	status.add_theme_color_override("font_color", colour(String(row["status"])))
	line.add_child(status)
	var share := _cell(String(row["share_text"]), SHARE_WIDTH)
	share.name = "TrailShare"
	share.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	line.add_child(share)
	if not compact:
		var second := _cell(claim_and_review(row), 0.0)
		second.name = "TrailClaim"
		second.theme_type_variation = &"Muted"
		lines.add_child(second)
	var hover: Dictionary = row.get("hover", {})
	EffectTooltip.attach(self, String(row["title"]), claim_and_review(row),
		(hover.get("claim", []) as Array) + (hover.get("share", []) as Array))
	gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			picked.emit(id))


## "Raises the minimum wage by 18%. After the vote." Each part a sentence.
static func claim_and_review(row: Dictionary) -> String:
	var parts := PackedStringArray()
	for key in ["claim", "review_text"]:
		var s := String(row.get(key, "")).strip_edges()
		if s != "":
			parts.append(s if s.ends_with(".") else s + ".")
	return " ".join(parts)


## The status colour: kept and on track green, behind and partly kept amber,
## broken red, waiting and under way the plain text colour.
static func colour(status: String) -> Color:
	match status:
		"kept", "on_track":
			return UiPalette.GOOD
		"lagging", "partly_kept":
			return UiPalette.WARN
		"broken":
			return UiPalette.BAD
	return UiPalette.TEXT_DIM


## The mark art when it exists, else a square in the status colour.
static func mark(status: String) -> Control:
	var path := "res://assets/ui/trail/status_%s.png" % status
	if ResourceLoader.exists(path):
		var icon := TextureRect.new()
		icon.texture = load(path)
		icon.custom_minimum_size = Vector2(16, 16)
		icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		return icon
	var square := ColorRect.new()
	square.name = "TrailMark"
	square.custom_minimum_size = MARK
	square.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	square.color = colour(status)
	square.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return square


static func _cell(text: String, width: float) -> Label:
	var label := Label.new()
	label.text = text
	label.custom_minimum_size.x = width
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label
