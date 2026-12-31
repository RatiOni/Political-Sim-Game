extends RefCounted
## The square (stage "square"): the crowd outside the Assembly in Vashtera for
## each live movement. A pure read of MovementsSim: it writes nothing. The
## feature's rules and all its new text are here.

const KEY := "square"
const SPEAK_COST := 5.0
const SPEAK_SHRINK := 0.1
## Once you have spoken to a crowd, this share of its figures goes home.
const LEAVING := 0.2
## In its first month a movement's crowd gathers from this share of its size.
const GATHER := 0.5

## Draft text. {demand} is MovementsSim.demand_text, a verb phrase.
const TEXT := {
	"demand": "They want the government to {demand}.",
	"speak": "Speak to them",
	"concede": "Promise to meet it",
	"wait": "Wait",
	"leave": "Go back inside",
	"not_live": "The crowd has gone home.",
	"forming": "Choose a government first.",
	"spoken": "You have spoken to them.",
	"capital": "Speaking takes {cost} political capital.",
	"opposition": "Only the government can promise that.",
	"promised": "You have already promised it.",
	"coming": "Their petition has not reached your desk yet.",
	"speak_label": "your speech in the square",
	"concede_label": "your promise to the square",
}
## Banner words per demand, in the pixel font (A-Z, space and ! only).
const BANNERS := {
	"minimum_wage_act": "A LIVING WAGE!",
	"agricultural_credit_act": "CREDIT FOR FARMS",
	"pension_indexation_act": "INDEX PENSIONS!",
	"industrial_recovery": "REOPEN THE WORKS",
	"school_building": "BUILD SCHOOLS!",
	"public_works": "WORK FOR ALL",
	"rail_spur": "BRING THE RAIL",
	"clinic_network": "CLINICS NOW!",
	"housing_programme": "HOMES FOR ALL",
	"industry_and_jobs": "MORE JOBS!",
	"education": "FUND OUR SCHOOLS",
	"infrastructure": "FIX THE ROADS",
	"regional_development": "INVEST IN US",
	"pensions": "RAISE PENSIONS!",
	"social_support": "HELP FAMILIES",
}


static func read_model(state: GameState) -> Dictionary:
	var rows: Array = []
	for m: Dictionary in MovementsSim.live(state):
		if String(m.status) != "live":
			continue
		var id := String(m.id)
		rows.append({"id": id, "name": _plain(String(m.name)),
			"demand": String(TEXT.demand).format({"demand": _plain(MovementsSim.demand_text(state, m))}),
			"banner": banner(String(m.demand.id)), "size": float(m.size), "shown": shown_size(state, m),
			"card": card_state(state, id), "spoken": has_spoken(state, id), "speak_reason": speak_reason(state, id),
			"concede_reason": concede_reason(state, id)})
	return {"movements": rows}


## Catalogue lines not yet written carry a tag the player should not see.
static func _plain(words: String) -> String:
	return words.replace("[draft] ", "")


static func banner(demand_id: String) -> String:
	if BANNERS.has(demand_id):
		return BANNERS[demand_id]
	var words := ""
	for c in demand_id.replace("_", " ").to_upper():
		if c == " " or c == "!" or (c >= "A" and c <= "Z"):
			words += c
	return words.left(18)


## Today's crowd: from last month's size to this month's, day by day.
static func shown_size(state: GameState, m: Dictionary) -> float:
	var size := float(m.size)
	var before := size * GATHER
	if int(m.formed_turn) != state.turn:
		# This month's close grew it if the hardship held, else thinned it (MovementsSim._tick).
		var held := MovementsSim._hardship(state, m) >= MovementsSim.FORM_HARDSHIP
		before = size / (1.0 + MovementsSim.GROWTH if held else 1.0 - MovementsSim.GROWTH)
	var last := Calendar.days_in_month(state.year, state.month)
	return lerpf(before, size, clampf(float(state.day - 1) / float(last - 1), 0.0, 1.0))


## Figures drawn for a movement of this size (sizes run about 0.003 to 0.15).
## Set by eye; tune from a capture.
static func heads(size: float) -> int:
	return clampi(roundi(10.0 + size * 800.0), 12, 96)


## Whether figure `i` of `count` has gone home once you have spoken: a scattered
## fifth, rounded up, so it shows at every size. 101 is a prime above any count,
## which makes the pick even.
static func gone_home(i: int, count: int) -> bool:
	return (i * 101 + 7) % count < ceili(count * LEAVING)


## The movement's question: "pending" on the desk, "coming" on its way, or "none".
static func card_state(state: GameState, id: String) -> String:
	for s in state.pending_situations:
		if s.event_id in MovementsSim.EVENTS and String(s.subject.get("movement_id", "")) == id:
			return "pending"
	var rows: Array = []
	rows.append_array(state.scheduled_events)
	for beat: Dictionary in Agenda._beats(state):
		rows.append(beat.data)
	for row: Dictionary in rows:
		var event_id := String(row.get("event_id", ""))
		if event_id in MovementsSim.EVENTS and String(row.get("subject", {}).get("movement_id", "")) == id \
				and EventsSim.audience_ok(state, EventsSim.event_by_id(event_id)):
			return "coming"
	return "none"


static func has_spoken(state: GameState, id: String) -> bool:
	return id in (state.campaign_meta.get(KEY, {}) as Dictionary).get("spoke", [])


## Why the player cannot speak to this crowd; "" when they can.
static func speak_reason(state: GameState, id: String) -> String:
	var reason := _closed(state, id)
	if reason != "":
		return reason
	if has_spoken(state, id):
		return TEXT.spoken
	if state.player.political_capital < SPEAK_COST:
		return String(TEXT.capital).format({"cost": "%.0f" % SPEAK_COST})
	return ""


## Why the player cannot give them what they ask (the card's Meet); "" when they can.
static func concede_reason(state: GameState, id: String) -> String:
	var reason := _closed(state, id)
	if reason != "":
		return reason
	if not state.player.in_government:
		return TEXT.opposition
	var m := MovementsSim.find(state, id)
	if String(m.answer) == "meet":
		return TEXT.promised
	# Asked of the last government, or not yet asked: the answer would be reset
	# (MovementsSim._hand_over) or the question could still lapse as ignored.
	if not bool(m.government) or card_state(state, id) == "coming":
		return TEXT.coming
	return ""


static func _closed(state: GameState, id: String) -> String:
	var m := MovementsSim.find(state, id)
	if m.is_empty() or String(m.status) != "live":
		return TEXT.not_live
	if not state.domestic.pending_formation.is_empty():
		return TEXT.forming
	return ""
