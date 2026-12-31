class_name LawActions
extends RefCounted

const ContentRepositoryScript = preload("res://scripts/native/content/content_repository.gd")
const ParliamentaryVoteScript = preload("res://scripts/native/sim/parliamentary_vote.gd")

const STATUTORY_PROPOSAL_COST := 10.0
const CONSTITUTIONAL_PROPOSAL_COST := 14.0
const LOBBY_BASE_COST := 6.0
const LOBBY_POWER_COST := 6.0
const LOBBY_INCREMENT := 0.22
const LOBBY_CAP := 0.50
const DEFEAT_APPROVAL_PENALTY := 0.015
const DEFEAT_CAPITAL_PENALTY := 10.0
const REPEAL_COST_SHARE := 0.8
## Loyalty a bloc that backed a bill loses when the government withdraws it (L9).
const WITHDRAWAL_LOYALTY_COST := 0.02

static var _catalog_cache: Array = []
static var _catalog_error: String = ""
## The array _catalog_cache held when it last passed validation, and its id -> row index.
## Tests swap _catalog_cache for another array; a different array is validated afresh.
static var _catalog_checked: Array = []
static var _catalog_index: Dictionary = {}

static func preview_bill(state: GameState, bill_id: String, clause_ids: Array = []) -> Dictionary:
	var check := _drafted(state, bill_id, clause_ids)
	if not check.get("ok", false):
		return check
	var law: Law = check["law"]
	return {"ok": true, "preview": _preview(state, law), "cost": proposal_cost(law)}

static func _drafted(state: GameState, bill_id: String, clause_ids: Array) -> Dictionary:
	var check := _candidate(state, bill_id)
	if not check.get("ok", false):
		return check
	var reason := Clauses.reason(check["law"], clause_ids)
	if reason != "":
		return _error(reason)
	return {"ok": true, "law": Clauses.compose(check["law"], clause_ids)}

static func propose(state: GameState, bill_id: String, clause_ids: Array = []) -> Dictionary:
	if state == null or state.player == null or not state.player.in_government:
		return _error("Only the sitting government can introduce legislation.")
	if state.pending_law != null:
		return _error("Another bill is already before parliament.")
	var check := _drafted(state, bill_id, clause_ids)
	if not check.get("ok", false):
		return check
	var law: Law = check["law"]
	var cost := proposal_cost(law)
	if not is_finite(state.player.political_capital) or state.player.political_capital < cost:
		return _error("Not enough political capital (need %.0f)." % cost)
	state.player.political_capital -= cost
	law.status = "proposed"
	law.proposed_by = state.player.faction_id
	law.proposed_turn = state.turn
	state.pending_law = law
	TrailLaws.open(state, law, cost)
	return {"ok": true, "message": "%s is before parliament." % law.name,
		"political_capital_cost": cost}

static func lobby(state: GameState, faction_id: String) -> Dictionary:
	var law := _pending(state)
	if law == null:
		return _error("No government bill is awaiting a vote.")
	var faction: Faction = null
	for candidate in state.country.factions:
		if candidate.id == faction_id:
			faction = candidate
			break
	if faction == null or faction.seats <= 0:
		return _error("That faction has no parliamentary delegation to lobby.")
	if float(law.lobbying_bonus.get(faction.id, 0.0)) >= LOBBY_CAP:
		return _error("That faction's lobbying bonus is already at the cap.")
	var cost := LOBBY_BASE_COST + faction.power * LOBBY_POWER_COST
	if not is_finite(state.player.political_capital) or state.player.political_capital < cost:
		return _error("Not enough political capital (need %.0f)." % cost)
	state.player.political_capital -= cost
	law.lobbying_bonus[faction.id] = minf(LOBBY_CAP,
		float(law.lobbying_bonus.get(faction.id, 0.0)) + LOBBY_INCREMENT)
	return {"ok": true, "message": "Lobbied %s on %s." % [faction.name, law.name],
		"political_capital_cost": cost}

