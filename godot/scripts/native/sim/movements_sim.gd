class_name MovementsSim
extends RefCounted
## L7 Movements. A household group (or a whole region) held in hardship for
## months organises and names one demand: a bill, a regional programme or a
## budget line, chosen from the catalogue (household_groups.json "movements")
## as the first row that whoever governs can really act on. Formation is a
## sustained condition, never a roll. Effects go through existing channels:
## strain rows (RegionDecisions' format; pressure is read by RegionsSim), the
## cause ledger, and a fading regional credit (never a permanent write).
## Review rulings 9 Dec: support effects only for budget-line demands (bills
## and programmes earn theirs through their own kept verdict); "met" on a line
## reads the eased actual share; in opposition the player may champion or
## leave a movement, and the verdict is the government's.
## Every number is a first guess, to be tuned from a probe.

const EVENTS := ["movement_formed", "movement_formed_opposition"]
const HANDLERS := ["movement_meet", "movement_refuse", "movement_ignore", "movement_champion", "movement_leave"]

const FORM_HARDSHIP := 0.55
const HYSTERESIS := 0.05
const FORM_PRESSURE := 0.45
const FORM_MONTHS := 6
const MAX_LIVE := 2
const KEY_COOLDOWN_MONTHS := 18
const NO_MOVEMENT_BEFORE_TURN := 6
const FADE_MONTHS := 3
const GROWTH := 0.05
const DEMAND_MONTHS := 9
const DEMAND_LINE_STEP := 0.01
const REVERSAL_MONTHS := 12

const LIVE_PRESSURE := 0.03
const MET_HARDSHIP := 0.03
const MET_HARDSHIP_MONTHS := 12
const MET_SUPPORT := 0.01
const MET_LOYALTY := 0.03
const REFUSED_PRESSURE := 0.05
const REFUSED_MONTHS := 6
const REFUSED_SUPPORT := 0.01
const IGNORED_PRESSURE := 0.06
const IGNORED_MONTHS := 9
const IGNORED_SUPPORT := 0.015
const TERM_SUPPORT_CAP := 0.04
const CREDIT_FADE_MONTHS := 48.0

const CHAMPION_COST := 6.0
const CHAMPION_MONTHLY := 0.01
const CHAMPION_REGION_CAP := 0.03
const CHAMPION_WIN := 0.005
const AI_LINE_LEAN := -0.2

const KEY := "movements"
const HISTORY_LIMIT := 20


# --- State -----------------------------------------------------------------

static func data(state: GameState) -> Dictionary:
	var d: Dictionary = state.campaign_meta.get(KEY, {})
	for k in ["live", "history"]:
		if not d.get(k) is Array:
			d[k] = []
	for k in ["months_over", "last_formed", "credits"]:
		if not d.get(k) is Dictionary:
			d[k] = {}
	d["next_id"] = int(d.get("next_id", 1))
	d["championed"] = String(d.get("championed", ""))
	state.campaign_meta[KEY] = d
	return d


static func live(state: GameState) -> Array:
	return (state.campaign_meta.get(KEY, {}) as Dictionary).get("live", [])


static func find(state: GameState, id: String) -> Dictionary:
	for m: Dictionary in live(state):
		if String(m.id) == id:
			return m
	return {}


static func _catalog() -> Dictionary:
	return ContentRepository.load_all().get("catalogs", {}).get("household_groups", {}).get("movements", {})


