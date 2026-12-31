class_name ReplayMap
extends ArdeniaMap

## The replay's own map. Loading a second ArdeniaMap freezes the game for about
## two seconds, so this one borrows what the dashboard's map has already baked
## (ground, line and road pictures, region shapes) and repaints only what grows,
## a step a frame. The dashboard's map is only read.

var _dashboard: ArdeniaMap
var _later: Dictionary = {}  ## growth targets still waiting for their programme buildings
var _built_for: Array = []  ## what the programme buildings were last placed for


func _init(dashboard: ArdeniaMap) -> void:
	super()
	_dashboard = dashboard


func _process(_delta: float) -> void:
	pass  # daylight throughout, and no pictures painted of its own


func _load() -> bool:
	if _dashboard == null or _dashboard.unavailable:
		return false
	_geo = _dashboard._geo
	_tiles = _dashboard._tiles
	_tilesets = _dashboard._tilesets
	# Not the outlines: the base retraces them into click shapes on every layout
	# (about 60 ms), and the replay takes no clicks.
	_shapes = _dashboard._shapes
	_cells = _dashboard._cells
	_bands = _dashboard._bands
	_country = _dashboard._country
	_centres = _dashboard._centres
	_labels.cities = _geo.cities
	_labels.towns = MapDetails.towns(_tiles)
	_labels.region_points = _centres
	if _dashboard._nations != null:
		_labels.nations = _dashboard._nations.labels
	_labels.to_physical = _map_to_physical
	_labels.region_of = func(p: Vector2) -> String: return region_at(_physical.position + p / _screen_scale)
	lines_night.visible = false
	routes_night.visible = false
	_borrow_ground()
	return true


## The dashboard's baked ground, in this map's own material and data textures.
func _borrow_ground() -> void:
	var from := _dashboard.ascii
	ascii._map = self
	ascii._base = from._base.duplicate() as Image  # a copy: the dashboard's is only read
	ascii._names_by_coords = from._names_by_coords
	ascii.material = from.material.duplicate()
	ascii._data = ImageTexture.create_from_image(ascii._base)
	ascii._lights = ImageTexture.create_from_image(AsciiTerrain.light_image(ascii._base))
	var mat := ascii.material as ShaderMaterial
	mat.set_shader_parameter("cells", ascii._data)
	mat.set_shader_parameter("night_light", ascii._lights)
	ascii.set_dusk_amount(0.0)
	var timer := Timer.new()
	timer.wait_time = AsciiTerrain.REFRESH_SECONDS
	timer.autostart = true
	timer.timeout.connect(ascii.refresh)
	ascii.add_child(timer)
	_apply_mode()


## The dashboard's level, unless a smaller one it has also painted is what fits.
func default_tile_px() -> int:
	var fits := super()
	var smaller := fits < _dashboard.tile_px \
		and _dashboard._pictures.has(_dashboard._key(false, fits, false)) \
		and _dashboard._pictures.has(_dashboard._key(true, fits, false))
	return fits if smaller else _dashboard.tile_px


func _apply_lines() -> void:
	# The dashboard's pictures, read afresh each time: it swaps a changed road
	# picture for a new one. A ceasefire line it has not painted stays as today.
	var today: Texture2D = _dashboard._pictures.get(_dashboard._key(false, tile_px, false))
	lines_rect.texture = _dashboard._pictures.get(_key(false, tile_px, false), today)
	routes_rect.texture = _dashboard._pictures.get(_dashboard._key(true, tile_px, false))
	lines_rect.size = Vector2(MapLines.canvas_size(tile_px))
	routes_rect.size = lines_rect.size


## A step a frame, so none runs long: the frame a month arrives only draws it,
## the towns follow on the next and the programme buildings on the one after.
func _paint_growth() -> void:
	if unavailable or _geo == null or terrain_layer.tile_set == null or regions.is_empty():
		return
	if not get_tree().process_frame.is_connected(_grow):
		get_tree().process_frame.connect(_grow, CONNECT_ONE_SHOT)


## Barricades show as sprites; the roads keep today's gaps.
func _grow() -> void:
	var still := Overlay.reduced_motion(self)
	var targets := GrowthLayers.all_targets(regions.values(), _geo, _tiles)
	GrowthPainter.apply(self, targets, GrowthLayers.overlay(regions.values(), _geo, _tiles, targets),
		_growth_started and not still)
	_growth_started = true
	construction.clear()  # scaffolding lasts 24 s, far longer than a replayed month
	if still:
		smoke_timer.stop()  # the chimneys hold still too
	var inputs := _building_inputs()
	if inputs == _built_for:
		return
	_built_for = inputs
	if _later.is_empty():
		get_tree().process_frame.connect(_place_later, CONNECT_ONE_SHOT)
	_later = targets


## What a programme building or prop stands for: programmes finished, who holds
## each region, Vetrenka's state, a factory falling idle, a badge under a name.
## Towns growing alone leave the buildings where they are.
func _building_inputs() -> Array:
	return regions.keys().map(func(id: String) -> Array:
		var row: Dictionary = regions[id]
		return [(row.get("programmes_done", []) as Array).size(), row.get("control"), row.get("vetrenka_status", ""),
			float(row.get("unemployment", 0.0)) > ProgrammeSites.FACTORY_IDLE,
			not (_labels.status.get(id, []) as Array).is_empty()])


func _place_later() -> void:
	_place_programmes(_later)
	_later = {}
	construction.clear()
