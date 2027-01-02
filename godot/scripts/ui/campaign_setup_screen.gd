class_name CampaignSetupScreen
extends Overlay

## How a new campaign begins: difficulty, background and a reading pane for
## the one in hand, on one screen. BEGIN emits the picks; BACK returns to the
## menu. Background abilities are not wired yet, so only descriptions show.

signal begin(difficulty_id: String, background_id: String)

const ROW := Vector2(0, 28)
const LIST_WIDTH := 240.0
const READING_CHARS := 70
const ROLE_PHRASES := {"government": "in government", "opposition": "in opposition", "contextual": "where the result puts you"}
## The player names themself; the game's leader until they do.
const DEFAULT_NAME := "Maren Steele"
const NAME_MAX := 32
const NAME_WIDTH := 280.0
## The highest seed the field takes: the top of randi()'s range, ten digits.
const SEED_MAX := 4294967295
const SEED_DIGITS := 10
const SEED_WIDTH := 140.0

var difficulty_id := "normal"
var background_id := ""
var player_name := ""
## What the campaign starts from; -1 (an empty field) draws a fresh one.
var campaign_seed := -1
var _options: Dictionary = {}
var _difficulties := VBoxContainer.new()
var _backgrounds := VBoxContainer.new()
var _reading_title := Label.new()
var _reading_body := Label.new()
var _name := LineEdit.new()
var _seed := LineEdit.new()
## The last all-digit seed text, put back when an edit brings anything else.
var _seed_text := ""
var _not_digit := RegEx.create_from_string("[^0-9]")
var _go := CellButton.new()


static func open(host: Node, options: Dictionary, role: String) -> CampaignSetupScreen:
	var setup := CampaignSetupScreen.new()
	setup.set_title("NEW CAMPAIGN")
	setup._options = options
	var backgrounds: Array = options.get("backgrounds", [])
	if not backgrounds.is_empty():
		setup.background_id = String(backgrounds[0]["id"])
	setup._build(role)
	host.add_child(setup)
	setup.find_child("BeginButton", true, false).grab_focus.call_deferred()
	return setup


func _build(role: String) -> void:
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 12)
	_difficulties.name = "DifficultyRows"
	_backgrounds.name = "BackgroundRows"
	columns.add_child(_column("Difficulty", _difficulties))
	columns.add_child(CharRule.new())
	columns.add_child(_column("Background", _backgrounds))
	columns.add_child(CharRule.new())
	var reading := VBoxContainer.new()
	_reading_title.name = "ReadingTitle"
	_reading_title.add_theme_color_override("font_color", UiPalette.GOLD)
	_reading_body.name = "ReadingBody"
	ReadingText.mark(_reading_body)
	_reading_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var font := get_theme_font("font", "Label")
	_reading_body.custom_minimum_size.x = font.get_string_size("0".repeat(READING_CHARS), HORIZONTAL_ALIGNMENT_LEFT, -1,
		get_theme_font_size("font_size", "Label")).x * 0.75
	reading.add_child(_reading_title)
	reading.add_child(_reading_body)
	columns.add_child(reading)
	body.add_child(columns)

	var difficulties: Array = _options.get("difficulties", [])
	for i in difficulties.size():
		_difficulties.add_child(_row("Difficulty_%d" % i, String(difficulties[i]["name"]), _pick_difficulty.bind(i)))
	var backgrounds: Array = _options.get("backgrounds", [])
	for i in backgrounds.size():
		_backgrounds.add_child(_row("Background_%d" % i, String(backgrounds[i]["name"]), _pick_background.bind(i)))

	var role_line := Label.new()
	role_line.name = "RoleLine"
	role_line.theme_type_variation = &"Muted"
	role_line.text = "You open %s" % String(ROLE_PHRASES.get(role, ROLE_PHRASES["contextual"]))
	body.add_child(role_line)
	var footer := HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_END
	footer.add_theme_constant_override("separation", 12)
	# The name and seed sit on the footer row, so the screen gains no line at 720.
	var name_label := Label.new()
	name_label.text = "Your name"
	footer.add_child(name_label)
	_name.name = "PlayerName"
	_name.max_length = NAME_MAX
	_name.custom_minimum_size = Vector2(NAME_WIDTH, 44)
	_name.text = String(_options.get("default_player_name", DEFAULT_NAME))
	_name.text_changed.connect(func(_text: String) -> void: _check_inputs())
	_name.text_submitted.connect(func(_text: String) -> void: _begin())
	footer.add_child(_name)
	var seed_label := Label.new()
	seed_label.text = "Seed"
	footer.add_child(seed_label)
	_seed.name = "SeedField"
	_seed.custom_minimum_size = Vector2(SEED_WIDTH, 44)
	_seed.text = str(randi())
	_seed.tooltip_text = "The same seed and choices give you the same campaign. Leave it empty to draw a new one."
	_seed.text_changed.connect(func(_text: String) -> void: _check_inputs())
	_seed.text_submitted.connect(func(_text: String) -> void: _begin())
	footer.add_child(_seed)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(gap)
	var back := CellButton.new()
	back.name = "BackButton"
	back.text = "Back"
	back.custom_minimum_size = Vector2(160, 44)
	back.pressed.connect(close)
	footer.add_child(back)
	_go.name = "BeginButton"
	_go.theme_type_variation = &"PrimaryButton"
	_go.text = "Begin"
	_go.custom_minimum_size = Vector2(160, 44)
	_go.pressed.connect(_begin)
	footer.add_child(_go)
	body.add_child(footer)
	_mark()
	_read_background()
	_check_inputs()


