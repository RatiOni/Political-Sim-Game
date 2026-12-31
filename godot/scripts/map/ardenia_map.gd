extends Control
class_name ArdeniaMap

signal region_selected(region_id: String)

const BORDERS_PATH := "res://data/map/baked/borders.json"
const UNAVAILABLE_TEXT := "Map data unavailable"
const OVERVIEW := TileArt.HALF
const MIDDLE := TileArt.MID
const DETAIL := TileArt.CELL
## Tile levels, smallest first; zoom steps through them.
const LEVELS: Array[int] = [OVERVIEW, MIDDLE, DETAIL]
## Space kept round the country's land box when the default view frames it.
const FRAME_MARGIN := 0.02
const HOVER_WIDTH := 1.0
const SELECTION_WIDTH := 3.0
## In a data mode the ground, roads and rails recede so the measured fill leads.
const QUIET_GROUND := Color(0.92, 0.92, 0.92)
const QUIET_LINES := 0.8
const SEPARATIST_WASH := Color(0.05, 0.05, 0.07, 0.35)
const DRAG_THRESHOLD := 4.0
const BUTTON_SIZE := Vector2(44, 44)
const BUTTON_MARGIN := 8.0
## The day/night toggle shows where it will take you: a moon by day, a sun
## by night (pixel icons, so they never depend on a font having the glyph).
const MOON_ICON: Array[String] = [
	"...#####...", ".#####.....", ".####......", "####.......", "####.......", "####.......",
	"####.......", "####.......", ".####......", ".#####.....", "...#####...",
]
const SUN_ICON: Array[String] = [
	".....#.....", ".#...#...#.", "..#.....#..", "....###....", "...#####...", "##.#####.##",
	"...#####...", "....###....", "..#.....#..", ".#...#...#.", ".....#.....",
]
const ICON_SCALE := 2
const ZOOM_IN_KEYS: Array[Key] = [KEY_EQUAL, KEY_PLUS, KEY_KP_ADD]
const ZOOM_OUT_KEYS: Array[Key] = [KEY_MINUS, KEY_KP_SUBTRACT]
const CORNERS: Array[Vector2i] = [Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]

var tiles_path := TileBaker.TILES_PATH
var regions: Dictionary = {}
## Which lens the region wash shows (`MapModes.MODES`); parties need `factions`.
var map_mode := MapModes.DEFAULT
## Shading writes so far; the idle path skips a frame whose light has not changed.
var shade_writes := 0
var _shade_last := -1.0
var factions: Array = []
var polygons: Dictionary = {}
var selected_id := ""
var hovered_id := ""
var unavailable := false
var tile_px := OVERVIEW
var zoom := 1
var terrain_layer := TileMapLayer.new()
var growth_layer := TileMapLayer.new()
var smoke_layer := TileMapLayer.new()
## What the player sees: the tile layers rendered as a living character grid.
var ascii := AsciiTerrain.new()
var smoke_desired: Dictionary = {}
var growth_desired: Dictionary = {}
## Building work you can see (living map): cell -> ["scaffold" or "rubble",
## msec it ends]. A building that goes up stands in scaffolding first; one that
## comes down leaves rubble. Both clear after CONSTRUCTION_SECONDS.
var construction: Dictionary = {}
## Finished programmes' buildings: cell -> sprite name (ProgrammeSites).
var programme_sites: Dictionary = {}
## Vetrenka's visible state by its city: cell -> sprite name (VetrenkaProps).
var vetrenka_props: Dictionary = {}
const CONSTRUCTION_SECONDS := 24.0
var growth_tween: Tween
var smoke_timer := Timer.new()
var smoke_frame := 0
var last_changed_cells := 0
var lines_builds := 0
var unknown_warnings := 0
var lines_rect := TextureRect.new()
var routes_rect := TextureRect.new()
## The same lines and routes in the night palette, faded in over the day ones
## as dusk falls, so night comes on by degrees.
var lines_night := TextureRect.new()
var routes_night := TextureRect.new()
## Trains running along the open rail lines.
var trains := MapTrains.new()
var routes_builds := 0
var zoom_in_button := Button.new()
var zoom_out_button := Button.new()
var dusk_button := Button.new()
var _sea := ColorRect.new()
var _physical := Node2D.new()
var _canvas := Node2D.new()
const RESTLESS_PRESSURE := 0.35
const PROTEST_PRESSURE := 0.6
const PRESSURE_TAGS := 3
var _highlight := Node2D.new()
var _labels := MapLabels.new()
var _notice := Label.new()
var _geo: MapGeometry
var _tiles: Dictionary = {}
var _rings: Dictionary = {}  # region -> its outline in map coordinates, built once
## Each region's traced outline, thinned, with its triangles: id ->
## [PackedVector2Array normalised to the map, PackedInt32Array].
var _shapes: Dictionary = {}
## The real neighbours on the foreign ground (null if the bake is missing).
var _nations: Nations
var _cells: Dictionary = {}
## Each region's border band at every width `MapModes.BAND_TILES` uses, as row
## runs of tiles: id -> [the tiles 1 step inside the edge, within 2 steps, ...].
var _bands: Dictionary = {}
var _centres: Dictionary = {}
var _country := Rect2()
var _tilesets: Dictionary = {}
var _day_textures: Dictionary = {}
var _dusk_textures: Dictionary = {}
## Painted lines and routes: [routes?, tile_px, night, front] -> texture. One takes
## 0.2 to 0.6 s to paint, so each level keeps its own and `_paint_ahead` paints in
## the background, one at a time. Changed roads show the old picture until then.
var _pictures := {}
var _shows := {}  # a picture's key -> the `_routes_state` it was painted from
var _ahead := []  # [key, task, the finished image, its state]; empty when idle
## Whether the Vetrenka ceasefire line is drawn (read by tests).
var front := true
var _covered: Dictionary = {}
## Rail lines a barricade cuts: no track drawn, no trains.
var _locked_rails: Dictionary = {}
var _routes_state := 0
var _dusk := false
var _warned_ids: Dictionary = {}
var _growth_started := false
var _snapshot_key := 0
var _user_zoomed := false
var _screen_scale := 1.0
var _base := Vector2.ZERO
var _origin := Vector2.ZERO
var _focus := Vector2(0.5, 0.5)
var _press_at := Vector2.ZERO
var _pressing := false
var _dragging := false