## movements.json holds the wording the player reads. These English lines stand
## in, key for key, for any line it does not have yet; the {placeholders} here are the fields
## each call supplies, and the only ones a catalogue line may use.
const LINES := {
	"log": {
		"formed": "{movement} forms in {region} and demands: {demand}.",
		"faded": "{movement} has faded.",
		"ignored": "{movement} was ignored: its demand went unmet.",
		"met": "The demand of {movement} has been met.",
		"refused": "{movement} was refused.",
	},
	"trail": {
		"title": "Demand of {movement}",
		"claim": "{movement} demands: {demand}.",
		"met_reversed": "The demand was met, then reversed.",
		"faded": "The movement faded.",
		"ignored": "The demand went unmet by the deadline.",
		"refused": "The demand was refused.",
		"met_left": "The demand was met before you left office.",
		"office_left": "You left office before the demand was met.",
	},
	"messages": {
		"meet": "You commit to {demand}. It counts when it is done.",
		"refuse": "You turn {movement} down.",
		"champion": "You take up the cause of {movement}.",
	},
	"reasons": {
		"only_opposition": "Only the opposition can champion a movement.",
		"not_live": "That movement is not live.",
		"already_met": "The government has already met it.",
		"other_champion": "You already champion another movement.",
		"already_champion": "You already champion this movement.",
		"needs_capital": "Requires {cost} political capital.",
	},
}


## One line the player reads: the catalogue's wording if it has this key, else the English above.
static func line(section: String, key: String, fields := {}) -> String:
	var written := String(ContentRepository.load_all().get("catalogs", {}).get("movements", {}).get(section, {}).get(key, ""))
	return (String(LINES[section][key]) if written == "" else written).format(fields)


# --- The monthly pass (after HouseholdsSim) ----------------------------------

static func monthly(state: GameState) -> Array[String]:
	var notes: Array[String] = []
	if state.country == null or state.country.id != "ardenia" or state.regions.is_empty():
		return notes
	var d := data(state)
	_fade_credits(state, d)
	_champion_takes_office(state, d)
	var watched := _watch(state, d)
	for m: Dictionary in d.live.duplicate():
		if _hand_over(state, d, m, notes):
			_tick(state, d, m, notes)
	if state.turn >= NO_MOVEMENT_BEFORE_TURN:
		_form(state, d, watched, notes)
	return notes


## Per key: the hardship read this month and the weight it carries.
static func _watch(state: GameState, d: Dictionary) -> Dictionary:
	var rows := {}
	for h: HouseholdGroupState in state.households.values():
		rows["%s:%s" % [h.region_id, h.group_id]] = {"region_id": h.region_id, "group_id": h.group_id,
			"value": h.hardship, "weight": RegionsSim.population_weight(state, h.region_id) * h.population_share, "extra": true}
	for rid in state.regions:
		var region: RegionState = state.regions[rid]
		rows["%s:" % rid] = {"region_id": String(rid), "group_id": "", "value": HouseholdsSim.regional_hardship(state, String(rid)),
			"weight": RegionsSim.population_weight(state, String(rid)), "extra": region.pressure >= FORM_PRESSURE}
	for key in rows:
		var row: Dictionary = rows[key]
		var n := int(d.months_over.get(key, 0))
		var region: RegionState = state.regions.get(row.region_id)
		if region == null or region.control == "separatist":
			n = 0
		elif float(row.value) >= FORM_HARDSHIP and bool(row.extra):
			n += 1
		elif float(row.value) < FORM_HARDSHIP - HYSTERESIS or not bool(row.extra):
			n = 0
		d.months_over[key] = n
	return rows


static func live_count(state: GameState) -> int:
	return live(state).filter(func(m: Dictionary) -> bool: return String(m.status) == "live").size()


static func _form(state: GameState, d: Dictionary, rows: Dictionary, notes: Array[String]) -> void:
	var ready: Array = []
	for key in rows:
		if int(d.months_over.get(key, 0)) < FORM_MONTHS:
			continue
		if live(state).any(func(m: Dictionary) -> bool: return String(m.key) == key):
			continue
		if d.last_formed.has(key) and state.turn - int(d.last_formed[key]) < KEY_COOLDOWN_MONTHS:
			continue
		ready.append([float(rows[key].value) * float(rows[key].weight), String(key)])
	ready.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0] or (a[0] == b[0] and String(a[1]) < String(b[1])))
	for pick: Array in ready:
		if live_count(state) >= MAX_LIVE:
			return
		var row: Dictionary = rows[pick[1]]
		# One live movement a region: the whole region and one of its groups would stack.
		if live(state).any(func(m: Dictionary) -> bool: return String(m.region_id) == String(row.region_id) and String(m.status) == "live"):
			continue
		var demand := pick_demand(state, String(row.region_id), String(row.group_id))
		if demand.is_empty():
			continue  # nothing anyone could grant: no movement; checked again next month
		_found(state, d, String(pick[1]), row, demand, notes)


