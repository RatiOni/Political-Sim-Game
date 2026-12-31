class_name ProgrammeSites
extends RefCounted

## Buildings left by finished regional programmes (living map, step 4: cities
## change visibly as they grow). Each completed programme
## (`programmes_done` on the region row) puts its building on the edge of the
## region's main city: a factory for industrial recovery, an office hall for
## an administrative mission, a crane over new housing for public works, a customs post
## for the customs clean-up and barracks for a security operation. A factory
## falls idle while the region's unemployment is high.

const BUILDING := {
	"industrial_recovery": "factory",
	"administrative_deployment": "office",
	"public_works": "works",
	"customs_enforcement": "customs",
	"security_stabilisation": "barracks",
	"clinic_network": "clinic",
	"school_building": "school",
	"land_survey": "survey",
	"regional_university": "university",
	"port_modernisation": "port",
	"rail_spur": "depot",
	"electrification": "pylon",
	"border_post": "watchtower",
	"police_academy": "academy",
	"housing_programme": "housing",
}
## At most this many buildings of one kind per region.
const PER_KIND := 3
## The ring round the city centre (tiles, Chebyshev) where they are put.
const NEAR := 3
const FAR := 7
const FACTORY_IDLE := 0.18
const SALT := 11


## cell -> sprite name for every region's finished programmes. `taken` cells
## (towns, hamlets) are left alone.
static func sites(rows: Array, geo: MapGeometry, tiles: Dictionary, taken: Dictionary) -> Dictionary:
	var out := {}
	for row in rows:
		var region := geo.region_ids.find(String(row.get("id", "")))
		if region < 0 or String(row.get("control", "")) == "separatist":
			continue
		var free := ring(region, geo, tiles).filter(func(cell: Vector2i) -> bool: return not taken.has(cell))
		var counts := {}
		var next := 0
		for entry in row.get("programmes_done", []):
			var id := String((entry as Dictionary).get("program_id", "")) if entry is Dictionary else ""
			if not BUILDING.has(id) or int(counts.get(id, 0)) >= PER_KIND or next >= free.size():
				continue
			counts[id] = int(counts.get(id, 0)) + 1
			var sprite: String = BUILDING[id]
			if sprite == "factory" and float(row.get("unemployment", 0.0)) > FACTORY_IDLE:
				sprite = "factory_idle"
			out[free[next]] = sprite
			next += 1
	return out


## Buildable home cells of `region` in the ring round its first city, in a
## fixed scattered order.
static func ring(region: int, geo: MapGeometry, tiles: Dictionary) -> Array[Vector2i]:
	var centre := Vector2i(-1, -1)
	for city in geo.cities:
		if geo.region_ids.find(String(city["region"])) == region:
			centre = Vector2i(Vector2(city["point"]) * Vector2(TileBaker.GRID))
			break
	var cells: Array[Vector2i] = []
	# Lesser rivers and marsh pools are drawn over the tile kinds; a building there would sit in the water.
	var streams := MapDetails.river_cells()
	# An estate is drawn over whatever shares its plot, so those are left alone too.
	var estates := MapDetails.estate_plots()
	if centre.x < 0:
		return cells
	for dy in range(-FAR, FAR + 1):
		for dx in range(-FAR, FAR + 1):
			var cell := centre + Vector2i(dx, dy)
			if maxi(absi(dx), absi(dy)) >= NEAR and TileBaker.region_at_tile(tiles, cell) == region \
					and not streams.has(cell) and not MapDetails.in_marsh(cell) \
					and not estates.has(cell) and GrowthLayers.kind_at(tiles, cell) in GrowthLayers.BUILDABLE:
				cells.append(cell)
	return GrowthLayers.hash_order(cells, SALT)
