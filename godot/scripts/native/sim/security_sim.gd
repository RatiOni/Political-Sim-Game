class_name SecuritySim
extends RefCounted

const State = preload("res://scripts/native/state/security_state.gd")
const TERMINAL := ["settled", "talks_failed", "retaken", "routed", "partitioned", "partitioned_contested"]
const CIVILIAN := ["settled", "retaken"]
## Costs are annual M, as in the existing budget_expenditure modifier contract.
## Four to six effective months make a real commitment; three failed reports or
## ten calendar months end it. No amount of waiting can produce a free victory.
const SPECS := {
	"talks": {"label": "Renew mediated talks", "portfolio": "Foreign Affairs", "load": 0.20, "months": 4.0, "share": 0.002},
	"isolate": {"label": "Seek diplomatic isolation", "portfolio": "Foreign Affairs", "load": 0.25, "months": 4.0, "share": 0.003},
	"campaign": {"label": "Prepare a limited campaign", "portfolio": "Defense", "load": 0.35, "months": 6.0, "share": 0.012},
	"stabilise": {"label": "Stabilise the region", "portfolio": "Interior", "load": 0.25, "months": 5.0, "share": 0.006},
	"reconstruct": {"label": "Rebuild civilian services", "portfolio": "Economy", "load": 0.25, "months": 5.0, "share": 0.008},
	"returns": {"label": "Support displaced families", "portfolio": "Justice", "load": 0.20, "months": 4.0, "share": 0.005},
}
const LAUNCH_READINESS := 0.55
const MAX_MONTHS := 10
const MAX_STALLS := 3
const OCCUPATION_SOURCE := "security:occupation"
## A campaign fought below this strength is routed (see campaign_strength).
const ROUT_THRESHOLD := 0.45
const ROUT_READINESS_LOSS := 0.25
## Retry bound: a routed army waits ROUT_COOLDOWN_MONTHS before another
## offensive, and after MAX_ROUTS routs no offensive is attempted again.
const ROUT_COOLDOWN_MONTHS := 12
const MAX_ROUTS := 2
const ROUTS_KEY := "vetrenka_routs"
const LAST_ROUT_KEY := "vetrenka_last_rout_turn"
## The turn the desk last changed the status: it writes no history row, and the
## office dates its frontier map by this.
const DESK_TURN_KEY := "vetrenka_desk_turn"

static func ensure(state: GameState) -> State:
	if state.security == null:
		state.security = State.new()
	return state.security as State

static func status(state: GameState) -> String:
	return String(state.campaign_meta.get("vetrenka_status", ""))

## Pending situations, delayed event rows and dated follow-ups are checked,
## including an arrival not yet shown to the player. Never expose their IDs.
static func legacy_pending(state: GameState) -> bool:
	for situation in state.pending_situations:
		if situation.event_id.begins_with("vetrenka_"):
			return true
	for row in state.scheduled_events:
		if _legacy_row(row):
			return true
	for row in state.campaign_meta.get(Agenda.KEY, []):
		if row is Dictionary and String(row.get("kind", "")) in ["follow_up", "situation_arrives"] \
			and _legacy_row(row.get("data", {})):
			return true
	return false

static func _legacy_row(row: Variant) -> bool:
	if not (row is Dictionary):
		return false
	return String(row.get("event_id", row.get("id", ""))).begins_with("vetrenka_")

static func workload(state: GameState, portfolio: String) -> float:
	if state.security == null:
		return 0.0
	var op: State.Operation = state.security.operation
	return float(SPECS[op.kind].load) if op != null and String(SPECS[op.kind].portfolio) == portfolio else 0.0

static func funding_ratio(state: GameState, portfolio: String) -> float:
	var ministry: MinistryState = state.ministries.get(portfolio)
	if ministry == null or ministry.baseline_funding <= 0.0:
		return 0.0
	return clampf(MinistriesSim.portfolio_funding(state, portfolio) / ministry.baseline_funding, 0.0, 3.0)

static func readiness_target(state: GameState) -> float:
	var quality := 0.30
	for minister in state.ministers:
		if minister.portfolio == "Defense":
			quality = minister.implementation_quality()
			break
	return clampf(0.75 * minf(1.4, funding_ratio(state, "Defense")) * (0.65 + 0.35 * quality), 0.0, 0.95)

static func mediator(state: GameState) -> String:
	var best := ""
	var highest := -2.0
	for country in state.world:
		if country.id == state.country.id or country.id == "krasova" \
			or String(country.agenda.get("backs", "")) == "vetrenka":
			continue
		var relation: Country.BilateralRelation = state.country.relations.get(country.id)
		if relation != null and relation.score > highest:
			highest = relation.score
			best = country.id
	return best