static func vote(state: GameState) -> Dictionary:
	var law := _pending(state)
	if law == null:
		return _error("No government bill is awaiting a vote.")
	law = _canonicalized_record(law)
	if law == null:
		return _error("This bill is not in the catalogue.")
	state.pending_law = law
	var projection := resolve(state, law)
	var passed := bool(projection["passed"])
	if not passed:
		state.player.approval = maxf(0.0, state.player.approval - DEFEAT_APPROVAL_PENALTY)
		state.player.political_capital = maxf(0.0, state.player.political_capital - DEFEAT_CAPITAL_PENALTY)
	# Before the bill leaves: favours called in on it are spent, lobbying is owed for (L3).
	Favours.after_vote(state, law, projection, passed)
	state.pending_law = null
	TrailDemands.votes_spent(state, law)
	_clear_beats(state)
	TrailLaws.refresh(state, law.id)
	OppositionSim.note_bill_result(state, law, passed)
	Voice.say(state, "vote_passed" if passed else "vote_failed", {"bill": law.name,
		"vfor": law.votes_for, "vagainst": law.votes_against, "threshold": projection["threshold"]})
	BlocLeaders.rebellion_line(state, law, projection["rebellions"])
	return {"ok": true, "passed": passed, "votes_for": law.votes_for,
		"votes_against": law.votes_against, "threshold": projection["threshold"],
		"rebellions": projection["rebellions"].duplicate(true),
		"message": "%s %s." % [law.name, "passed" if passed else "was defeated"]}

static func resolve(state: GameState, law: Law) -> Dictionary:
	var projection := _projection(state, law)
	law.votes_for = int(projection["votes_for"])
	law.votes_against = int(projection["votes_against"])
	if bool(projection["passed"]):
		law.status = "enacted"
		law.enacted_turn = state.turn
		_apply_effects_once(state, law)
		state.enacted_laws.append(law)
	else:
		law.status = "rejected"
	state.law_history.append(Law.from_dict(law.to_dict()))
	_apply_rebellion_penalties(state, projection["rebellions"])
	return projection

static func projection(state: GameState, law: Law) -> Dictionary:
	return _projection(state, law)

static func canonical(source: Law) -> Law:
	return _canonicalized_record(source)

static func catalog_laws() -> Array[Law]:
	var out: Array[Law] = []
	for raw in _catalog():
		out.append(Law.from_catalog(raw))
	return out

static func withdraw(state: GameState) -> Dictionary:
	var law := _pending(state)
	if law == null:
		return _error("No government bill can be withdrawn.")
	_charge_backers(state, law)
	law.status = "withdrawn"
	state.law_history.append(Law.from_dict(law.to_dict()))
	# Remembered by the parties the bill was written to please (L1 memory; L9 adds a cost).
	var pleased: Dictionary = law.effects.get("faction_loyalty_deltas", {})
	for key in pleased:
		var f := EffectBundle.resolve_faction(state, String(key))
		if f != null and float(pleased[key]) > 0.0:
			CauseLedger.note(state, f, "loyalty", CauseLedger.cause("withdrew", "bill_withdrawn", law.id, law.name))
	Favours.withdrawn(state, law.id)
	state.pending_law = null
	_clear_beats(state)
	TrailLaws.refresh(state, law.id)
	return {"ok": true, "message": "Withdrew %s." % law.name}


## L9: each bloc leaning for the bill in the projection at withdrawal loses
## WITHDRAWAL_LOYALTY_COST and remembers why; blocs leaning against are untouched.
static func _charge_backers(state: GameState, law: Law) -> void:
	var why := CauseLedger.cause("withdrew", "bill_withdrawn", law.id, law.name)
	for row in _projection(state, law)["breakdown"]:
		for wing_row in row["wings"]:
			if float(wing_row["lean"]) < 0.0:
				continue
			for f in state.country.factions:
				for wing in f.wings:
					if wing.id == String(wing_row["wing_id"]):
						CauseLedger.shift(state, wing, "loyalty", -WITHDRAWAL_LOYALTY_COST, why)


