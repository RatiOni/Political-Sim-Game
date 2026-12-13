class_name SecurityState
extends RefCounted

## The force is a stock built through funded months, never a budget target.
## Operations are separate from the original event arc and contain no hidden roll.
const KINDS := ["talks", "isolate", "campaign", "stabilise", "reconstruct", "returns"]
const MAX_REPORTS := 24

class Operation extends RefCounted:
	var id: String = ""
	var kind: String = ""
	var origin_status: String = ""
	var started_turn: int = 0
	var ticks: int = 0
	var stalled: int = 0
	var progress: float = 0.0
	var funding_sum: float = 0.0
	var annual_cost: float = 0.0
	var mediator_id: String = ""

	func to_dict() -> Dictionary:
		return {"id": id, "kind": kind, "origin_status": origin_status,
			"started_turn": started_turn, "ticks": ticks, "stalled": stalled,
			"progress": progress, "funding_sum": funding_sum, "annual_cost": annual_cost,
			"mediator_id": mediator_id}

	static func from_dict(d: Dictionary) -> Operation:
		var op := Operation.new()
		for key in ["id", "kind", "origin_status", "mediator_id"]:
			op.set(key, String(d.get(key, "")))
		for key in ["started_turn", "ticks", "stalled"]:
			op.set(key, int(d.get(key, 0)))
		for key in ["progress", "funding_sum", "annual_cost"]:
			op.set(key, float(d.get(key, 0.0)))
		return op

var readiness: float = 0.30
var civilian_hardship: float = 0.0
var displaced: float = 0.0
var diplomatic_leverage: float = 0.0
var aftermath_status: String = ""
var operation: Operation = null
var sequence: int = 0
var last_monthly_turn: int = -1
var reports: Array[Dictionary] = []

func to_dict() -> Dictionary:
	return {"readiness": readiness, "civilian_hardship": civilian_hardship,
		"displaced": displaced, "diplomatic_leverage": diplomatic_leverage,
		"aftermath_status": aftermath_status, "sequence": sequence,
		"last_monthly_turn": last_monthly_turn,
		"operation": null if operation == null else operation.to_dict(), "reports": reports.duplicate(true)}

static func from_dict(raw: Variant = null) -> SecurityState:
	var out := SecurityState.new()
	if raw == null:
		return out
	if not (raw is Dictionary):
		return null
	var d: Dictionary = raw
	for key in ["readiness", "civilian_hardship", "displaced", "diplomatic_leverage"]:
		if not _number(d.get(key, out.get(key))):
			return null
		out.set(key, float(d.get(key, out.get(key))))
	for key in ["sequence", "last_monthly_turn"]:
		if not _integer(d.get(key, out.get(key))):
			return null
		out.set(key, int(d.get(key, out.get(key))))
	if not (d.get("aftermath_status", "") is String):
		return null
	out.aftermath_status = String(d.get("aftermath_status", ""))
	var op: Variant = d.get("operation")
	if op != null:
		if not (op is Dictionary):
			return null
		for key in ["id", "kind", "origin_status", "mediator_id"]:
			if not (op.get(key, "") is String):
				return null
		for key in ["started_turn", "ticks", "stalled"]:
			if not _integer(op.get(key, 0)):
				return null
		for key in ["progress", "funding_sum", "annual_cost"]:
			if not _number(op.get(key, 0.0)):
				return null
		out.operation = Operation.from_dict(op)
	var rows: Variant = d.get("reports", [])
	if not (rows is Array) or rows.size() > MAX_REPORTS:
		return null
	for row in rows:
		if not (row is Dictionary) or not _integer(row.get("turn", -1)):
			return null
		for key in ["date", "kind", "outcome", "text"]:
			if not (row.get(key, "") is String):
				return null
		out.reports.append(row.duplicate(true))
	return out if out.validation_errors().is_empty() else null

static func _number(v: Variant) -> bool:
	return (v is float or v is int) and is_finite(float(v))

static func _integer(v: Variant) -> bool:
	return _number(v) and float(v) == floorf(float(v))

func validation_errors() -> Array[String]:
	var errors: Array[String] = []
	for key in ["readiness", "civilian_hardship", "displaced", "diplomatic_leverage"]:
		var value: float = get(key)
		if not is_finite(value) or value < 0.0 or value > 1.0:
			errors.append("security.%s must be finite and in 0..1" % key)
	if sequence < 0 or last_monthly_turn < -1:
		errors.append("security counters are invalid")
	if reports.size() > MAX_REPORTS:
		errors.append("security report history is too long")
	if operation != null:
		var op := operation
		if op.id == "" or op.kind not in KINDS or op.started_turn < 0 \
			or op.ticks < 0 or op.ticks > 12 or op.stalled < 0 or op.stalled > op.ticks:
			errors.append("security operation identity/counters are invalid")
		if not is_finite(op.progress) or op.progress < 0.0 or op.progress > 12.0 \
			or not is_finite(op.funding_sum) or op.funding_sum < 0.0 or op.funding_sum > 36.0 \
			or not is_finite(op.annual_cost) or op.annual_cost < 0.0:
			errors.append("security operation values are invalid")
	return errors
