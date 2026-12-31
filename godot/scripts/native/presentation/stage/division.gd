extends RefCounted
## What the Division shows, and every new line of its text.

const TEXT := {
	"title": "Division",
	"count": "AYE %d   NO %d   %d TO PASS",
	"moves": "Moves left: %d",
	"no_moves": "No moves left.",
	"no_vote": "No vote is waiting.",
	"no_clause": "That clause is not on the bill.",
	"unknown": "That cannot be done here.",
	"call_in": "Call in",
	"ask": "Ask",
	"drop": "Drop: %s",
	"vote": "Let them vote",
	"close": "Close",
	"aye": "Aye",
	"no": "No",
	"says": "%s: “%s”",
	"passed": "Carried, %d to %d.",
	"defeated": "Defeated, %d to %d.",
	"anyway": "%s would have backed you anyway.",
	"anyway_owed": "%s would have backed you anyway. You still owe them.",
	"anyway_owed_some": "%s would have backed you anyway. You still owe %s.",
	"nobody": "Nobody on the fence came over for free.",
	"and": "%s and %s",
	"hint_aye": ["We're with you.", "Count us in.", "You have our votes."],
	"hint_no": ["Don't look to us.", "We can't wear this.", "Not this time."],
	"hint_waver": ["We're still talking it over.", "Ask us nicely.", "That depends."],
	# In opposition, on the government's bill.
	"opp_moves": "Moves left: %d · %.0f PC",
	"court": "Court · %.0f PC",
	"priced": "%s · %.0f PC",
	"respond": {"support": "Support", "oppose": "Oppose", "amend": "Amend"},
	"declared": {"": "Your answer:", "support": "You are backing it.", "oppose": "You are opposing it.",
		"amend": "You are offering an amendment."},
	"opp_anyway": "%s would have voted no anyway.",
	"opp_nobody": "Nobody on the fence would have voted no anyway.",
	"opp_hint_aye": ["We're backing this one.", "This one has our votes.", "We'll vote it through."],
	"opp_hint_no": ["We can't back this one.", "They won't get our votes.", "Not for us, not this time."],
	"opp_hint_waver": ["We're still talking it over.", "Make your case.", "That depends."],
}
## The reaction lines' words for each move.
const LABELS := {"call_in": "calling in a favour", "ask": "asking for a favour", "drop": "dropping a clause",
	"court": "the approach to a governing bloc", "respond": "the opposition's answer to the bill"}
## Blocs left uncounted until the vote: the closest ones.
const FENCE := 3


## Empty unless the pending bill's vote can be held now. In opposition the
## government's bill, with your answer to it in place of clauses to drop.
static func read_model(state: GameState) -> Dictionary:
	var drafted := DivisionSim.drafted(state)
	if drafted == null or not DivisionSim.votable(state):
		return {}
	var governing := state.player.in_government
	var projection := LawActions.projection(state, drafted)
	var clauses: Array = []
	for id in drafted.clause_ids if governing else []:
		clauses.append({"id": id, "name": String(Clauses.find(id).get("name", id))})
	var out := {
		"bill_id": drafted.id, "bill_name": drafted.name,
		"due": DivisionSim.waiting(state), "close": DivisionSim.is_close(state),
		"votes_for": projection["votes_for"], "votes_against": projection["votes_against"],
		"threshold": projection["threshold"], "moves_left": DivisionSim.moves_left(state),
		"clauses": clauses, "blocs": _blocs(state, drafted.id, projection),
	}
	if not governing:
		var responses := {}
		for r in OppositionActions.RESPONSE_COSTS:
			responses[r] = {"cost": OppositionActions.RESPONSE_COSTS[r], "reason": OppositionActions.response_reason(state, r)}
		out.merge({"opposition": true, "response": state.opposition.response, "pc": state.player.political_capital,
			"court_cost": OppositionActions.COURT_COST, "responses": responses})
	return out


## Each voting bloc (a party without blocs votes as one), the closest last.
static func _blocs(state: GameState, bill_id: String, projection: Dictionary) -> Array:
	var favours := Favours.wings_on(state, bill_id)
	var out: Array = []
	for row in projection["breakdown"]:
		var f := Elections._faction(state, String(row["faction_id"]))
		if (row["wings"] as Array).is_empty():
			out.append(_bloc(state, bill_id, f, "", f.name, int(row["seats"]), float(row["lean"]), favours))
			continue
		for wing in row["wings"]:
			if int(wing["seats"]) > 0:
				out.append(_bloc(state, bill_id, f, String(wing["wing_id"]), String(wing["name"]),
					int(wing["seats"]), float(wing["lean"]), favours))
	out.sort_custom(func(a, b):
		var x := absf(a["lean"])
		var y := absf(b["lean"])
		return x > y if x != y else String(a["id"]) < String(b["id"]))
	var opening := DivisionSim.opening(state)
	for i in out.size():
		out[i]["fence"] = i >= out.size() - FENCE
		out[i]["opening_aye"] = bool(opening.get(out[i]["id"], out[i]["aye"]))
	return out


