class_name SecuritySection
extends VBoxContainer

## Lives in the existing Vetrenka dossier's scroll area. This view does no
## eligibility or simulation work and accepts snapshot.security directly.
signal action_requested(kind: String, args: Dictionary)

var _key: int = -1
var _options_key: int = -1
var _readiness := Label.new()
var _civilian := Label.new()
var _note := Label.new()
var _operation := Label.new()
var _progress := ProgressBar.new()
var _cancel := Button.new()
var _options := VBoxContainer.new()
var _report := Label.new()

func _init() -> void:
	name = "SecuritySection"
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 7)
	var heading := Label.new()
	heading.text = "SECURITY AND CIVILIAN RECOVERY"
	heading.theme_type_variation = &"Section"
	add_child(heading)
	_setup_label(_readiness, "Readiness", 42)
	_setup_label(_civilian, "CivilianConsequences", 42)
	_setup_label(_note, "SecurityNote", 62)
	_setup_label(_operation, "OperationProgress", 42)
	_progress.name = "SecurityProgress"
	_progress.custom_minimum_size.y = 16
	_progress.show_percentage = false
	add_child(_progress)
	_cancel.name = "CancelSecurityOperation"
	_cancel.text = "Cancel operation"
	_cancel.custom_minimum_size.y = 30
	_cancel.pressed.connect(func(): action_requested.emit("cancel", {}))
	add_child(_cancel)
	_options.name = "SecurityOptions"
	_options.add_theme_constant_override("separation", 5)
	add_child(_options)
	_setup_label(_report, "SecurityLastReport", 86)

func _setup_label(label: Label, id: String, height: float) -> void:
	label.name = id
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.custom_minimum_size = Vector2(0, height)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.clip_text = true
	add_child(label)

func apply_snapshot(model: Dictionary) -> void:
	var key := model.hash()
	if key == _key:
		return
	_key = key
	_readiness.text = "Army readiness %d%% / sustained capability %d%%\nActual Defence funding %d%% of its operating norm" % [
		roundi(float(model.get("readiness", 0.0)) * 100.0), roundi(float(model.get("readiness_target", 0.0)) * 100.0),
		roundi(float(model.get("actual_funding_ratio", 0.0)) * 100.0)]
	_civilian.text = "Civilian hardship %d%% / displacement %d%%\nOccupation and protection: %.1f M a year" % [
		roundi(float(model.get("civilian_hardship", 0.0)) * 100.0), roundi(float(model.get("displaced", 0.0)) * 100.0),
		float(model.get("occupation_annual_cost", 0.0))]
	_note.text = String(model.get("note", ""))
	var op: Dictionary = model.get("operation", {})
	var running := not op.is_empty()
	_cancel.disabled = not bool(model.get("cancel_enabled", false))
	_cancel.tooltip_text = String(model.get("cancel_reason", ""))
	_progress.value = float(op.get("progress", 0.0))
	_progress.max_value = maxf(1.0, float(op.get("months", 1.0)))
	_operation.text = "%s: %.1f / %.0f effective months\nNext report %s; actual funding %d%%" % [op.label, float(op.progress), float(op.months), op.next_report,
		roundi(float(op.actual_funding_ratio) * 100.0)] if running else "No operation is running."
	var rows: Array = model.get("options", [])
	if rows.hash() != _options_key:
		_options_key = rows.hash()
		for child in _options.get_children():
			_options.remove_child(child)
			child.queue_free()
		for row: Dictionary in rows:
			var button := Button.new()
			button.name = "Security_%s" % String(row.kind)
			button.text = "%s · %s workload +%d%% · %.1f M a month" % [row.label, PortfolioName.of(row.portfolio), roundi(float(row.load) * 100.0), float(row.annual_cost) / 12.0]
			button.custom_minimum_size.y = 30
			button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			button.disabled = not bool(row.get("enabled", false))
			button.tooltip_text = String(row.get("reason", ""))
			var kind := String(row.kind)
			button.pressed.connect(func(): action_requested.emit(kind, {}))
			EffectTooltip.attach(button, String(row.label), String(row.get("reason", "")), row.get("effects_preview", []))
			_options.add_child(button)
	var reports: Array = model.get("reports", [])
	_report.text = "No security report yet."
	if not reports.is_empty():
		var latest: Dictionary = reports.back()
		_report.text = "%s / %s\n%s" % [latest.get("date", ""), String(latest.get("outcome", "")).capitalize(), latest.get("text", "")]
