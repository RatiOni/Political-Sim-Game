class_name EscalationSim
extends RefCounted
## The escalation ladder (international design spec, section 5). A rival's
## hostile plan against the player becomes a proxy move that feeds a 0..1
## tension gauge and opens an incident the player answers. Rungs: 0.3 routine,
## 0.5 crisis (monthly mobilisation charge), 0.75 a limited armed clash that
## ends through talks, mediation or ceasefire. No occupation, no full war.
## Fully deterministic: the hostile plan is the trigger, and moves rotate.
##
## Intended: a passive government never drifts into
## a crisis on its own. Unprovoked feeds peak near 0.10 and decay; the upper rungs
## are reached only when the player responds in kind or lets incidents fester.
## Do not retune feeds or decay to make the world escalate unprompted.

const ROUTINE := 0.3
const CRISIS := 0.5
const CLASH := 0.75
const DECAY := 0.02
const DETERRENCE := 0.6 # a defence pact or the Meridian guarantee scales every feed
const INCIDENT_MONTHS := 2
const CRISIS_STABILITY := 0.004
const CRISIS_DEBT := 0.001
const CLASH_MONTHLY_STABILITY := 0.01

# id: [tension, label, foreshadowing dispatch line]
const PROXY_MOVES := {
	"fund_vetrenka": [0.05, "funds the Vetrenka separatists", "Rifles and money are getting across the ceasefire line into Vetrenka."],
	"sponsor_unrest": [0.04, "sponsors unrest", "Agitators paid from abroad are turning a region against the government."],
	"sabotage_supply": [0.06, "sabotages supply lines", "A rail signal box is on fire, and investigators suspect sabotage."],
	"border_incident": [0.10, "provokes a border incident", "There is an exchange of fire at a border post."],
	"information_campaign": [0.03, "runs an information campaign", "Foreign-made stories are flooding the papers and the airwaves."],
}

# id: [tension delta, approval delta, Foreign Affairs workload, label]
const RESPONSES := {
	"de_escalate": [-0.08, -0.01, 0.05, "De-escalate"],
	"respond_in_kind": [0.06, 0.01, 0.05, "Respond in kind"],
	"internationalise": [-0.05, 0.0, 0.10, "Internationalise"],
	"ignore": [0.02, 0.0, 0.0, "Ignore"],
}

# id: [tension delta, Foreign Affairs workload, insurgency delta, label]
const CLASH_ENDINGS := {
	"talks": [-0.30, 0.15, 0.0, "Open talks"],
	"mediation": [-0.35, 0.20, 0.0, "Accept third-party mediation"],
	"ceasefire": [-0.20, 0.0, 0.03, "Declare a ceasefire"],
}
const CLASH_LOAD := 0.10


static func _meta(state: GameState) -> Dictionary:
	if not (state.campaign_meta.get("escalation") is Dictionary):
		state.campaign_meta["escalation"] = {"tension": 0.0, "incident": null, "clash": false, "fed_turn": -1}
	return state.campaign_meta["escalation"]


static func tension(state: GameState) -> float:
	return float(state.campaign_meta.get("escalation", {}).get("tension", 0.0))


static func rung(value: float) -> String:
	if value >= CLASH: return "clash"
	if value >= CRISIS: return "crisis"
	if value >= ROUTINE: return "routine"
	return "calm"


static func _shift(state: GameState, amount: float) -> void:
	var meta := _meta(state)
	meta["tension"] = clampf(float(meta["tension"]) + amount, 0.0, 1.0)


## Called by WorldSim when a rival's hostile plan lands on the player.
static func on_hostile(state: GameState, actor: Country, shielded: bool, notes: Array[String]) -> String:
	# Rotate through the repertoire rather than draw from state.rng: the hostile
	# plan itself was the trigger, and an extra draw would shift every later event.
	var ids: Array = PROXY_MOVES.keys()
	ids.sort()
	var meta := _meta(state)
	var count := int(meta.get("moves", 0))
	var move := String(ids[count % ids.size()])
	meta["moves"] = count + 1
	var row: Array = PROXY_MOVES[move]
	# Below the routine rung a move is posturing: it feeds tension but does no
	# concrete harm, so a quiet relationship plays exactly as it did before the ladder.
	if tension(state) >= ROUTINE:
		_apply_move(state, move)
	_shift(state, float(row[0]) * (DETERRENCE if shielded else 1.0))
	meta["fed_turn"] = state.turn
	if meta["incident"] == null:
		meta["incident"] = {"actor": actor.id, "actor_name": actor.name, "move": move, "turn": state.turn}
	notes.append("INCIDENT — %s %s. %s" % [actor.name, row[1], row[2]])
	return move


