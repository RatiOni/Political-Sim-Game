class_name LegacySim
extends RefCounted
## Term reports at each general election and the one-time epilogue after the third
## (Early Access runs about 12 years and ends in March 2005,
## once that election is fought; play may continue afterwards).
## Deterministic: grades read the record against the ordinary-government trajectory.

const HORIZON_TURN := 3 * Elections.TERM_MONTHS # March 2005, from the March 1993 start
const OPPOSITION_SCALE := 10.0
const GRADE_FLOORS := [["A", 0.10], ["B", 0.035], ["C", -0.035], ["D", -0.10]]

const HEADLINES := {
	"government": {"A": "A government that turned the country's fortunes around.",
		"B": "A solid term, and better than most people expected.",
		"C": "An ordinary term in which nothing was won or thrown away.",
		"D": "A disappointing term that left the country no better off.",
		"E": "A failed term, and what people remember is what went wrong."},
	"opposition": {"A": "A formidable opposition that looked ready to govern.",
		"B": "A credible opposition, which kept the government honest.",
		"C": "An opposition that did not give ground.",
		"D": "A muddled opposition that hardly ever landed a blow.",
		"E": "An opposition in disarray."},
}

# [min average score, min share of terms governing, title], first match wins.
const TITLES := [
	[0.08, 0.6, "Architect of Modern Ardenia"],
	[0.08, 0.0, "The Conscience of the Republic"],
	[0.03, 0.6, "The Steady Hand"],
	[0.03, 0.0, "A Respected Voice"],
	[-0.03, 0.6, "Caretaker of the Republic"],
	[-0.03, 0.0, "A Long Parliamentary Career"],
	[-1e9, 0.6, "A Legacy Contested"],
	[-1e9, 0.0, "A Footnote of the Transition"],
]


static func grade(score: float) -> String:
	for floor_pair in GRADE_FLOORS:
		if score >= float(floor_pair[1]):
			return floor_pair[0]
	return "E"


static func term_report(state: GameState, was_governing: bool) -> Dictionary:
	var role := "government" if was_governing else "opposition"
	var score := PollsSim.record(state) if was_governing else OppositionSim.electoral_edge(state) * OPPOSITION_SCALE
	var g := grade(score)
	return {"turn": state.turn, "year": state.year, "role": role, "grade": g,
		"score": score, "headline": HEADLINES[role][g], "reasons": _reasons(state, was_governing)}


static func _reasons(state: GameState, was_governing: bool) -> Array[String]:
	if not was_governing:
		return ["Opposition credibility stands at %d%%." % roundi(state.opposition.credibility * 100.0)] as Array[String]
	var ordinary := PollsSim.ordinary_government(state)
	var out: Array[String] = []
	for row in [["Approval", PollsSim.government_approval(state), "approval"],
			["Household confidence", HouseholdsSim.national_confidence(state), "confidence"],
			["Stability", state.stability_value, "stability"]]:
		var gap := roundi((float(row[1]) - float(ordinary[row[2]])) * 100.0)
		out.append("%s %s an ordinary government by %d point%s." % [row[0], "beat" if gap >= 0 else "trailed", absi(gap), "" if absi(gap) == 1 else "s"])
	return out


static func record_term(state: GameState, was_governing: bool) -> Dictionary:
	var report := term_report(state, was_governing)
	var reports: Array = state.campaign_meta.get("term_reports", [])
	reports.append(report)
	state.campaign_meta["term_reports"] = reports
	return report


static func maybe_epilogue(state: GameState) -> Array[String]:
	# The third general election since the start, however a snap election moved it.
	if state.turn < HORIZON_TURN or state.election_history.size() < 3 or state.campaign_meta.has("epilogue"):
		return [] as Array[String]
	var reports: Array = state.campaign_meta.get("term_reports", [])
	var grades: Array = []
	var total := 0.0
	var governing := 0
	for r in reports:
		grades.append(String(r["grade"]))
		total += float(r["score"])
		governing += 1 if r["role"] == "government" else 0
	var average := total / reports.size() if reports.size() > 0 else 0.0
	var share := float(governing) / reports.size() if reports.size() > 0 else (1.0 if state.player.in_government else 0.0)
	var title := ""
	for row in TITLES:
		if average >= float(row[0]) and share >= float(row[1]):
			title = row[2]
			break
	var summary := "%d years after the Reckoning, %s is remembered as \"%s\"." % [state.year - 1993, state.player.name, title]
	state.campaign_meta["epilogue"] = {"year": state.year, "title": title, "summary": summary, "grades": grades,
		"stats": {"terms": reports.size(), "terms_governing": governing,
			"elections_won": state.player.elections_won, "average_score": average},
		"arcs": ending_arcs(state), "promises": ending_promises(state), "course": ending_course(state),
		"leaders": ending_leaders(state), "party": ending_party(state)}
	return ["EPILOGUE — %s" % summary] as Array[String]


