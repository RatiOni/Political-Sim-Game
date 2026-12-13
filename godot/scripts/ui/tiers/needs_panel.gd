class_name NeedsPanel
extends TierFrame

## NEEDS YOU: at most four decisions or deadlines, soonest first, each a serif
## headline over a dim detail line with a red due marker; a fifth row reads
## `+N more` and opens the full decision list (`more_requested`).

signal more_requested

const WIDE_ROWS := 4  # Relevance.NEEDS_ROWS: the engine sends four
const ROWS := 4
const EMPTY_TEXT := "Nothing needs you."
const FACE := Vector2(32, 32)
const FACE_ROOM := 36.0
const ROW_HEIGHT := 36.0  # 44 in the spec; 36 is what fits 1280x720 with THIS MONTH
## The kind's mark (visual polish item 5), always 16 px: beside a face it is a
## badge in the slot's lower right corner; alone it takes a narrow column,
## so the detail line keeps its 30-character budget at 1280x720.
const BADGE := Vector2(16, 16)
const MARK_ROOM := 20.0

var _more := Button.new()


func _init() -> void:
	_setup("NeedsPanel", "Needs you", UiPalette.BAD, ROWS, ROW_HEIGHT, WIDE_ROWS)
	for row in _rows:
		var stack := VBoxContainer.new()
		stack.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		stack.add_theme_constant_override("separation", 0)
		stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(stack)
		var portrait := DossierPortrait.new()
		portrait.name = "Portrait"
		portrait.position = Vector2(0, 2)
		portrait.size = FACE
		portrait.visible = false
		portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE  # the row keeps its click and hover
		row.add_child(portrait)
		var mark := TextureRect.new()
		mark.name = "Mark"
		mark.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		mark.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		mark.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		mark.visible = false
		mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(mark)
		TierFrame.line(stack, "Title", &"Headline", UiPalette.TEXT).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var under := HBoxContainer.new()
		under.mouse_filter = Control.MOUSE_FILTER_IGNORE
		stack.add_child(under)
		under.size_flags_vertical = Control.SIZE_EXPAND_FILL
		var detail := TierFrame.line(under, "Detail", &"", UiPalette.TEXT_DIM)
		detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		wrap_line(detail)  # the lapse line reads whole when the row has room
		TierFrame.line(under, "Due", &"", UiPalette.BAD)
	_more.name = "More"
	_more.flat = true
	_more.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_more.custom_minimum_size = Vector2(0, 20)
	_more.focus_mode = Control.FOCUS_NONE
	_more.add_theme_color_override("font_color", UiPalette.BAD)
	_more.pressed.connect(func() -> void: more_requested.emit())
	_rows[0].get_parent().add_child(_more)


## `items`: rows with title, detail, due_text, route, and optionally lapse_text (the row) with lapse_lines (the hover); `more`: how many wait
## beyond these four. The rows keep their size when empty.
## `invitation` (snapshot["invitation"]): with nothing to decide,
## the first row offers its finished line in place of "Nothing needs you."
## and opens that region.
func show_items(items: Array, more: int, invitation: Dictionary = {}) -> void:
	_routes = []
	for i in _rows.size():
		var row := _rows[i]
		var item: Dictionary = items[i] if i < items.size() else {}
		_routes.append(item.get("route", {}))
		row.disabled = item.is_empty()
		var person: Dictionary = item.get("portrait", {})
		var portrait := row.find_child("Portrait", true, false) as DossierPortrait
		portrait.visible = not person.is_empty()
		var tag := String(item.get("tag_name", ""))
		var mark := row.find_child("Mark", true, false) as TextureRect
		mark.visible = tag != ""
		if mark.visible:
			mark.texture = NeedsMarks.texture(tag)
			mark.size = BADGE
			mark.position = portrait.position + (FACE - BADGE if portrait.visible else Vector2(0, 2))
		(row.get_child(0) as Control).offset_left = FACE_ROOM if portrait.visible else (MARK_ROOM if mark.visible else 0.0)
		if portrait.visible:
			portrait.set_person(String(person["seed"]), MapModes.SPHERE_COLOURS.get(String(person["sphere"]), UiPalette.TEXT_DIM), "", String(person["gender"]))
		# What letting it lapse costs takes the detail line; the detail moves to the hover.
		var lapse := String(item.get("lapse_text", ""))
		var detail := String(item.get("detail", ""))
		var hover: Array = [String(item.get("title", "")), detail]
		var lines: Array = item.get("lapse_lines", [])
		hover.append_array(lines.map(func(l: Variant) -> String: return "If it lapses: " + String(l)) if not lines.is_empty() else [lapse])
		row.tooltip_text = "\n".join(PackedStringArray(hover.filter(func(s: String) -> bool: return s != "")))
		(row as TierFrame.TipRow).effect_lines = item.get("effect_lines", item.get("effects_preview", []))
		(row.find_child("Title", true, false) as Label).text = String(item.get("title", EMPTY_TEXT if i == 0 else ""))
		var line := row.find_child("Detail", true, false) as Label
		line.text = lapse if lapse != "" else detail
		line.add_theme_color_override("font_color", UiPalette.BAD if lapse != "" else UiPalette.TEXT_DIM)
		var due := row.find_child("Due", true, false) as Label
		due.text = String(item.get("due_text", ""))
		# Red only for a countdown at three days or fewer; rows without one stay dim.
		var days := int(item.get("days_left", -1))
		due.add_theme_color_override("font_color", UiPalette.BAD if days >= 0 and days <= 3 else UiPalette.TEXT_DIM)
	set_quiet(items.is_empty(), _rows[0].find_child("Title", true, false), &"Headline", UiPalette.TEXT)
	if items.is_empty() and String(invitation.get("text", "")) != "" and String(invitation.get("region_id", "")) != "":
		var title := _rows[0].find_child("Title", true, false) as Label
		# The figure on the headline line, the question on the detail line, so
		# the question reads whole at 1280 (the question is the point).
		var text := String(invitation["text"])
		var cut := text.find(". ")
		title.text = text if cut < 0 else text.substr(0, cut + 1)
		title.add_theme_color_override("font_color", UiPalette.TEXT)
		var question := _rows[0].find_child("Detail", true, false) as Label
		question.text = "" if cut < 0 else text.substr(cut + 2)
		question.add_theme_color_override("font_color", UiPalette.TEXT)
		_rows[0].disabled = false
		_rows[0].tooltip_text = String(invitation["text"])
		_routes[0] = {"region_id": String(invitation["region_id"])}
	_more.text = "+%d more" % more if more > 0 else " "  # a blank still holds the line's height
	_more.disabled = more <= 0
