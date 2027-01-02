class_name TouchesPanel
extends TierFrame

## TOUCHES YOU: the three largest measured effects on the player's own figures
## this month, one line each, with the figure as a mono tag on the right.
## Each row says in a few words why the figure matters to the player, hovers
## the full reason, and opens what it names.

const WIDE_ROWS := 5
const ROWS := 3
## One line of the game font is 17 px; 20 holds it and gives THIS MONTH the rest at 720.
const ROW_HEIGHT := 20.0
const EMPTY_TEXT := "Nothing reached you this month."
const HINT := "What this month did to your own figures. Click a row to open it."

## Keyed by the item's effect: [short reason on the row, full reason on hover, desk to open].
const WHY := {
	"pc": ["pays for your moves", "Political capital pays for this month's moves, lobbying and bills. With less of it you get fewer moves.", "records"],
	"treasury": ["funds the budget", "Every line is paid from the treasury. It borrows whatever you spend above revenue, and the interest is paid first.", "budget"],
	"approval": ["keeps you in office", "Approval is what the public thinks of you, and it decides whether you keep office at the election.", "records"],
	"stability": ["holds off unrest", "Stability is how well the state holds together, and when it's low you get unrest and crises.", "records"],
	"polling": ["your seats next vote", "Your party's polling becomes its seats at the next election.", "records"],
	"credibility": ["makes attacks land", "Credibility decides whether your attacks and promises land with the public.", "records"],
	"region": ["unrest if it climbs", "Regional pressure that keeps climbing turns into unrest there.", ""],
	"faction": ["how they vote", "A bloc's loyalty decides how its members vote on your bills.", "legislation"],
	"relation": ["trade and answers", "Relations decide trade, aid and how that power answers your requests.", "diplomacy"],
}


func _init() -> void:
	_setup("TouchesPanel", "Touches you", UiPalette.hue("SKY"), ROWS, ROW_HEIGHT, WIDE_ROWS)
	for row in _rows:
		var line := HBoxContainer.new()
		line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(line)
		var title := TierFrame.line(line, "Title", &"", UiPalette.TEXT)
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		wrap_line(title)
		# The figure never trims: the title gives way to it.
		var tag := TierFrame.line(line, "Tag", &"", UiPalette.TEXT)
		tag.clip_text = false
		tag.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	# The reason is added only where it fits, so a resize re-reads it; the text
	# never sizes the row, so this cannot loop.
	(_rows[0].find_child("Title", true, false) as Label).resized.connect(func() -> void: show_items(_items))
	_heading.mouse_filter = Control.MOUSE_FILTER_STOP
	_heading.tooltip_text = HINT


## At 720 a row is one line: the title alone fits, its reason stays on hover
## (review of 4e608c6: "POLITICAL CAPITAL: PAYS …").
var _wide := true
var _items: Array = []
## What the first row says when it lists nothing (News levels name their own).
var empty_text := EMPTY_TEXT


func set_wide(wide: bool) -> void:
	super.set_wide(wide)
	if wide != _wide:
		_wide = wide
		show_items(_items)


func show_items(items: Array) -> void:
	_items = items
	_routes = []
	for i in _rows.size():
		var row := _rows[i]
		var item: Dictionary = items[i] if i < items.size() else {}
		var why: Array = WHY.get(_figure(item), ["", "", ""])
		_routes.append(_route(item, String(why[2])))
		row.disabled = item.is_empty()
		var title := String(item.get("title", empty_text if i == 0 else ""))
		var label := row.find_child("Title", true, false) as Label
		var tag := row.find_child("Tag", true, false) as Label
		tag.text = String(item.get("tag", ""))
		if not item.is_empty() and String(why[0]) != "" and _fits(label, "%s: %s" % [title, why[0]]):
			title = "%s: %s" % [title, why[0]]
		row.tooltip_text = "" if item.is_empty() else "%s  %s\n%s" % [String(item.get("title", "")), String(item.get("tag", "")), why[1]]
		(row as TierFrame.TipRow).effect_lines = effect_lines(item)
		label.text = title
	set_quiet(items.is_empty(), _rows[0].find_child("Title", true, false), &"", UiPalette.TEXT)


## Whether `text` reads whole in the label: one line at 720, two in a tall
## window, with a word's slack for wrapping. A row whose label has no width
## yet (first build) takes the bare title.
func _fits(label: Label, text: String) -> bool:
	# The tag's own text sets its width; the title has what the row leaves.
	var tag := label.get_parent().find_child("Tag", false, false) as Label
	var width: float = (label.get_parent() as Control).size.x - tag.get_minimum_size().x - 4.0
	if width <= 0.0:
		return false
	var font := label.get_theme_font("font")
	var used := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("font_size")).x
	return used <= width * (1.0 if not _wide else 1.5)


## The effect the item is about: its largest, as Relevance.tag picks it.
static func _figure(item: Dictionary) -> String:
	var effects: Dictionary = item.get("effects", {})
	var best := ""
	var weight := -1.0
	for figure in effects:
		if absf(float(effects[figure])) > weight:
			weight = absf(float(effects[figure]))
			best = String(figure)
	return best


## The item's own route, or the desk that shows its figure when it has none.
static func _route(item: Dictionary, desk: String) -> Dictionary:
	var route: Dictionary = item.get("route", {})
	if route.is_empty() and desk != "" and not item.is_empty():
		return {"desk": desk}
	return route


## The touch's measured change as coloured hover lines. Every figure here is
## the player's own and higher is better, except a region's pressure.
## Goodness by sign; take the engine's `good` once the preview provides it.
static func effect_lines(item: Dictionary) -> Array:
	if item.has("effect_lines"):
		return item["effect_lines"]
	if item.has("effects_preview"):
		return item["effects_preview"]
	var out: Array = []
	var effects: Dictionary = item.get("effects", {})
	for figure in effects:
		var value := float(effects[figure])
		out.append({"text": String(Relevance.TAG_WORDS.get(figure, figure)), "value": value,
			"good": value < 0.0 if figure == "region" else value > 0.0})
	return out
