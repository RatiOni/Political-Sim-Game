extends Node


signal state_changed(snapshot: Dictionary)
signal fatal_error(message: String)

const _MONTH_NAMES := ["Jan", "Feb", "Mar", "Apr", "May", "Jun",
	"Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

const SaveStoreScript = preload("res://scripts/native/state/save_store.gd")
const BudgetSimScript = preload("res://scripts/native/sim/budget_sim.gd")
const PoliticalCapitalScript = preload("res://scripts/native/sim/political_capital.gd")
const MinistriesSimScript = preload("res://scripts/native/sim/ministries_sim.gd")
const EconomySimScript = preload("res://scripts/native/sim/economy_sim.gd")
const RegionsSimScript = preload("res://scripts/native/sim/regions_sim.gd")
const HouseholdsSimScript = preload("res://scripts/native/sim/households_sim.gd")
const StabilitySimScript = preload("res://scripts/native/sim/stability_sim.gd")
const MonthlyDigestScript = preload("res://scripts/native/presentation/monthly_digest.gd")
const RegionalProgramActionsScript = preload("res://scripts/native/actions/regional_program_actions.gd")
const BudgetActionsScript = preload("res://scripts/native/actions/budget_actions.gd")
const LawActionsScript = preload("res://scripts/native/actions/law_actions.gd")
const CabinetActionsScript = preload("res://scripts/native/actions/cabinet_actions.gd")

var _state: GameState = null
var _busy := false
## The frame _busy was set on. Every operation is synchronous, so a latch from an
## earlier frame was left by a script error mid-operation and is stale (review S2).
var _busy_frame := -1
var _last_snapshot: Dictionary = {}
## The Parliament moment turns this on: a close vote then waits for it (not saved).
var hold_divisions := false


func _ready() -> void:
	pass


func _set_busy() -> void:
	_busy = true
	_busy_frame = Engine.get_process_frames()


func _is_busy() -> bool:
	return _busy and _busy_frame == Engine.get_process_frames()


func new_campaign(config: Dictionary) -> Dictionary:
	if _is_busy():
		return {"ok": false, "error": "another NativeGame operation is already in flight"}
	_set_busy()
	var result := _do_new_campaign(config)
	if result.get("ok", false):
		state_changed.emit(result.get("snapshot", {}))
	elif _state == null:
		fatal_error.emit(str(result.get("error", "Unknown error")))
	_busy = false
	return result


## One day. `why` names what stopped the clock, for the message settings: "vote" (your bill was
## voted), "situation" (a major one arrived), "incident" (a border incident or clash opened),
## "state" (close_stop: election, forced confidence vote, civil war). "world" is added whenever a
## foreign or power line reached the wire that day, stop or not.
func advance_day() -> Dictionary:
	if _is_busy():
		return {"ok": false, "error": "another NativeGame operation is already in flight"}
	if _state == null:
		return {"ok": false, "error": "no campaign is active"}
	if not _state.domestic.pending_formation.is_empty():
		var held: Array[String] = ["state"]  # an election still waits for its government
		return {"ok": false, "error": "Choose a government, or opposition, before you carry on.", "stop": true,
			"why": held}
	_set_busy()
	var heard := Agenda.world_lines(_state).size()
	var month_rolled := Calendar.advance_day(_state)
	if month_rolled:
		close_month(_state)
		heard = 0  # the close empties the wire before it writes to it
	var beats := {"ran": false, "stop": false, "situation_arrived": false}
	if _state.domestic.pending_formation.is_empty():
		beats = run_beats(_state, hold_divisions)
	# An ordinary day changes only the date: reuse every other section of the
	# last full snapshot instead of rebuilding it (a rebuild costs ~10-15 ms,
	# one dropped frame per day). Only `date` reads state.day / day_index, and,
	# while a situation is open, the four sections that count its days down
	# (review S11): those are rebuilt, the rest is reused.
	var snap: Dictionary
	if not month_rolled and not bool(beats["ran"]) and not _last_snapshot.is_empty():
		snap = _last_snapshot.duplicate()
		_refresh_day(snap, _state, bool(beats.get("world_moved", false)))
		_last_snapshot = snap
	else:
		snap = snapshot()
	state_changed.emit(snap)
	_busy = false
	var result := {"ok": true, "snapshot": snap, "month_rolled": month_rolled}
	result.merge(beats)
	var why: Array[String] = []
	why.assign(beats.get("why", []))
	if month_rolled and bool(_state.campaign_meta.get("close_stop", false)):
		result["stop"] = true
		why.append("state")
	if Agenda.world_lines(_state).size() > heard:
		why.append("world")
	result["why"] = why
	return result


## Everything due today, in the agenda's order. Later tasks add kinds here.
## `hold`: a close law vote waits for the Division instead of being held.
static func run_beats(state: GameState, hold := false) -> Dictionary:
	var out := {"ran": false, "stop": false, "situation_arrived": false, "world_moved": false}
	for line in EventsSim.lapse_due(state):
		Agenda.note(state, line)
		out["ran"] = true
	for beat in Agenda.take_due(state):
		_run_beat(state, beat, out, hold)
	if bool(out["ran"]) and state.campaign_meta.has("touches_base"):
		state.campaign_meta["touches"] = MonthlyTouches.diff(state.campaign_meta["touches_base"],
			MonthlyTouches.capture(state), state)
	return out


## What the agenda panel reads: the next known beat (or the books closing on
## the 1st of next month), up to five upcoming beats, and this month's moves.
static func agenda_read_model(state: GameState) -> Dictionary:
	var up := Agenda.upcoming(state)
	var close_index := state.day_index + Calendar.days_in_month(state.year, state.month) - state.day + 1
	# A beat dated after the 1st of next month still waits behind the close.
	var next: Dictionary = (up[0] as Dictionary).duplicate() \
		if not up.is_empty() and int(up[0]["day_index"]) <= close_index else \
		{"label": "Books close", "day_index": close_index, "date_text": Agenda.date_text(state, close_index)}
	return {"next": next, "upcoming": up,
		"moves_taken": (state.campaign_meta.get("moves_taken", []) as Array).duplicate(true)}


static func _run_beat(state: GameState, beat: Dictionary, out: Dictionary, hold := false) -> void:
	if out.has("held"):
		DivisionSim.requeue(state, beat)  # waits behind the held vote, in the same order
		return
	var data: Dictionary = beat["data"]
	if not String(beat["kind"]) in ["foreign_acts", "power_moves"]:
		out["ran"] = true
	else:
		# A world beat that says nothing can still change plans, relations or spheres.
		out["world_moved"] = true
	match String(beat["kind"]):
		"bill_verdicts":
			if state.pending_law != null and state.pending_law.id == String(data.get("bill_id", "")):
				out.merge(LawActionsScript.beat_verdicts(state), true)
		"bill_vote":
			if state.pending_law != null and state.pending_law.id == String(data.get("bill_id", "")):
				if hold and DivisionSim.is_close(state):
					DivisionSim.requeue(state, beat)
					out["held"] = true
				else:
					out.merge(LawActionsScript.beat_vote(state), true)
				_halt(out, true, "vote")
		"government_vote":
			var bill := state.opposition.government_bill
			if bill != null and bill.id == String(data.get("bill_id", "")):
				if hold and DivisionSim.is_close(state):
					DivisionSim.requeue(state, beat)
					out["held"] = true
					_halt(out, true, "vote")  # only a held one stops the clock
				else:
					# Not out["vote"]: the app announces that as your own bill.
					out["government_vote"] = OppositionSim.divide_today(state)
		"move_reports":
			Agenda.note(state, MonthlyMoves.report(state, data))
		"situation_arrives", "follow_up":
			var arrived := EventsSim.arrive_beat(state, data)
			if String(arrived["line"]) != "":
				Agenda.note(state, String(arrived["line"]))
				out["situation_arrived"] = true
				_halt(out, bool(arrived["major"]), "situation")
		"foreign_acts":
			# A day whose countries change nothing visible keeps the cached snapshot.
			var owed := answer_owed(state)
			var acted := WorldSim.act(state, int(data.get("index", -1)))
			for line in acted["lines"]:
				Agenda.note(state, String(line))
				Agenda.note_world(state, String(line))
			var spoke := not (acted["lines"] as Array).is_empty()
			out["ran"] = bool(out["ran"]) or spoke or bool(acted["against_player"])
			_halt(out, opens_answer(owed, answer_owed(state)), "incident")
		"power_moves":
			var owed := answer_owed(state)
			var moved := PowerSim.act(state, String(data.get("power", "")))
			for line in moved["lines"]:
				Agenda.note(state, String(line))
				Agenda.note_world(state, String(line))
			out["ran"] = bool(out["ran"]) or not (moved["lines"] as Array).is_empty()
			_halt(out, opens_answer(owed, answer_owed(state)), "incident")
		"poll":
			var line := String(data.get("line", ""))
			if line != "":
				Agenda.note(state, line)


## Stops the clock when `halts`, and records why for the message settings.
static func _halt(out: Dictionary, halts: bool, tag: String) -> void:
	if not halts:
		return
	out["stop"] = true
	var why: Array = out.get_or_add("why", [])
	if not why.has(tag):
		why.append(tag)


## Urgent = something now owes the player an answer, as the Alerts desk lists
## it: a major situation arriving, the own bill's vote, an election, a forced
## confidence vote, a civil war starting or ending (close_stop), or a world or
## power act that opens a border incident or an armed clash. A line that only
## condemns, pressures, sanctions or destabilises Ardenia puts nothing on the
## desk to answer: it is news and does not stop (PowerSim's "stop" flag still
## marks such a blow, but the clock no longer reads it).
static func answer_owed(state: GameState) -> Dictionary:
	var meta: Dictionary = state.campaign_meta.get("escalation", {})
	var incident: Variant = meta.get("incident")
	return {"incident": incident.duplicate() if incident is Dictionary else null, "clash": bool(meta.get("clash", false))}


static func opens_answer(before: Dictionary, after: Dictionary) -> bool:
	return (bool(after["clash"]) and not bool(before["clash"])) \
		or (after["incident"] != null and after["incident"] != before["incident"])


## A close reached without living through the days (tests, probes) still votes on the
## government's bill, lets last month's countries act and its poll report, so stale
## beats never pile up. In play every such beat has already run by the 28th, so this is a no-op.
static func _flush_month_beats(state: GameState) -> void:
	var kinds := ["government_vote", "foreign_acts", "power_moves", "poll"]
	var stale := Agenda._beats(state).filter(func(b): return String(b["kind"]) in kinds)
	for kind: String in kinds:
		Agenda.cancel(state, kind)
	stale.sort_custom(Agenda._before)
	var out := {"ran": false, "stop": false, "situation_arrived": false}
	for beat in stale:
		_run_beat(state, beat, out)


## Which world line last named each country, so a later change to that
## relation links back to the story (Relevance: a world item never climbs).
static func _note_world_mentions(state: GameState) -> void:
	var ids: Dictionary = state.campaign_meta.get("world_ids", {})
	for line in Relevance.world_lines(state):
		for c in state.world:
			if c.id != state.country.id and String(line).contains(c.name):
				ids[c.id] = Relevance.world_id(String(line))
	state.campaign_meta["world_ids"] = ids


static func next_month(state: GameState) -> void:
	if state.domestic != null and not state.domestic.pending_formation.is_empty():
		return
	while not Calendar.advance_day(state):
		run_beats(state)
	close_month(state)
	if state.domestic == null or state.domestic.pending_formation.is_empty():
		run_beats(state)


## Per-phase timing for tools/close_month_timing.gd (review S11). Off in play: one
## bool test per phase.
static var timing_on := false
static var timing: Dictionary = {}


static func _lap(phase: String, started: int) -> int:
	if not timing_on:
		return 0
	var now := Time.get_ticks_usec()
	timing[phase] = int(timing.get(phase, 0)) + (now - started)
	return now


static func close_month(state: GameState) -> void:
	var t := Time.get_ticks_usec() if timing_on else 0
	var before: Dictionary = MonthlyDigestScript.capture(state)
	t = _lap("capture_before", t)
	var touches_before := MonthlyTouches.capture(state)
	state.turn += 1
	Agenda.reset_month(state)
	_flush_month_beats(state)
	WorldSim.schedule_acts(state)
	PowerSim.schedule(state)
	BudgetSimScript.process_fiscal_year(state)
	PoliticalCapitalScript.regenerate(state)
	t = _lap("schedule_budget_capital", t)
	MinisterTasks.monthly(state)
	MinistriesSimScript.simulate(state)
	t = _lap("ministries", t)
	PolicyConsequences.monthly(state)
	t = _lap("policy", t)
	var security_notes := SecuritySim.monthly(state)
	t = _lap("security", t)
	DiplomacySim.monthly(state)
	var foreign_notes := ForeignSim.monthly(state)
	var world_notes := WorldSim.monthly(state)
	world_notes.append_array(foreign_notes)
	world_notes.append_array(OppositionSim.monthly(state))
	world_notes.append_array(EscalationSim.monthly(state))
	t = _lap("world_foreign_opposition", t)
	EconomySimScript.update(state)
	t = _lap("economy", t)
	SecuritySim.after_economy(state)
	t = _lap("security_after_economy", t)
	RegionsSimScript.simulate(state)
	t = _lap("regions", t)
	HouseholdsSimScript.simulate(state)
	var movement_notes := MovementsSim.monthly(state)
	t = _lap("households", t)
	CabinetSim.monthly(state)
	var domestic_notes := DomesticPolitics.monthly(state)
	domestic_notes.append_array(Favours.monthly(state))
	t = _lap("cabinet_domestic", t)
	var trail_notes := Trail.monthly(state)
	t = _lap("trail", t)
	StabilitySimScript.update_approval(state)
	StabilitySimScript.update_stability(state)
	t = _lap("approval_stability", t)
	var after: Dictionary = MonthlyDigestScript.capture(state)
	t = _lap("capture_after", t)
	state.record_economic_sample()
	MonthlyMoves.note_shown(state)
	# Computed at the close (elections read it); its line lands on the 15th.
	Agenda.schedule(state, Agenda.day_of_month(state, 15), "poll", {"label": "Poll", "line": PollsSim.monthly(state)})
	t = _lap("sample_moves_poll", t)
	var election_notes := Elections.monthly(state)
	t = _lap("elections", t)
	var formation_pending := not state.domestic.pending_formation.is_empty()
	var confidence_notes: Array[String] = []
	if not formation_pending:
		confidence_notes = ConfidenceSim.monthly(state)
	formation_pending = not state.domestic.pending_formation.is_empty()
	var close_stop := not election_notes.is_empty() or not confidence_notes.is_empty()
	election_notes.append_array(confidence_notes)
	var civil_war_before := state.civil_war
	t = _lap("confidence", t)
	var crisis_notes := CrisisSim.monthly(state)
	t = _lap("crisis", t)
	# The close stops the clock only for an election, a forced confidence vote,
	# or the player's civil war starting or ending; other crisis notes run on.
	state.campaign_meta["close_stop"] = close_stop or state.civil_war != civil_war_before
	var epilogue_notes: Array[String] = []
	if not formation_pending:
		epilogue_notes = LegacySim.maybe_epilogue(state)
	epilogue_notes.append_array(ReformSim.review(state))
	Modifiers.age_all(state)
	t = _lap("epilogue_reform_modifiers", t)
	var situation_notes := EventsSim.monthly(state)
	t = _lap("events", t)
	# In order of consequence: an election, the month's own reckoning, crises and situations, then the world. The poll
	# and the countries' own acts land later, on their days.
	state.monthly_digest = election_notes
	state.monthly_digest.append_array(epilogue_notes)
	state.monthly_digest.append_array(domestic_notes)
	state.monthly_digest.append_array(movement_notes)
	state.monthly_digest.append_array(trail_notes)
	state.monthly_digest.append_array(security_notes)
	state.monthly_digest.append_array(MonthlyDigestScript.build(state, before, after))
	state.monthly_digest.append_array(crisis_notes)
	if String(state.campaign_meta.get("budget_change_note", "")) != "":
		state.monthly_digest.append(String(state.campaign_meta["budget_change_note"]))
	state.monthly_digest.append_array(situation_notes)
	state.monthly_digest.append_array(world_notes)
	t = _lap("digest", t)
	state.front_page = Press.front_page(state, before, MonthlyDigestScript.capture(state))
	t = _lap("press", t)
	_note_world_mentions(state)
	state.campaign_meta["touches"] = MonthlyTouches.diff(touches_before, MonthlyTouches.capture(state), state)
	state.campaign_meta["touches_base"] = touches_before
	t = _lap("touches", t)
	if not formation_pending:
		state.monthly_news.clear()
	# Opens anyone who arrived this month, forgets anyone who left. Changes no figure.
	CauseLedger.sync(state)
	# Bloc leaders change their tone only once loyalty is clearly past the band (L2).
	BlocLeaders.update(state)
	# The replay's monthly record (replay_record.gd). Reads only.
	ReplayRecord.record(state)


func start_regional_program(region_id: String, program_id: String) -> Dictionary:
	return _guarded(func() -> Dictionary:
		var content := ContentRepository.load_all()
		if content.has("error"):
			return {"ok": false, "error": "Could not load regional programme content: %s" % content["error"]}
		return RegionalProgramActionsScript.start(_state, region_id, program_id, content), ReactionSubject.programme(ContentRepository.load_all(), program_id))


func security_action(kind: String, args: Dictionary = {}) -> Dictionary:
	return _guarded(func() -> Dictionary:
		return SecurityActions.act(_state, kind, args), "the Vetrenka operation")


func domestic_action(kind: String, args: Dictionary = {}) -> Dictionary:
	return _guarded(func() -> Dictionary:
		var outcome := DomesticPoliticsActions.act(_state, kind, args)
		if not outcome.get("ok", false):
			outcome["error"] = outcome.get("message", "Political action refused")
		elif kind in ["coalition", "decline"]:
			_state.monthly_digest.append_array(outcome.get("notes", []))
			_state.monthly_digest.append_array(LegacySim.maybe_epilogue(_state))
			var numbers: Array = _state.front_page.get("numbers", [])
			var before: Dictionary = numbers[0] if numbers.size() == 2 else {}
			var after: Dictionary = numbers[1] if numbers.size() == 2 else {}
			_state.front_page = Press.front_page(_state, before, after)
			_state.monthly_news.clear()
			# A vote that fell on election day is held here: hand it to the screen.
			# A close one waits for the Division instead (hold_divisions).
			outcome["vote"] = run_beats(_state, hold_divisions).get("vote", {})
		return outcome, "the political agreement", kind in ["coalition", "decline"])


func set_budget_target(line_id: String, share: float) -> Dictionary:
	return _guarded(func() -> Dictionary: return BudgetActionsScript.set_target(_state, line_id, share), "the budget change")


func set_budget_lock(line_id: String, locked: bool) -> Dictionary:
	return _guarded(func() -> Dictionary: return BudgetActionsScript.set_lock(_state, line_id, locked), "the budget lock")


func preview_budget_target(line_id: String, share: float) -> Dictionary:
	if _is_busy() or _state == null:
		return {"ok": false, "error": "no campaign is available"}
	return BudgetActionsScript.preview_target(_state, line_id, share).duplicate(true)


func preview_budget_level(level: float) -> Dictionary:
	if _is_busy() or _state == null:
		return {"ok": false, "error": "no campaign is available"}
	return BudgetActionsScript.preview_level(_state, level).duplicate(true)


func set_budget_level(level: float) -> Dictionary:
	return _guarded(func() -> Dictionary: return BudgetActionsScript.set_level(_state, level), "the spending level")


func public_line(move_id: String, line: String) -> Dictionary:
	return _guarded(func() -> Dictionary: return PublicLineActions.act(_state, move_id, line), "the public line")


func start_initiative(kind: String, country_id: String, terms: String = "") -> Dictionary:
	return _guarded(func() -> Dictionary: return InitiativeSim.start(_state, kind, country_id, terms), "the foreign initiative")


func cancel_initiative(initiative_id: String) -> Dictionary:
	return _guarded(func() -> Dictionary: return InitiativeSim.cancel(_state, initiative_id), "the foreign initiative")


func resolve_situation(event_id: String, option_id: String) -> Dictionary:
	return _guarded(func() -> Dictionary: return EventActions.resolve(_state, event_id, option_id), ReactionSubject.situation(_state, event_id))


func preview_bill(bill_id: String, clause_ids: Array = []) -> Dictionary:
	if _is_busy():
		return {"ok": false, "error": "another NativeGame operation is already in flight"}
	if _state == null:
		return {"ok": false, "error": "no campaign is active"}
	return LawActionsScript.preview_bill(_state, bill_id, clause_ids).duplicate(true)


func propose_law(bill_id: String, clause_ids: Array = []) -> Dictionary:
	return _guarded(func() -> Dictionary:
		var result: Dictionary = LawActionsScript.propose(_state, bill_id, clause_ids)
		if result.get("ok", false):
			LawActionsScript.schedule(_state)
		return result, ReactionSubject.bill(bill_id, "the new bill"))


func lobby_law(faction_id: String) -> Dictionary:
	return _guarded(func() -> Dictionary: return LawActionsScript.lobby(_state, faction_id), "the lobbying effort")


func call_law_vote() -> Dictionary:
	return _guarded(func() -> Dictionary:
		var wait := LawActionsScript.vote_wait_reason(_state)
		if wait != "":
			return {"ok": false, "error": wait}
		return LawActionsScript.vote(_state), ReactionSubject.pending(_state, "the vote"))


func withdraw_law() -> Dictionary:
	return _guarded(func() -> Dictionary: return LawActionsScript.withdraw(_state), ReactionSubject.of("the withdrawal of", _state.pending_law.name if _state != null and _state.pending_law != null else "", "the withdrawn bill"))

func issue_cabinet_shortlist(portfolio: String) -> Dictionary:
	return _guarded(func() -> Dictionary: return CabinetActionsScript.issue_shortlist(_state, portfolio), "the reshuffle talk")

## `favour_wing_id`: a bloc whose favour is called in to take the change of minister (L3).
func appoint_minister(portfolio: String, candidate_id: String, favour_wing_id := "") -> Dictionary:
	return _guarded(func() -> Dictionary: return CabinetActionsScript.appoint(_state, portfolio, candidate_id, favour_wing_id), "the appointment")

## A minister's standing task (L4); "" for `task_id` clears it. `target` is a
## region, ministry or country id when the task names one.
func set_minister_task(portfolio: String, task_id: String, target := "") -> Dictionary:
	return _guarded(func() -> Dictionary: return MinisterTasks.set_task(_state, portfolio, task_id, target), MinisterTasks.text("labels", "task_reaction", "the minister's task"))
func respond_to_government_bill(response: String) -> Dictionary:
	return _guarded(func() -> Dictionary: return OppositionActions.respond(_state, response), "the opposition's answer to the bill")


func add_pledge(bill_id: String) -> Dictionary:
	return _guarded(func() -> Dictionary: return OppositionActions.add_pledge(_state, bill_id), ReactionSubject.of("the pledge on", _bill_name(bill_id), "the new pledge"))


func drop_pledge(bill_id: String) -> Dictionary:
	return _guarded(func() -> Dictionary: return OppositionActions.drop_pledge(_state, bill_id), ReactionSubject.of("the dropped pledge on", _bill_name(bill_id), "the dropped pledge"))


func campaign_on_pledge(bill_id: String) -> Dictionary:
	return _guarded(func() -> Dictionary: return OppositionActions.campaign(_state, bill_id), ReactionSubject.of("the campaign on", _bill_name(bill_id), "the campaign"))


func appoint_shadow_minister(portfolio: String) -> Dictionary:
	return _guarded(func() -> Dictionary: return OppositionActions.appoint_shadow(_state, portfolio), "the shadow appointment")


## Court a governing bloc's leader (L10).
func court_bloc(wing_id: String) -> Dictionary:
	return _guarded(func() -> Dictionary: return OppositionActions.court_bloc(_state, wing_id), "the approach to a governing bloc")


## Call a courted bloc's favour in on the "confidence" vote or the government "bill".
func call_in_courted(wing_id: String, on: String) -> Dictionary:
	return _guarded(func() -> Dictionary: return OppositionActions.call_in_courted(_state, wing_id, on), "the favour called in")


## Wizard contract: {ok, difficulties: [{id, name, description}], backgrounds: [{id, name, description, action_label}]}.
static func campaign_options() -> Dictionary:
	var content := ContentRepository.load_all()
	if content.has("error"):
		return {"ok": false, "error": String(content["error"])}
	var out := {"ok": true, "difficulties": [], "backgrounds": []}
	for key in ["difficulties", "backgrounds"]:
		for row in content.get("catalogs", {}).get(key, []):
			out[key].append({"id": row.get("id", ""), "name": row.get("name", ""),
				"description": row.get("description", ""), "action_label": row.get("action_label", "")})
	return out


func background_action() -> Dictionary:
	return _guarded(func() -> Dictionary: return BackgroundSim.act(_state), "the personal initiative")


func respond_to_incident(response: String) -> Dictionary:
	return _guarded(func() -> Dictionary: return EscalationSim.respond(_state, response), "the answer to the incident")


func end_clash(path: String) -> Dictionary:
	return _guarded(func() -> Dictionary: return EscalationSim.end_clash(_state, path), "the end of the clash")


func repeal_law(law_id: String) -> Dictionary:
	return _guarded(func() -> Dictionary: return LawActionsScript.repeal(_state, law_id), ReactionSubject.enacted(_state, law_id))


func call_confidence_vote() -> Dictionary:
	return _guarded(func() -> Dictionary: return ConfidenceSim.call_vote(_state), "the confidence vote")


func take_monthly_move(move_id: String) -> Dictionary:
	var label := MonthlyMoves.label(_state, MonthlyMoves.definition(move_id)).to_lower() if MonthlyMoves.definition(move_id).has("label") else "the move"
	return _guarded(func() -> Dictionary: return MonthlyMoves.take(_state, move_id), label)



func _bill_name(bill_id: String) -> String:
	var law := LawActionsScript.catalog_law(bill_id)
	return law.name if law != null else ""


func adopt_reform_objective(objective_id: String) -> Dictionary:
	return _guarded(func() -> Dictionary: return ReformSim.adopt(_state, objective_id), "the new reform objective")


const GUIDE_MODES := ["off", "offered", "opening", "year", "done"]


## The guide's own record. The guide writes nothing else (guidance only), and
## nothing but the guide reads it, so no state_changed is emitted.
func update_guide(record: Dictionary) -> Dictionary:
	if _state == null:
		return {"ok": false, "error": "no campaign is active"}
	if not GUIDE_MODES.has(String(record.get("mode", ""))):
		return {"ok": false, "error": "unknown guide mode"}
	_state.campaign_meta["guide"] = record.duplicate(true)
	# An ordinary day reuses the cached snapshot; the guide is part of it.
	invalidate_snapshot()
	return {"ok": true}


func acknowledge_epilogue() -> Dictionary:
	return _guarded(func() -> Dictionary:
		LegacySim.acknowledge_epilogue(_state)
		return {"ok": true})


## The on-screen features keep their reads and actions in their own files, one
## per feature and each optional: presentation/stage/ and actions/stage/.
const STAGE_FEATURES := ["division", "election_night", "campaign_bus", "coalition_table",
	"ribbon", "replay", "office", "square"]


func stage_action(feature: String, kind: String, args: Dictionary = {}, allow_formation := false) -> Dictionary:
	var module := _stage_module("actions", feature)
	if module == null:
		return {"ok": false, "error": "That cannot be done here."}
	var label := String(module.get_script_constant_map().get("LABELS", {}).get(kind, "the latest move"))
	return _guarded(func() -> Dictionary: return module.act(_state, kind, args), label, allow_formation)


## For a room that is only looked at (presentation module with ON_DEMAND): its
## read model when opened, and what it remembers it showed. No snapshot rebuild,
## so looking neither costs a frame nor marks the campaign unsaved.
func stage_query(feature: String) -> Dictionary:
	var module := _stage_module("presentation", feature)
	return {} if module == null or _state == null else module.read_model(_state).duplicate(true)


func stage_note(feature: String, kind: String, args: Dictionary) -> Dictionary:
	var module := _stage_module("actions", feature)
	return {"ok": false} if module == null or _state == null else module.act(_state, kind, args)


static func _stage_module(folder: String, feature: String) -> GDScript:
	if not feature in STAGE_FEATURES:
		return null
	var path := "res://scripts/native/%s/stage/%s.gd" % [folder, feature]
	return load(path) as GDScript if ResourceLoader.exists(path) else null


## Rebuilt every day, so each read_model stays cheap.
static func _stage_section(state: GameState) -> Dictionary:
	var out := {}
	for feature in STAGE_FEATURES:
		var module := _stage_module("presentation", feature)
		if module != null and not module.get_script_constant_map().has("ON_DEMAND"):
			out[feature] = module.read_model(state).duplicate(true)
	return out


## Every player action runs here: one in-flight guard, same-day reactions
## (flavour only) from who gained and lost, then a fresh snapshot.
func _guarded(action: Callable, label := "the latest move", allow_formation := false) -> Dictionary:
	if _is_busy():
		return {"ok": false, "error": "another NativeGame operation is already in flight"}
	if _state == null:
		return {"ok": false, "error": "no campaign is active"}
	if not allow_formation and not _state.domestic.pending_formation.is_empty():
		return {"ok": false, "error": "Choose a government, or opposition, before you carry on."}
	_set_busy()
	var before := ReactionsSim.capture(_state)
	var raw: Variant = action.call()
	var result: Dictionary = raw if raw is Dictionary else {"ok": false, "error": "%s failed" % label}
	if result.get("ok", false) and not result.get("read_only", false):  # a read rebuilds nothing
		if not result.get("quiet", false):
			ReactionsSim.react(_state, label, before)
		result["snapshot"] = snapshot()
		state_changed.emit(result["snapshot"])
	_busy = false
	return result


func save(slot: String) -> Dictionary:
	if _is_busy():
		return {"ok": false, "error": "another NativeGame operation is already in flight"}
	if _state == null:
		return {"ok": false, "error": "no campaign is active"}
	_set_busy()
	var meta := {"date_text": _date_text(_state),
		"leader": _state.player.name if _state.player != null else ""}
	var result := SaveStoreScript.save_slot(slot, _state, meta)
	_busy = false
	return result


func load(slot: String, interactive_elections := false) -> Dictionary:
	if _is_busy():
		return {"ok": false, "error": "another NativeGame operation is already in flight"}
	_set_busy()
	var stored := SaveStoreScript.load_slot(slot)
	if not stored.get("ok", false):
		_busy = false
		return stored
	var incoming: GameState = stored.get("state")
	if interactive_elections:
		incoming.domestic.interactive_elections = true
	# No-ops for any save the game wrote or the loader upgraded (SaveMigrations.finish);
	# kept so a state made by hand is still complete before it is played.
	BudgetSimScript.ensure_budget_state(incoming)
	ForeignSim.ensure(incoming)
	var errors := StateValidator.validate(incoming)
	if not errors.is_empty():
		_busy = false
		var message := "Loaded campaign failed validation: %s" % [", ".join(errors)]
		return {"ok": false, "error": message}
	_state = incoming
	var snap := snapshot()
	state_changed.emit(snap)
	_busy = false
	# "warnings": plain lines for records the save held but that could not be read.
	return {"ok": true, "snapshot": snap, "from_backup": bool(stored.get("from_backup", false)),
		"warnings": (stored.get("warnings", []) as Array).duplicate()}


func snapshot() -> Dictionary:
	if _state == null:
		_last_snapshot = {}
		return {}
	# _build_snapshot copies every read model it takes from state, so the result
	# shares nothing with it and needs no second deep copy (review S11).
	_last_snapshot = _build_snapshot(_state)
	return _last_snapshot


## Anything that changes the state without going through snapshot() must call
## this, or the next ordinary day would show a stale snapshot.
func invalidate_snapshot() -> void:
	_last_snapshot = {}


## The sections that change on an ordinary day: the date always, and while a
## situation is open, the ones counting its days down.
## After a world beat that said nothing, the diplomacy desk is rebuilt (a plan made
## in silence shows that same day, review ruling 21 Nov); the other world sections
## stay reused, for cost.
static func _refresh_day(snap: Dictionary, state: GameState, world_moved := false) -> void:
	snap["date"] = _date_section(state)
	snap["stage"] = _stage_section(state)
	snap["world_moves"] = PowerSim.read_model(state)  # a public line closes on its 31st day
	if world_moved:
		snap["diplomacy"] = DiplomacyActions.read_model(state).duplicate(true)
	if state.pending_situations.is_empty():
		return
	snap["decisions"] = Alerts.rows(state)
	snap["situations"] = EventActions.read_model(state).duplicate(true)
	var tiers := Relevance.build(state)
	snap["tiers"] = tiers
	snap["invitation"] = Invitation.build(state, tiers.get("needs", []))


static func _date_section(state: GameState) -> Dictionary:
	return {"text": _date_text(state), "year": state.year, "month": state.month,
		"day": state.day, "day_index": state.day_index, "turn": state.turn}


func _do_new_campaign(config: Dictionary) -> Dictionary:
	var content := ContentRepository.load_all()
	if content.has("error"):
		var content_message := "Could not load campaign content: %s" % [content["error"]]
		return {"ok": false, "error": content_message}
	var fresh: GameState = GameFactory.new_campaign(content, config)
	if fresh == null:
		var factory_message := "Could not build a campaign from the given config."
		return {"ok": false, "error": factory_message}
	fresh.domestic.interactive_elections = bool(config.get("interactive_elections", false))
	fresh.rng = SimRng.from_seed(int(config.get("seed", 0)))
	BudgetSimScript.ensure_budget_state(fresh)
	ForeignSim.ensure(fresh)
	var errors := StateValidator.validate(fresh)
	if not errors.is_empty():
		var validation_message := "New campaign failed validation: %s" % [", ".join(errors)]
		return {"ok": false, "error": validation_message}
	_state = fresh
	var snap := snapshot()
	return {"ok": true, "snapshot": snap}


static func _build_snapshot(state: GameState) -> Dictionary:
	var reports: Array = state.campaign_meta.get("term_reports", [])
	var content := ContentRepository.load_all()
	var regional_catalog: Dictionary = content.get("catalogs", {}).get("regions_and_programs", {}) if not content.has("error") else {}
	var profiles: Dictionary = regional_catalog.get("region_profiles", {})
	var definitions: Dictionary = regional_catalog.get("regional_programs", {})
	var active_by_region := {}
	for active in state.regional_programs:
		if active is RegionState.RegionalProgram:
			active_by_region[active.region_id] = active
	var regions: Array = []
	for key in state.regions.keys():
		var region: RegionState = state.regions[key]
		var profile: Dictionary = profiles.get(region.id, {})
		var active_model: Variant = null
		if active_by_region.has(region.id):
			var active: RegionState.RegionalProgram = active_by_region[region.id]
			var definition: Dictionary = definitions.get(active.program_id, {})
			active_model = {
				"instance_id": active.id,
				"program_id": active.program_id,
				"name": String(definition.get("name", active.program_id.capitalize())),
				"short_name": String(definition.get("short_name", definition.get("name", active.program_id.capitalize()))),
				"months_active": active.months_active,
				"duration": active.duration,
				"monthly_cost": active.monthly_cost,
			}
		regions.append({
			"id": region.id,
			"name": String(profile.get("name", region.id.capitalize())),
			"pressure": region.pressure,
			"unemployment": region.unemployment,
			"state_reach": region.state_reach,
			"population": region.population,
			"population_share": RegionsSimScript.population_weight(state, region.id),
			"development": region.development,
			"hardship": HouseholdsSimScript.region_hardship(state, region.id),
			"party_support": region.party_support.duplicate(),
			"control": region.control,
			"control_label": String(regional_catalog.get("control_labels", {}).get(region.control, region.control.capitalize())),
			"insurgency": state.insurgency_pressure if region.id == "vetrenka" else 0.0,
			"civil_war": state.civil_war,
			"vetrenka_status": str(state.campaign_meta.get("vetrenka_status", "")) if region.id == "vetrenka" else "",
			"issue_id": region.issue_id,
			"active_program": active_model,
			"programmes_done": region.programmes_done.duplicate(true),
			"decisions": RegionDecisions.log_for(state, region.id),
			"decision_state": RegionDecisions.map_state(state, region.id),
			"movements": MovementsSim.read_model(state, region.id),
			"program_options": RegionalProgramActionsScript.options_for(state, region.id, content),
		})
	regions.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a["id"]) < str(b["id"]))
	var factions: Array = []
	if state.country != null:
		for faction in state.country.factions:
			factions.append({
				"id": faction.id,
				"name": faction.name,
				"short_name": faction.short_name if faction.short_name != "" else faction.name,
				"seats": faction.seats,
				"support": faction.support,
				"loyalty": faction.loyalty,
				"in_coalition": faction.in_coalition,
				"color": faction.color,
				"why": {"loyalty": CauseLedger.explain(state, faction, "loyalty"), "support": CauseLedger.explain(state, faction, "support")},
			})
	var economy := {"growth": 0.0, "unemployment": 0.0, "inflation": 0.0,
		"debt": 0.0, "revenue": 0.0, "expenditure": 0.0, "figures": {}}
	if state.country != null and state.country.economy != null:
		var source: Economy = state.country.economy
		economy = {
			"growth": source.growth_rate,
			"unemployment": source.unemployment,
			"inflation": source.inflation,
			"debt": source.public_debt_pct,
			"revenue": source.budget.revenue if source.budget != null else 0.0,
			"expenditure": source.budget.expenditure if source.budget != null else 0.0,
			"figures": EconomyLedger.read_model(state),
		}
	var player := {"name": "", "title": "", "party_id": "",
		"in_government": true, "approval": 0.5, "political_capital": 0.0}
	if state.player != null:
		player = {
			"name": state.player.name,
			"title": state.player.title,
			"party_id": state.player.faction_id,
			"in_government": state.player.in_government,
			"approval": state.player.approval,
			"political_capital": state.player.political_capital,
		}
	var tiers := Relevance.build(state)
	return {
		"date": _date_section(state),
		"stage": _stage_section(state),
		"player": player,
		"headline": {"stability": _stability_label(state.stability_value), "value": state.stability_value, "attention_spent": 0},
		"economy": economy,
		"regions": regions,
		"factions": factions,
		"decisions": Alerts.rows(state),
		"budget": _budget_snapshot(state),
		"legislation": LawActionsScript.read_model(state).duplicate(true),
		"enacted_law_ids": state.enacted_laws.map(func(l: Law) -> String: return l.id),
		"cabinet": CabinetActionsScript.read_model(state).duplicate(true),
		"situations": EventActions.read_model(state).duplicate(true),
		"diplomacy": DiplomacyActions.read_model(state).duplicate(true),
		"foreign": OrientationActions.read_model(state).duplicate(true),
		"initiatives": InitiativeOptions.read_model(state),
		"spheres": SphereSim.read_model(state),
		"leaders": LeaderSim.read_model(state),
		"world_moves": PowerSim.read_model(state),
		"world_crises": WorldCrisisModel.crises(state),
		"defections": WorldCrisisModel.defections(state),
		"opposition": OppositionActions.read_model(state).duplicate(true),
		"domestic": DomesticPolitics.read_model(state),
		"plan_course": PlanCourse.build(state),
		"trail": TrailModel.build(state),
		"security": SecuritySim.read_model(state),
		"ministries": _ministries_snapshot(state),
		"households": _household_snapshot(state),
		"history": _history_snapshot(state),
		"digest": state.monthly_digest.duplicate(),
		"breakdowns": {
			"approval": {"base": 0.5, "terms": StabilitySimScript.approval_breakdown(state)},
			"stability": {"base": 0.0, "terms": StabilitySimScript.stability_breakdown(state)},
		},
		"reform": ReformSim.read_model(state),
		"confidence": ConfidenceSim.read_model(state),
		"escalation": EscalationSim.read_model(state),
		"reactions": ReactionsSim.read_model(state),
		"this_month": MonthlyMoves.read_model(state),
		"this_month_reason": MonthlyMoves.empty_reason(state),
		"agenda": agenda_read_model(state),
		"tiers": tiers,
		"invitation": Invitation.build(state, tiers.get("needs", [])),
		"political_capital": PoliticalCapitalScript.breakdown(state),
		"ministry_load": MinistryGate.read_model(state),
		"background_action": BackgroundSim.read_model(state),
		"guide": (state.campaign_meta.get("guide", {}) as Dictionary).duplicate(true),
		"dispatches": Press.lines(state.front_page),
		"front_page": state.front_page.duplicate(true),
		"term_reports": reports.duplicate(true),
		"latest_term_report": (reports[-1] as Dictionary).duplicate() if not reports.is_empty() else null,
		"epilogue": (state.campaign_meta["epilogue"] as Dictionary).duplicate(true) if state.campaign_meta.has("epilogue") else null,
		"epilogue_seen": bool(state.campaign_meta.get("epilogue_seen", false)),
	}