static func level_zoom(physical_width: float, px: int) -> int:
	return maxi(1, floori(physical_width / (TileBaker.GRID.x * px)))


func _init() -> void:
	_build_nodes()


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	set_notify_transform(true)
	resized.connect(_layout)
	get_viewport().size_changed.connect(_layout)
	mouse_exited.connect(func(): hovered_id = ""; _redraw())
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)
	unavailable = not _load()
	_notice.visible = unavailable
	_physical.visible = not unavailable
	zoom_in_button.visible = not unavailable
	zoom_out_button.visible = not unavailable
	dusk_button.visible = not unavailable
	_layout()
	_paint_growth()
	var settings := get_node_or_null("/root/Settings")
	if settings != null:
		settings.changed.connect(func(_key: String) -> void: _sync_motion())
	_sync_motion()


## Reduced motion stills the trains and the terrain shader's own motion.
func _sync_motion() -> void:
	if unavailable:
		return
	var still := Overlay.reduced_motion(self)
	(ascii.material as ShaderMaterial).set_shader_parameter("motion", 0.0 if still else 1.0)
	trains.moving = not still


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSFORM_CHANGED and is_node_ready() and not unavailable:
		_place()


func _build_nodes() -> void:
	clip_contents = true
	_sea.color = MapPalette.DAY[MapPalette.INK]
	_sea.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sea.show_behind_parent = true
	_sea.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_sea)
	_physical.show_behind_parent = true
	_physical.name = "Physical"
	add_child(_physical)
	_physical.add_child(_canvas)
	for layer in [terrain_layer, growth_layer, smoke_layer]:
		layer.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_canvas.add_child(layer)
	# The tile layers stay the model the growth painter and tests work on;
	# `ascii` draws them, so they are kept but not shown.
	for layer in [terrain_layer, growth_layer, smoke_layer]:
		layer.self_modulate = Color(1, 1, 1, 0)
	_canvas.add_child(ascii)
	terrain_layer.name = "Terrain"
	growth_layer.name = "Growth"
	smoke_layer.name = "Smoke"
	routes_rect.name = "Routes"
	lines_rect.name = "Lines"
	routes_night.name = "RoutesNight"
	lines_night.name = "LinesNight"
	for rect in [routes_rect, routes_night, lines_rect, lines_night]:
		rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_canvas.add_child(rect)
	_highlight.draw.connect(_draw_highlight)
	_canvas.add_child(_highlight)
	trains.name = "Trains"
	_canvas.add_child(trains)
	_apply_mode()
	smoke_timer.name = "SmokeTimer"
	smoke_timer.wait_time = GrowthPainter.SMOKE_SECONDS
	smoke_timer.timeout.connect(func() -> void: GrowthPainter.step_smoke(self))
	add_child(smoke_timer)

	_labels.name = "Labels"
	_physical.add_child(_labels)
	_notice.name = "Unavailable"
	_notice.text = UNAVAILABLE_TEXT
	_notice.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_notice.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_notice.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_notice)
	_build_zoom_button(zoom_in_button, "ZoomIn", "+", "Zoom in to detail (+ or mouse wheel)", zoom_in)
	_build_zoom_button(zoom_out_button, "ZoomOut", "-", "Zoom out to the overview (- or mouse wheel)", zoom_out)
	_build_zoom_button(dusk_button, "Dusk", "", "Skip ahead to day or night (the cycle runs on its own)", func() -> void:
		DayCycle.skip()
		set_dusk(DayCycle.is_night()))
	dusk_button.icon = _pixel_icon(MOON_ICON)
	dusk_button.set_meta("skin_glyph", "☾")  # read by ButtonSkin
	dusk_button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER


func _build_zoom_button(button: Button, id: String, label: String, tip: String, action: Callable) -> void:
	button.name = id
	button.text = label
	button.tooltip_text = tip
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = BUTTON_SIZE
	button.size = BUTTON_SIZE
	button.add_theme_font_override("font", MapLabels.crisp(MapLabels.REGION_FONT))
	button.add_theme_font_size_override("font_size", 32)
	for state in ["normal", "hover", "pressed", "disabled"]:
		var box := StyleBoxFlat.new()
		box.bg_color = MapPalette.DAY[MapPalette.INK if state != "hover" else MapPalette.ROCK_DARK]
		box.border_color = MapPalette.DAY[MapPalette.GOLD_DARK if state == "disabled" else MapPalette.GOLD]
		box.set_border_width_all(2)
		box.anti_aliasing = false
		button.add_theme_stylebox_override(state, box)
	button.add_theme_color_override("font_color", MapPalette.DAY[MapPalette.SNOW])
	button.add_theme_color_override("font_disabled_color", MapPalette.DAY[MapPalette.ROCK])
	button.pressed.connect(func(): action.call())
	add_child(button)