static func trust(state: GameState, country_id: String) -> float:
	var relation: Country.BilateralRelation = state.country.relations.get(country_id)
	return relation.score if relation != null else -1.0

static func reason_for(state: GameState, kind: String) -> String:
	if state == null or state.player == null or state.country == null:
		return "No campaign is active."
	if kind != "cancel" and not SPECS.has(kind):
		return "Unknown security operation."
	if not state.player.in_government:
		return "Only the government can direct this operation."
	if state.country.id != "ardenia":
		return "This dossier concerns Ardenia."
	var s: State = state.security
	if kind == "cancel":
		return "No operation is running." if s == null or s.operation == null else ""
	if legacy_pending(state):
		return "The current Vetrenka decision must report back first."
	if status(state) not in TERMINAL:
		return "The original Vetrenka negotiations are still open."
	if s != null and s.operation != null:
		return "An operation is already running. Finish or cancel it first."
	if kind in ["stabilise", "reconstruct", "returns"] and status(state) not in CIVILIAN:
		return "Work inside Vetrenka needs a settlement or state control."
	if kind in ["isolate", "campaign"] and status(state) in CIVILIAN:
		return "The region now needs civilian security and reconstruction."
	if kind == "campaign" and routs(state) >= MAX_ROUTS:
		return "The army has been routed %d times and will not attempt another offensive." % MAX_ROUTS
	if kind == "campaign" and routs(state) > 0 \
			and state.turn - int(state.campaign_meta.get(LAST_ROUT_KEY, -ROUT_COOLDOWN_MONTHS)) < ROUT_COOLDOWN_MONTHS:
		return "The army is regrouping after its rout, and another offensive is possible %d months after the rout." % ROUT_COOLDOWN_MONTHS
	if kind == "campaign" and (s == null or s.readiness < LAUNCH_READINESS):
		return "First build army readiness up to %d%% with real Defence funding." % roundi(LAUNCH_READINESS * 100.0)
	if kind in ["talks", "isolate"]:
		var partner := mediator(state)
		if partner == "" or trust(state, partner) < -0.20:
			return "No mediator trusts you enough yet, so improve foreign relations first."
	return ""

static func _observe_aftermath(state: GameState, s: State) -> void:
	var now := status(state)
	if now not in TERMINAL or now == s.aftermath_status:
		return
	# Once per new terminal status: loading a mid-operation save cannot reapply it.
	s.aftermath_status = now
	if now in ["retaken", "routed"]:
		s.civilian_hardship = maxf(s.civilian_hardship, 0.40 if now == "retaken" else 0.48)
		s.displaced = maxf(s.displaced, 0.45 if now == "retaken" else 0.55)
	elif now == "settled":
		s.civilian_hardship = maxf(s.civilian_hardship, 0.18)
		s.displaced = maxf(s.displaced, 0.22)

static func _fiscal_base(state: GameState) -> float:
	return maxf(1.0, state.active_budget.expenditure() if state.active_budget != null else state.country.economy.structural_expenditure)

static func _set_cost(state: GameState, source: String, annual: float, label: String) -> void:
	for modifier in state.modifiers:
		if modifier.source_id == source:
			modifier.magnitude = annual
			return
	if annual <= 0.0:
		return
	var modifier := Modifier.new()
	modifier.id = source
	modifier.source_id = source
	modifier.source = label
	modifier.target = "budget_expenditure"
	modifier.magnitude = annual
	modifier.institutional = false
	state.modifiers.append(modifier)

static func remove_cost(state: GameState, source: String) -> void:
	for i in range(state.modifiers.size() - 1, -1, -1):
		if state.modifiers[i].source_id == source:
			state.modifiers.remove_at(i)

static func _occupation_cost(state: GameState, s: State) -> void:
	var region: RegionState = state.regions.get("vetrenka")
	var occupied := status(state) == "retaken" and region != null \
		and (region.pressure > 0.28 or s.displaced > 0.15)
	if occupied:
		_set_cost(state, OCCUPATION_SOURCE, _fiscal_base(state) * 0.004, "Vetrenka occupation and civilian protection")
	else:
		remove_cost(state, OCCUPATION_SOURCE)