## One row per year: the mean of the monthly books the left panel shows, the
## rate that moves the debt. Years older than the recent window hold one sample.
static func _budget_outturns(state: GameState) -> Array:
	var rows: Array = []
	var months := 0
	for s: RefCounted in state.economic_history:
		if rows.is_empty() or int(rows.back()["year"]) != s.year:
			rows.append({"year": s.year, "revenue": 0.0, "expenditure": 0.0, "balance": 0.0})
			months = 0
		var row: Dictionary = rows.back()
		months += 1
		row["revenue"] += (s.revenue - row["revenue"]) / months
		row["expenditure"] += (s.expenditure - row["expenditure"]) / months
		row["balance"] = row["revenue"] - row["expenditure"]
	return rows


## Chart contract: {"economy": [sample dicts, oldest first], "budgets": [{year,
## revenue, expenditure, balance}: what each year actually ran at], "budget_shares": [{year, month,
## shares: {line_id: share}}: one per sample, monthly in the recent window, yearly beyond], "elections": [{turn, year, month,
## turnout, was_snap, vote_share: {faction_id: share}}]}.
static func _history_snapshot(state: GameState) -> Dictionary:
	var budgets := _budget_outturns(state)
	var elections: Array = []
	for r in state.election_history:
		elections.append({"turn": r.turn, "year": r.year, "month": r.month, "turnout": r.turnout,
			"was_snap": r.was_snap, "vote_share": r.vote_share.duplicate()})
	return {
		"economy": state.economic_history.map(func(h: RefCounted) -> Dictionary: return h.to_dict()),
		"budgets": budgets,
		"budget_shares": state.economic_history.map(func(h: RefCounted) -> Dictionary:
			return {"year": h.year, "month": h.month, "shares": h.shares.duplicate()}),
		"elections": elections,
	}


