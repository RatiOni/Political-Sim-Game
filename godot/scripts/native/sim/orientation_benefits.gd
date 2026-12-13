class_name OrientationBenefits
extends RefCounted

## What leaning towards a sphere pays (spec section 4). Each milestone the player
## reaches after the opening can carry a `pays` block in foreign_orientation.json:
## markets (growth per year), aid (revenue, as a share of GDP per year) and
## security (stability). Markets and aid are Foreign Affairs modifiers, so a
## swamped ministry delivers less of them, and they end with the step. Milestones
## held at the start pay nothing, so the neutral calibration does not move.
## No random numbers.

const PREFIX := "pays:"
const RAMP_MONTHS := 12


static func pays(milestone_id: String) -> Dictionary:
	var p: Variant = ForeignSim.milestone(milestone_id).get("pays", {})
	return p if p is Dictionary else {}


## The stability the steps in force add.
static func security(state: GameState) -> float:
	var total := 0.0
	for id in state.foreign.reached:
		total += float(pays(String(id)).get("security", 0.0))
	return total


static func monthly(state: GameState) -> void:
	var live := {}
	for id in state.foreign.reached:
		var p := pays(String(id))
		for kind in ["markets", "aid"]:
			if float(p.get(kind, 0.0)) > 0.0:
				live["%s%s:%s" % [PREFIX, id, kind]] = [String(id), kind, float(p[kind])]
	state.modifiers = state.modifiers.filter(func(m: Modifier) -> bool: return not m.id.begins_with(PREFIX) or live.has(m.id))
	for key in live:
		var row: Array = live[key]
		_upsert(state, String(key), String(row[0]), String(row[1]), float(row[2]))


static func _upsert(state: GameState, id: String, milestone: String, kind: String, rate: float) -> void:
	var magnitude := rate if kind == "markets" else state.country.economy.gdp * rate
	for m in state.modifiers:
		if m.id == id:
			m.magnitude = magnitude
			return
	var m := Modifier.new()
	m.id = id
	m.source = "%s: %s" % [ForeignSim.milestone_name(milestone), "markets" if kind == "markets" else "aid"]
	m.target = "gdp_growth" if kind == "markets" else "budget_revenue"
	m.magnitude = magnitude
	m.onset_delay = 0
	m.ramp_duration = RAMP_MONTHS
	m.hold_duration = Modifier.HOLDS_FOREVER
	m.source_id = milestone
	m.portfolio = InitiativeSim.PORTFOLIO
	state.modifiers.append(m)