func _load() -> bool:
	_geo = MapGeometry.load_world()
	_tiles = TileBaker.load_tiles(tiles_path)
	for px in TileArt.SIZES:
		var tileset := TileArt.load_tileset(px)
		if tileset == null:
			push_error("ArdeniaMap: the %d px tile set is missing" % px)
			return false
		_tilesets[px] = tileset
		_day_textures[px] = _source(tileset).texture
		_dusk_textures[px] = ImageTexture.create_from_image(TileArt.dusk_atlas(_day_textures[px].get_image()))
	var borders: Variant = JSON.parse_string(FileAccess.get_file_as_string(BORDERS_PATH))
	if _geo == null or _tiles.is_empty() or not (borders is Dictionary) or not (borders.get("outlines") is Dictionary):
		push_error("ArdeniaMap: map data unavailable")
		return false
	for id in borders["outlines"]:
		var ring := PackedVector2Array()
		for p in borders["outlines"][id]:
			ring.append(Vector2(float(p[0]), float(p[1])))
		_rings[String(id)] = ring
	_shapes = _region_shapes(borders["outlines"])
	if not _fill_terrain():
		push_error("ArdeniaMap: the tile file holds no Ardenian cells")
		return false
	_nations = Nations.load_baked()
	ascii.build(self, _tiles)
	_centres = _region_centres()
	_labels.cities = _geo.cities
	_labels.towns = MapDetails.towns(_tiles)
	_labels.region_points = _centres
	if _nations != null:
		_labels.nations = _nations.labels
	_labels.to_physical = _map_to_physical
	_labels.region_of = func(p: Vector2) -> String: return region_at(_physical.position + p / _screen_scale)
	return true


static func _pixel_icon(rows: Array[String]) -> ImageTexture:
	var image := Image.create_empty(rows[0].length() * ICON_SCALE, rows.size() * ICON_SCALE, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))
	for y in rows.size():
		for x in rows[y].length():
			if rows[y][x] == "#":
				image.fill_rect(Rect2i(x * ICON_SCALE, y * ICON_SCALE, ICON_SCALE, ICON_SCALE), MapPalette.DAY[MapPalette.SNOW])
	return ImageTexture.create_from_image(image)


static func _source(tileset: TileSet) -> TileSetAtlasSource:
	return tileset.get_source(tileset.get_source_id(0)) as TileSetAtlasSource


func _fill_terrain() -> bool:
	var cells := TileArt.index()
	var kinds: PackedByteArray = _tiles["kinds"]
	var variants: PackedByteArray = _tiles["variants"]
	var country := PackedVector2Array()
	for id in _geo.region_ids:
		_cells[id] = {}
	for y in TileBaker.GRID.y:
		for x in TileBaker.GRID.x:
			var i := y * TileBaker.GRID.x + x
			var region := TileBaker.region_at_tile(_tiles, Vector2i(x, y))
			var kind := TileArt.KINDS[kinds[i]]
			var key := TileArt.foreign_key(kind, variants[i]) if region == MapBaker.FOREIGN_REGION else TileArt.variant_key(kind, variants[i])
			terrain_layer.set_cell(Vector2i(x, y), 0, Vector2i(cells[key][0], cells[key][1]))
			if region < _geo.region_ids.size():
				_cells[_geo.region_ids[region]][Vector2i(x, y)] = true
				country.append(Vector2(x, y))
	if country.is_empty():
		return false
	_trace_bands()
	var bounds := Rect2(country[0], Vector2.ONE)
	for p in country:
		bounds = bounds.expand(p).expand(p + Vector2.ONE)
	_country = Rect2(bounds.position / Vector2(TileBaker.GRID), bounds.size / Vector2(TileBaker.GRID))
	return true


func _region_centres() -> Dictionary:
	var out := {}
	for id in _cells:
		var sum := Vector2.ZERO
		for cell in _cells[id]:
			sum += Vector2(cell) + Vector2(0.5, 0.5)
		out[id] = sum / maxf(1.0, _cells[id].size()) / Vector2(TileBaker.GRID)
	return out


func atlas_texture() -> Texture2D:
	if terrain_layer.tile_set == null:
		return null
	return _source(terrain_layer.tile_set).texture



## Day and night follow the shared clock as time passes: the light fades
## every frame, and the day/night state turns over where the clock is heading.
func _process(_delta: float) -> void:
	if unavailable:
		return
	_paint_ahead()
	if DayCycle.is_night() != _dusk:
		set_dusk(not _dusk)
	var amount := 1.0 - DayCycle.daylight()
	# Idle: the light has not moved since the last frame, so nothing to write.
	if absf(amount - _shade_last) < 0.0005:
		return
	_shade(amount)


func is_dusk() -> bool:
	return _dusk


func set_dusk(on: bool) -> void:
	if unavailable:
		return
	_dusk = on
	dusk_button.icon = _pixel_icon(SUN_ICON if on else MOON_ICON)
	dusk_button.set_meta("skin_glyph", "☀" if on else "☾")  # read by ButtonSkin
	for px in _tilesets:
		_source(_tilesets[px]).texture = _dusk_textures[px] if on else _day_textures[px]
	_shade(1.0 if on else 0.0)
	GrowthPainter.refresh_lights(self)