static func _budget_snapshot(state: GameState) -> Dictionary:
	var model: Dictionary = BudgetActionsScript.read_model(state).duplicate(true)
	if model.get("ok", false):
		model["revenue_sources"] = _revenue_sources(state)
		model["debt_service"] = state.country.economy.debt_service
	return model


## Read-only split of `economy.budget.revenue` into the same terms
## `EconomySim._update_budget_lines` sums: structural revenue, customs on
## trade, and each `budget_revenue` modifier grouped by label. Rows add up to
## the live revenue figure; modifier rows may be negative.
static func _revenue_sources(state: GameState) -> Array:
	var econ := state.country.economy
	var rows: Array = [
		{"name": "Taxes and domestic revenue", "value": econ.structural_revenue},
		{"name": "Customs on trade", "value": econ.trade_revenue_contribution},
	]
	var by_label := {}
	for m: Modifier in state.modifiers:
		if m.target != "budget_revenue":
			continue
		var value := m.current_value()
		if m.institutional:
			value *= EconomySim._implementation_quality_for(state, m.portfolio)
		by_label[m.source] = float(by_label.get(m.source, 0.0)) + value
	for label: String in by_label:
		if not is_zero_approx(float(by_label[label])):
			rows.append({"name": label, "value": float(by_label[label])})
	return rows