static func acknowledge_epilogue(state: GameState) -> void:
	state.campaign_meta["epilogue_seen"] = true


## Review S6: once the votes are counted, an opposition term's grade takes in
## its result. The seat swing (as a share of the chamber) is added to the
## edge score, and a term that lost seats cannot grade A. A government term is
## graded on its record and left as it is.
const SEAT_SWING_WEIGHT := 1.0


static func settle_result(state: GameState, was_governing: bool, seat_change: int, total_seats: int) -> void:
	var reports: Array = state.campaign_meta.get("term_reports", [])
	if was_governing or reports.is_empty():
		return
	var report: Dictionary = reports[-1]
	var score := float(report["score"]) + float(seat_change) / float(maxi(1, total_seats)) * SEAT_SWING_WEIGHT
	var g := grade(score)
	if seat_change < 0 and g == "A":
		g = "B"
	report["score"] = score
	report["grade"] = g
	report["headline"] = HEADLINES["opposition"][g]
	var reasons: Array = report.get("reasons", [])
	if seat_change > 0:
		reasons.append("Your party gained %d seat%s." % [seat_change, "" if seat_change == 1 else "s"])
	elif seat_change < 0:
		reasons.append("Your party lost %d seat%s." % [-seat_change, "" if seat_change == -1 else "s"])
	else:
		reasons.append("Your party held its seats.")
	report["reasons"] = reasons


## ---- What the ending names (L11). Computed once, when the epilogue fires. ----

static func ending_arcs(state: GameState) -> Dictionary:
	var out := {}
	for arc in ["vasca", "vetrenka"]:
		var status := String(state.campaign_meta.get("%s_status" % arc, "unresolved"))
		out[arc] = {"status": status, "line_id": "epilogue_%s_%s" % [arc, status]}
	return out


## One promise kept and one broken: the largest of each, from the keeper (Trail),
## else, for a save from before it, from what the archive still holds. Never invented.
static func ending_promises(state: GameState) -> Dictionary:
	var kept: Dictionary = state.campaign_meta.get(Trail.ENDING_KEY, {})
	var out := {}
	for verdict in ["kept", "broken"]:
		var row: Variant = kept.get(verdict)
		if not row is Dictionary:
			row = Trail.largest_in_archive(state, verdict)
		if row is Dictionary and not (row as Dictionary).is_empty():
			out[verdict] = {"title": row["title"], "kind": row["kind"], "year": row["year"], "verdict": verdict}
	return out


static func ending_leaders(state: GameState) -> Array:
	var out: Array = []
	for row in CauseLedger.most_dealt(state, 3):
		for f in state.country.factions:
			for w in f.wings:
				if w.id != String(row["wing_id"]):
					continue
				var block := BlocLeaders.leader_block(state, f, w)
				if block.is_empty():
					continue
				var memory: Array = block["memory"]
				out.append({"id": block["id"], "bloc_id": w.id, "name": block["name"], "stance": block["stance"],
					"dealings": int(row["dealings"]), "last": {} if memory.is_empty() else memory[0]})
	return out


static func ending_party(state: GameState) -> Dictionary:
	var own := EffectBundle.resolve_faction(state, state.player.faction_id)
	if own == null:
		return {}
	var history := state.election_history
	var start := own.seats
	var last := "none"
	if not history.is_empty():
		var first: ElectionResult = history[0]
		start = int(first.final_seats.get(own.id, 0)) - int(first.seat_changes.get(own.id, 0))
		var change := int((history[-1] as ElectionResult).seat_changes.get(own.id, 0))
		last = "won" if change > 0 else ("lost" if change < 0 else "held")
	return {"name": own.name, "seats_start": start, "seats_end": own.seats, "in_government": state.player.in_government, "last_result": last}


static func ending_course(state: GameState) -> Array:
	return PlanCourse.course(state).map(func(b: Dictionary) -> Dictionary:
		return {"id": b["id"], "p": b["p"], "lean": b["lean"], "pole": b["pole"], "reading": b["reading"]})