## The first demand row whoever governs can act on now; {} when none can.
static func pick_demand(state: GameState, region_id: String, group_id: String) -> Dictionary:
	for row: Dictionary in _catalog().get("demands", {}).get(group_id, []):
		var id := String(row.id)
		match String(row.kind):
			"bill":
				var law := LawActions.catalog_law(id)
				if law != null and LawActions._availability_reason(state, law) == "":
					return {"kind": "bill", "id": id}
			"programme":
				var defs := RegionalProgramActions._definitions(ContentRepository.load_all())
				var programme := {"kind": "programme", "id": id, "region_id": region_id}
				# One the region has already finished would be met the month it was asked.
				if defs.has(id) and RegionalProgramActions._disabled_reason(state, region_id, id, defs[id]) == "" \
						and not demand_met(state, programme):
					return programme
			"line":
				var budget := BudgetSim.ensure_budget_state(state)
				if not budget.targets.has(id):
					continue
				var target := float(budget.shares.get(id, budget.targets[id])) + DEMAND_LINE_STEP
				# Out of office the budget is the government's (BudgetSim.ai_targets); in office, the player's desk.
				if state.player.in_government and BudgetActions._edit_refusal(state, id, target) != "":
					continue
				return {"kind": "line", "id": id, "target": target}
	# L6 law levels add a "level" row kind here via LawActions.step_candidate.
	return {}


static func demand_met(state: GameState, demand: Dictionary) -> bool:
	var id := String(demand.get("id", ""))
	match String(demand.get("kind", "")):
		"bill":
			return state.enacted_laws.any(func(l: Law) -> bool: return l.id == id)
		"programme":
			var rid := String(demand.region_id)
			if state.regional_programs.any(func(p) -> bool: return p.program_id == id and p.region_id == rid):
				return true
			var region: RegionState = state.regions.get(rid)
			return region != null and region.programmes_done.any(func(r: Dictionary) -> bool: return String(r.program_id) == id)
		"line":
			# The eased actual share, not the target (review ruling 2). Most of the step in place
			# counts (what BudgetSim calls shown): the whole of it eases in more slowly than a
			# movement waits (DEMAND_MONTHS).
			var budget := BudgetSim.ensure_budget_state(state)
			return float(budget.shares.get(id, 0.0)) >= float(demand.target) - DEMAND_LINE_STEP * BudgetSim.SHOWN_RESIDUAL - 1e-6
	return false


static func _found(state: GameState, d: Dictionary, key: String, row: Dictionary, demand: Dictionary, notes: Array[String]) -> void:
	var rid := String(row.region_id)
	var gid := String(row.group_id)
	var id := "mv%d" % int(d.next_id)
	d.next_id = int(d.next_id) + 1
	var h: HouseholdGroupState = state.households.get(key)
	var share := 1.0 if h == null else h.population_share
	var m := {"id": id, "key": key, "region_id": rid, "group_id": gid, "name": name_for(rid, gid), "demand": demand,
		"formed_turn": state.turn, "deadline_turn": state.turn + DEMAND_MONTHS, "status": "live", "answer": "",
		"size": RegionsSim.population_weight(state, rid) * share * float(row.value), "low_months": 0,
		"met_turn": -1, "champion_gain": 0.0, "government": state.player.in_government, "ruling": state.ruling_faction_id}
	d.live.append(m)
	d.last_formed[key] = state.turn
	RegionDecisions._strain(state, rid, "", "pressure", LIVE_PRESSURE, DEMAND_MONTHS, _strain_id(m, "live"))
	var formed := line("log", "formed", {"movement": m.name, "region": TrailText.region_name(rid), "demand": demand_text(state, m)})
	RegionDecisions._log(state, rid, formed)
	notes.append(formed)
	if state.player.in_government:
		_open_record(state, m)
		EventsSim.queue(state, "movement_formed", state.turn, "", _subject(state, m))
	else:
		EventsSim.queue(state, "movement_formed_opposition", state.turn, "", _subject(state, m))


