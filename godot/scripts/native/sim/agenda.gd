class_name Agenda
extends RefCounted
## Dated beats through the month.
## Kept in campaign_meta, which is already saved and deep-copied, as parliament's
## schedule was. The books still close on the 1st; beats are the month's events.

const KEY := "agenda"
const SEQ_KEY := "agenda_seq"
const LINES_KEY := "beat_lines"
## Foreign beats' lines: world news for the ticker, apart from reports and arrivals.
const WORLD_LINES_KEY := "world_beat_lines"
## Same-day order: parliament first, then arrivals, then reports, the world, the poll.
const KINDS := ["bill_verdicts", "bill_vote", "government_vote", "follow_up", "situation_arrives", "move_reports", "foreign_acts", "power_moves", "poll"]
## Beats the player may see coming. Arrivals and foreign plans are never announced.
const KNOWN_KINDS := ["bill_verdicts", "bill_vote", "government_vote", "move_reports", "poll"]
const LABELS := {"bill_verdicts": "Partners' verdicts", "bill_vote": "Vote", "government_vote": "Vote", "move_reports": "Report", "poll": "Poll"}
const MONTHS := ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]


static func _beats(state: GameState) -> Array:
	var raw: Variant = state.campaign_meta.get(KEY, [])
	return raw if raw is Array else []


static func schedule(state: GameState, day_index: int, kind: String, data: Dictionary = {}) -> String:
	if not kind in KINDS:
		push_error("unknown beat kind %s" % kind)
		return ""
	var seq := int(state.campaign_meta.get(SEQ_KEY, 0)) + 1
	state.campaign_meta[SEQ_KEY] = seq
	var beats := _beats(state)
	beats.append({"id": "%s:%d" % [kind, seq], "day_index": day_index, "kind": kind, "seq": seq,
		"data": data.duplicate(true)})
	state.campaign_meta[KEY] = beats
	return "%s:%d" % [kind, seq]


static func take_due(state: GameState) -> Array:
	var due: Array = []
	var rest: Array = []
	for b in _beats(state):
		(due if int(b["day_index"]) <= state.day_index else rest).append(b)
	due.sort_custom(_before)
	state.campaign_meta[KEY] = rest
	return due


static func _before(a: Dictionary, b: Dictionary) -> bool:
	if int(a["day_index"]) != int(b["day_index"]):
		return int(a["day_index"]) < int(b["day_index"])
	var ka := KINDS.find(String(a["kind"]))
	var kb := KINDS.find(String(b["kind"]))
	return ka < kb if ka != kb else int(a["seq"]) < int(b["seq"])


static func cancel(state: GameState, kind: String) -> void:
	state.campaign_meta[KEY] = _beats(state).filter(func(b): return String(b["kind"]) != kind)


static func has_kind(state: GameState, kind: String, key := "", value: Variant = null) -> bool:
	return _beats(state).any(func(b): return String(b["kind"]) == kind \
		and (key == "" or (b["data"] as Dictionary).get(key) == value))


static func upcoming(state: GameState, limit := 5) -> Array:
	var known := _beats(state).filter(func(b): return String(b["kind"]) in KNOWN_KINDS)
	known.sort_custom(_before)
	var out: Array = []
	for b in known.slice(0, limit):
		out.append({"day_index": int(b["day_index"]), "kind": String(b["kind"]),
			"label": String((b["data"] as Dictionary).get("label", LABELS[b["kind"]])),
			"date_text": date_text(state, int(b["day_index"]))})
	return out


## Day index of day `day` of the current month, clamped to the month.
static func day_of_month(state: GameState, day: int) -> int:
	var last := Calendar.days_in_month(state.year, state.month)
	return state.day_index - state.day + clampi(day, 1, last)


## "14 Mar" for a day index in this month or a later one.
static func date_text(state: GameState, day_index: int) -> String:
	var y := state.year
	var m := state.month
	var d := state.day + (day_index - state.day_index)
	while d > Calendar.days_in_month(y, m):
		d -= Calendar.days_in_month(y, m)
		m += 1
		if m > 12:
			m = 1
			y += 1
	return "%d %s" % [d, MONTHS[m - 1]]


static func note(state: GameState, line: String) -> void:
	var lines: Array = state.campaign_meta.get(LINES_KEY, [])
	lines.append(line)
	state.campaign_meta[LINES_KEY] = lines


static func lines(state: GameState) -> Array:
	return (state.campaign_meta.get(LINES_KEY, []) as Array).duplicate()


## At the close: the past month's lines and taken moves are done.
static func reset_month(state: GameState) -> void:
	state.campaign_meta[LINES_KEY] = []
	state.campaign_meta[WORLD_LINES_KEY] = []
	# A late move still due to report keeps its row until the report fills it.
	state.campaign_meta["moves_taken"] = (state.campaign_meta.get("moves_taken", []) as Array).filter(
		func(r): return String(r.get("result", "")) == "")


static func note_world(state: GameState, line: String) -> void:
	var lines: Array = state.campaign_meta.get(WORLD_LINES_KEY, [])
	lines.append(line)
	state.campaign_meta[WORLD_LINES_KEY] = lines


static func world_lines(state: GameState) -> Array:
	return (state.campaign_meta.get(WORLD_LINES_KEY, []) as Array).duplicate()