static func report(state: GameState, kind: String, outcome: String, text: String) -> void:
	var s := ensure(state)
	s.reports.append({"turn": state.turn, "date": "%d %s %d" % [state.day, Agenda.MONTHS[state.month - 1], state.year],
		"kind": kind, "outcome": outcome, "text": text})
	while s.reports.size() > State.MAX_REPORTS:
		s.reports.pop_front()
	state.monthly_digest.append(text)

## Return the reports generated by this close. The main monthly digest is
## reconstructed later, so the caller must append these notes to it.
static func monthly(state: GameState) -> Array[String]:
	var first := state.monthly_digest.size()
	_monthly_step(state)
	var notes: Array[String] = []
	for i in range(first, state.monthly_digest.size()):
		notes.append(state.monthly_digest[i])
	return notes

static func _monthly_step(state: GameState) -> void:
	var s := ensure(state)
	if state.country.id != "ardenia" or s.last_monthly_turn == state.turn:
		return
	s.last_monthly_turn = state.turn
	_observe_aftermath(state, s)
	var target := readiness_target(state)
	# Equipment, training and maintenance change slowly even when funds arrive.
	s.readiness = clampf(s.readiness + clampf((target - s.readiness) * 0.16, -0.10, 0.06), 0.0, 0.95)
	_occupation_cost(state, s)
	if s.operation == null:
		return
	var op := s.operation
	if not state.player.in_government:
		_finish(state, "cancelled", "The new government ends your Vetrenka operation, and its running cost stops with it.")
		return
	if legacy_pending(state) or status(state) != op.origin_status:
		_finish(state, "cancelled", "A new Vetrenka decision replaces the operation, so its running cost stops.")
		return
	if op.kind == "campaign" and campaign_strength(state) < ROUT_THRESHOLD:
		_rout(state)
		return
	var spec: Dictionary = SPECS[op.kind]
	var portfolio := String(spec.portfolio)
	var funding := funding_ratio(state, portfolio)
	var delivered := float(MinistriesSim.preview(state, portfolio).delivery)
	var pace := minf(1.25, funding) * delivered
	if op.kind == "campaign":
		pace *= s.readiness / 0.70
	elif op.kind in ["talks", "isolate"]:
		pace *= clampf(0.75 + trust(state, op.mediator_id) * 0.25 + s.diplomatic_leverage * 0.30, 0.30, 1.25)
	op.ticks += 1
	op.funding_sum += funding
	if pace < 0.35:
		op.stalled += 1
	else:
		op.stalled = 0
		op.progress += minf(1.25, pace)
	if op.kind == "campaign":
		# These costs arrive while fighting, including a failed or cancelled war.
		s.civilian_hardship = minf(1.0, s.civilian_hardship + 0.025)
		s.displaced = minf(1.0, s.displaced + 0.020)
		s.readiness = maxf(0.0, s.readiness - 0.010)
		state.insurgency_pressure = minf(1.0, state.insurgency_pressure + 0.008)
	var progress_line := "%s: %.1f of %.0f effective months, %d%% actual funding. %s" % [
		spec.label, op.progress, spec.months, roundi(funding * 100.0),
		"Work has stalled." if pace < 0.35 else "Work continues."]
	if op.progress >= float(spec.months):
		_succeed(state)
	elif op.stalled >= MAX_STALLS or op.ticks >= MAX_MONTHS:
		_finish(state, "withdrawn", "%s ends after %s without reaching its objective. Funding or delivery could not keep it going, and the civilian costs remain." % [spec.label, OptionPreview.months(op.ticks)])
	else:
		report(state, op.kind, "stalled" if pace < 0.35 else "progress", progress_line)

