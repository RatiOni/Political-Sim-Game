class_name RegionLandmarks
extends RefCounted

## What stands by the two newer regions' towns (2026-11-21 brief), in the
## map's existing pixel art, on the ring round the town like Vetrenka's props:
## Lower Kesla's municipal pumping station and the freight yard on the
## railway embankment by Brodets; the old pit head and its workers' housing
## at Haldovo in the Southern Mining Basin. A region row may override a set
## by state (`landmarks` key: an array of sprite names), so a decision's
## outcome can change what stands there.

const PROPS := {
	"lower_kesla": ["works", "depot"],
	"mining_basin": ["factory_idle", "housing", "housing"],
}
## What a region's live decision outcome (the snapshot row's `decision_state`,
## RegionDecisions) puts there instead: water over the unprotected side of the
## Kesla, the pit head lit while its wages are paid, gone once it shuts.
const BY_STATE := {
	"lower_kesla": {"flood": {"villages_flooded": ["works", "depot", "rubble"], "line_cut": ["works", "rubble"]}},
	"mining_basin": {"pit": {"working": ["factory", "housing", "housing"], "paid_winter": ["factory", "housing", "housing"], "closed": ["rubble", "housing", "housing"]}},
}


static func props_for(row: Dictionary) -> Array:
	var id := String(row.get("id", ""))
	if row.has("landmarks"):
		return row["landmarks"]
	var state: Dictionary = row.get("decision_state", {})
	var table: Dictionary = BY_STATE.get(id, {})
	for key in table:
		if state.has(key) and table[key].has(String(state[key])):
			return table[key][String(state[key])]
	return PROPS.get(id, [])


## cell -> sprite; `taken` cells are left alone.
static func sites(rows: Array, geo: MapGeometry, tiles: Dictionary, taken: Dictionary) -> Dictionary:
	var out := {}
	for row in rows:
		var id := String(row.get("id", ""))
		if not PROPS.has(id) or String(row.get("control", "")) == "separatist":
			continue
		var region := geo.region_ids.find(id)
		if region < 0:
			continue
		var props := props_for(row)
		var free := ProgrammeSites.ring(region, geo, tiles).filter(func(cell: Vector2i) -> bool: return not taken.has(cell) and not out.has(cell))
		for i in mini(props.size(), free.size()):
			out[free[i]] = props[i]
	return out