## How far night has fallen, 0 (day) to 1 (night): darkens the ground and
## fades the night-palette lines in over the day ones.
func _shade(amount: float) -> void:
	_shade_last = amount
	shade_writes += 1
	ascii.set_dusk_amount(amount)
	lines_night.modulate.a = amount
	routes_night.modulate.a = amount
	trains.night = amount
	# The region wash dims with the ground, so it never glows over a dark map.
	_highlight.modulate = Color.WHITE.lerp(Color(0.5, 0.52, 0.68), amount)


func _apply_lines() -> void:
	lines_rect.texture = _picture(_key(false, tile_px, false))
	lines_night.texture = _picture(_key(false, tile_px, true))
	for rect in [lines_rect, lines_night]:
		rect.size = Vector2(MapLines.canvas_size(tile_px))
	trains.tile_px = tile_px
	trains.rebuild(_geo, _locked_rails, _development_at)
	_apply_routes()


static func _palette(night: bool) -> PackedColorArray:
	return MapPalette.DUSK if night else MapPalette.DAY


func _apply_routes() -> void:
	_routes_state = [_covered, _locked_rails].hash()
	routes_rect.texture = _picture(_key(true, tile_px, false))
	routes_night.texture = _picture(_key(true, tile_px, true))
	for rect: TextureRect in [routes_rect, routes_night]:
		rect.size = rect.texture.get_size()


func _key(routes: bool, px: int, night: bool) -> Array:
	return [routes, px, night, 0 if routes else int(front)]


func _picture(key: Array) -> Texture2D:
	if not _pictures.has(key) and not _ahead.is_empty() and _ahead[0] == key:
		_finish_ahead()  # half painted already: wait for the rest
	if not _pictures.has(key):
		if key[0]:
			routes_builds += 1
		else:
			lines_builds += 1
		_keep(key, _paint(key, _geo, _tiles, _covered, _locked_rails), _routes_state)
	return _pictures[key]


static func _paint(key: Array, geo: MapGeometry, tiles: Dictionary, covered: Dictionary, locked: Dictionary) -> Image:
	if key[0]:
		return MapLines.routes(geo, _palette(key[2]), key[1], covered, locked, tiles)
	return MapLines.build(tiles, geo, _palette(key[2]), key[1], bool(key[3]))


## The worker reads `_geo`, `_tiles`, `_covered` and `_locked_rails` while the
## game runs: replace those whole, never change them in place. `_layout` paints
## the first level on the main thread, which fills the lists MapLines keeps.
func _paint_ahead() -> void:
	if not _ahead.is_empty():
		if WorkerThreadPool.is_task_completed(_ahead[1]):
			_finish_ahead()
		return
	for px in [tile_px] + LEVELS:
		for kind in 4:
			var key := _key(kind > 1, px, kind % 2 == 1)
			if not _pictures.has(key) or (key[0] and _shows[key] != _routes_state):
				var done: Array[Image] = []
				var paint := _paint.bind(key, _geo, _tiles, _covered, _locked_rails)
				_ahead = [key, WorkerThreadPool.add_task(func() -> void: done.append(paint.call())), done, _routes_state]
				return


func _finish_ahead() -> void:
	WorkerThreadPool.wait_for_task_completion(_ahead[1])
	_keep(_ahead[0], _ahead[2][0], _ahead[3])
	var key: Array = _ahead[0]
	_ahead = []
	if key[0] and key[1] == tile_px:
		_apply_routes()  # the map is showing this one


func _keep(key: Array, image: Image, state: int) -> void:
	_shows[key] = state
	_pictures[key] = ImageTexture.create_from_image(image)


func _exit_tree() -> void:
	if not _ahead.is_empty():
		_finish_ahead()


func screen_transform() -> Transform2D:
	return get_viewport().get_final_transform() * get_global_transform_with_canvas()


func physical_size() -> Vector2:
	return size * screen_transform().get_scale().x


func default_tile_px() -> int:
	var panel := physical_size()
	# Judge by the country, not the whole grid: the sea and foreign margin may
	# crop (the map pans) as long as Ardenia and its margin fit at that level.
	for i in range(LEVELS.size() - 1, 0, -1):
		var px := LEVELS[i]
		var framed := _country.size * Vector2(TileBaker.GRID * px * level_zoom(panel.x, px)) * (1.0 + FRAME_MARGIN)
		if framed.x <= panel.x and framed.y <= panel.y:
			return px
	return OVERVIEW


func _layout() -> void:
	zoom_in_button.position = Vector2(size.x - BUTTON_SIZE.x - BUTTON_MARGIN, BUTTON_MARGIN)
	zoom_out_button.position = zoom_in_button.position + Vector2(0, BUTTON_SIZE.y + BUTTON_MARGIN / 2.0)
	dusk_button.position = zoom_out_button.position + Vector2(0, BUTTON_SIZE.y + BUTTON_MARGIN / 2.0)
	if unavailable or not is_inside_tree():
		return
	_set_level(tile_px if _user_zoomed else default_tile_px())