static func _succeed(state: GameState) -> void:
	var s := ensure(state)
	var op := s.operation
	var region: RegionState = state.regions.get("vetrenka")
	var line := ""
	var before := status(state)
	match op.kind:
		"talks":
			if status(state) in CIVILIAN:
				if region != null:
					region.pressure = maxf(0.05, region.pressure - 0.12)
				line = "Mediators have agreed stronger guarantees for civilians. Local pressure falls, although reconstruction and returns are still unfinished."
			else:
				Arcs.run(state, "vetrenka_settle")
				line = "Talks through a mediator have agreed autonomy under a postwar framework, but civilian services and displaced families still need help."
			DiplomacySim.shift(state, op.mediator_id, 0.04, "Vetrenka mediation delivered")
		"isolate":
			s.diplomatic_leverage = minf(1.0, s.diplomatic_leverage + 0.25)
			DiplomacySim.shift(state, "krasova", -0.08, "Vetrenka diplomatic isolation")
			line = "Foreign partners are restricting support to the separatist authorities, which gives future mediation more leverage and lowers Krasova's trust. No territory changes hands."
		"campaign":
			Arcs.run(state, "vetrenka_won")
			s.readiness = maxf(0.0, s.readiness - 0.12)
			DiplomacySim.shift(state, "krasova", -0.18, "Ardenian campaign in Vetrenka")
			DiplomacySim.shift(state, op.mediator_id, -0.06, "Civilian harm in Vetrenka")
			line = "The limited campaign has restored state control. It leaves an army occupation, civilian damage and displaced families, and the Treasury has to pay for protection and returns."
		"stabilise":
			if region != null:
				region.state_reach = minf(0.95, region.state_reach + 0.15)
				region.pressure = maxf(0.05, region.pressure - 0.18)
			state.insurgency_pressure = maxf(0.0, state.insurgency_pressure - 0.10)
			line = "Civilian police and local administration are expanding and violence is falling. Housing and getting families home still need separate work."
		"reconstruct":
			s.civilian_hardship = maxf(0.0, s.civilian_hardship - 0.25)
			if region != null:
				region.state_reach = minf(0.95, region.state_reach + 0.08)
				region.unemployment = maxf(0.02, region.unemployment - 0.015)
			line = "Clinics, utilities and housing are reopening, and civilian hardship is falling. Finishing the rebuilding does not erase the war or settle every property claim."
		"returns":
			s.displaced = maxf(0.0, s.displaced - 0.22)
			s.civilian_hardship = maxf(0.0, s.civilian_hardship - 0.07)
			if region != null:
				region.pressure = maxf(0.05, region.pressure - 0.08)
			line = "Displaced families are getting help with housing and property, so more of them can go home safely. The remaining claims are still being processed."
	_note_desk_change(state, before)
	_observe_aftermath(state, s)
	_finish(state, "completed", line)
	_occupation_cost(state, s)

## How well the army can hold a campaign this month: actual Defence funding,
## readiness, the Defence minister and the country's stability. No roll: an
## army below ROUT_THRESHOLD breaks in the first month it fights that way.
static func campaign_strength(state: GameState) -> float:
	var quality := 0.30
	for minister in state.ministers:
		if minister.portfolio == "Defense":
			quality = minister.implementation_quality()
			break
	var readiness := 0.0 if state.security == null else state.security.readiness
	return clampf(0.35 * minf(1.0, funding_ratio(state, "Defense")) + 0.35 * readiness
		+ 0.15 * quality + 0.15 * clampf(state.stability_value, 0.0, 1.0), 0.0, 1.0)

static func routs(state: GameState) -> int:
	return int(state.campaign_meta.get(ROUTS_KEY, 0))

static func _note_desk_change(state: GameState, before: String) -> void:
	if status(state) != before:
		state.campaign_meta[DESK_TURN_KEY] = state.turn

static func _rout(state: GameState) -> void:
	var s := ensure(state)
	state.campaign_meta[ROUTS_KEY] = routs(state) + 1
	state.campaign_meta[LAST_ROUT_KEY] = state.turn
	var stability := state.stability_value
	var before := status(state)
	Arcs.run(state, "vetrenka_lost")
	_note_desk_change(state, before)
	s.readiness = maxf(0.0, s.readiness - ROUT_READINESS_LOSS)
	DiplomacySim.shift(state, "krasova", -0.06, "Failed Ardenian offensive in Vetrenka")
	_observe_aftermath(state, s)
	_finish(state, "routed", "The Vetrenka offensive has been routed. The army has lost ground and %d points of readiness, and stability is down %d points." % [
		roundi(ROUT_READINESS_LOSS * 100.0), roundi((stability - state.stability_value) * 100.0)])

static func _finish(state: GameState, outcome: String, line: String) -> void:
	var s := ensure(state)
	var op := s.operation
	if op == null:
		return
	# The operation ran during this month. Its final operating expenditure must
	# remain in the books through EconomySim.update; after_economy clears it.
	s.operation = null
	report(state, op.kind, outcome, line)

## A change of government ends a running operation at once: cost and workload
## stop now, not at the next close. Civilian costs already incurred remain.
static func end_with_government(state: GameState) -> void:
	var s: State = state.security
	if s == null or s.operation == null:
		return
	remove_cost(state, s.operation.id)
	_finish(state, "cancelled", "With the change of government your Vetrenka operation ends, along with its running cost.")