static func _subject(state: GameState, m: Dictionary) -> Dictionary:
	var rid := String(m.region_id)
	return {"movement_id": String(m.id), "region_id": rid, "region": TrailText.region_name(rid), "movement": m.name,
		"demand": demand_text(state, m)}


static func name_for(region_id: String, group_id: String) -> String:
	var names: Dictionary = _catalog().get("names", {})
	var group := ""
	for g: Dictionary in ContentRepository.load_all().get("catalogs", {}).get("household_groups", {}).get("groups", []):
		if String(g.id) == group_id:
			group = String(g.name)
	# A name written for this group wins over the one template every group shares.
	var template := String(names.get("by_group", {}).get(group_id, names.get("group" if group_id != "" else "region", "{region}")))
	return template.format({"region": TrailText.region_name(region_id), "group": group})


static func demand_text(state: GameState, m: Dictionary) -> String:
	var demand: Dictionary = m.demand
	var what := String(demand.id)
	match String(demand.kind):
		"bill":
			var law := LawActions.catalog_law(what)
			what = what if law == null else law.name
		"programme":
			what = String(RegionalProgramActions._definitions(ContentRepository.load_all()).get(what, {}).get("name", what))
		"line":
			what = BudgetActions._line_name(what)
	return String(_catalog().get("demand_lines", {}).get(String(demand.kind), "{what}")).format(
		{"what": what, "region": TrailText.region_name(String(m.region_id)), "share": "%.1f%%" % (float(demand.get("target", 0.0)) * 100.0)})


static func _strain_id(m: Dictionary, part: String) -> String:
	return "movement:%s:%s" % [String(m.id), part]


# --- A change of government ----------------------------------------------------

## A change of government hands a movement over cleanly. The old government's open promise
## closes without blame (kept if it had met the demand), and the new government answers an
## unmet demand itself, with the full time again. What the old one did is not the new one's
## credit. While the player stays in office the movement stays theirs. False when it ended.
static func _hand_over(state: GameState, d: Dictionary, m: Dictionary, notes: Array[String]) -> bool:
	var was_player := bool(m.government)
	if was_player == state.player.in_government and (state.player.in_government
			or String(m.get("ruling", state.ruling_faction_id)) == state.ruling_faction_id):
		return true
	var row := _record(state, m)
	if not row.is_empty() and not state.player.in_government:
		# Met but not yet registered (passed this month): still theirs.
		if String(m.status) == "met" or demand_met(state, m.demand):
			Trail.settle(state, row, "kept", line("trail", "met_left"))
		else:
			Trail.settle(state, row, "abandoned", line("trail", "office_left"))
	m["government"] = state.player.in_government
	m["ruling"] = state.ruling_faction_id
	if String(m.status) != "live":
		return true
	if demand_met(state, m.demand):
		_meet(state, d, m, notes, false)
		return true
	if not state.player.in_government and String(m.demand.kind) == "programme":
		_end(state, d, m, "abandoned", "")  # only the player can launch a programme
		return false
	m["answer"] = ""
	m["low_months"] = 0
	m["deadline_turn"] = state.turn + DEMAND_MONTHS
	RegionDecisions._strain(state, String(m.region_id), "", "pressure", LIVE_PRESSURE, DEMAND_MONTHS, _strain_id(m, "live"))
	if state.player.in_government:
		_open_record(state, m)
		EventsSim.queue(state, "movement_formed", state.turn, "", _subject(state, m))
	elif was_player:
		EventsSim.queue(state, "movement_formed_opposition", state.turn, "", _subject(state, m))
	return true


# --- A live movement's month -----------------------------------------------