# A tabled government bill comes to a vote one to two weeks later;
# coalition partners give their verdict after a week.
const SCHEDULE_KEY := "scheduled_vote"  # legacy saves only; SaveMigrations.v6_to_v7 turns it into beats
const VERDICTS_KEY := "partner_verdicts"
const VOTE_DELAY_MIN := 7
const VOTE_DELAY_SPAN := 8
const VERDICT_DELAY := 7


static func vote_delay_days(bill_id: String) -> int:
	return VOTE_DELAY_MIN + absi(hash(bill_id)) % VOTE_DELAY_SPAN


static func schedule(state: GameState) -> void:
	var law := _pending(state)
	if law == null:
		return
	_clear_beats(state)
	Agenda.schedule(state, state.day_index + VERDICT_DELAY, "bill_verdicts", {"bill_id": law.id})
	Agenda.schedule(state, state.day_index + vote_delay_days(law.id), "bill_vote",
		{"bill_id": law.id, "label": "Vote on %s" % law.name})


static func _clear_beats(state: GameState) -> void:
	Agenda.cancel(state, "bill_verdicts")
	Agenda.cancel(state, "bill_vote")
	state.campaign_meta.erase(VERDICTS_KEY)


## "" if the scheduled vote may be held now, else why not.
static func vote_wait_reason(state: GameState) -> String:
	var day := vote_day_index(state)
	if day < 0 or state.day_index >= day:
		return ""
	return "The vote is set for %d days from now." % (day - state.day_index)


## Day index of the pending bill's vote beat, or -1.
static func vote_day_index(state: GameState) -> int:
	for b in Agenda.upcoming(state, 99):
		if b["kind"] == "bill_vote":
			return int(b["day_index"])
	return -1


## The verdicts beat: partners' public stance, a week after tabling.
static func beat_verdicts(state: GameState) -> Dictionary:
	var verdicts := partner_verdicts(state)
	state.campaign_meta[VERDICTS_KEY] = verdicts
	for v in verdicts:
		var speaker := String(v["leader"]) if String(v["leader"]) != "" else String(v["name"])
		ReactionsSim.note(state, speaker, String(v["faction_id"]), "praise" if v["stance"] == "support" else "criticism",
			"%s says %s will %s the bill." % [speaker, v["name"], "back" if v["stance"] == "support" else "vote against"])
	return {"verdicts": verdicts}


## The vote beat.
static func beat_vote(state: GameState) -> Dictionary:
	var before := ReactionsSim.capture(state)
	var subject := ReactionSubject.pending(state, "the vote")
	var result := vote(state)
	if result.get("ok", false):
		ReactionsSim.react(state, subject, before)
	return {"vote": result}


## Coalition partners' public stance on the pending bill, from the vote projection.
static func partner_verdicts(state: GameState) -> Array:
	var law := _pending(state)
	if law == null:
		return []
	var out: Array = []
	for row in _projection(state, law)["breakdown"]:
		var f: Faction = null
		for candidate in state.country.factions:
			if candidate.id == row["faction_id"]:
				f = candidate
		if f == null or not f.in_coalition or f.id == state.player.faction_id or f.seats <= 0:
			continue
		out.append({"faction_id": f.id, "name": f.name, "leader": f.leader,
			"stance": "support" if float(row["votes_for"]) >= float(row["votes_against"]) else "oppose"})
	return out

