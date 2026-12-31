extends RefCounted

## The morning-after table's one move: two parties of the new government trade
## ministries in the month it was formed. A standing task stays with its
## ministry, so trading back restores the cabinet exactly.


static func act(state: GameState, kind: String, args: Dictionary) -> Dictionary:
	if kind != "swap":
		return {"ok": false, "error": "That cannot be done here."}
	# Any moment of the election month passes; only the table calls it.
	if not state.player.in_government or state.election_history.is_empty() \
			or state.election_history[-1].turn != state.turn:
		return {"ok": false, "error": "The cabinet is settled."}
	var a := CabinetActions._minister_for(state, String(args.get("a", "")))
	var b := CabinetActions._minister_for(state, String(args.get("b", "")))
	if a == null or b == null or a.faction_id == b.faction_id or not _partner(state, a) or not _partner(state, b):
		return {"ok": false, "error": "Only two parties of the new government can trade ministries."}
	var portfolio := a.portfolio
	var task := a.task
	a.portfolio = b.portfolio
	a.task = b.task
	b.portfolio = portfolio
	b.task = task
	_rename_stories(state, [a, b])
	return {"ok": true, "quiet": true}


## Open situations, waiting follow-ups and dated beats keep their minister, so
## their stored portfolio follows the minister (EventSubject).
static func _rename_stories(state: GameState, moved: Array) -> void:
	var subjects: Array = state.pending_situations.map(func(s: Situation) -> Dictionary: return s.subject)
	subjects.append_array(state.scheduled_events.map(func(row: Dictionary) -> Dictionary: return row.get("subject", {})))
	subjects.append_array(Agenda._beats(state).map(func(beat: Dictionary) -> Dictionary: return beat.data.get("subject", {})))
	for subject: Dictionary in subjects:
		for m: Minister in moved:
			if String(subject.get("minister_id", "")) == m.id:
				subject["portfolio"] = m.portfolio


static func _partner(state: GameState, m: Minister) -> bool:
	var f := Elections._faction(state, m.faction_id)
	return f != null and f.in_coalition
