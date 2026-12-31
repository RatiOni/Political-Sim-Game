extends RefCounted
## The Division's moves and its vote (NativeGame.stage_action("division", ...)).

const DivisionView = preload("res://scripts/native/presentation/stage/division.gd")
const NativeGameScript = preload("res://scripts/native/native_game.gd")
const LABELS := DivisionView.LABELS


static func act(state: GameState, kind: String, args: Dictionary) -> Dictionary:
	if kind == "resolve":
		return _resolve(state)
	if DivisionSim.pending(state) == null or not DivisionSim.votable(state):
		return _error(DivisionView.TEXT["no_vote"])
	if DivisionSim.moves_left(state) <= 0:
		return _error(DivisionView.TEXT["no_moves"])
	# How the chamber stood before your first move, for "would have backed you anyway".
	var opening := DivisionSim.opening(state)
	if opening.is_empty():
		for bloc in DivisionView.read_model(state).get("blocs", []):
			opening[bloc["id"]] = bloc["aye"]
	var result: Dictionary
	# Each move refuses the side it does not belong to, on its own.
	match kind:
		"call_in":
			result = DomesticPoliticsActions.act(state, "favour_call_in", args) if state.player.in_government \
				else OppositionActions.call_in_courted(state, String(args.get("wing_id", "")), "bill")
		"ask":
			result = DomesticPoliticsActions.act(state, "favour_ask", args)
		"court":
			result = OppositionActions.court_bloc(state, String(args.get("wing_id", "")))
		"respond":
			result = OppositionActions.respond(state, String(args.get("response", "")))
		"drop":
			result = LawActions.drop_clause(state, String(args.get("clause_id", "")))
			if not result["ok"]:
				return _error(DivisionView.TEXT["no_clause"])
		_:
			return _error(DivisionView.TEXT["unknown"])
	if result.get("ok", false):
		DivisionSim.use_move(state, opening)
	return result


## Runs the waiting vote and everything that waited behind it, as the day would have.
static func _resolve(state: GameState) -> Dictionary:
	if not DivisionSim.waiting(state):
		return _error(DivisionView.TEXT["no_vote"])
	var beats := NativeGameScript.run_beats(state)
	var vote: Dictionary = beats.get("vote", beats.get("government_vote", {}))
	state.campaign_meta.erase(DivisionSim.MOVES_KEY)
	# `why`: a situation or incident that waited behind the vote is told as the day would have.
	return {"ok": true, "vote": vote, "why": beats.get("why", []), "quiet": true}


static func _error(message: String) -> Dictionary:
	return {"ok": false, "error": message}