## Strikes an enacted law: its modifiers lapse (by source_id), and the
## factions it pleased resent the loss while its opponents are pleased.
static func repeal(state: GameState, law_id: String) -> Dictionary:
	var law: Law = null
	for row in state.enacted_laws:
		if row.id == law_id:
			law = row
	var reason := _repeal_reason(state, law)
	if reason != "":
		return _error(reason)
	state.player.political_capital -= repeal_cost(law)
	state.enacted_laws.erase(law)
	TrailLaws.refresh(state, law.id)
	state.modifiers = state.modifiers.filter(func(m: Modifier) -> bool: return m.source_id != law.id)
	PolicyConsequences.refresh_income_levels(state)
	EffectBundle.reverse_structural(state, law.effects)
	var deltas: Dictionary = law.effects.get("faction_loyalty_deltas", {})
	for key in deltas:
		var f := EffectBundle.resolve_faction(state, String(key))
		if f != null:
			var why := CauseLedger.cause("withdrew" if float(deltas[key]) > 0.0 else "event", "law_repealed", law.id, law.name)
			CauseLedger.shift(state, f, "loyalty", -float(deltas[key]), why)
			CauseLedger.shift(state, f, "support", -float(deltas[key]) * 0.3, why, 0.0, 1.0)
	var record := Law.from_dict(law.to_dict())
	record.status = "repealed"
	state.law_history.append(record)
	Voice.record(state, "law_repealed", {"bill": law.name}, "%s is struck from the statute book." % law.name)
	var message := "%s is struck from the statute book." % law.name
	if law.id == "land_reform_act":
		message += " Nothing new will be delivered, but completed land transfers and their credit stay."
	return {"ok": true, "message": message}

static func repeal_cost(law: Law) -> float:
	return proposal_cost(law) * REPEAL_COST_SHARE

static func _repeal_reason(state: GameState, law: Law) -> String:
	if state == null or state.player == null or not state.player.in_government:
		return "Only the sitting government can repeal legislation."
	if law == null:
		return "No such law is on the statute book."
	if state.player.political_capital < repeal_cost(law):
		return "Not enough political capital (need %.0f)." % repeal_cost(law)
	return ""

