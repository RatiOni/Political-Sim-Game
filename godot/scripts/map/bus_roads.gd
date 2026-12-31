extends RefCounted

## Ardenia's drawn roads (trunk roads and byroads, the curves the map draws) as
## one graph, for the campaign bus: the way from one region's city to another's.
## Points are in tiles. Built once.

## Road points this close (tiles) are one junction.
const MERGE := 1.0

static var _graph: AStar2D
static var _cities: Dictionary = {}  # region id -> graph point id
static var _capital := ""
static var _km_per_tile := 0.0


static func capital() -> String:
	_build()
	return _capital


static func city(region_id: String) -> Vector2:
	_build()
	return _graph.get_point_position(_cities[region_id]) if _cities.has(region_id) else Vector2.ZERO


## The road from one region's city to another's; empty if either has none.
static func path(from_region: String, to_region: String) -> PackedVector2Array:
	_build()
	if not (_cities.has(from_region) and _cities.has(to_region)):
		return PackedVector2Array()
	return _graph.get_point_path(_cities[from_region], _cities[to_region])


static func km(from_region: String, to_region: String) -> float:
	var line := path(from_region, to_region)
	var tiles := 0.0
	for i in range(1, line.size()):
		tiles += line[i - 1].distance_to(line[i])
	return tiles * _km_per_tile


static func _build() -> void:
	if _graph != null:
		return
	var geo := MapGeometry.load_world()
	var grid := Vector2(TileBaker.GRID)
	_graph = AStar2D.new()
	var lines: Array = []
	for route in geo.routes:
		if route["kind"] == "road":
			lines.append(MapLines._off_river(MapLines.smooth(route["points"]), geo, 1.0)[0])
	for road in geo.byroads:
		lines.append(MapLines.smooth(road))
	for line: PackedVector2Array in lines:
		var last := -1
		for p in line:
			var id := _point(p * grid)
			if last >= 0 and id != last:
				_graph.connect_points(last, id)
			last = id
	for town in geo.cities:
		_cities[String(town.region)] = _graph.get_closest_point(Vector2(town.point) * grid)
		if town.capital:
			_capital = String(town.region)
	_km_per_tile = geo.extent_m.x / grid.x / 1000.0


static func _point(at: Vector2) -> int:
	if _graph.get_point_count() > 0:
		var near := _graph.get_closest_point(at)
		if _graph.get_point_position(near).distance_to(at) <= MERGE:
			return near
	var id := _graph.get_point_count()
	_graph.add_point(id, at)
	return id
