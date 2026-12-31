class_name CabinetActions
extends RefCounted


const CORE_PORTFOLIOS: Array[String] = ["Finance", "Interior", "Foreign Affairs", "Defense", "Economy", "Justice"]
const RESHUFFLE_COOLDOWN_MONTHS := 6
## A party's loyalty gain when one of its own is appointed (not the player's party).
const APPOINT_REWARD_COALITION := 0.04
const APPOINT_REWARD_OUTSIDE := 0.06
## The cabinet's price (L4 section 2).
const DISMISSAL_COST := 0.06
## The outgoing party's own cost when its post goes to another party (pre-L4, kept).
const PARTY_CHANGE_COST := 0.05
const REVOLVING_DOOR_MONTHS := 3
const REVOLVING_DOOR_APPROVAL := 0.01
const REWARDS_KEY := "appointment_rewards"
const LAST_NAMES: Array[String] = ["Voss", "Haan", "Koval", "Petrov", "Marsh", "Bauer", "Dragu", "Kessler", "Orlov", "Renz", "Sava", "Lindqvist"]

static func issue_shortlist(state: GameState, portfolio: String) -> Dictionary:
	var reason := _action_reason(state, portfolio)
	if reason != "":
		return _error(reason)
	if state.cabinet_shortlists.has(portfolio):
		return {"ok": true, "message": "The existing shortlist remains open."}
	var blocked := _issue_block_reason(state, portfolio)
	if blocked != "":
		return _error(blocked)
	var factions := _candidate_factions(state)
	if factions.size() < 1:
		return _error("No faction that qualifies can supply a minister.")
	var picks: Array[Faction] = []
	picks.append(_own_faction(state))
	picks.append(_partner_or_outreach_faction(state, picks[0]))
	picks.append(_wildcard_faction(state, picks))
	var candidates: Array[Minister] = []
	for index in range(3):
		var faction: Faction = picks[index] if index < picks.size() and picks[index] != null else factions[index % factions.size()]
		candidates.append(generate_candidate(state, portfolio, faction, index == 2))
	state.cabinet_shortlists[portfolio] = candidates
	return {"ok": true, "message": "You have three candidates ready for %s." % portfolio}

## With `favour_wing_id`, that bloc's favour is called in (L3): its party takes
## the loss of its minister without the loyalty cost. Spent only if it does.
static func appoint(state: GameState, portfolio: String, candidate_id: String, favour_wing_id := "") -> Dictionary:
	var reason := _action_reason(state, portfolio)
	if reason != "":
		return _error(reason)
	if candidate_id == "":
		return _error("Pick a named candidate before you appoint.")
	if favour_wing_id != "" and Favours.call_in_reason(state, favour_wing_id) != "":
		return _error(Favours.call_in_reason(state, favour_wing_id))
	var shortlist: Variant = state.cabinet_shortlists.get(portfolio, null)
	if not (shortlist is Array):
		return _error("This appointment needs a shortlist first.")
	var overloaded := MinistryGate.reason(state, portfolio, MinistryGate.CABINET_LOAD)
	if overloaded != "":
		return _error(overloaded)
	var selected: Minister = null
	for row in shortlist:
		if row is Minister and (row as Minister).id == candidate_id:
			selected = row as Minister
			break
	if selected == null:
		return _error("That candidate is not on the current shortlist.")
	var old := _minister_for(state, portfolio)
	var revolving := old != null and state.campaign_meta.has("reshuffled_%s" % portfolio) \
		and state.turn - int(state.campaign_meta["reshuffled_%s" % portfolio]) < REVOLVING_DOOR_MONTHS
	state.ministers = state.ministers.filter(func(row: Minister) -> bool: return row.portfolio != portfolio)
	selected.portfolio = portfolio
	state.ministers.append(selected)
	state.cabinet_shortlists.erase(portfolio)
	if old != null:
		_dismiss(state, old, selected.faction_id, portfolio, favour_wing_id, revolving)
	var incoming := _faction(state, selected.faction_id)
	if incoming != null:
		var reward := 0.0
		if incoming.id != state.player.faction_id:
			reward = APPOINT_REWARD_COALITION if incoming.in_coalition else APPOINT_REWARD_OUTSIDE
		reward += Minister.trait_effect(selected.trait_id, "appoint_faction_bonus", 0.0)
		_reward_once(state, incoming, reward, CauseLedger.cause("gave", "minister_appointed", selected.id, portfolio))
	# A minister of the bloc's party repays what you owe the bloc (L3 revision 1).
	Favours.repay_party(state, selected.faction_id)
	state.campaign_meta["reshuffled_%s" % portfolio] = state.turn
	MinistryGate.commit(state, portfolio, MinistryGate.CABINET_LOAD, MinistryGate.CABINET_MONTHS)
	return {"ok": true, "message": "%s appointed as %s." % [selected.name, portfolio],
		"appointed_id": selected.id}