func _set_level(px: int) -> void:
	if px != tile_px or terrain_layer.tile_set == null:
		tile_px = px
		terrain_layer.tile_set = _tilesets[tile_px]
		growth_layer.tile_set = _tilesets[tile_px]
		smoke_layer.tile_set = _tilesets[tile_px]
		_apply_lines()
	zoom = level_zoom(physical_size().x, tile_px)
	_canvas.scale = Vector2(zoom, zoom)
	ascii.set_level(tile_px, tile_px * zoom * screen_transform().get_scale().x)
	_labels.region_size = 2 * tile_px * zoom
	_labels.city_scale = zoom
	_labels.detail = tile_px == DETAIL
	zoom_in_button.disabled = tile_px == DETAIL
	zoom_out_button.disabled = tile_px == OVERVIEW
	_place()


func canvas_extent() -> Vector2:
	return Vector2(TileBaker.GRID * tile_px * zoom)


func _place() -> void:
	var screen := screen_transform()
	_screen_scale = screen.get_scale().x
	var physical_origin := screen.origin
	_base = physical_origin - physical_origin.round()
	_physical.scale = Vector2.ONE / _screen_scale
	_physical.position = -_base / _screen_scale
	var panel := size * _screen_scale
	var extent := canvas_extent()
	var wanted := Vector2.ZERO
	for axis in 2:
		if extent[axis] <= panel[axis]:
			# Centre the country, not the grid: the margins around it are
			# drawn (sea and frontier), so the panel stays full either way.
			wanted[axis] = roundf(_base[axis] + panel[axis] / 2.0 - _country.get_center()[axis] * extent[axis])
		else:
			var free := roundf(_base[axis] + panel[axis] / 2.0 - _focus[axis] * extent[axis])
			wanted[axis] = clampf(free, ceilf(_base[axis] + panel[axis] - extent[axis]), floorf(_base[axis]))
	_origin = wanted
	_focus = (_base + panel / 2.0 - _origin) / extent
	_canvas.position = _origin
	_labels.bounds = Rect2(_base, panel)
	_labels.px_per_mile = extent.x / WorldProjection.FRAME.size.x
	_labels.blocked.clear()
	for button in [zoom_in_button, zoom_out_button, dusk_button]:
		_labels.blocked.append(Rect2(_base + button.position * _screen_scale, button.size * _screen_scale).grow(4))
	# map_to_local as one transform: a call for each of the outlines' 54,000
	# points cost about 30 ms on every frame of a camera glide.
	var step := canvas_extent() / _screen_scale
	var to_local := Transform2D(Vector2(step.x, 0), Vector2(0, step.y), map_to_local(Vector2.ZERO))
	polygons.clear()
	for id: String in _rings:
		polygons[id] = to_local * (_rings[id] as PackedVector2Array)
	_redraw()


func _map_to_physical(p: Vector2) -> Vector2:
	return _origin + p * canvas_extent()


func map_to_local(p: Vector2) -> Vector2:
	return _physical.position + _map_to_physical(p) / _screen_scale


func local_to_map(p: Vector2) -> Vector2:
	return ((p - _physical.position) * _screen_scale - _origin) / canvas_extent()


func pan_by(delta: Vector2) -> void:
	if unavailable:
		return
	_focus -= delta * _screen_scale / canvas_extent()
	_place()


## Where a finished programme's building stands, as a map point (0..1), or
## (-1, -1) when the region has no such building on the map (report's
## "Look at the project", review of 4e608c6). The last one of its kind wins:
## buildings go up in the order the programmes finished.
func programme_point(region_id: String, program_id: String) -> Vector2:
	var region := _geo.region_ids.find(region_id) if _geo != null else -1
	var kind := String(ProgrammeSites.BUILDING.get(program_id, ""))
	var found := Vector2(-1, -1)
	for cell: Vector2i in programme_sites:
		if region >= 0 and TileBaker.region_at_tile(_tiles, cell) == region and String(programme_sites[cell]).begins_with(kind) and kind != "":
			found = (Vector2(cell) + Vector2(0.5, 0.5)) / Vector2(TileBaker.GRID)
	return found


## Zoom in, a level at a time, until `map_point` can sit in the middle of the
## panel (at the framing zoom the edges hold the view still).
func show_point(map_point: Vector2) -> void:
	centre_on(map_point)
	while _focus.distance_to(map_point) > 0.01 and tile_px < LEVELS[-1]:
		zoom_in()
		centre_on(map_point)


func centre_on(map_point: Vector2) -> void:
	if unavailable:
		return
	_focus = map_point
	_place()


func zoom_in(anchor: Variant = null) -> void:
	_zoom_to(LEVELS[mini(LEVELS.find(tile_px) + 1, LEVELS.size() - 1)], anchor)


func zoom_out(anchor: Variant = null) -> void:
	_zoom_to(LEVELS[maxi(LEVELS.find(tile_px) - 1, 0)], anchor)


func _zoom_to(px: int, anchor: Variant) -> void:
	if unavailable or px == tile_px:
		return
	var at: Vector2 = anchor if anchor is Vector2 else (map_to_local(_centres[selected_id]) if _centres.has(selected_id) else size / 2.0)
	var held := local_to_map(at)
	_user_zoomed = true
	_set_level(px)
	_focus = held + (_base + size * _screen_scale / 2.0 - (at - _physical.position) * _screen_scale) / canvas_extent()
	_place()


func _redraw() -> void:
	queue_redraw()
	_highlight.queue_redraw()
	_labels.queue_redraw()


