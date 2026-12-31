class_name TrailState
extends RefCounted
## The commitment ledger. Rows are plain dictionaries, like
## DomesticPoliticsState.promises, so saves stay hand-readable and old saves
## need no migration: a missing "trail" key is an empty ledger.

const KINDS := ["law", "programme", "budget", "appointment", "promise", "deal", "favour", "movement"]
const OPEN_STATUSES := ["pending", "delivering", "on_track", "lagging"]
const SETTLED_STATUSES := ["kept", "partly_kept", "broken", "abandoned"]

var records: Array[Dictionary] = []
var next_id: int = 1


func to_dict() -> Dictionary:
	return {"records": records.duplicate(true), "next_id": next_id}


## null means malformed (the caller refuses the save). Missing means empty.
static func from_dict(data: Variant) -> TrailState:
	var out := TrailState.new()
	if data == null:
		return out
	if not data is Dictionary:
		return null
	var raw: Variant = data.get("records", [])
	if not raw is Array:
		return null
	for row in raw:
		if not row is Dictionary:
			return null
		out.records.append(row.duplicate(true))
	out.next_id = GameState._int_field(data, "next_id", 1)
	return out


func validation_errors(state: GameState) -> Array[String]:
	var errors: Array[String] = []
	if next_id < 1:
		errors.append("trail id counter is invalid")
	var ids := {}
	var open := 0
	var settled := 0
	var favours_open := 0
	var favours_settled := 0
	for r in records:
		var id := int(r.get("id", 0))
		if id < 1 or id >= next_id or ids.has(id):
			errors.append("trail record identity is invalid")
		ids[id] = true
		var status := String(r.get("status", ""))
		if String(r.get("kind", "")) not in KINDS or status not in OPEN_STATUSES + SETTLED_STATUSES:
			errors.append("trail record has an unknown kind or status")
		var opened := int(r.get("opened_turn", -1))
		if opened < 0 or opened > state.turn:
			errors.append("trail record has an invalid opening date")
		if not r.get("claim", null) is Dictionary or not r.get("reading", null) is Dictionary or not r.get("reviews", null) is Array:
			errors.append("trail record is missing its claim, reading or reviews")
			continue
		var share := float(r.reading.get("share", Trail.NO_READING))
		if not is_finite(share) or share > 1.000001 or (share < 0.0 and share != Trail.NO_READING):
			errors.append("trail record reading is out of range")
		var is_settled := int(r.get("settled_turn", -1)) >= 0
		if is_settled != (status in SETTLED_STATUSES):
			errors.append("trail record status disagrees with its settled date")
		if is_settled and (int(r.settled_turn) > state.turn or int(r.settled_turn) < opened):
			errors.append("trail record has an invalid settled date")
		if String(r.get("kind", "")) == Trail.FAVOUR:
			favours_settled += 1 if is_settled else 0
			favours_open += 0 if is_settled else 1
		elif is_settled:
			settled += 1
		else:
			open += 1
	if open > Trail.OPEN_LIMIT or settled > Trail.ARCHIVE_LIMIT \
			or favours_open > Trail.FAVOUR_OPEN_LIMIT or favours_settled > Trail.FAVOUR_ARCHIVE_LIMIT:
		errors.append("trail exceeds its bounds")
	return errors