static func _tick(state: GameState, d: Dictionary, m: Dictionary, notes: Array[String]) -> void:
	var met := demand_met(state, m.demand)
	if String(m.status) == "met":
		if not met:
			_end(state, d, m, "broken", line("trail", "met_reversed"))
		elif state.turn - int(m.met_turn) >= REVERSAL_MONTHS:
			_end(state, d, m, "kept", "")
		return
	if met:
		_meet(state, d, m, notes)
		return
	var value := _hardship(state, m)
	m["low_months"] = int(m.low_months) + 1 if value < FORM_HARDSHIP - HYSTERESIS else 0
	if int(m.low_months) >= FADE_MONTHS:
		RegionDecisions._log(state, String(m.region_id), line("log", "faded", {"movement": m.name}))
		_end(state, d, m, "abandoned", line("trail", "faded"))
		return
	m["size"] = float(m.size) * (1.0 + GROWTH if value >= FORM_HARDSHIP else 1.0 - GROWTH)
	if String(d.championed) == String(m.id) and not state.player.in_government:
		var gain := minf(CHAMPION_MONTHLY, CHAMPION_REGION_CAP - float(m.champion_gain))
		if gain > 0.0:
			_credit(state, d, String(m.region_id), state.player.faction_id, gain)
			m["champion_gain"] = float(m.champion_gain) + gain
	if not state.player.in_government:
		_ai_answer(state, m, notes)
	if state.turn >= int(m.deadline_turn):
		if String(m.answer) == "ai_refuse":
			_refused(state, d, m)
		else:
			_penalty(state, m, IGNORED_PRESSURE, IGNORED_MONTHS, -IGNORED_SUPPORT, "broke", "movement_ignored")
			RegionDecisions._log(state, String(m.region_id), line("log", "ignored", {"movement": m.name}))
			_end(state, d, m, "broken", line("trail", "ignored"))


static func _hardship(state: GameState, m: Dictionary) -> float:
	if String(m.group_id) == "":
		return HouseholdsSim.regional_hardship(state, String(m.region_id))
	var h: HouseholdGroupState = state.households.get(String(m.key))
	return 0.0 if h == null else h.hardship


## `credit` false: met by the last government; the people got it, the new one earns nothing.
static func _meet(state: GameState, d: Dictionary, m: Dictionary, notes: Array[String], credit := true) -> void:
	m["status"] = "met"
	m["met_turn"] = state.turn
	var rid := String(m.region_id)
	RegionDecisions._strain(state, rid, "", "pressure", 0.0, 0, _strain_id(m, "live"))
	for h: HouseholdGroupState in state.households.values():
		if h.region_id == rid and (String(m.group_id) == "" or h.group_id == String(m.group_id)):
			RegionDecisions._strain(state, rid, h.group_id, "hardship", -MET_HARDSHIP, MET_HARDSHIP_MONTHS, _strain_id(m, "met:" + h.group_id))
	if credit and String(m.demand.kind) == "line":
		var why := CauseLedger.cause("gave", "movement_met", String(m.id), String(m.name))
		_support(state, d, rid, MET_SUPPORT, why)
		var bloc := _faction(state, String(_catalog().get("blocs", {}).get(String(m.group_id), "")))
		if bloc != null:
			CauseLedger.shift(state, bloc, "loyalty", MET_LOYALTY, why, 0.0, 1.0)
	if String(d.championed) == String(m.id):
		d.championed = ""  # won: free to take up another while the reversal window runs
		if credit:
			OppositionSim.shift_credibility(state, CHAMPION_WIN)
	var row := _record(state, m)
	if not row.is_empty():
		row["reading"] = {"turn": state.turn, "share": 1.0, "by_region": {rid: 1.0},
			"by_group": {} if String(m.group_id) == "" else {String(m.group_id): 1.0}}
		row.claim["review_turn"] = state.turn + REVERSAL_MONTHS
	var said := line("log", "met", {"movement": m.name})
	RegionDecisions._log(state, rid, said)
	notes.append(said)