static func read_model(state: GameState) -> Dictionary:
	if state == null or state.player == null or state.country == null:
		return _error("No campaign is active.")
	var catalog := _catalog()
	if catalog.is_empty():
		return _error(_catalog_error if _catalog_error != "" else "Bill catalogue is unavailable.")
	var bills: Array = []
	for raw in catalog:
		var law := Law.from_catalog(raw)
		var content_reason := _content_reason(state, law)
		if content_reason != "":
			return _error("Bill catalogue is invalid: %s" % content_reason)
		var reason := _availability_reason(state, law)
		bills.append({"id": law.id, "name": law.name, "description": law.description, "trail_id": Trail.id_for(state, "law", law.id),
			"tier": law.tier, "portfolio": law.portfolio, "cost": proposal_cost(law), "currency": "pc",
			"clause_ids": Clauses.rows_for(law), "effects_preview": OptionPreview.rows(state, raw, ""),
			"delivery": LawDelivery.readout(state, law.id, false),
			"eligible": reason == "", "disabled_reason": reason})
	var clause_rows: Array = []
	for clause in Clauses.catalog():
		clause_rows.append({"id": clause.get("id", ""), "name": clause.get("name", ""),
			"description": clause.get("description", ""), "pc_cost": float(clause.get("pc_cost", 0.0)), "cost": float(clause.get("pc_cost", 0.0)), "currency": "pc",
			"portfolios": (clause.get("portfolios", []) as Array).duplicate(), "effects_preview": OptionPreview.rows(state, clause, "")})
	var pending_preview: Variant = null
	var pending_record: Variant = null
	if state.pending_law != null:
		var canonical_pending := _canonicalized_record(state.pending_law)
		if canonical_pending == null:
			return _error("This bill no longer exists.")
		pending_preview = _preview(state, canonical_pending)
		pending_record = canonical_pending.to_dict()
		var vote_day := vote_day_index(state)
		if vote_day >= 0:
			pending_record["vote_day_index"] = vote_day
			pending_record["vote_date_text"] = Agenda.date_text(state, vote_day)
			pending_record["partner_verdicts"] = (state.campaign_meta.get(VERDICTS_KEY, []) as Array).duplicate(true)
	var enacted: Array = []
	for law in state.enacted_laws:
		var canonical_enacted := _canonicalized_record(law)
		if canonical_enacted != null:
			var record := canonical_enacted.to_dict()
			record["policy_delivery"] = PolicyConsequences.preview_rows(state, law.id)
			enacted.append(record)
	var history: Array = []
	for law in state.law_history:
		var canonical_history := _canonicalized_record(law)
		if canonical_history != null:
			history.append(canonical_history.to_dict())
	var pending_reason := "" if _pending(state) != null else "No government bill is awaiting a vote."
	var lobby_rows: Array = []
	for faction in state.country.factions:
		var cost := LOBBY_BASE_COST + faction.power * LOBBY_POWER_COST
		var reason := pending_reason
		if reason == "" and faction.seats <= 0:
			reason = "That faction has no parliamentary delegation to lobby."
		elif reason == "" and float(state.pending_law.lobbying_bonus.get(faction.id, 0.0)) >= LOBBY_CAP:
			reason = "That faction's lobbying bonus is already at the cap."
		elif reason == "" and state.player.political_capital < cost:
			reason = "Not enough political capital (need %.0f)." % cost
		lobby_rows.append({"id": faction.id, "name": faction.name, "seats": faction.seats,
			"currency": "pc", "cost": cost, "current_bonus": 0.0 if state.pending_law == null else
				float(state.pending_law.lobbying_bonus.get(faction.id, 0.0)),
			"eligible": reason == "", "disabled_reason": reason})
	var repeal_rows: Array = []
	for law in state.enacted_laws:
		var reason := _repeal_reason(state, law)
		repeal_rows.append({"id": law.id, "name": law.name, "cost": repeal_cost(law), "trail_id": Trail.id_for(state, "law", law.id),
			"currency": "pc", "enacted_turn": law.enacted_turn, "eligible": reason == "", "disabled_reason": reason,
			"delivery": LawDelivery.readout(state, law.id, true)})
	return {"ok": true, "bills": bills, "repeal": repeal_rows, "clauses": clause_rows,
		"max_clauses": Clauses.MAX_PER_BILL,
		"pending": pending_record,
		"pending_preview": pending_preview, "enacted": enacted, "history": history,
		"political_capital": state.player.political_capital,
		"actions": {
			"propose": {"eligible": state.player.in_government and state.pending_law == null,
				"disabled_reason": "" if state.player.in_government and state.pending_law == null else
					("Only the sitting government can introduce legislation." if not state.player.in_government else "Another bill is already before parliament.")},
			"lobby": {"eligible": pending_reason == "", "disabled_reason": pending_reason},
			"vote": {"eligible": pending_reason == "" and vote_wait_reason(state) == "",
				"disabled_reason": pending_reason if pending_reason != "" else vote_wait_reason(state)},
			"withdraw": {"eligible": pending_reason == "", "disabled_reason": pending_reason},
		},
		"lobby_factions": lobby_rows}

static func proposal_cost(law: Law) -> float:
	var base := CONSTITUTIONAL_PROPOSAL_COST if law != null and law.tier == "constitutional" else STATUTORY_PROPOSAL_COST
	return base + (Clauses.pc_cost(law.clause_ids) if law != null else 0.0)

