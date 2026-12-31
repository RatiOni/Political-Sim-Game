class_name TrailDemands
extends RefCounted
## Coalition deals and partner demands (trail slice 2a: the deal half of S2-4
## and S2-9). When the player forms a government, the deal is a commitment.
## Each pivotal partner (one whose seats the majority needs) states one demand:
## a minister of its own if the cabinet has none, else a programme in the
## region where it is strongest. At the deadline a met demand earns a bounded
## rise in loyalty; an unmet one draws a repair deadline, withheld votes on
## the next government bill, or a walk-out, by the partner's loyalty. No RNG.

## What an unmet demand risks, said where the player sees the demand. Votes are
## withheld only on a related bill (review S9; spec "same beneficiaries"): one
## whose authored effects move that party's loyalty, either way.
const UNMET_TEXT := "Leave it undone for %d months and they may vote against the next bill that touches them, or walk out of the coalition."


static func pivotal(state: GameState, coalition_ids: Array) -> Array[Faction]:
	var total := 0
	var seats := 0
	for f in state.country.factions:
		total += f.seats
		if f.id in coalition_ids:
			seats += f.seats
	var majority := total / 2 + 1
	var out: Array[Faction] = []
	for f in state.country.factions:
		if f.id in coalition_ids and f.id != state.player.faction_id and seats - f.seats < majority:
			out.append(f)
	return out


static func demand_for(state: GameState, f: Faction) -> Dictionary:
	var d := _ask(state, f)
	d["if_unmet"] = UNMET_TEXT % TrailReactors.DEMAND_MONTHS
	return d


static func _ask(state: GameState, f: Faction) -> Dictionary:
	if not state.ministers.any(func(m: Minister) -> bool: return m.faction_id == f.id):
		return {"faction_id": f.id, "party": f.name, "kind": "ministry",
			"text": "The %s want one of their own as a minister in the cabinet." % f.name}
	var region_id := _stronghold(state, f.id)
	return {"faction_id": f.id, "party": f.name, "kind": "programme", "region_id": region_id,
		"region": TrailText.region_name(region_id),
		"text": "The %s want a programme started in %s." % [f.name, TrailText.region_name(region_id)]}


## The governed region where the party polls best.
static func _stronghold(state: GameState, faction_id: String) -> String:
	var best := ""
	var best_share := -1.0
	var ids: Array = state.regions.keys()
	ids.sort()
	for id in ids:
		var r: RegionState = state.regions[id]
		if r.control == "separatist":
			continue
		var share := float(r.party_support.get(faction_id, 0.0))
		if share > best_share:
			best = String(id)
			best_share = share
	return best


## What each pivotal partner of a would-be coalition asks, for the formation screen.
static func for_coalition(state: GameState, coalition_ids: Array) -> Array:
	return pivotal(state, coalition_ids).map(func(f: Faction) -> Dictionary: return demand_for(state, f))


## Called when an election settles with the player leading the government.
static func open_deal(state: GameState, result: ElectionResult) -> Dictionary:
	for r in state.trail.records:
		if int(r.settled_turn) < 0 and String(r.kind) == "deal":
			Trail.settle(state, r, "abandoned", "A new election has overtaken the deal.")
	var partners: Array = result.coalition_faction_ids.filter(func(id: String) -> bool: return id != state.player.faction_id)
	var demands: Array = []
	for f in pivotal(state, result.coalition_faction_ids):
		var d := demand_for(state, f)
		d["deadline_turn"] = state.turn + TrailReactors.DEMAND_MONTHS
		d["status"] = "open"
		demands.append(d)
	var claim := {
		"text": "Govern with %s." % (", ".join(partners.map(func(id: String) -> String: return _name(state, id))) if not partners.is_empty() else "no partners"),
		"partners": partners, "demands": demands,
		"start_turn": state.turn, "review_turn": state.turn + TrailReactors.DEAL_REVIEW_MONTHS,
		"horizon_months": TrailReactors.DEAL_REVIEW_MONTHS,
		"who": partners.map(func(id: String) -> Dictionary: return {"kind": "party", "id": id, "side": "gains"}),
		"preview": _preview(demands),
	}
	var row := Trail.open_record(state, "deal", "deal:%d" % result.turn, "The coalition deal", claim,
		{"pc": 0.0, "money_m": 0.0, "workload": 0.0}, {"portfolio": "", "needs": ["partners"]})
	row["status"] = "delivering"
	row["reading"] = {"turn": state.turn, "share": _share(demands), "by_region": {}, "by_group": {}}
	return row