static func _refused(state: GameState, d: Dictionary, m: Dictionary) -> void:
	_penalty(state, m, REFUSED_PRESSURE, REFUSED_MONTHS, -REFUSED_SUPPORT, "refused", "movement_refused")
	RegionDecisions._log(state, String(m.region_id), line("log", "refused", {"movement": m.name}))
	_end(state, d, m, "broken", line("trail", "refused"))


static func _penalty(state: GameState, m: Dictionary, pressure: float, months: int, support: float, kind: String, label: String) -> void:
	var rid := String(m.region_id)
	RegionDecisions._strain(state, rid, "", "pressure", 0.0, 0, _strain_id(m, "live"))
	RegionDecisions._strain(state, rid, "", "pressure", pressure, months, _strain_id(m, "after"))
	if String(m.demand.kind) == "line":
		_support(state, data(state), rid, support, CauseLedger.cause(kind, label, String(m.id), String(m.name)))


## Ends a movement. The trail row (government only) settles with it; a met
## row past its window is left to Trail._judge, which reads its share of 1.
static func _end(state: GameState, d: Dictionary, m: Dictionary, verdict: String, report: String) -> void:
	RegionDecisions._strain(state, String(m.region_id), "", "pressure", 0.0, 0, _strain_id(m, "live"))
	d.live.erase(m)
	if String(d.championed) == String(m.id):
		d.championed = ""
	m["verdict"] = verdict
	m["ended_turn"] = state.turn
	d.history.append(m)
	while d.history.size() > HISTORY_LIMIT:
		d.history.pop_front()
	var row := _record(state, m)
	if not row.is_empty() and not (verdict == "kept" and int(row.claim.review_turn) <= state.turn):
		Trail.settle(state, row, verdict, report)


# --- Support: national through the ledger, regional as a fading credit -------

static func _support(state: GameState, d: Dictionary, region_id: String, delta: float, why: Dictionary) -> void:
	var ruling := _faction(state, state.ruling_faction_id)
	if ruling == null:
		return
	var cap: Dictionary = d.get("cap", {})
	if int(cap.get("term", -1)) != state.last_election_turn:
		cap = {"term": state.last_election_turn, "moved": {}}
	var used := float(cap.moved.get(ruling.id, 0.0))
	var allowed := signf(delta) * minf(absf(delta), maxf(0.0, TERM_SUPPORT_CAP - used))
	if is_zero_approx(allowed):
		return
	cap.moved[ruling.id] = used + absf(allowed)
	d["cap"] = cap
	CauseLedger.shift(state, ruling, "support", allowed, why, 0.0, 1.0)
	_credit(state, d, region_id, ruling.id, allowed)


static func _credit(state: GameState, d: Dictionary, region_id: String, party: String, amount: float) -> void:
	var region: RegionState = state.regions.get(region_id)
	if region == null:
		return
	RegionsSim._shift_party_support(region, {party: 1.0}, amount)
	var key := "%s:%s" % [region_id, party]
	d.credits[key] = float(d.credits.get(key, 0.0)) + amount


## Each month 1/CREDIT_FADE_MONTHS of every standing credit is taken back.
static func _fade_credits(state: GameState, d: Dictionary) -> void:
	for key in d.credits.keys():
		var parts := String(key).split(":")
		var amount := float(d.credits[key])
		var fade := amount / CREDIT_FADE_MONTHS
		var region: RegionState = state.regions.get(parts[0])
		if region != null:
			RegionsSim._shift_party_support(region, {parts[1]: 1.0}, -fade)
		amount -= fade
		if absf(amount) < 0.0001:
			d.credits.erase(key)
		else:
			d.credits[key] = amount


# --- The situation's answers --------------------------------------------------