static func _preview(state: GameState, law: Law) -> Dictionary:
	var canonical := _canonicalized_record(law)
	if canonical != null:
		law = canonical
	var projection := _projection(state, law)
	var effect_rows: Array = []
	for key in ["gdp_growth_delta", "unemployment_delta", "inflation_delta",
		"budget_revenue_delta", "budget_expenditure_delta", "one_time_debt_pct_delta"]:
		var value := float(law.effects.get(key, 0.0))
		if not is_zero_approx(value):
			effect_rows.append({"key": key, "value": value})
	for pair in [["faction_loyalty_deltas", "loyalty"], ["faction_power_deltas", "power"]]:
		var deltas: Dictionary = law.effects.get(pair[0], {})
		for faction_id in deltas:
			var faction_name := String(faction_id).replace("_", " ").capitalize()
			for faction in state.country.factions:
				if faction.id == faction_id:
					faction_name = faction.name
					break
			effect_rows.append({"key": "faction_%s" % pair[1], "subject": faction_name,
				"value": float(deltas[faction_id])})
	for modifier in law.effects.get("modifiers", []):
		if modifier is Dictionary:
			effect_rows.append({"key": String(modifier.get("target", "modifier")),
				"value": float(modifier.get("magnitude", 0.0)),
				"delay": int(modifier.get("onset_delay", 0))})
	return {"bill": law.to_dict(), "effects": effect_rows,
		"policy_delivery": PolicyConsequences.preview_rows(state, law.id),
		"record_rule": Trail.record_rule(),
		"votes_for": projection["votes_for"], "votes_against": projection["votes_against"],
		"threshold": projection["threshold"], "passed": projection["passed"],
		"breakdown": projection["breakdown"].duplicate(true),
		"rebellions": projection["rebellions"].duplicate(true),
		"favour_wings": Favours.wings_on(state, law.id),
		"political_capital_cost": proposal_cost(law)}

static func _candidate(state: GameState, bill_id: String) -> Dictionary:
	if state == null or state.country == null:
		return _error("No campaign is active.")
	var law := _canonical_law(bill_id)
	if law == null:
		return _error("Unknown bill: %s." % bill_id)
	var reason := _availability_reason(state, law)
	return _error(reason) if reason != "" else {"ok": true, "law": law}

## The authored bill as a fresh Law, or null.
static func catalog_law(bill_id: String) -> Law:
	return _canonical_law(bill_id)

static func _canonical_law(bill_id: String) -> Law:
	var catalog := _catalog()
	if catalog.is_empty() or not _catalog_index.has(bill_id):
		return null
	return Law.from_catalog(catalog[int(_catalog_index[bill_id])])

static func _canonicalized_record(source: Law) -> Law:
	if source == null:
		return null
	var law := _canonical_law(source.id)
	if law == null:
		return null
	law = Clauses.compose(law, source.clause_ids)
	law.status = source.status
	law.lobbying_bonus = source.lobbying_bonus.duplicate(true)
	law.votes_for = source.votes_for
	law.votes_against = source.votes_against
	law.proposed_by = source.proposed_by
	law.proposed_turn = source.proposed_turn
	law.enacted_turn = source.enacted_turn
	return law

static func _content_reason(state: GameState, law: Law) -> String:
	var faction_ids := {}
	for faction in state.country.factions:
		faction_ids[faction.id] = true
	for key in ["faction_loyalty_deltas", "faction_power_deltas"]:
		for faction_id in law.effects.get(key, {}):
			if not faction_ids.has(faction_id):
				return "%s references unknown faction '%s'." % [law.id, faction_id]
	return ""

static func _availability_reason(state: GameState, law: Law) -> String:
	if law.tier == "executive_order":
		return "Executive orders are not available."
	if not (law.tier in ["statutory", "constitutional"]):
		return "This kind of measure is not available."
	if state.pending_law != null and state.pending_law.id != law.id:
		return "Another bill is already before parliament."
	for enacted in state.enacted_laws:
		if enacted.id == law.id:
			return "This law is already in force."
	return ""

static func _pending(state: GameState) -> Law:
	if state == null or state.player == null or not state.player.in_government:
		return null
	if state.pending_law == null or state.pending_law.status != "proposed":
		return null
	return state.pending_law

