class_name Invitation
extends RefCounted
## The opening invitation: when nothing needs the player, point at
## the most pressured region the state governs, its defining issue, and one live
## figure behind it. Read only, no RNG; re-chosen every read so it never goes stale.

## Below this a region is calm (the same line SecuritySim uses for unrest).
const CALM_PRESSURE := 0.28


static func build(state: GameState, needs: Array) -> Dictionary:
	if not needs.is_empty():
		return {}
	var best: RegionState = null
	var ids: Array = state.regions.keys()
	ids.sort()
	for id in ids:
		var r: RegionState = state.regions[id] as RegionState
		if r == null or r.control == "separatist" or r.issue_id == "" or r.pressure < CALM_PRESSURE:
			continue
		if best == null or r.pressure > best.pressure:
			best = r
	if best == null:
		return {}
	return {"region_id": best.id, "issue_id": best.issue_id,
		"figure": {"label": "unemployment", "value": best.unemployment},
		"text": FIGURE.format({"pct": "%d%%" % roundi(best.unemployment * 100.0), "region": region_label(best.id)})
			+ " " + String(QUESTIONS.get(best.issue_id, ""))}


## The region as the 30-character line names it: its short name when the
## catalogue gives one (the two long working names), else its name.
static func region_label(id: String) -> String:
	var profiles: Dictionary = ContentRepository.load_all().get("catalogs", {}).get("regions_and_programs", {}).get("region_profiles", {})
	return String(profiles.get(id, {}).get("short_name", TrailText.region_name(id)))


## Shortened for 1280x720: the UI splits at the first ". " and each
## part must fit 30 characters.
const FIGURE := "{pct} in {region} are jobless."
const QUESTIONS := {
	"absent_state": "Who there would notice?",
	"administrative_overload": "Why, with the strongest state?",
	"customs_capture": "Who is the trade working for?",
	"eastern_frontier": "What do the market towns lack?",
	"highland_corridor": "Who keeps Karsen's road open?",
	"industrial_reckoning": "What would reopen the plants?",
	"kesla_floodplain": "Whose bank do the pumps hold?",
	"last_seams": "Who pays when the pit shuts?",
	"land_settlement": "Who will farm the land?",
	"orchard_credit": "Why can't the growers borrow?",
	"unsettled_ceasefire": "What can anyone build there?",
	"western_lifeline": "What if the roads west close?",
}
