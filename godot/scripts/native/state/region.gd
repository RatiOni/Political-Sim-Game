class_name RegionState
extends RefCounted


class RegionalProgram extends RefCounted:
	var id: String
	var program_id: String
	var region_id: String
	var started_turn: int
	var duration: int
	var monthly_cost: float
	var months_active: int = 0


	func to_dict() -> Dictionary:
		return {
			"id": id,
			"program_id": program_id,
			"region_id": region_id,
			"started_turn": started_turn,
			"duration": duration,
			"monthly_cost": monthly_cost,
			"months_active": months_active,
		}


	static func from_dict(data: Dictionary) -> RegionalProgram:
		if not (data is Dictionary):
			push_error("RegionalProgram.from_dict: expected a Dictionary, got %s" % [data])
			return null
		var p := RegionalProgram.new()
		p.id = String(data.get("id", ""))
		p.program_id = String(data.get("program_id", ""))
		p.region_id = String(data.get("region_id", ""))
		p.started_turn = GameState._int_field(data, "started_turn", 0)
		p.duration = GameState._int_field(data, "duration", 0)
		p.monthly_cost = float(data.get("monthly_cost", 0.0))
		p.months_active = GameState._int_field(data, "months_active", 0)
		return p


var id: String
var unemployment: float
var state_reach: float
var pressure: float
var control: String = "state"
var issue_id: String = ""
var party_support: Dictionary = {}
var support_anchor: Dictionary = {}
var population: float = 0.0
var development: float = 0.0
## Programmes that ran to completion here: {"program_id", "month" (the turn)}.
## The living map keeps their buildings; the Record lists them.
var programmes_done: Array[Dictionary] = []


func to_dict() -> Dictionary:
	return {
		"id": id,
		"unemployment": unemployment,
		"state_reach": state_reach,
		"pressure": pressure,
		"control": control,
		"issue_id": issue_id,
		"party_support": party_support.duplicate(true),
		"support_anchor": support_anchor.duplicate(true),
		"population": population,
		"development": development,
		"programmes_done": programmes_done.duplicate(true),
	}


static func from_dict(data: Dictionary) -> RegionState:
	if not (data is Dictionary):
		push_error("RegionState.from_dict: expected a Dictionary, got %s" % [data])
		return null
	var r := RegionState.new()
	r.id = String(data.get("id", ""))
	r.unemployment = float(data.get("unemployment", 0.0))
	r.state_reach = float(data.get("state_reach", 0.0))
	r.pressure = float(data.get("pressure", 0.0))
	r.control = String(data.get("control", "state"))
	r.issue_id = String(data.get("issue_id", ""))
	var party_support_data: Variant = data.get("party_support", {})
	r.party_support = party_support_data.duplicate(true) if party_support_data is Dictionary else {}
	var anchor_data: Variant = data.get("support_anchor", {})
	r.support_anchor = anchor_data.duplicate(true) if anchor_data is Dictionary else {}
	r.population = float(data.get("population", 0.0))
	r.development = float(data.get("development", 0.0))
	for row in data.get("programmes_done", []):
		if row is Dictionary:
			r.programmes_done.append({"program_id": String(row.get("program_id", "")), "month": int(row.get("month", 0))})
	return r
