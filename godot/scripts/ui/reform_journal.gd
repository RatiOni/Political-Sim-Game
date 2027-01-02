class_name ReformJournal
extends Overlay

## The government's purpose: the seven objectives, most urgent first, what is
## driving each, the one adopted and how it is going, and what came before.
## Adopting asks the app (`adopt_requested`); the app feeds the new model
## back through `show_model`. Works in opposition too, as a programme.

signal adopt_requested(objective_id: String)

const ROW := Vector2(0, 28)
const LIST_WIDTH := 372.0  # the longest objective whole
const READING_WIDTH := 448.0
const URGENCY_WORDS := {"Critical": "critical", "Pressing": "serious", "Material": "moderate", "Long-term": "low"}
## What each of the engine's signals means, as the end of "Why: ...".
const SIGNAL_PHRASES := {
	"inflation_pressure": "prices are rising",
	"real_income_loss": "wages buy less than they did",
	"household_hardship": "households are struggling",
	"unemployment_pressure": "too many people are out of work",
	"employment_insecurity": "people fear for their jobs",
	"regional_jobs_gap": "jobs are scarce in some regions",
	"service_access_gap": "people cannot reach public services",
	"public_delivery_gap": "public services are not delivering",
	"regional_reach_gap": "the state barely reaches some regions",
	"growth_gap": "the economy is growing too slowly",
	"workforce_gap": "workers lack the skills employers need",
	"ministry_delivery_gap": "ministries are not getting things done",
	"deficit_pressure": "the budget is short of money",
	"debt_pressure": "the national debt is heavy",
	"governing_overhead": "existing commitments take up the government's time",
	"bureaucratic_gap": "the civil service is too weak for the job",
	"ministry_backlog": "ministries have too much work waiting",
	"regional_service_gap": "some regions have far worse services",
	"rural_hardship": "farm households are struggling",
	"regional_pressure": "local anger is rising",
}

var selected := 0
var _model: Dictionary = {}
var _rows := VBoxContainer.new()
var _active := Label.new()
var _name := Label.new()
var _body := Label.new()
var _facts := VBoxContainer.new()
var _adopt := CellButton.new()
var _status := Label.new()
var _history := Label.new()


static func open(host: Node, model: Dictionary) -> ReformJournal:
	var journal := ReformJournal.new()
	journal.set_title("REFORM JOURNAL")
	journal._build()
	journal.show_model(model)
	host.add_child(journal)
	return journal


func _build() -> void:
	_active.name = "ActiveLine"
	_active.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_active.custom_minimum_size.x = LIST_WIDTH + READING_WIDTH
	ReadingText.mark(_active)
	body.add_child(_active)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 12)
	_rows.name = "ObjectiveRows"
	_rows.custom_minimum_size.x = LIST_WIDTH
	columns.add_child(_rows)
	columns.add_child(CharRule.new())
	var reading := VBoxContainer.new()
	_name.name = "ObjectiveName"
	_name.add_theme_color_override("font_color", UiPalette.TEXT)
	_body.name = "ObjectiveBody"
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.custom_minimum_size.x = READING_WIDTH
	ReadingText.mark(_body)
	reading.add_child(_name)
	reading.add_child(_body)
	_facts.name = "ObjectiveFacts"
	reading.add_child(_facts)
	_adopt.name = "AdoptButton"
	_adopt.theme_type_variation = &"PrimaryButton"
	_adopt.custom_minimum_size = Vector2(240, 32)
	_adopt.pressed.connect(func() -> void: adopt_requested.emit(_selected_id()))
	reading.add_child(_adopt)
	_status.name = "ReformStatus"
	_status.theme_type_variation = &"Muted"
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size.x = READING_WIDTH
	reading.add_child(_status)
	columns.add_child(reading)
	body.add_child(columns)
	_history.name = "HistoryLine"
	_history.theme_type_variation = &"Muted"
	_history.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_history.custom_minimum_size.x = LIST_WIDTH + READING_WIDTH
	body.add_child(_history)
	var footer := HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_END
	var close_button := CellButton.new()
	close_button.name = "CloseReformsButton"
	close_button.text = "Close"
	close_button.custom_minimum_size = Vector2(160, 44)
	close_button.pressed.connect(close)
	footer.add_child(close_button)
	body.add_child(footer)


