class_name GovernmentForeign
extends RefCounted

## While the player is out of office the sitting government runs foreign policy by
## its ideology (spec section 4), through the same relation and influence rules as
## the powers, and every move is on the wire under its foreign minister's name. It
## draws no random numbers and moves every third month.

const EVERY_MONTHS := 3
const NATIONALIST_BELOW := -0.3
const LIBERAL_ABOVE := 0.3
const IMPROVE_RELATION := 0.03
const COOL_RELATION := -0.02
const IMPROVE_SHIFT := 0.012
const COOL_SHIFT := -0.006
## lean -> [the power it courts, the power it cools towards ("" for none)]
const LEAN := {"nationalist": ["krasova", "concert"], "liberal": ["concert", "krasova"], "centrist": ["hanlin", ""]}


static func lean_of(state: GameState) -> String:
	var social := SphereSim._ruling_social(state)
	if social <= NATIONALIST_BELOW:
		return "nationalist"
	return "liberal" if social >= LIBERAL_ABOVE else "centrist"


static func monthly(state: GameState) -> void:
	if state.player == null or state.player.in_government or state.foreign.influence.is_empty() \
			or state.foreign.leaders.is_empty() or state.turn % EVERY_MONTHS != 0:
		return
	var lean: Array = LEAN[lean_of(state)]
	var minister := InitiativeSim.minister(state)
	var who := minister.name if minister != null else "an official"
	_move(state, "government_foreign_improve", String(lean[0]), IMPROVE_RELATION, IMPROVE_SHIFT, who)
	if String(lean[1]) != "":
		_move(state, "government_foreign_cool", String(lean[1]), COOL_RELATION, COOL_SHIFT, who)


static func _move(state: GameState, key: String, power: String, relation: float, shift: float, who: String) -> void:
	var lead := PowerSim.lead_of(state, power)
	DiplomacySim.shift(state, lead.id, relation, "The government's foreign policy.")
	SphereSim._shift(state, state.country.id, power, shift)
	Agenda.note_world(state, Voice.say(state, key, {"minister": who, "target": lead.name}))