static func _projection(state: GameState, law: Law) -> Dictionary:
	var ideology := Faction.Ideology.new()
	ideology.economic = law.ideology_economic
	ideology.social = law.ideology_social
	var stakes := {}
	var loyalty_deltas: Dictionary = law.effects.get("faction_loyalty_deltas", {})
	for faction in state.country.factions:
		var affinity := 1.0 - faction.effective_ideology().distance_to(ideology) / ParliamentaryVoteScript.MAX_DISTANCE
		var authored := float(loyalty_deltas.get(faction.id, 0.0))
		var coalition := 0.08 if faction.in_coalition else -0.03
		stakes[faction.id] = clampf((affinity - 0.5) * 0.28 + authored + coalition, -0.25, 0.25)
	var lobbying: Dictionary = law.lobbying_bonus.duplicate(true)
	for id in TrailDemands.withholding(state, law):
		lobbying[id] = TrailReactors.WITHHOLD_LEAN
	var motion := {"id": law.id, "ideology": ideology, "stakes": stakes,
		"lobbying_bonus": lobbying,
		"favour_wings": Favours.wings_on(state, law.id),
		"sponsor_id": law.proposed_by if law.proposed_by != "" else state.player.faction_id,
		"player_faction_id": state.player.faction_id,
		"required_fraction": 2.0 / 3.0 if law.tier == "constitutional" else 0.5}
	return ParliamentaryVoteScript.project(state.country.factions, motion)

static func _apply_effects_once(state: GameState, law: Law) -> void:
	EffectBundle.apply(state, law.effects, law.name, law.id)

static func _apply_rebellion_penalties(state: GameState, rebellions: Array) -> void:
	var rebel_ids := {}
	for row in rebellions:
		rebel_ids[String(row["wing_id"])] = true
	for faction in state.country.factions:
		for wing in faction.wings:
			if rebel_ids.has(wing.id):
				CauseLedger.set_value(state, wing, "loyalty", maxf(-1.0, wing.loyalty - 0.025), CauseLedger.cause("vote", "vote_rebellion"))

## The validated catalogue, shared and read-only: callers copy what they keep
## (Law.from_catalog deep-copies effects). Validated once per cache array.
static func _catalog() -> Array:
	if not _catalog_cache.is_empty() and is_same(_catalog_cache, _catalog_checked):
		return _catalog_cache
	var raw: Variant = _catalog_cache
	if _catalog_cache.is_empty():
		var content: Dictionary = ContentRepositoryScript.load_all()
		raw = content.get("catalogs", {}).get("bills", [])
	_catalog_error = _validate_catalog(raw)
	if _catalog_error != "":
		return []
	_catalog_cache = (raw as Array).duplicate(true)
	_catalog_checked = _catalog_cache
	_catalog_index.clear()
	for i in range(_catalog_cache.size()):
		_catalog_index[String(_catalog_cache[i]["id"])] = i
	return _catalog_cache