static func _apply_move(state: GameState, move: String) -> void:
	match move:
		"fund_vetrenka":
			state.insurgency_pressure = clampf(state.insurgency_pressure + 0.04, 0.0, 1.0)
		"sponsor_unrest":
			var worst: RegionState = null
			for id in state.regions:
				var r: RegionState = state.regions[id]
				if r.control != "separatist" and (worst == null or r.pressure > worst.pressure):
					worst = r
			if worst != null:
				worst.pressure = clampf(worst.pressure + 0.06, 0.0, 1.0)
		"sabotage_supply":
			state.country.economy.growth_rate -= 0.002
		"information_campaign":
			# Aimed at whoever governs; an opposition leader is not its target.
			if state.player.in_government:
				state.player.approval = clampf(state.player.approval - 0.015, 0.0, 1.0)
			else:
				state.stability_value = maxf(0.0, state.stability_value - 0.01)


static func respond(state: GameState, response: String) -> Dictionary:
	var meta := _meta(state)
	if meta["incident"] == null:
		return {"ok": false, "error": "There is no open incident."}
	if not RESPONSES.has(response):
		return {"ok": false, "error": "Unknown response."}
	var row: Array = RESPONSES[response]
	_commit(state, float(row[2]))
	state.player.approval = clampf(state.player.approval + float(row[1]), 0.0, 1.0)
	_shift(state, float(row[0]))
	if response == "respond_in_kind":
		DiplomacySim.shift(state, String(meta["incident"]["actor"]), -0.05)
	meta["incident"] = null
	return {"ok": true, "message": "%s: tension now %d%%." % [row[3], roundi(tension(state) * 100.0)]}


## A crisis is answered or it is not; the answer loads the ministry, and never refuses.
static func _commit(state: GameState, added: float) -> void:
	if added > 0.0:
		MinistryGate.commit(state, EventsSim.FOREIGN_PORTFOLIO, added, EventsSim.ANSWER_MONTHS)


static func end_clash(state: GameState, path: String) -> Dictionary:
	var meta := _meta(state)
	if not bool(meta["clash"]):
		return {"ok": false, "error": "There is no armed clash to end."}
	if not CLASH_ENDINGS.has(path):
		return {"ok": false, "error": "Unknown way to end the clash."}
	var row: Array = CLASH_ENDINGS[path]
	_commit(state, float(row[1]))
	state.insurgency_pressure = clampf(state.insurgency_pressure + float(row[2]), 0.0, 1.0)
	_shift(state, float(row[0]))
	meta["clash"] = false
	return {"ok": true, "message": "%s: the guns fall silent." % row[3]}


static func monthly(state: GameState) -> Array[String]:
	var notes: Array[String] = []
	if not (state.campaign_meta.get("escalation") is Dictionary):
		return notes
	var meta := _meta(state)
	var incident: Variant = meta["incident"]
	if incident is Dictionary and state.turn - int(incident["turn"]) >= INCIDENT_MONTHS:
		_shift(state, float(RESPONSES["ignore"][0]))
		meta["incident"] = null
		notes.append("Nobody answers the %s incident, and tension rises." % String(incident["actor_name"]))
	if int(meta["fed_turn"]) < state.turn - 1 and not bool(meta["clash"]):
		_shift(state, -DECAY)
	var value := tension(state)
	if bool(meta["clash"]):
		state.stability_value = maxf(0.0, state.stability_value - CLASH_MONTHLY_STABILITY)
	elif value >= CLASH:
		meta["clash"] = true
		state.stability_value = maxf(0.0, state.stability_value - 0.06)
		state.player.approval = clampf(state.player.approval - 0.04, 0.0, 1.0)
		state.country.economy.growth_rate -= 0.004
		_commit(state, CLASH_LOAD)
		notes.append("ARMED CLASH — fighting has broken out on the border, and it will take talks, mediation or a ceasefire to end it.")
	elif value >= CRISIS:
		state.stability_value = maxf(0.0, state.stability_value - CRISIS_STABILITY)
		state.country.economy.public_debt_pct += CRISIS_DEBT
		notes.append("CRISIS — the army stays mobilised (tension %d%%)." % roundi(value * 100.0))
	return notes


## Snapshot contract: {tension, rung, incident: null|{actor, actor_name, move, turn},
## clash, responses: [{id, label, tension, currency: "ministry", portfolio, added_load}], clash_endings: [same]}.
static func read_model(state: GameState) -> Dictionary:
	var meta: Dictionary = state.campaign_meta.get("escalation", {})
	var responses: Array = []
	for id in RESPONSES:
		responses.append({"id": id, "label": RESPONSES[id][3], "currency": "ministry", "portfolio": EventsSim.FOREIGN_PORTFOLIO,
			"added_load": RESPONSES[id][2], "tension": RESPONSES[id][0]})
	var endings: Array = []
	for id in CLASH_ENDINGS:
		endings.append({"id": id, "label": CLASH_ENDINGS[id][3], "currency": "ministry", "portfolio": EventsSim.FOREIGN_PORTFOLIO,
			"added_load": CLASH_ENDINGS[id][1], "tension": CLASH_ENDINGS[id][0]})
	var value := float(meta.get("tension", 0.0))
	var incident: Variant = meta.get("incident")
	return {"tension": value, "rung": rung(value), "incident": incident.duplicate() if incident is Dictionary else null,
		"clash": bool(meta.get("clash", false)), "responses": responses, "clash_endings": endings}
