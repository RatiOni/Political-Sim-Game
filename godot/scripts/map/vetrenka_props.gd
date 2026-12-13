class_name VetrenkaProps
extends RefCounted

## Vetrenka's visible states (adopted roadmap, 2026-11-10): what stands by
## Vetrenka's city tells the player where the conflict is without a legend.
## Each `vetrenka_status` puts its own props on the ring round the city,
## using the map's existing pixel art.

const PROPS := {
	"": ["barricade", "barricade"],
	"talks_failed": ["barricade", "barricade", "barricade"],
	"routed": ["barricade", "barricade", "barricade", "rubble", "rubble"],
	"partitioned": ["barricade", "barracks"],
	"partitioned_contested": ["barricade", "barricade", "barricade", "barracks"],
	"retaken": ["rubble", "rubble", "barracks"],
	"settled": ["customs", "office"],
}


## cell -> sprite for Vetrenka's current status; `taken` cells are left alone.
static func sites(rows: Array, geo: MapGeometry, tiles: Dictionary, taken: Dictionary) -> Dictionary:
	var out := {}
	var region := geo.region_ids.find("vetrenka")
	if region < 0:
		return out
	for row in rows:
		if String(row.get("id", "")) != "vetrenka":
			continue
		var props: Array = PROPS.get(String(row.get("vetrenka_status", "")), [])
		var free := ProgrammeSites.ring(region, geo, tiles).filter(func(cell: Vector2i) -> bool: return not taken.has(cell))
		for i in mini(props.size(), free.size()):
			out[free[i]] = props[i]
	return out
