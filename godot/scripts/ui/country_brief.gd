class_name CountryBrief
extends PanelContainer

## The right-hand brief in WORLD mode: the selected country's flag, standing
## with Ardenia, treaties and any open tension, and the way to the Diplomacy
## desk, which stays the place where things are done. Reads the snapshot's
## diplomacy row; leader, trust and plan show when the row carries them.

signal open_in_diplomacy(country_id: String)

const FLAG_SIZE := Vector2(48, 32)

var country_id := ""
var _flag_slot := Control.new()
var _name := Label.new()
var _status := Label.new()
var _facts := Label.new()
var _open := CellButton.new()


func _init() -> void:
	name = "CountryBrief"
	visible = false
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 6)
	add_child(content)
	var heading := Label.new()
	heading.text = "Country brief / selected"
	heading.theme_type_variation = &"Section"
	heading.clip_text = true
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_child(heading)
	var title := HBoxContainer.new()
	title.add_theme_constant_override("separation", 10)
	_flag_slot.custom_minimum_size = FLAG_SIZE
	title.add_child(_flag_slot)
	_name.name = "CountryName"
	_name.theme_type_variation = &"Title"
	title.add_child(_name)
	content.add_child(title)
	for label in [_name, _status]:
		label.clip_text = true
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.name = "CountryStatus"
	content.add_child(_status)
	_facts.name = "CountryFacts"
	# Wraps in the space above the button; clipped, so a long plan cannot grow the column.
	_facts.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_facts.clip_text = true
	_facts.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(_facts)
	_open.name = "OpenInDiplomacy"
	_open.text = "Open in diplomacy"
	_open.custom_minimum_size = Vector2(0, 44)
	_open.pressed.connect(func() -> void: open_in_diplomacy.emit(country_id))
	_open.disabled = true
	content.add_child(_open)
	_name.text = "No country selected"
	_status.text = "Click a country on the map."


func show_country(row: Dictionary, escalation: Dictionary) -> void:
	country_id = String(row.get("id", ""))
	_open.disabled = country_id == ""
	_name.text = String(row.get("name", country_id.capitalize()))
	for child in _flag_slot.get_children():
		_flag_slot.remove_child(child)
		child.queue_free()
	var flag := TextureRect.new()
	flag.texture = FlagView.texture(country_id)
	flag.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	flag.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	flag.custom_minimum_size = FLAG_SIZE
	_flag_slot.add_child(flag)
	_status.text = String(row.get("status", ""))
	var lines: Array[String] = []
	if String(row.get("leader", "")) != "":
		lines.append("Leader: %s" % row["leader"])
	lines.append("Relations: %.0f (scale -100 to 100)" % (float(row.get("score", 0.0)) * 100.0))
	if row.has("trust"):
		lines.append("Trust: %.0f (scale 0 to 100)" % (float(row["trust"]) * 100.0))
	lines.append("Government: %s" % String(row.get("regime", "")).replace("_", " ").capitalize())
	lines.append("Trade: %.0f M a year" % float(row.get("trade", 0.0)))
	var treaties: Array = row.get("treaties", [])
	lines.append("Treaties: %s" % (", ".join(PackedStringArray(treaties.map(func(t: Dictionary) -> String: return String(t.get("name", t.get("type", "")))))) if not treaties.is_empty() else "none"))
	if bool(row.get("sanctioned", false)):
		lines.append("Under Ardenian sanctions")
	if bool(row.get("in_civil_war", false)):
		lines.append("In civil war")
	var incident: Variant = escalation.get("incident")
	if incident is Dictionary and String(incident.get("actor", "")) == country_id:
		lines.append("Tension: %s" % String(escalation.get("rung", "")).capitalize())
	if String(row.get("plan", "")) != "":
		lines.append("Plan: %s" % row["plan"])
	_facts.text = "\n".join(PackedStringArray(lines))