func set_map_mode(mode: String) -> void:
	if mode == map_mode or not MapModes.MODES.has(mode):
		return
	map_mode = mode
	_apply_mode()
	_highlight.queue_redraw()


## Shows the ground the way the current view needs it; also run once at the
## start, so a map opens in its default view without being told to.
func _apply_mode() -> void:
	ascii.set_physical(map_mode == MapModes.PHYSICAL)
	ascii.set_political(map_mode == MapModes.POLITICAL)
	_quiet_for_mode()


## Terrain and political views show the ground itself; every other view shows a
## measure, so the ground darkens and the roads, rails and trains fade behind it.
func _quiet_for_mode() -> void:
	var data := not MapModes.plain(map_mode)
	ascii.self_modulate = QUIET_GROUND if data else Color.WHITE
	for rect in [routes_rect, lines_rect, routes_night, lines_night]:
		rect.self_modulate.a = QUIET_LINES if data else 1.0
	trains.self_modulate.a = QUIET_LINES if data else 1.0


func apply_snapshot(values: Array, selection: String, faction_rows: Array = []) -> void:
	factions = faction_rows
	# The clock pushes a snapshot every day; repainting an unchanged map
	# re-runs the growth painter and reads as the whole map twitching.
	var key := [values, selection].hash()
	if key == _snapshot_key:
		last_changed_cells = 0
		return
	_snapshot_key = key
	regions.clear()
	for region in values:
		if not (region is Dictionary and region.has("id")):
			continue
		var id := str(region["id"])
		if _geo == null or _geo.region_ids.has(id):
			regions[id] = region.duplicate(true)
		elif not _warned_ids.has(id):
			_warned_ids[id] = true
			unknown_warnings += 1
			push_warning("ArdeniaMap: ignoring unknown region id '%s'" % id)
	selected_id = selection if polygons.has(selection) else ""
	_labels.status = status_tags(regions)
	var stands := MapLines.front_stands(String(regions.get("vetrenka", {}).get("vetrenka_status", "")))
	if stands != front:
		front = stands
		if _geo != null and not _tiles.is_empty():
			_apply_lines()
	_paint_growth()
	if _geo != null and not _tiles.is_empty():
		var named := MapDetails.towns(_tiles)
		named.append_array(GrowthLayers.new_towns(regions.values(), _geo, _tiles))
		_labels.towns = named
	_redraw()


func _paint_growth() -> void:
	if unavailable or _geo == null or terrain_layer.tile_set == null or regions.is_empty():
		return
	var targets := GrowthLayers.all_targets(regions.values(), _geo, _tiles)
	var overlay := GrowthLayers.overlay(regions.values(), _geo, _tiles, targets)
	_place_programmes(targets)
	_cover_routes(overlay["covered"], overlay["locked_rails"])
	GrowthPainter.apply(self, targets, overlay, _growth_started)
	_growth_started = true


func select_region(region_id: String) -> void:
	if not polygons.has(region_id):
		return
	selected_id = region_id
	centre_on(_centres[region_id])
	region_selected.emit(region_id)


func region_at(position: Vector2) -> String:
	if unavailable:
		return ""
	var cell := Vector2i((local_to_map(position) * Vector2(TileBaker.GRID)).floor())
	var index := TileBaker.region_at_tile(_tiles, cell)
	return _geo.region_ids[index] if index < _geo.region_ids.size() else ""


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_on_motion(event)
	elif event is InputEventMouseButton:
		_on_button(event)
	elif event is InputEventKey and event.pressed and (event.keycode in ZOOM_IN_KEYS or event.keycode in ZOOM_OUT_KEYS):
		if event.keycode in ZOOM_IN_KEYS:
			zoom_in()
		else:
			zoom_out()
		accept_event()
	elif event.is_action_pressed("ui_right") or event.is_action_pressed("ui_down") or event.is_action_pressed("ui_left") or event.is_action_pressed("ui_up"):
		var ids := polygons.keys()
		if ids.is_empty():
			return
		var direction := -1 if event.is_action_pressed("ui_left") or event.is_action_pressed("ui_up") else 1
		select_region(ids[posmod(ids.find(selected_id) + direction, ids.size())])
		accept_event()


func _on_motion(event: InputEventMouseMotion) -> void:
	if _pressing and (_dragging or event.position.distance_to(_press_at) > DRAG_THRESHOLD):
		pan_by(event.relative if _dragging else event.position - _press_at)
		_dragging = true
		accept_event()
		return
	var id := region_at(event.position)
	if id != hovered_id:
		hovered_id = id
		_redraw()


func _on_button(event: InputEventMouseButton) -> void:
	if event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
		zoom_in(event.position)
	elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		zoom_out(event.position)
	elif event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		grab_focus()
		_pressing = true
		_dragging = false
		_press_at = event.position
	elif event.button_index == MOUSE_BUTTON_LEFT:
		if _pressing and not _dragging:
			select_region(region_at(event.position))
		_pressing = false
		_dragging = false
	else:
		return
	accept_event()


func _draw() -> void:
	if has_focus():
		draw_style_box(get_theme_stylebox("focus", "ArdeniaMap"), Rect2(Vector2(2, 2), size - Vector2(4, 4)))