static func run(state: GameState, handler_id: String, subject: Dictionary) -> String:
	var m := find(state, String(subject.get("movement_id", "")))
	if m.is_empty() or String(m.status) != "live":
		return ""
	match handler_id:
		"movement_meet":
			m["answer"] = "meet"
			return line("messages", "meet", {"demand": demand_text(state, m)})
		"movement_refuse":
			m["answer"] = "refused"
			_refused(state, data(state), m)
			return line("messages", "refuse", {"movement": m.name})
		"movement_ignore":
			m["answer"] = "ignored"
			return ""
		"movement_champion":
			return _champion(state, m)
		"movement_leave":
			return ""
	return ""


static func preview_rows(_state: GameState, handler_id: String, _subject: Dictionary) -> Array:
	match handler_id:
		"movement_meet":
			return [{"text": "Judged on delivery within %d months, not on the promise" % DEMAND_MONTHS, "tone": 0},
				{"text": "Met: hardship -%.0f for %d months" % [MET_HARDSHIP * 100.0, MET_HARDSHIP_MONTHS], "tone": 1}]
		"movement_refuse":
			return [{"text": "Unrest +%.0f for %d months" % [REFUSED_PRESSURE * 100.0, REFUSED_MONTHS], "tone": -1}]
		"movement_ignore":
			return [{"text": "Unmet by the deadline: unrest +%.0f for %d months" % [IGNORED_PRESSURE * 100.0, IGNORED_MONTHS], "tone": -1}]
		"movement_champion":
			return [{"text": "Your support in the region +%.0f a month while it lasts, up to %.0f" % [CHAMPION_MONTHLY * 100.0, CHAMPION_REGION_CAP * 100.0], "tone": 1}]
		"movement_leave":
			return [{"text": "No cost", "tone": 0}]
	return []


# --- Opposition: champion, and the government's fixed-rule answer ------------

static func champion_reason(state: GameState, movement_id: String) -> String:
	if state.player.in_government:
		return line("reasons", "only_opposition")
	var m := find(state, movement_id)
	if m.is_empty() or String(m.status) != "live":
		return line("reasons", "not_live")
	if String(m.answer) == "ai_meet" and demand_met(state, m.demand):
		return line("reasons", "already_met")
	var current := String(data(state).championed)
	if current != "" and current != movement_id:
		return line("reasons", "other_champion")
	if current == movement_id:
		return line("reasons", "already_champion")
	return ""


## The desk action: charges CHAMPION_COST (the situation's option charges its own pc_cost).
static func champion(state: GameState, movement_id: String) -> Dictionary:
	var reason := champion_reason(state, movement_id)
	if reason == "" and state.player.political_capital < CHAMPION_COST:
		reason = line("reasons", "needs_capital", {"cost": "%.0f" % CHAMPION_COST})
	if reason != "":
		return {"ok": false, "error": reason}
	state.player.political_capital -= CHAMPION_COST
	return {"ok": true, "message": _champion(state, find(state, movement_id))}


static func _champion(state: GameState, m: Dictionary) -> String:
	if champion_reason(state, String(m.id)) != "":
		return ""
	data(state).championed = String(m.id)
	var demand: Dictionary = m.demand
	var opp := state.opposition
	if String(demand.kind) == "bill" and opp.pledge_for(String(demand.id)).is_empty() \
			and opp.pledges.size() < OppositionActions.MAX_PLEDGES:
		opp.pledges.append({"bill_id": String(demand.id), "status": "pledged", "campaigns": 0})
	return line("messages", "champion", {"movement": m.name})


## The AI government answers by fixed rule: meet when cheap and on-side, else refuse at the deadline.
static func _ai_answer(state: GameState, m: Dictionary, notes: Array[String]) -> void:
	if String(m.answer) == "ai_refuse" or String(m.answer) == "ai_meet":
		return
	var demand: Dictionary = m.demand
	var ruling := _faction(state, state.ruling_faction_id)
	var meet := false
	match String(demand.kind):
		"bill":
			var law := LawActions.catalog_law(String(demand.id))
			if law != null and OppositionSim.pressure_score(state, law) > 0.0 and OppositionSim._government_may_bring(state, law):
				if state.opposition.government_bill != null:
					return  # wait for the Chamber; decided next month
				OppositionSim._introduce(state, law, notes)
				meet = true
		"line":
			if ruling != null and ruling.ideology.economic <= AI_LINE_LEAN and BudgetSim.AI_LEFT_TILT.has(String(demand.id)):
				var budget := BudgetSim.ensure_budget_state(state)
				# Locks belong to the player's desk; the government's budget (ai_targets) ignores them.
				budget.targets = BudgetSim.with_target(budget.targets, {}, String(demand.id), float(demand.target))
				meet = true
		# Programme demands never form out of office: only a sitting government can launch one.
	m["answer"] = "ai_meet" if meet else "ai_refuse"


