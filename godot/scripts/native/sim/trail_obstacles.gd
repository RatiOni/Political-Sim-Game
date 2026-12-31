class_name TrailObstacles
extends RefCounted
## What holds a commitment back (trail slice 2, S2-5). Only for rows behind
## or judged short. Every obstacle is a figure another desk already prints,
## with the lever that moves it; largest first. Finds nothing rather than
## inventing a cause. Pure: reads the state, changes nothing.

## The desks a lever can open. "region" is a region's dossier on the map.
const DESKS := ["budget", "legislation", "cabinet", "region", "diplomacy"]
## A region below this reach is one where enforcement is weak.
const LOW_REACH := 0.5
const NOTHING := "Nothing in particular is in its way, and it just takes time to show."


static func for_row(state: GameState, row: Dictionary) -> Array:
	if not (String(row.get("status", "")) in ["lagging", "partly_kept", "broken"]):
		return []
	var out: Array = []
	var portfolio := String(row.get("condition", {}).get("portfolio", ""))
	if portfolio != "" and state.ministries.has(portfolio):
		_ministry(state, portfolio, out)
	_regions(state, row, out)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.size) > float(b.size) or (float(a.size) == float(b.size) and String(a.id) < String(b.id)))
	if out.is_empty():
		out.append({"id": "none", "label": NOTHING, "size": 0.0, "lever": {}})
	return out


static func _ministry(state: GameState, portfolio: String, out: Array) -> void:
	var load := MinistryGate.load_of(state, portfolio)
	if float(load.workload) > float(load.capacity):
		out.append({"id": "ministry_load", "label": "The %s ministry has more work than it can do" % portfolio,
			"size": float(load.workload) - float(load.capacity), "lever": {"desk": "cabinet", "target": portfolio}})
	var ministry: MinistryState = state.ministries[portfolio]
	if ministry.funding_ratio < 1.0:
		out.append({"id": "funding_gap", "label": "The %s ministry is short of money" % portfolio,
			"size": 1.0 - ministry.funding_ratio, "lever": {"desk": "budget", "target": portfolio}})
	var mean := 0.0
	var holder: Minister = null
	for m in state.ministers:
		mean += m.implementation_quality()
		if m.portfolio == portfolio:
			holder = m
	mean /= maxf(1.0, float(state.ministers.size()))
	var quality := 0.0 if holder == null else holder.implementation_quality()
	if quality < mean:
		out.append({"id": "minister", "label": ("No one holds the %s portfolio" % portfolio) if holder == null else "%s delivers less than the average minister" % holder.name,
			"size": mean - quality, "lever": {"desk": "cabinet", "target": portfolio}})


static func _regions(state: GameState, row: Dictionary, out: Array) -> void:
	var by_region: Dictionary = row.get("reading", {}).get("by_region", {})
	for id in by_region:
		var share := float(by_region[id])
		var region: RegionState = state.regions.get(String(id))
		if region == null or share >= Trail.PARTLY_AT:
			continue
		if region.control == "separatist":
			out.append({"id": "not_governed:%s" % id, "label": "%s is not governed by the state" % TrailText.region_name(String(id)),
				"size": 1.0 - share, "lever": {"desk": "region", "target": String(id)}})
		elif region.state_reach < LOW_REACH:
			out.append({"id": "enforcement:%s" % id, "label": "The state reaches too little of %s" % TrailText.region_name(String(id)),
				"size": 1.0 - share, "lever": {"desk": "region", "target": String(id)}})