## Trimmed, inner spaces collapsed, control characters dropped, at most
## NAME_MAX characters; "" when nothing is left.
static func clean_name(raw: String) -> String:
	var kept := ""
	for i in raw.length():
		var code := raw.unicode_at(i)
		if code == 9:
			kept += " "
		elif code >= 32 and not (code >= 127 and code < 160):
			kept += raw[i]
	var words := kept.split(" ", false)
	return " ".join(words).substr(0, NAME_MAX)


## The name and the seed share Begin's one gate. A seed edit that brings
## anything but digits is undone whole, since stripping it would turn "-42" or
## "1,234" into another seed; a number too big stays on show and is refused.
func _check_inputs() -> void:
	player_name = clean_name(_name.text)
	var typed := _seed.text.strip_edges()
	if _not_digit.search(typed) != null:
		typed = _seed_text
	if typed != _seed.text:
		var caret := _seed.caret_column - (_seed.text.length() - typed.length())
		_seed.text = typed
		_seed.caret_column = caret
	_seed_text = typed
	# Length first: to_int() wraps past int64.
	var seed_ok := typed.length() <= SEED_DIGITS and typed.to_int() <= SEED_MAX
	campaign_seed = typed.to_int() if seed_ok and typed != "" else -1
	var why := ""
	if player_name == "":
		why = "Name yourself to begin."
	elif not seed_ok:
		why = "A seed runs from 0 to %d." % SEED_MAX
	_go.disabled = why != ""
	_go.tooltip_text = why


func _begin() -> void:
	_check_inputs()  # text_changed arrives deferred: read the fields as they are now
	if _go.disabled:
		return
	begin.emit(difficulty_id, background_id)
	close()


func _pick_difficulty(index: int) -> void:
	difficulty_id = String(_options["difficulties"][index]["id"])
	_mark()
	var row: Dictionary = _options["difficulties"][index]
	_read(String(row["name"]), String(row.get("description", "")))


func _pick_background(index: int) -> void:
	background_id = String(_options["backgrounds"][index]["id"])
	_mark()
	_read_background()


func _read_background() -> void:
	for row in _options.get("backgrounds", []):
		if String(row["id"]) == background_id:
			var text := String(row.get("description", ""))
			if String(row.get("action_label", "")) != "":
				text += "\n\nAbility: %s." % String(row["action_label"])
			_read(String(row["name"]), text)


func _read(title: String, text: String) -> void:
	_reading_title.text = title.to_upper()
	_reading_body.text = text


func _mark() -> void:
	var difficulties: Array = _options.get("difficulties", [])
	for i in difficulties.size():
		_set_active(_difficulties.get_child(i), String(difficulties[i]["id"]) == difficulty_id)
	var backgrounds: Array = _options.get("backgrounds", [])
	for i in backgrounds.size():
		_set_active(_backgrounds.get_child(i), String(backgrounds[i]["id"]) == background_id)


static func _set_active(button: Node, active: bool) -> void:
	button.set_meta("active", active)
	(button as CanvasItem).queue_redraw()


func _column(heading: String, rows: VBoxContainer) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.custom_minimum_size.x = LIST_WIDTH
	var label := Label.new()
	label.text = heading
	label.theme_type_variation = &"Section"
	column.add_child(label)
	column.add_child(rows)
	return column


func _row(row_name: String, text: String, on_press: Callable) -> CellButton:
	var button := CellButton.new()
	button.name = row_name
	button.text = text
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.custom_minimum_size = ROW
	button.pressed.connect(on_press)
	return button