static func _validate_catalog(raw: Variant) -> String:
	if not (raw is Array) or raw.is_empty():
		return "Bill catalogue is unavailable."
	var ids := {}
	for index in range(raw.size()):
		var row: Variant = raw[index]
		if not (row is Dictionary):
			return "Bill catalogue row %d is not an object." % index
		var bill_id := String(row.get("id", ""))
		if bill_id == "" or String(row.get("name", "")) == "" or String(row.get("description", "")) == "":
			return "Bill catalogue row %d has incomplete identity text." % index
		if ids.has(bill_id):
			return "Bill catalogue contains duplicate id '%s'." % bill_id
		ids[bill_id] = true
		if not String(row.get("tier", "")) in ["statutory", "constitutional", "executive_order"]:
			return "Bill '%s' has an unsupported tier." % bill_id
		var ideology: Variant = row.get("ideology")
		if not (ideology is Dictionary):
			return "Bill '%s' has no ideology object." % bill_id
		for axis in ["economic", "social"]:
			var value: Variant = ideology.get(axis)
			if not (typeof(value) in [TYPE_INT, TYPE_FLOAT]) or not is_finite(float(value)) or absf(float(value)) > 1.0:
				return "Bill '%s' has invalid %s ideology." % [bill_id, axis]
		var effects: Variant = row.get("effects")
		if not (effects is Dictionary):
			return "Bill '%s' has no effects object." % bill_id
		for key in ["gdp_growth_delta", "unemployment_delta", "inflation_delta", "budget_revenue_delta", "budget_expenditure_delta", "one_time_debt_pct_delta"]:
			if effects.has(key) and (not (typeof(effects[key]) in [TYPE_INT, TYPE_FLOAT]) or not is_finite(float(effects[key]))):
				return "Bill '%s' has invalid effect '%s'." % [bill_id, key]
		for key in ["faction_loyalty_deltas", "faction_power_deltas"]:
			var deltas: Variant = effects.get(key, {})
			if not (deltas is Dictionary):
				return "Bill '%s' has invalid %s." % [bill_id, key]
			for faction_id in deltas:
				var delta: Variant = deltas[faction_id]
				if String(faction_id) == "" or not (typeof(delta) in [TYPE_INT, TYPE_FLOAT]) or not is_finite(float(delta)):
					return "Bill '%s' has malformed faction delta." % bill_id
		var modifiers: Variant = effects.get("modifiers", [])
		if not (modifiers is Array):
			return "Bill '%s' has invalid modifiers." % bill_id
		for modifier in modifiers:
			if not (modifier is Dictionary) or String(modifier.get("id", "")) == "" or String(modifier.get("target", "")) == "":
				return "Bill '%s' has a malformed modifier." % bill_id
			var magnitude: Variant = modifier.get("magnitude")
			if not (typeof(magnitude) in [TYPE_INT, TYPE_FLOAT]) or not is_finite(float(magnitude)):
				return "Bill '%s' has a non-finite modifier." % bill_id
			if typeof(modifier.get("source", "")) != TYPE_STRING or String(modifier.get("source", "")) == "":
				return "Bill '%s' has an invalid modifier source." % bill_id
			var portfolio: Variant = modifier.get("portfolio", null)
			if portfolio != null and typeof(portfolio) != TYPE_STRING:
				return "Bill '%s' has an invalid modifier portfolio." % bill_id
			if typeof(modifier.get("institutional", true)) != TYPE_BOOL:
				return "Bill '%s' has an invalid institutional flag." % bill_id
			var source_id: Variant = modifier.get("source_id", null)
			if source_id != null and typeof(source_id) != TYPE_STRING:
				return "Bill '%s' has an invalid modifier source id." % bill_id
			for timing in ["onset_delay", "ramp_duration", "decay_duration", "age"]:
				var timing_value: Variant = modifier.get(timing, 0)
				if not (typeof(timing_value) in [TYPE_INT, TYPE_FLOAT]) or float(timing_value) != floorf(float(timing_value)) or int(timing_value) < 0:
					return "Bill '%s' has invalid modifier timing." % bill_id
			var hold: Variant = modifier.get("hold_duration", null)
			if hold != null and (not (typeof(hold) in [TYPE_INT, TYPE_FLOAT]) or float(hold) != floorf(float(hold)) or int(hold) < 0):
				return "Bill '%s' has invalid modifier hold duration." % bill_id
	return ""

static func _error(message: String) -> Dictionary:
	return {"ok": false, "error": message}

## The Division's clause drop: the pending bill without one clause. Lobbying and
## favours stay; the PC paid for the clause is not refunded. (Its words are the
## Division's, in presentation/stage/division.gd.)
static func drop_clause(state: GameState, clause_id: String) -> Dictionary:
	var law := _pending(state)
	if law == null or not clause_id in law.clause_ids:
		return {"ok": false}
	law.clause_ids.erase(clause_id)
	state.pending_law = _canonicalized_record(law)
	var record := Trail.find_open(state, "law", law.id)
	if not record.is_empty():  # the open promise follows the bill it is now about
		var bill := state.pending_law
		record["claim"]["preview"] = OptionPreview.rows(state, {"id": bill.id, "effects": bill.effects}, "")
		record["claim"]["who"] = TrailLaws.who(state, bill)
		record["claim"]["horizon_months"] = TrailLaws.horizon_months(bill)
		record["cost"]["money_m"] = float(bill.effects.get("budget_expenditure_delta", 0.0))
	return {"ok": true}
