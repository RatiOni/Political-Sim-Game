class_name TrailView
extends VBoxContainer

## An opened commitment: its trail in plain sentences, how far it reaches in
## each region, then what stands in the way and who reacted (hidden while empty).

signal lever_requested(desk: String, target: String)

const PLACE_WIDTH := 140.0
const BAR := Vector2(160, 8)
const LINE_HEIGHT := 22.0
const DEMAND_STATUS := {"open": "open", "repair": "asks for a repair", "met": "met", "withholding": "withholding its votes",
	"withheld": "withheld its votes", "walked": "walked out", "unmet": "not met"}


func setup(row: Dictionary) -> void:
	name = "TrailView"
	add_theme_constant_override("separation", 2)
	for sentence in row.get("sentences", []):
		var label := Label.new()
		label.text = String(sentence)
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		add_child(ReadingText.mark(label))
	var where: Array = row.get("where", [])
	if not where.is_empty():
		add_child(_section("By region"))
		for place: Dictionary in where:
			add_child(_place_row(place))
	var demands: Array = row.get("demands", [])
	if not demands.is_empty():
		add_child(_section("What the partners asked"))
		for demand: Dictionary in demands:
			add_child(_line(demand_line(demand)))
	var obstacles: Array = row.get("obstacles", [])
	if not obstacles.is_empty():
		add_child(_section("In the way"))
		for obstacle: Dictionary in obstacles:
			add_child(_obstacle_row(obstacle))
	var reactions: Array = row.get("reactions", [])
	if not reactions.is_empty():
		add_child(_section("Reactions"))
		for reaction in reactions:
			add_child(_line(String(reaction)))


func _place_row(place: Dictionary) -> Control:
	var line := HBoxContainer.new()
	line.custom_minimum_size.y = LINE_HEIGHT
	line.add_theme_constant_override("separation", 8)
	line.add_child(_line(String(place["name"]), PLACE_WIDTH))
	# A bar because the share is bounded 0..1 and higher is better.
	var bar := ColorRect.new()
	bar.custom_minimum_size = BAR
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.color = UiPalette.EDGE
	var fill := ColorRect.new()
	fill.size = Vector2(BAR.x * clampf(float(place.get("share", 0.0)), 0.0, 1.0), BAR.y)
	fill.color = UiPalette.TEXT
	bar.add_child(fill)
	line.add_child(bar)
	var text := _line(String(place.get("text", "")), 0.0)
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(text)
	return line


func _obstacle_row(obstacle: Dictionary) -> Control:
	var line := HBoxContainer.new()
	line.custom_minimum_size.y = LINE_HEIGHT + 6.0
	line.add_theme_constant_override("separation", 8)
	var label := _line(String(obstacle.get("label", "")), 0.0)
	label.set_meta("keep_case", true)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(label)
	var lever: Dictionary = obstacle.get("lever", {})
	# The lever's words come from TrailText.lever_text; a row with no
	# lever ("No single cause...") has no button.
	var words := TrailText.lever_text(lever)
	if words != "":
		var button := CellButton.new()
		button.name = "Lever"
		button.text = words
		button.custom_minimum_size.y = 24.0
		button.ready.connect(func() -> void: CellFit.fit(button), CONNECT_ONE_SHOT)
		button.pressed.connect(func() -> void: lever_requested.emit(String(lever.get("desk", "")), String(lever.get("target", ""))))
		line.add_child(button)
	return line


## "Agrarian Union: land registration funding for Sela · open". The partner's
## words and where the demand stands (S2-9).
static func demand_line(demand: Dictionary) -> String:
	return "%s: %s · %s" % [demand.get("party", ""), demand.get("text", ""), DEMAND_STATUS.get(String(demand.get("status", "")), String(demand.get("status", "")))]


static func _section(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.theme_type_variation = &"Section"
	return label


static func _line(text: String, width: float = 0.0) -> Label:
	var label := Label.new()
	label.text = text
	label.custom_minimum_size.x = width
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.tooltip_text = text
	label.mouse_filter = Control.MOUSE_FILTER_STOP
	return label