func show_model(model: Dictionary) -> void:
	_model = model
	var objectives: Array = model.get("objectives", [])
	selected = clampi(selected, 0, maxi(0, objectives.size() - 1))
	for child in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()
	for i in objectives.size():
		var row := CellButton.new()
		row.name = "Objective_%d" % i
		row.text = String(objectives[i]["name"])
		row.alignment = HORIZONTAL_ALIGNMENT_LEFT
		EffectTooltip.attach(row, row.text, "How urgent: %s." % _urgency_word(objectives[i]), objectives[i].get("effects_preview", []))
		row.custom_minimum_size = ROW
		row.pressed.connect(_select.bind(i))
		_rows.add_child(row)
	var active: Variant = model.get("active")
	if active is Dictionary:
		_active.text = "Adopted %s %d: %s. Urgency stands at %.0f out of 100 now, against %.0f when you adopted it." % [
			Press.MONTHS[clampi(int(active.get("adopted_month", 1)), 1, 12) - 1], int(active.get("adopted_year", 0)),
			String(active.get("name", "")),
			float(active.get("current_score", 0.0)) * 100.0, float(active.get("adopted_score", 0.0)) * 100.0]
	else:
		_active.text = "There is no reform objective yet. Choose what this government is for."
	var history: Array = model.get("history", [])
	var past: Array[String] = []
	for entry in history:
		past.append("%s (%s)" % [_name_of(String(entry.get("objective_id", ""))), String(entry.get("outcome", ""))])
	_history.text = "Before: %s" % ", ".join(past) if not past.is_empty() else ""
	_select(selected)


func set_status(message: String) -> void:
	_status.text = message


func _select(index: int) -> void:
	selected = index
	var objectives: Array = _model.get("objectives", [])
	for i in _rows.get_child_count():
		_rows.get_child(i).set_meta("active", i == index)
		(_rows.get_child(i) as CanvasItem).queue_redraw()
	if objectives.is_empty():
		return
	var objective: Dictionary = objectives[index]
	_name.text = String(objective["name"]).to_upper()
	_body.text = String(objective["body"])
	_show_facts(objective)
	var active: Variant = _model.get("active")
	var is_active: bool = active is Dictionary and String(active.get("objective_id", "")) == String(objective["id"])
	var price: Dictionary = _model.get("adopt", {}) if _model.get("adopt") is Dictionary else {"cost": float(_model.get("adopt_cost", 10.0))}
	_adopt.text = CostLabel.with("Adopt", price)
	_adopt.disabled = is_active
	_status.text = "This is what the government is for at the moment." if is_active \
		else ("If you adopt this, it replaces the current objective." if active is Dictionary else "")


func _show_facts(objective: Dictionary) -> void:
	for child in _facts.get_children():
		_facts.remove_child(child)
		child.queue_free()
	var score := roundi(float(objective["score"]) * 100.0)
	_fact("urgency", "How urgent: %d out of 100 (%s)." % [score, _urgency_word(objective)], "How urgent",
		"It is worked out from the problems under Why, and a higher figure means more harm being done now.",
		[{"text": "Urgency %d of 100" % score, "tone": 0}])
	var causes: Array = objective.get("leading", [])
	var rows: Array = causes.map(func(c: Dictionary) -> Dictionary:
		return {"text": "%s: %d of 100" % [String(c["label"]).capitalize(), roundi(float(c["value"]) * 100.0)], "tone": 0})
	_fact("why", "Why: %s." % why_text(causes), "Why", "How bad each of the causes is today.", rows)
	var who := String(objective.get("portfolio", ""))
	_fact("who", "Who runs it: the %s ministry." % who, "Who runs it", "The ministry responsible for this problem.", [])
	_fact("what", "What it does: %s" % plain_effect(objective), "What it does", "", objective.get("effects_preview", []))


func _fact(key: String, text: String, title: String, hover: String, rows: Array) -> void:
	var line := Label.new()
	line.name = "Fact_%s" % key
	line.text = text
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.custom_minimum_size.x = READING_WIDTH
	line.mouse_filter = Control.MOUSE_FILTER_STOP
	ReadingText.mark(line)
	_facts.add_child(line)
	EffectTooltip.attach(line, title, hover, rows)


static func _urgency_word(objective: Dictionary) -> String:
	return String(URGENCY_WORDS.get(String(objective.get("urgency", "")), String(objective.get("urgency", "")).to_lower()))


## "a, b, and c" in plain words.
static func why_text(causes: Array) -> String:
	if causes.is_empty():
		return "nothing in particular"
	var parts: Array = causes.map(func(c: Dictionary) -> String: return String(SIGNAL_PHRASES.get(String(c["signal"]), c["label"])))
	if parts.size() == 1:
		return parts[0]
	return "%s, and %s" % [", ".join(PackedStringArray(parts.slice(0, -1))), parts[-1]]


## What adopting really does: until reforms are given effects,
## an objective moves no figure. Workload only applies in government, so the
## engine's rows decide whether it is said.
static func plain_effect(objective: Dictionary) -> String:
	var rows: Array = objective.get("effects_preview", [])
	var loads := rows.any(func(r: Dictionary) -> bool: return String(r.get("text", "")).contains("workload"))
	return "nothing by itself, though it %smay pay %d political capital if this problem improves." % [
		"adds %s workload and " % MinistryGate.REFORM_PORTFOLIO if loads else "", roundi(ReformSim.ACHIEVED_CAPITAL)]


func _selected_id() -> String:
	var objectives: Array = _model.get("objectives", [])
	return String(objectives[selected]["id"]) if selected < objectives.size() else ""


func _name_of(id: String) -> String:
	for objective in _model.get("objectives", []):
		if String(objective["id"]) == id:
			return String(objective["name"])
	return id.capitalize()