## Called once the monthly economic accounts have been calculated. Explicit
## player cancellations still call remove_cost immediately between closes.
static func after_economy(state: GameState) -> void:
	var active := "" if state.security == null or state.security.operation == null else state.security.operation.id
	for i in range(state.modifiers.size() - 1, -1, -1):
		var source: String = state.modifiers[i].source_id
		if source.begins_with("security:operation:") and source != active:
			state.modifiers.remove_at(i)

static func read_model(state: GameState) -> Dictionary:
	if state == null or state.country == null:
		return {}
	# Read-only: old saves and daily snapshots must not acquire progress or costs.
	var s: State = state.security
	var readiness := s.readiness if s != null else 0.30
	var pending := legacy_pending(state)
	var options: Array[Dictionary] = []
	for kind in SPECS:
		var spec: Dictionary = SPECS[kind]
		var reason := reason_for(state, kind)
		options.append({"kind": kind, "label": spec.label, "enabled": reason == "", "reason": reason,
			"portfolio": spec.portfolio, "load": spec.load, "months": spec.months,
			"annual_cost": _fiscal_base(state) * float(spec.share), "effects_preview": _effects(state, kind)})
	var operation := {}
	if s != null and s.operation != null:
		var op := s.operation
		var spec: Dictionary = SPECS[op.kind]
		operation = op.to_dict()
		operation.merge({"label": spec.label, "months": spec.months, "maximum_months": MAX_MONTHS,
			"portfolio": spec.portfolio, "load": spec.load,
			"actual_funding_ratio": funding_ratio(state, String(spec.portfolio)),
			"next_report": "1 %s %d" % [Agenda.MONTHS[state.month % 12], state.year + (1 if state.month == 12 else 0)]})
	var region: RegionState = state.regions.get("vetrenka")
	return {"readiness": readiness, "readiness_target": readiness_target(state),
		"cancel_enabled": reason_for(state, "cancel") == "", "cancel_reason": reason_for(state, "cancel"),
		"actual_funding_ratio": funding_ratio(state, "Defense"), "launch_readiness": LAUNCH_READINESS,
		"status": status(state), "legacy_pending": pending,
		"note": "The current Vetrenka decision has not reported back, so its result is not known yet." if pending else
			"Real Defence spending and leadership build readiness over several months. An operation ends after three stalled reports or ten months, and cancelling it does not take away the civilian costs.",
		"civilian_hardship": 0.0 if s == null else s.civilian_hardship,
		"displaced": 0.0 if s == null else s.displaced,
		"diplomatic_leverage": 0.0 if s == null else s.diplomatic_leverage,
		"occupation_annual_cost": _fiscal_base(state) * 0.004 if status(state) == "retaken" and region != null \
			and (region.pressure > 0.28 or (s != null and s.displaced > 0.15)) else 0.0,
		"operation": operation, "options": options,
		"reports": [] if s == null else s.reports.duplicate(true)}

static func _effects(state: GameState, kind: String) -> Array:
	var spec: Dictionary = SPECS[kind]
	var effects := [{"text": "%s workload +%.2f until completion or cancellation" % [spec.portfolio, spec.load], "tone": -1},
		{"text": "Treasury: %.1f M a year (%.1f M monthly) while running" % [_fiscal_base(state) * float(spec.share), _fiscal_base(state) * float(spec.share) / 12.0], "tone": -1},
		{"text": "Needs %.0f effective funded months and stops by month %d" % [spec.months, MAX_MONTHS], "tone": 0}]
	match kind:
		"campaign":
			effects.append({"text": "Military control means an occupation, and hardship and displacement rise in every month of fighting. Krasova trust -0.18 on victory, mediator trust -0.06.", "tone": -1})
			effects.append({"text": "Strength is now %d%%, and below %d%% the army is routed, which costs readiness and stability." % [
				roundi(campaign_strength(state) * 100.0), roundi(ROUT_THRESHOLD * 100.0)], "tone": -1})
		"talks", "isolate":
			effects.append({"text": "Runs on mediator trust and Foreign Affairs delivery and costs no political or diplomatic points. Mediation trust -0.015 at commitment, isolation -0.030.", "tone": 0})
		"stabilise": effects.append({"text": "State reach +0.15, local pressure -0.18, insurgency -0.10 on completion", "tone": 1})
		"reconstruct": effects.append({"text": "Civilian hardship -0.25, state reach +0.08, local unemployment -1.5 points on completion", "tone": 1})
		"returns": effects.append({"text": "Displacement -0.22, hardship -0.07, local pressure -0.08 on completion", "tone": 1})
	return effects