static func _bloc(state: GameState, bill_id: String, f: Faction, wing_id: String, bloc_name: String,
		seats: int, lean: float, favours: Dictionary) -> Dictionary:
	var governing := state.player.in_government
	var id := wing_id if wing_id != "" else f.id
	var leader := BlocLeaders.row_for(wing_id)
	# In opposition only a favour you called in counts; the whip against of one you courted is not.
	var favoured := favours.has(wing_id) if governing \
		else String(state.opposition.courted.get(wing_id, {}).get("called_on", "")) == bill_id
	var restive := wing_id != "" and BlocLeaders.form(state, wing_id) == "restive"
	var out := {
		"id": id, "wing_id": wing_id, "faction_id": f.id,
		"name": bloc_name, "party": f.name, "seats": seats, "lean": lean, "aye": lean >= 0.0,
		"person": String(leader.get("id", id)),
		"leader": String(leader.get("name", "")), "gender": String(leader.get("gender", "")),
		"hint": _hint(state.turn, bill_id, id, lean, restive, not governing),
		# How it would vote without that favour: yours pull towards you, theirs away from the bill.
		"favour": favoured, "free_aye": lean - (Favours.FAVOUR_LEAN if favoured else 0.0) * (1.0 if governing else -1.0) >= 0.0,
		"own": f.id == state.player.faction_id,
	}
	if governing:
		out["call_in"] = Favours.call_in_reason(state, wing_id) if wing_id != "" else TEXT["no_vote"]
		out["ask"] = Favours.ask_reason(state, wing_id) if wing_id != "" else TEXT["no_vote"]
		out["you_owe"] = not Favours.live(state, wing_id, Favours.YOU_OWE).is_empty()
	else:
		out["call_in"] = OppositionActions.call_in_reason(state, wing_id, "bill") if wing_id != "" else TEXT["no_vote"]
		out["court"] = OppositionActions.court_reason(state, wing_id) if wing_id != "" else TEXT["no_vote"]
		var found := f.wings.filter(func(w): return w.id == wing_id)
		out["refuses"] = not found.is_empty() and found[0].loyalty > BlocLeaders.LOYAL_ABOVE
		out["you_owe"] = false
	return out


## What a bloc's leader lets on. Some bluff (restive ones more often), the same
## way every time for the same bill and month: no dice.
static func _hint(turn: int, bill_id: String, id: String, lean: float, restive: bool, opposition := false) -> String:
	var salt := absi(hash("%s|%s|%d" % [bill_id, id, turn]))
	var bluffs := salt % (2 if restive else 4) == 0
	var kind := "opp_hint_" if opposition else "hint_"
	var pool: Array = TEXT[kind + ("aye" if (lean >= 0.0) != bluffs else "no")]
	if absf(lean) < 0.05:
		pool = TEXT[kind + "waver"]
	return pool[(salt >> 3) % pool.size()]


## One line after the result: who would have backed you anyway (in opposition, voted
## no anyway), judged on each bloc's vote as the chamber opened (one your moves won
## over did not). A favour that bought nothing is named first.
static func anyway_line(blocs: Array, opposition := false) -> String:
	var kind := "opp_" if opposition else ""
	var yours := blocs.filter(func(b): return b["opening_aye"] != opposition)
	var wasted := yours.filter(func(b): return b["favour"] and b["free_aye"] != opposition)
	if not wasted.is_empty():
		var owed := wasted.filter(func(b): return b["you_owe"])
		if owed.is_empty():
			return TEXT[kind + "anyway"] % _names(wasted)
		if owed.size() == wasted.size():
			return TEXT["anyway_owed"] % _names(wasted)
		return TEXT["anyway_owed_some"] % [_names(wasted), _names(owed, true)]
	var free := yours.filter(func(b): return b["fence"] and b["aye"] != opposition and not b["favour"] and not b["own"])
	return TEXT[kind + "nobody"] if free.is_empty() else TEXT[kind + "anyway"] % _names(free)


## "The Grange and the Circle": only the first keeps its capital article, and
## not even that in the middle of a sentence (`mid`).
static func _names(blocs: Array, mid := false) -> String:
	var names: Array = blocs.map(func(b): return String(b["name"]))
	for i in range(0 if mid else 1, names.size()):
		if names[i].begins_with("The "):
			names[i] = "the " + names[i].substr(4)
	if names.size() == 1:
		return names[0]
	return TEXT["and"] % [", ".join(names.slice(0, -1)), names[-1]]