## Line shares the AI budget must keep: lines it raised to meet a movement,
## until the reversal window closes and the movement leaves the live list.
static func ai_line_floors(state: GameState) -> Array:
	var out: Array = []
	for m: Dictionary in live(state):
		if String(m.answer) == "ai_meet" and String(m.demand.kind) == "line":
			out.append({"id": String(m.demand.id), "share": float(m.demand.target)})
	return out


## A championed demand still open when the player takes office becomes their commitment (L10 hook).
static func _champion_takes_office(state: GameState, d: Dictionary) -> void:
	if not state.player.in_government or String(d.championed) == "":
		return
	var m := find(state, String(d.championed))
	d.championed = ""
	if m.is_empty() or String(m.status) != "live":
		return
	m["government"] = true
	m["ruling"] = state.ruling_faction_id
	m["answer"] = "meet"
	m["deadline_turn"] = maxi(int(m.deadline_turn), state.turn + DEMAND_MONTHS)
	RegionDecisions._strain(state, String(m.region_id), "", "pressure", LIVE_PRESSURE, DEMAND_MONTHS, _strain_id(m, "live"))
	_open_record(state, m)


# --- Trail -------------------------------------------------------------------

static func _open_record(state: GameState, m: Dictionary) -> void:
	var who: Array = [{"kind": "region", "id": String(m.region_id)}]
	if String(m.group_id) != "":
		who.append({"kind": "group", "id": String(m.group_id), "side": "gains"})
	var months := int(m.deadline_turn) - state.turn
	var claim := {"text": line("trail", "claim", {"movement": m.name, "demand": demand_text(state, m)}), "start_turn": state.turn,
		"review_turn": int(m.deadline_turn), "horizon_months": months, "who": who, "up_to": -1.0,
		"region_id": String(m.region_id), "group_id": String(m.group_id), "movement_id": String(m.id)}
	var row := Trail.open_record(state, "movement", String(m.id), line("trail", "title", {"movement": m.name}), claim,
		{"pc": 0.0, "money_m": 0.0}, {})
	row["status"] = "delivering"


static func _record(state: GameState, m: Dictionary) -> Dictionary:
	return Trail.find_open(state, "movement", String(m.id))


## Trail._sync: MovementsSim.monthly already judged the movement this close; keep the reading dated.
static func sync(state: GameState, row: Dictionary) -> void:
	row.reading["turn"] = state.turn


# --- Read model ---------------------------------------------------------------

static func read_model(state: GameState, region_id: String) -> Array:
	var total := 0.0
	for r in state.regions.values():
		total += (r as RegionState).population
	var out: Array = []
	for m: Dictionary in live(state):
		if String(m.region_id) != region_id:
			continue
		out.append({"id": String(m.id), "name": String(m.name), "group_id": String(m.group_id), "status": String(m.status),
			"demand": demand_text(state, m), "demand_kind": String(m.demand.kind), "answer": String(m.answer),
			"months_left": maxi(0, int(m.deadline_turn) - state.turn), "headcount": roundi(float(m.size) * total) * 1000,  # total is in thousands
			"championed": String((state.campaign_meta.get(KEY, {}) as Dictionary).get("championed", "")) == String(m.id),
			"champion_reason": champion_reason(state, String(m.id))})
	return out


static func _faction(state: GameState, id: String) -> Faction:
	for f in state.country.factions:
		if f.id == id:
			return f
	return null