static func read_model(state: GameState) -> Dictionary:
	if state == null or state.player == null or state.country == null:
		return _error("No campaign is active.")
	var rows: Array = []
	for portfolio in CORE_PORTFOLIOS:
		var incumbent := _minister_for(state, portfolio)
		var candidates: Array = []
		var pending: Variant = state.cabinet_shortlists.get(portfolio, [])
		if pending is Array:
			for candidate in pending:
				if candidate is Minister:
					candidates.append(_minister_row(state, candidate as Minister))
		var reason := _action_reason(state, portfolio)
		var issue_reason := reason
		if issue_reason == "":
			issue_reason = "A shortlist is already open." if not candidates.is_empty() else _issue_block_reason(state, portfolio)
		rows.append({"portfolio": portfolio, "incumbent": null if incumbent == null else _minister_row(state, incumbent),
			"candidates": candidates, "issue_eligible": issue_reason == "",
			"issue_reason": issue_reason, "currency": "ministry", "added_load": MinistryGate.CABINET_LOAD,
			"cooldown_months": _cooldown_left(state, portfolio),
			"appoint_eligible": reason == "" and not candidates.is_empty(),
			"appoint_reason": reason if reason != "" else ("Issue a shortlist first." if candidates.is_empty() else ""),
			"task": MinisterTasks.task_row(incumbent), "tasks_available": MinisterTasks.available(state, portfolio)})
	return {"ok": true, "portfolios": rows}

static func _action_reason(state: GameState, portfolio: String) -> String:
	if state == null or state.player == null or state.country == null:
		return "No campaign is active."
	if not state.player.in_government:
		return "Only the sitting government can appoint ministers."
	if not CORE_PORTFOLIOS.has(portfolio):
		return "Unknown cabinet portfolio."
	return ""

static func _issue_block_reason(state: GameState, portfolio: String) -> String:
	var waiting := _cooldown_left(state, portfolio)
	if waiting > 0:
		return "The %s post was filled only recently, and you can reshuffle it again in %d month%s." % [
			portfolio, waiting, "" if waiting == 1 else "s"]
	return MinistryGate.reason(state, portfolio, MinistryGate.CABINET_LOAD)

static func _cooldown_left(state: GameState, portfolio: String) -> int:
	var key := "reshuffled_%s" % portfolio
	if not state.campaign_meta.has(key):
		return 0
	return maxi(0, int(state.campaign_meta[key]) + RESHUFFLE_COOLDOWN_MONTHS - state.turn)


static func _candidate_factions(state: GameState) -> Array[Faction]:
	var out: Array[Faction] = []
	for faction in state.country.factions:
		if faction != null and faction.seats > 0:
			out.append(faction)
	return out

static func _own_faction(state: GameState) -> Faction:
	return _faction(state, state.player.faction_id)

static func _partner_or_outreach_faction(state: GameState, own: Faction) -> Faction:
	var candidates: Array[Faction] = []
	for faction in _candidate_factions(state):
		if faction != own and faction.in_coalition:
			candidates.append(faction)
	if candidates.is_empty():
		for faction in _candidate_factions(state):
			if faction != own:
				candidates.append(faction)
	if candidates.is_empty(): return own
	candidates.sort_custom(func(a: Faction, b: Faction) -> bool: return a.loyalty > b.loyalty)
	return candidates[0]

static func _wildcard_faction(state: GameState, excluded: Array) -> Faction:
	var options: Array[Faction] = []
	for faction in _candidate_factions(state):
		if not excluded.has(faction): options.append(faction)
	if options.is_empty(): options = _candidate_factions(state)
	return options[state.rng.choose_index(options.size())]

static func generate_candidate(state: GameState, portfolio: String, faction: Faction, wildcard: bool) -> Minister:
	var minister := Minister.new()
	minister.id = "cab_%s_%d" % [portfolio.to_lower().replace(" ", "_"), state.rng.next_u32()]
	# One draw over both lists keeps the RNG stream as it was before the split.
	var pick := state.rng.choose_index(Minister.FEMALE_FIRST_NAMES.size() + Minister.MALE_FIRST_NAMES.size())
	var female := pick < Minister.FEMALE_FIRST_NAMES.size()
	var first: String = Minister.FEMALE_FIRST_NAMES[pick] if female else Minister.MALE_FIRST_NAMES[pick - Minister.FEMALE_FIRST_NAMES.size()]
	minister.gender = "f" if female else "m"
	minister.name = "%s %s" % [first, LAST_NAMES[state.rng.choose_index(LAST_NAMES.size())]]
	minister.portfolio = portfolio
	minister.faction_id = faction.id
	minister.competence = clampf(0.38 + state.rng.next_float() * 0.44 + (0.14 if wildcard else 0.0), 0.0, 0.95)
	minister.loyalty = clampf(0.50 + faction.loyalty * 0.25 + (state.rng.next_float() - 0.5) * 0.18, 0.15, 0.95)  # CauseLedger: opening value
	minister.ambition = clampf(0.12 + state.rng.next_float() * 0.58, 0.0, 0.90)
	var traits: Array = Minister.TRAIT_EFFECTS.keys()
	traits.sort()
	minister.trait_id = String(traits[state.rng.choose_index(traits.size())])
	return minister

