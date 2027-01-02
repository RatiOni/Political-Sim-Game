class_name ThisMonthPanel
extends TierFrame

## THIS MONTH: up to three moves the player can take now (snapshot["this_month"]).
## Each row shows the label and its cost; the body is the hover text. A click
## asks for the move by id. An empty month puts the engine's reason (why no
## move is on offer) in the first row and leaves the rest blank.

const WIDE_ROWS := 4
const ROWS := 3
const ROW_HEIGHT := 22.0
const EMPTY_TEXT := "No move: capital spent or moves resting."

signal move_requested(move_id: String)


func _init() -> void:
	_setup("ThisMonthPanel", "This month", UiPalette.hue("LAND"), ROWS, ROW_HEIGHT, WIDE_ROWS)  # offers, not demands: never amber
	wrap_compact = true
	route_requested.connect(func(route: Dictionary) -> void: move_requested.emit(String(route.get("move", ""))))
	for row in _rows:
		var line := HBoxContainer.new()
		line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(line)
		var title := TierFrame.line(line, "Title", &"", UiPalette.TEXT)
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		wrap_line(title)
		# The cost never clips: the title gives way to it with an ellipsis.
		var cost := TierFrame.line(line, "Cost", &"", UiPalette.hue("SKY"))  # political capital's colour, as in the header
		cost.clip_text = false
		cost.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING


## `taken`: moves already paid for this month (label, report_date, result).
## They fill rows first, unclickable: "label · reports 9 Mar", then, once the
## report lands, "label · result", dimmed. Offered moves fill the rest.
func show_items(moves: Array, empty_reason := "", taken: Array = []) -> void:
	_routes = []
	for i in _rows.size():
		var row := _rows[i]
		var label := row.find_child("Title", true, false) as Label
		var cost := row.find_child("Cost", true, false) as Label
		if i < taken.size():
			var done: Dictionary = taken[i]
			var result := String(done.get("result", ""))
			_routes.append({})
			row.disabled = true
			row.tooltip_text = result
			(row as TierFrame.TipRow).effect_lines = []
			label.text = "%s · %s" % [String(done.get("label", "")), result if result != "" else "reports " + String(done.get("report_date", ""))]
			label.add_theme_color_override("font_color", UiPalette.TEXT_DIM if result != "" else UiPalette.TEXT)
			cost.text = ""
			continue
		var k := i - taken.size()
		var move: Dictionary = moves[k] if k < moves.size() else {}
		_routes.append({"move": String(move["id"])} if not move.is_empty() else {})
		row.disabled = move.is_empty()
		row.tooltip_text = "%s\n%s" % [String(move.get("label", "")), String(move.get("body", ""))] if not move.is_empty() else ""
		(row as TierFrame.TipRow).effect_lines = move.get("effect_lines", move.get("effects_preview", []))
		var title := String(move.get("label", ""))
		var idle := moves.is_empty() and taken.is_empty()
		if idle and i == 0:
			title = empty_reason if empty_reason != "" else EMPTY_TEXT
		label.text = title
		label.add_theme_color_override("font_color", UiPalette.TEXT_DIM if idle else UiPalette.TEXT)
		cost.text = cost_text(move)


static func cost_text(move: Dictionary) -> String:
	if move.is_empty():
		return ""
	if String(move.get("currency", "")) == "ministry":
		# Short, so the move's name keeps the row: "Finance work +12%" takes 12% of its capacity.
		return "%s work +%d%%" % [String(move.get("portfolio", "")), roundi(float(move.get("added_load", 0.0)) * 100.0)]
	return CostLabel.text(move)
