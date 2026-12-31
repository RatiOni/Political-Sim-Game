class_name LegislationExtras
extends VBoxContainer

## What the legislation desk adds beyond a bill: clauses that shape it (at
## most `max_clauses`), the laws on the books with their repeal, and the
## government's standing in a confidence vote. Shows and asks only; the app
## runs the calls.

signal clauses_changed(ids: Array)
signal repeal_requested(law_id: String)
signal confidence_requested
signal trail_requested(id: int)

const ROW := Vector2(0, 28)
const DELIVERY_LINE := Vector2(0, 22)

var _clauses := GridContainer.new()
var _repeal := VBoxContainer.new()
var confidence := ConfidenceRow.new()
var _chosen: Array = []
var _max := 3


func _init() -> void:
	name = "LegislationExtras"
	add_theme_constant_override("separation", 4)
	add_child(_heading("Clauses"))
	_clauses.name = "ClauseToggles"
	# Two abreast, so every clause shows without scrolling.
	_clauses.columns = 2
	add_child(_clauses)
	add_child(_heading("On the books"))
	_repeal.name = "RepealRows"
	add_child(_repeal)
	confidence.requested.connect(func() -> void: confidence_requested.emit())
	add_child(confidence)


## `bill` is the selected bill row; `locked` shows a tabled bill's clauses
## without letting them change.
func show_clauses(bill: Dictionary, catalogue: Array, max_clauses: int, chosen: Array, locked: bool) -> void:
	_max = max_clauses
	_chosen = chosen.duplicate()
	_clear(_clauses)
	var fitting: Array = bill.get("clause_ids", [])
	for clause in catalogue:
		var id := String(clause["id"])
		if not fitting.has(id):
			continue
		var toggle := CellToggle.new()
		toggle.name = "Clause_%s" % id
		toggle.text = "%s +%.0f PC" % [String(clause["name"]), float(clause.get("cost", clause.get("pc_cost", 0.0)))]
		EffectTooltip.attach(toggle, String(clause["name"]), String(clause.get("description", "")), clause.get("effects_preview", []))
		toggle.custom_minimum_size = ROW
		toggle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		toggle.set_meta("clause_id", id)
		toggle.button_pressed = _chosen.has(id)
		toggle.disabled = locked
		toggle.toggled.connect(_on_toggled.bind(id))
		_clauses.add_child(toggle)
	_limit(locked)


func show_repeal(rows: Array) -> void:
	_clear(_repeal)
	for row in rows:
		var button := CellButton.new()
		button.name = "Repeal_%s" % String(row["id"])
		button.text = "Repeal %s — %.1f PC" % [String(row["name"]), float(row.get("cost", 0.0))]
		button.custom_minimum_size = ROW
		button.disabled = not bool(row.get("eligible", false))
		button.tooltip_text = String(row.get("disabled_reason", "")) if button.disabled else "Lingering effects lapse, and the parties' loyalty moves the other way."
		button.pressed.connect(func() -> void: repeal_requested.emit(String(row["id"])))
		var trail_id := int(row.get("trail_id", 0))
		if trail_id > 0:
			# The law's commitment, beside its repeal: what it promised and how it is going.
			var line := HBoxContainer.new()
			button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			line.add_child(button)
			var link := CellButton.new()
			link.name = "CommitmentLink_%s" % String(row["id"])
			link.text = "Commitment"
			link.custom_minimum_size = Vector2(140, ROW.y)
			link.tooltip_text = "Open this law's commitment in the Record desk."
			link.pressed.connect(func() -> void: trail_requested.emit(trail_id))
			line.add_child(link)
			_repeal.add_child(line)
		else:
			_repeal.add_child(button)
		var delivery: Array = row.get("delivery", [])
		if not delivery.is_empty():
			_repeal.add_child(_delivery_block(String(row["id"]), String(row["name"]), delivery))
	if rows.is_empty():
		var none := Label.new()
		none.theme_type_variation = &"Muted"
		none.text = "No laws enacted during this campaign."
		_repeal.add_child(none)


func _on_toggled(on: bool, id: String) -> void:
	if on and not _chosen.has(id) and _chosen.size() >= _max:
		var toggle := _clauses.get_node_or_null("Clause_%s" % id) as BaseButton
		if toggle != null:
			toggle.set_pressed_no_signal(false)
		return
	if on and not _chosen.has(id):
		_chosen.append(id)
	elif not on:
		_chosen.erase(id)
	_limit(false)
	clauses_changed.emit(_chosen.duplicate())


## At the limit, unchosen clauses close.
func _limit(locked: bool) -> void:
	for toggle in _clauses.get_children():
		var id := String(toggle.get_meta("clause_id"))
		toggle.disabled = locked or (_chosen.size() >= _max and not _chosen.has(id))


## Who a law covers, who actually gets it, and when: three fixed-height lines,
## each trimmed, the whole readout on hover.
func _delivery_block(id: String, law_name: String, delivery: Array) -> Control:
	var block := VBoxContainer.new()
	block.name = "Delivery_%s" % id
	block.add_theme_constant_override("separation", 0)
	for line: Dictionary in delivery:
		var label := Label.new()
		label.name = "Delivery%s" % String(line["label"]).replace(" ", "")
		label.text = "%s: %s" % [line["label"], line["text"]]
		label.theme_type_variation = &"Muted"
		label.custom_minimum_size = DELIVERY_LINE
		label.clip_text = true
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		label.mouse_filter = Control.MOUSE_FILTER_STOP
		block.add_child(label)
	EffectTooltip.attach(block, law_name, "", delivery_rows(delivery))
	block.mouse_filter = Control.MOUSE_FILTER_STOP
	for label in block.get_children():
		EffectTooltip.attach(label, law_name, "", delivery_rows(delivery))
	return block


## The readout as neutral hover rows: "Covers: ...", "Gets it: ...", "When: ...".
static func delivery_rows(delivery: Array) -> Array:
	return delivery.map(func(line: Dictionary) -> Dictionary: return {"text": "%s: %s" % [line["label"], line["text"]], "tone": 0})


func _heading(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.theme_type_variation = &"Section"
	return label


static func _clear(node: Node) -> void:
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()