## What is happening in each region, as short words under its name:
## the running programme, unrest, armed conflict, lost control. Unrest and
## restlessness are named only for the PRESSURE_TAGS most pressed regions,
## so a chip marks where it is worst instead of covering the whole country.
static func status_tags(rows: Dictionary) -> Dictionary:
	var pressed: Array = rows.keys().filter(func(id: Variant) -> bool:
		return float((rows[id] as Dictionary).get("pressure", 0.0)) > RESTLESS_PRESSURE)
	pressed.sort_custom(func(a: Variant, b: Variant) -> bool:
		return float(rows[a].get("pressure", 0.0)) > float(rows[b].get("pressure", 0.0)))
	pressed = pressed.slice(0, PRESSURE_TAGS)
	var tags := {}
	for id in rows:
		var row: Dictionary = rows[id]
		var list: Array = []
		var program: Variant = row.get("active_program")
		if program is Dictionary:
			list.append([String(program.get("short_name", "Programme")).to_upper(), UiPalette.GOLD, false])
		if String(row.get("control", "")) == "separatist":
			list.append(["SEPARATIST", MapPalette.DAY[MapPalette.ROCK_LIGHT], false])
		elif bool(row.get("civil_war", false)) or float(row.get("insurgency", 0.0)) > 0.4:
			list.append(["CONFLICT", UiPalette.BAD, true])
		elif not pressed.has(id):
			pass
		elif float(row.get("pressure", 0.0)) > PROTEST_PRESSURE:
			# Filled: unrest is the strongest badge on the map, restlessness an outline.
			list.append(["UNREST", UiPalette.BAD, false, true])
		elif float(row.get("pressure", 0.0)) > RESTLESS_PRESSURE:
			list.append(["RESTLESS", UiPalette.WARN, false])
		tags[id] = list
	return tags


## Outlines thinned to a point every third of a tile, then triangulated once.
static func _region_shapes(outlines: Dictionary) -> Dictionary:
	var out := {}
	var grid := Vector2(TileBaker.GRID)
	for id in outlines:
		var ring := PackedVector2Array()
		for p in outlines[id]:
			var v := Vector2(float(p[0]), float(p[1]))
			if ring.is_empty() or (v - ring[ring.size() - 1]).length() * grid.x >= 0.35:
				ring.append(v)
		out[String(id)] = [ring, Geometry2D.triangulate_polygon(ring)]
	return out


func _shape_points(id: String) -> PackedVector2Array:
	var out := PackedVector2Array()
	var extent := Vector2(TileBaker.GRID * tile_px)
	for p: Vector2 in _shapes[id][0]:
		out.append(p * extent)
	return out


## The current view's mark on every region: a light tint of the land in the
## step's colour, filled to the traced outline so it curves with the borders,
## and over it the band inside the border that carries the step. Separatist
## ground keeps its own dark wash in every mode.
func _draw_pressure() -> void:
	var tile := float(tile_px)
	for id in _cells:
		var row: Dictionary = regions.get(id, {})
		if String(row.get("control", "")) == "separatist":
			_fill_region(id, SEPARATIST_WASH)
			continue
		var colour := MapModes.wash(map_mode, row, factions)
		if colour.a <= 0.0:
			continue
		var field := colour.a * MapModes.FIELD_SHARE
		_fill_region(id, Color(colour, field))
		# The band lies over the tint, so it adds only what the tint lacks.
		var band := Color(colour, (colour.a * MapModes.BAND_SHARE - field) / (1.0 - field))
		for run: Rect2i in band_runs(row, id):
			_highlight.draw_rect(Rect2(Vector2(run.position) * tile, Vector2(run.size) * tile), band)


func _fill_region(id: String, colour: Color) -> void:
	if _shapes.has(id) and not (_shapes[id][1] as PackedInt32Array).is_empty():
		RenderingServer.canvas_item_add_triangle_array(_highlight.get_canvas_item(), _shapes[id][1], _shape_points(id), PackedColorArray([colour]))
		return
	var tile := float(tile_px)
	for cell in _cells[id]:
		_highlight.draw_rect(Rect2(Vector2(cell) * tile, Vector2(tile, tile)), colour)


## The band region `id` wears for `row` in the current view, as row runs of
## tiles; empty where the view marks nothing.
func band_runs(row: Dictionary, id: String) -> Array:
	var mark := MapModes.mark(map_mode, row, factions)
	var bands: Array = _bands.get(id, [])
	var width := MapModes.band_tiles(int(mark.get("step", 0)))
	if float(mark["density"]) <= 0.0 or bands.is_empty() or width <= 0:
		return []
	return bands[mini(width, bands.size()) - 1]


## Works out every region's border band once: the tiles within 1, 2, ... steps
## of the region's edge, kept as row runs so a band is a few hundred rectangles.
func _trace_bands() -> void:
	var widest: int = MapModes.BAND_TILES.max()
	for id in _cells:
		var cells: Dictionary = _cells[id]
		var seen := {}
		var ring: Array[Vector2i] = []
		for cell: Vector2i in cells:
			for side in TileBaker.SIDES:
				if not cells.has(cell + side):
					seen[cell] = true
					ring.append(cell)
					break
		var within: Array[Vector2i] = []
		var bands := []
		for _width in widest:
			within.append_array(ring)
			bands.append(_row_runs(within))
			var deeper: Array[Vector2i] = []
			for cell in ring:
				for side in TileBaker.SIDES:
					var inner := cell + side
					if cells.has(inner) and not seen.has(inner):
						seen[inner] = true
						deeper.append(inner)
			ring = deeper
		_bands[id] = bands


