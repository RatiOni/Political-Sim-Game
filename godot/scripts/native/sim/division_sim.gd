class_name DivisionSim
extends RefCounted
## The Division: a close vote on your own bill, or in opposition on the government's,
## which the Parliament moment lets you watch and sway (NativeGame.hold_divisions).
## The vote itself is the ordinary one; this only says when it is close and keeps it waiting.

## Close: the ayes within this many of the number needed, either way.
const CLOSE_MARGIN := 12
## Moves the player may make in one division.
const MAX_MOVES := 3
const MOVES_KEY := "division_moves"  # campaign_meta: {bill, turn, used, ayes}; cleared with the vote


## The bill a Division can be about, or null: yours in office, the government's out of it.
static func pending(state: GameState) -> Law:
	var law := state.pending_law if state.player.in_government else state.opposition.government_bill
	return law if law != null and law.status == "proposed" else null


## The text that will be voted on: the catalogue's, amended if you offered an amendment.
static func drafted(state: GameState) -> Law:
	var law := pending(state)
	var copy: Law = LawActions.canonical(law) if law != null else null
	if copy != null and not state.player.in_government and state.opposition.response == "amend":
		OppositionActions.apply_amendment(state, copy)
	return copy


static func is_close(state: GameState) -> bool:
	var law := drafted(state)
	if law == null:
		return false
	var projection := LawActions.projection(state, law)
	return absi(int(projection["votes_for"]) - int(projection["threshold"])) <= CLOSE_MARGIN


## Day index of the pending vote's beat, or -1.
static func vote_day(state: GameState) -> int:
	if state.player.in_government:
		return LawActions.vote_day_index(state)
	for b in Agenda.upcoming(state, 99):
		if b["kind"] == "government_vote":
			return int(b["day_index"])
	return -1


## True while the vote's day has come and it still waits for the moment.
static func waiting(state: GameState) -> bool:
	var day := vote_day(state)
	return pending(state) != null and day >= 0 and day <= state.day_index \
		and state.domestic.pending_formation.is_empty()


## Whether moves can be made now: on your bill once its day has come (or with none
## booked), on the government's while it waits on its day.
static func votable(state: GameState) -> bool:
	if state.player.in_government:
		return LawActions.vote_wait_reason(state) == "" and state.domestic.pending_formation.is_empty()
	return waiting(state)


## Puts a beat taken today back on the agenda as it was, to run after the vote.
static func requeue(state: GameState, beat: Dictionary) -> void:
	var beats: Array = state.campaign_meta.get(Agenda.KEY, [])
	beats.append(beat)
	state.campaign_meta[Agenda.KEY] = beats


static func moves_left(state: GameState) -> int:
	return MAX_MOVES - int(_moves(state).get("used", 0))


## Each bloc's vote as the chamber stood before the first move; empty before one.
static func opening(state: GameState) -> Dictionary:
	return _moves(state).get("ayes", {})


static func use_move(state: GameState, opening_ayes: Dictionary) -> void:
	var law := pending(state)
	state.campaign_meta[MOVES_KEY] = {"bill": law.id, "turn": law.proposed_turn,
		"used": int(_moves(state).get("used", 0)) + 1, "ayes": opening_ayes}


static func _moves(state: GameState) -> Dictionary:
	var row: Dictionary = state.campaign_meta.get(MOVES_KEY, {})
	var law := pending(state)
	var same := law != null and String(row.get("bill", "")) == law.id and int(row.get("turn", -1)) == law.proposed_turn
	return row if same else {}