static func _name(state: GameState, id: String) -> String:
	for f in state.country.factions:
		if f.id == id:
			return f.name
	return id


static func _faction(state: GameState, id: String) -> Faction:
	for f in state.country.factions:
		if f.id == id:
			return f
	return null


static func met(state: GameState, d: Dictionary, since: int) -> bool:
	match String(d.kind):
		"ministry":
			return state.ministers.any(func(m: Minister) -> bool: return m.faction_id == String(d.faction_id))
		"programme":
			var region: RegionState = state.regions.get(String(d.region_id))
			return state.regional_programs.any(func(p: RegionState.RegionalProgram) -> bool: return p.region_id == String(d.region_id) and p.started_turn >= since) \
				or (region != null and region.programmes_done.any(func(x: Dictionary) -> bool: return int(x["month"]) >= since))
	return false


static func _share(demands: Array) -> float:
	if demands.is_empty():
		return 1.0
	return float(demands.filter(func(d: Dictionary) -> bool: return String(d.status) == "met").size()) / float(demands.size())


## The monthly pass for a deal row: a partner gone breaks it; a demand at its
## deadline is met, repaired, withheld or walked out on.
static func sync(state: GameState, row: Dictionary) -> void:
	var claim: Dictionary = row.claim
	for id in claim.partners:
		var f := _faction(state, String(id))
		if f == null or not f.in_coalition:
			Trail.settle(state, row, "broken", "The %s left the coalition." % _name(state, String(id)))
			return
	for d: Dictionary in claim.demands:
		if String(d.status) in ["open", "repair"] and met(state, d, int(claim.start_turn)):
			_meet(state, d)
		elif String(d.status) in ["open", "repair"] and state.turn >= int(d.deadline_turn):
			_react(state, d)
			if String(d.status) == "walked":
				Trail.settle(state, row, "broken", "The %s walked out: %s" % [String(d.party), String(d.text)])
				return
	row["reading"] = {"turn": state.turn, "share": _share(claim.demands), "by_region": {}, "by_group": {}}


static func _meet(state: GameState, d: Dictionary) -> void:
	d["status"] = "met"
	var f := _faction(state, String(d.faction_id))
	if f != null:
		CauseLedger.set_value(state, f, "loyalty", minf(1.0, f.loyalty + TrailReactors.DEMAND_MET_LOYALTY), CauseLedger.cause("kept", "demand_met", String(d.get("kind", ""))))


static func _react(state: GameState, d: Dictionary) -> void:
	var f := _faction(state, String(d.faction_id))
	if f == null:
		d["status"] = "unmet"
		return
	if f.loyalty < TrailReactors.WALK_LOYALTY:
		d["status"] = "walked"
		f.in_coalition = false
		state.ministers = state.ministers.filter(func(m: Minister) -> bool: return m.faction_id != f.id)
	elif String(d.status) == "open" and f.loyalty >= TrailReactors.REPAIR_LOYALTY:
		d["status"] = "repair"
		d["deadline_turn"] = state.turn + TrailReactors.REPAIR_MONTHS
	else:
		d["status"] = "withholding"


## Parties withholding their votes from the next related government bill. With
## no law, every withholding party (for the desk); with one, only those it touches.
static func withholding(state: GameState, law: Law = null) -> Array[String]:
	var out: Array[String] = []
	if state.trail == null:
		return out
	for r in state.trail.records:
		if int(r.settled_turn) < 0 and String(r.kind) == "deal":
			for d in r.claim.demands:
				if String(d.status) == "withholding" and (law == null or related(law, String(d.faction_id))):
					out.append(String(d.faction_id))
	return out


## After a government bill's vote: the votes withheld on it have been spent.
## A partner the bill did not touch keeps its grievance for the next one.
static func votes_spent(state: GameState, law: Law = null) -> void:
	for r in state.trail.records:
		if int(r.settled_turn) < 0 and String(r.kind) == "deal":
			for d in r.claim.demands:
				if String(d.status) == "withholding" and (law == null or related(law, String(d.faction_id))):
					d["status"] = "withheld"



## A bill relates to a party when its authored effects move that party's loyalty.
static func related(law: Law, faction_id: String) -> bool:
	return absf(float(law.effects.get("faction_loyalty_deltas", {}).get(faction_id, 0.0))) > 0.0


static func _preview(demands: Array) -> Array:
	var out: Array = []
	for d in demands:
		out.append({"text": String(d.text), "tone": 0})
		out.append({"text": String(d.if_unmet), "tone": -1})
	return out