## Tiles as runs along each row, left to right.
static func _row_runs(cells: Array[Vector2i]) -> Array[Rect2i]:
	var ordered := cells.duplicate()
	ordered.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y or (a.y == b.y and a.x < b.x))
	var runs: Array[Rect2i] = []
	for cell: Vector2i in ordered:
		if not runs.is_empty() and runs[-1].position.y == cell.y and runs[-1].end.x == cell.x:
			runs[-1] = runs[-1].grow_individual(0, 0, 1, 0)
		else:
			runs.append(Rect2i(cell, Vector2i.ONE))
	return runs


func _draw_highlight() -> void:
	_draw_pressure()
	if _cells.has(hovered_id) and hovered_id != selected_id:
		_outline(hovered_id, HOVER_WIDTH, MapPalette.DAY[MapPalette.ROCK_LIGHT])
	if _cells.has(selected_id):
		# A dark edge under the white line: the selection reads over any fill.
		_outline(selected_id, SELECTION_WIDTH + 2.0, MapPalette.DAY[MapPalette.INK])
		_outline(selected_id, SELECTION_WIDTH, MapPalette.DAY[MapPalette.SNOW])


func _outline(id: String, width: float, colour: Color) -> void:
	if _shapes.has(id):
		var ring := _shape_points(id)
		ring.append(ring[0])
		_highlight.draw_polyline(ring, colour, width, true)
		return
	var cells: Dictionary = _cells[id]
	var tile := float(tile_px)
	for cell in cells:
		var origin := Vector2(cell) * tile
		for side in TileBaker.SIDES:
			if cells.has(cell + side):
				continue
			var at := origin + Vector2(tile - width if side.x > 0 else 0.0, tile - width if side.y > 0 else 0.0)
			var extent := Vector2(width if side.x != 0 else tile, width if side.y != 0 else tile)
			_highlight.draw_rect(Rect2(at, extent), colour)
		for corner in CORNERS:
			if cells.has(cell + Vector2i(corner.x, 0)) and cells.has(cell + Vector2i(0, corner.y)) and not cells.has(cell + corner):
				var at := origin + Vector2(tile - width if corner.x > 0 else 0.0, tile - width if corner.y > 0 else 0.0)
				_highlight.draw_rect(Rect2(at, Vector2(width, width)), colour)


func _cover_routes(covered: Dictionary, _locked: Dictionary) -> void:
	_covered = covered
	# The track is there from 1993; only a barricade closes a line. The
	# development gate (`_locked`) holds back the growth upgrades only.
	_locked_rails = MapTrains.closed(_geo, covered)
	_apply_routes()
	trains.rebuild(_geo, _locked_rails, _development_at)


## The development of the region under a map point (0 off home ground).
func _development_at(p: Vector2) -> float:
	var index := TileBaker.region_at_tile(_tiles, Vector2i((p * Vector2(TileBaker.GRID)).floor()))
	if index < 0 or index >= _geo.region_ids.size():
		return 0.0
	return float(regions.get(_geo.region_ids[index], {}).get("development", 0.0))


## Drop finished building work; true if anything cleared.
func prune_construction() -> bool:
	var now := Time.get_ticks_msec()
	var done := construction.keys().filter(func(cell: Vector2i) -> bool: return int(construction[cell][1]) <= now)
	for cell in done:
		construction.erase(cell)
	return not done.is_empty()


## Tiles under each region's name at the current view (cell -> true).
func _label_cells() -> Dictionary:
	var out := {}
	var extent := canvas_extent()
	if extent.x <= 0.0 or extent.y <= 0.0:
		return out
	for id in _labels.region_points:
		var rect: Rect2 = _labels._wanted_rect(String(id), _map_to_physical(_labels.region_points[id]))
		var a := Vector2i(((rect.position - _origin) / extent * Vector2(TileBaker.GRID)).floor())
		var b := Vector2i(((rect.end - _origin) / extent * Vector2(TileBaker.GRID)).floor())
		for y in range(a.y, b.y + 1):
			for x in range(a.x, b.x + 1):
				out[Vector2i(x, y)] = true
	return out


## How many props and programme buildings sit under a region's name now.
func sites_under_labels() -> int:
	var under := _label_cells()
	var n := 0
	for cell in vetrenka_props.keys() + programme_sites.keys():
		if under.has(cell):
			n += 1
	return n


## Put each finished programme's building by its region's city; a new one
## goes up in scaffolding first.
func _place_programmes(targets: Dictionary) -> void:
	# Region names stay on their centroids; nothing is built under them.
	var taken := _label_cells()
	for region_id in targets:
		for key in ["town_cells", "tower_cells", "capital_cells", "hamlet_cells"]:
			for cell in targets[region_id].get(key, []):
				taken[cell] = true
	var props := VetrenkaProps.sites(regions.values(), _geo, _tiles, taken)
	taken.merge(props)
	var landmarks := RegionLandmarks.sites(regions.values(), _geo, _tiles, taken)
	taken.merge(landmarks)
	props.merge(landmarks)
	vetrenka_props = props
	var sites := ProgrammeSites.sites(regions.values(), _geo, _tiles, taken)
	if _growth_started:
		var until := Time.get_ticks_msec() + int(CONSTRUCTION_SECONDS * 1000.0)
		for cell in sites:
			if not programme_sites.has(cell):
				construction[cell] = ["scaffold", until]
	programme_sites = sites
