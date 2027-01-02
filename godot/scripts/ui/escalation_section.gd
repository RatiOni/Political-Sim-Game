class_name EscalationSection
extends VBoxContainer

## Tension with the outside world: a gauge with its rung marks, the open
## incident and the four ways to answer it, or — once it has come to
## fighting — the three ways to end the clash. Shows and asks; the app runs
## `respond_to_incident` / `end_clash`.

signal response_chosen(id: String)
signal ending_chosen(id: String)

## Rung thresholds, as the engine draws them.
const MARKS := {"routine": 0.3, "crisis": 0.5, "clash": 0.75}
const GAUGE_CELLS := 20
const GAUGE_WIDTH := 480.0
const RUNG_WORDS := {"calm": "Calm", "routine": "Routine friction", "crisis": "Crisis", "clash": "Armed clash"}

var _gauge := StatBar.new()
var _situation := Label.new()
var _choices := VBoxContainer.new()


func _init() -> void:
	name = "EscalationSection"
	add_theme_constant_override("separation", 4)
	_gauge.name = "TensionGauge"
	_gauge.max_cells = GAUGE_CELLS
	_gauge.marks = MARKS.values()
	_gauge.figure_beside = true
	_gauge.rising_is_bad = true  # tension easing is no loss
	_gauge.custom_minimum_size.x = GAUGE_WIDTH
	_gauge.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	add_child(_gauge)
	_situation.name = "IncidentLine"
	_situation.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ReadingText.mark(_situation)
	add_child(_situation)
	_choices.name = "EscalationChoices"
	add_child(_choices)
	add_child(HSeparator.new())


## Something here wants an answer: an open incident, or fighting to end.
static func waits(model: Dictionary) -> bool:
	return bool(model.get("clash", false)) or model.get("incident") is Dictionary


func show_model(model: Dictionary) -> void:
	var tension := float(model.get("tension", 0.0))
	var rung := String(model.get("rung", "calm"))
	var ink := UiPalette.BAD if rung == "clash" else (UiPalette.WARN if rung == "crisis" else UiPalette.TEXT)
	_gauge.set_meter("Tension", tension, "%s %.0f%%" % [String(RUNG_WORDS.get(rung, rung)), tension * 100.0], ink)
	_gauge.figure_color = ink
	for child in _choices.get_children():
		_choices.remove_child(child)
		child.queue_free()
	var incident: Variant = model.get("incident")
	# An incident wants an answer and leads the desk; a quiet border is a footnote.
	var waiting := waits(model)
	_situation.theme_type_variation = &"Headline" if waiting else &"Muted"
	ReadingText.rebase(_situation)
	_situation.add_theme_color_override("font_color", UiPalette.WARN if waiting else UiPalette.TEXT_DIM)
	if bool(model.get("clash", false)):
		_situation.text = "There is fighting on the border, and every month of it costs stability. End it."
		for ending in model.get("clash_endings", []):
			_choices.add_child(_choice("End_%s" % ending["id"], ending, ending_chosen))
	elif incident is Dictionary:
		_situation.text = "%s: %s. Answer within two months, or it is ignored." % [String(incident.get("actor_name", "")),
			String(incident.get("move", "")).replace("_", " ")]
		for response in model.get("responses", []):
			_choices.add_child(_choice("Respond_%s" % response["id"], response, response_chosen))
	else:
		_situation.text = "No incident is open." if tension < 0.3 else "No incident is open, but the region is on edge."


func _choice(node_name: String, row: Dictionary, chosen: Signal) -> CellButton:
	var button := CellButton.new()
	button.name = node_name
	var shift := float(row.get("tension", 0.0))
	button.text = CostLabel.with(String(row["label"]), row)
	EffectTooltip.attach(button, String(row["label"]), "Tension %+.0f" % (shift * 100.0), row.get("effects_preview", []))
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.custom_minimum_size = Vector2(0, 28)
	button.pressed.connect(func() -> void: chosen.emit(String(row["id"])))
	return button