static func _minister_row(state: GameState, minister: Minister) -> Dictionary:
	var faction := _faction(state, minister.faction_id)
	return {"id": minister.id, "name": minister.name, "gender": minister.gender, "faction_id": minister.faction_id,
		"faction_name": minister.faction_id if faction == null else faction.name, "portfolio": minister.portfolio,
		"competence": minister.competence, "effective_competence": minister.effective_competence(),
		"loyalty": minister.loyalty, "ambition": minister.ambition, "trait": minister.trait_label(),
		"implementation_quality": minister.implementation_quality(), "threat": minister.threat_level(),
		"threat_threshold": Arcs.SCHEMER_THRESHOLD,
		"why": {"loyalty": CauseLedger.explain(state, minister, "loyalty")}}

static func _minister_for(state: GameState, portfolio: String) -> Minister:
	for candidate in state.ministers:
		if candidate is Minister and (candidate as Minister).portfolio == portfolio: return candidate as Minister
	return null

static func _faction(state: GameState, faction_id: String) -> Faction:
	for faction in state.country.factions:
		if faction.id == faction_id: return faction
	return null

## The cabinet's price (L4 section 2): the outgoing minister's bloc (the
## dominant wing of their party; the party itself when it has none) loses
## DISMISSAL_COST in every case. When the post goes to another party, the
## outgoing party also loses PARTY_CHANGE_COST unless a favour from one of its
## blocs is called in (L3; the favour waives only that party-level cost; review
## ruling). Within REVOLVING_DOOR_MONTHS of their appointment the player loses
## REVOLVING_DOOR_APPROVAL. The minister's party is named in the press.
static func _dismiss(state: GameState, old: Minister, incoming_id: String, portfolio: String, favour_wing_id: String, revolving: bool) -> void:
	var party := _faction(state, old.faction_id)
	if party != null:
		var bloc: Object = party.dominant_wing()
		if bloc == null:
			bloc = party
		CauseLedger.shift(state, bloc, "loyalty", -DISMISSAL_COST, CauseLedger.cause("broke", "minister_dismissed", old.id, old.name))
	if old.faction_id != incoming_id and not Favours.waive_dismissal(state, favour_wing_id, old.faction_id):
		_adjust_loyalty(state, old.faction_id, -PARTY_CHANGE_COST, CauseLedger.cause("broke", "minister_dismissed", old.id, old.name))
	if revolving:
		state.player.approval = clampf(state.player.approval - REVOLVING_DOOR_APPROVAL, 0.0, 1.0)
	Voice.say(state, "minister_dismissed", {"minister": old.name,
		"party": old.faction_id if party == null else party.name, "portfolio": PortfolioName.of(portfolio)})


## The appointment reward is paid once per party per term (L4 section 2).
## campaign_meta[REWARDS_KEY] = {term: [party ids paid]}, the current term only.
static func _reward_once(state: GameState, incoming: Faction, reward: float, why: Dictionary) -> void:
	var paid := _paid_this_term(state)
	if paid.has(incoming.id):
		reward = 0.0
	elif reward != 0.0:
		state.campaign_meta[REWARDS_KEY] = {str(state.last_election_turn): paid + [incoming.id]}
	_adjust_loyalty(state, incoming.id, reward, why)


## True when `faction_id` has had its appointment reward this term.
static func reward_paid(state: GameState, faction_id: String) -> bool:
	return _paid_this_term(state).has(faction_id)


static func _paid_this_term(state: GameState) -> Array:
	var table: Variant = state.campaign_meta.get(REWARDS_KEY, {})
	var paid: Variant = (table as Dictionary).get(str(state.last_election_turn), []) if table is Dictionary else []
	return paid if paid is Array else []


static func _adjust_loyalty(state: GameState, faction_id: String, amount: float, why: Dictionary) -> void:
	var faction := _faction(state, faction_id)
	if faction != null: CauseLedger.shift(state, faction, "loyalty", amount, why)

static func _error(message: String) -> Dictionary:
	return {"ok": false, "error": message}