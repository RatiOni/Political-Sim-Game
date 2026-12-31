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
const RUNG_WORDS := {"calm": "Calm", "routine": "Routine friction", "crisis": "Crisis", "clash": "Armed clash"}

var _gauge := Label.new()
var _situation := Label.new()
var _choices := VBoxContainer.new()


func _init() -> void:
	name = "EscalationSection"
	add_theme_constant_override("separation", 4)
	var heading := Label.new()
	heading.text = "Tension"
	heading.theme_type_variation = &"Section"
	add_child(heading)
	_gauge.name = "TensionGauge"
	add_child(_gauge)
	_situation.name = "IncidentLine"
	_situation.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ReadingText.mark(_situation)
	add_child(_situation)
	_choices.name = "EscalationChoices"
	add_child(_choices)
	add_child(HSeparator.new())


func show_model(model: Dictionary) -> void:
	var tension := float(model.get("tension", 0.0))
	var rung := String(model.get("rung", "calm"))
	_gauge.text = "%s  %s %.0f%%" % [gauge_text(tension), String(RUNG_WORDS.get(rung, rung)).to_upper(), tension * 100.0]
	_gauge.add_theme_color_override("font_color", UiPalette.BAD if rung == "clash" else (UiPalette.WARN if rung == "crisis" else UiPalette.TEXT))
	for child in _choices.get_children():
		_choices.remove_child(child)
		child.queue_free()
	var incident: Variant = model.get("incident")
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


## `[········|·····|····|·····]`: filled to `tension`, with a bar at each rung.
static func gauge_text(tension: float) -> String:
	var out := "["
	for i in GAUGE_CELLS:
		var at := float(i) / GAUGE_CELLS
		var mark := false
		for threshold in MARKS.values():
			if is_equal_approx(at, float(threshold)):
				mark = true
		out += "|" if mark else ("#" if at < tension else ".")
	return out + "]"


func _choice(node_name: String, row: Dictionary, chosen: Signal) -> CellButton:
	var button := CellButton.new()
	button.name = node_name
	var shift := float(row.get("tension", 0.0))
	button.text = CostLabel.with(String(row["label"]), row)
	EffectTooltip.attach(button, String(row["label"]), "Tension %+.0f" % (shift * 100.0), row.get("effects_preview", []))
	button.custom_minimum_size = Vector2(0, 28)
	button.pressed.connect(func() -> void: chosen.emit(String(row["id"])))
	return button