static func _ministries_snapshot(state: GameState) -> Dictionary:
	var out := {}
	for portfolio in state.ministries:
		var ministry: MinistryState = state.ministries[portfolio] as MinistryState
		if ministry == null:
			continue
		out[String(portfolio)] = {
			"capacity": ministry.capacity,
			"workload": ministry.workload,
			"delivery": ministry.delivery,
			"backlog": ministry.backlog,
			"funding": ministry.funding,
			"funding_ratio": ministry.funding_ratio,
			"months_overloaded": ministry.months_overloaded,
			"workload_breakdown": ministry.workload_breakdown.duplicate(true),
		}
	return out


static func _household_snapshot(state: GameState) -> Dictionary:
	return {
		"count": state.households.size(),
		"national_confidence": HouseholdsSimScript.national_confidence(state),
		"national_hardship": HouseholdsSimScript.national_hardship(state),
		"national_real_income": HouseholdsSimScript.national_real_income(state),
		"national_living_cost": HouseholdsSimScript.national_living_cost(state),
		"national_service_access": HouseholdsSimScript.national_service_access(state),
	}

static func _date_text(state: GameState) -> String:
	var month_name := str(state.month)
	if state.month >= 1 and state.month <= 12:
		month_name = _MONTH_NAMES[state.month - 1]
	return "%d %s %d" % [state.day, month_name, state.year]


static func _stability_label(value: float) -> String:
	# Judge the whole percent the player is shown, so the word and the figure
	# beside it never disagree (0.548 shows as 55%, which is Stable).
	value = roundf(value * 100.0) / 100.0
	if value >= 0.75:
		return "Solid"
	if value >= 0.55:
		return "Stable"
	if value >= 0.35:
		return "Fragile"
	if value >= 0.20:
		return "Crisis"
	return "Collapsing"
