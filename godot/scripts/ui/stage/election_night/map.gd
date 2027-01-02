extends Control

## The country by night in the map's own tiles, filling in with the winners'
## colours as each region declares. A light copy of its own: the dashboard map
## is never touched. It is built a few milliseconds a frame, so nothing stalls.

const MARGIN := 3.0  # tiles kept clear round the country
const FRONT := 3.0  # tiles of bright edge on a region that is filling
const FILL_ALPHA := 0.74
const WAITING := Color(0.66, 0.66, 0.72, 0.22)
const HATCH := Color(0.55, 0.55, 0.6, 0.85)
const CAPTION_PX := 17
const LINE_H := 19
const BUDGET_USEC := 5000  # of building, each frame
const SIDES := [[Vector2i(1, 0), Vector2(1, 0), Vector2(1, 1)], [Vector2i(-1, 0), Vector2(0, 0), Vector2(0, 1)],
	[Vector2i(0, 1), Vector2(0, 1), Vector2(1, 1)], [Vector2i(0, -1), Vector2(0, 0), Vector2(1, 0)]]

var _geo: MapGeometry
var _tiles: Dictionary
var _jobs: Array[Callable] = []  # what is left to build, a row or so each
var _sprites: ImageTexture  # the night atlas
var _base: ImageTexture
var _level := 0  # the tile art size of _base
var _wanted := 0  # the size being baked
var _atlas: Image  # the night atlas, while a ground is baked
var _ground: Image
var _overlay: Image  # one pixel a tile
var _overlay_texture: ImageTexture
var _repaint := false  # _overlay changed since its texture was sent
var _cells := {}  # region id -> Array of Vector2i
var _middle := {}  # region id -> Vector2, in tiles
var _reach := {}  # region id -> the farthest cell from the middle
var _edges := {}  # region id -> PackedVector2Array of segment ends, in tiles
var _borders := PackedVector2Array()  # all of them
var _bounds := Rect2()
var _country := Rect2()  # _bounds with the margin, once every row is read
var _names: Dictionary
var _outside: Array
var _colour := {}  # region id -> its winner's colour
var _amount := {}  # region id -> how much of it is filled
var _caption := {}
var _next := ""
var _clock := 0.0


func _init(names: Dictionary, outside: Array) -> void:
	_names = names
	_outside = outside
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	resized.connect(_fit_art)
	_jobs.append(_load_world)
	_jobs.append(_load_tiles)
	for y in TileBaker.GRID.y:
		_jobs.append(_collect_row.bind(y))
	_jobs.append(_finish_collect)


func built() -> bool:
	return _jobs.is_empty() and _base != null


func _ready() -> void:
	set_process(true)  # builds; stops once done and nothing is awaited


## Fill `amount` (0..1) of a region with its winner's colour, from the middle
## outward, and write `caption` under its name once it has begun.
func reveal(id: String, colour: Color, amount: float, caption: String) -> void:
	if is_equal_approx(amount, 1.0):
		amount = 1.0  # a hair under one would leave the farthest tile bright
	if is_equal_approx(float(_amount.get(id, 0.0)), amount):
		return
	_amount[id] = amount
	_colour[id] = colour
	_caption[id] = caption if amount > 0.0 else ""
	_paint(id)


## The region being waited for; its border pulses. Empty when none is.
func wait_for(id: String) -> void:
	_next = id
	set_process(id != "" or not _jobs.is_empty())
	queue_redraw()


func _process(delta: float) -> void:
	var stop := Time.get_ticks_usec() + BUDGET_USEC
	while not _jobs.is_empty() and Time.get_ticks_usec() < stop:
		(_jobs.pop_front() as Callable).call()
	_clock += delta
	queue_redraw()
	if _jobs.is_empty() and _next == "":
		set_process(false)


func _draw() -> void:
	# The page round it: a panel taller than the map showed a strip of sea across the land.
	draw_rect(Rect2(Vector2.ZERO, size), UiPalette.WINDOW)
	if _base == null or size.x <= 0.0 or size.y <= 0.0:
		return
	if _repaint:
		_overlay_texture.update(_overlay)
		_repaint = false
	var fit := _placing()
	var cell: float = fit["cell"]
	var view: Rect2 = fit["view"]
	var origin: Vector2 = fit["origin"]
	var dest := Rect2(origin, view.size * cell)
	draw_texture_rect_region(_base, dest, Rect2(view.position * _level, view.size * _level))
	draw_texture_rect_region(_overlay_texture, dest, view)
	var place := func(tile: Vector2) -> Vector2: return origin + (tile - view.position) * cell
	_draw_borders(origin - view.position * cell, cell)
	_draw_places(place, cell)
	_draw_captions()


## Screen pixels a tile, the tiles shown and where they start.
func _placing() -> Dictionary:
	var cell := _cell_size()
	var view := _view(size / cell)
	return {"cell": cell, "view": view, "origin": ((size - view.size * cell) * 0.5).floor()}


## The part of the map to show: the country, widened to the panel's shape.
func _view(span: Vector2) -> Rect2:
	var grid := Vector2(TileBaker.GRID)
	var shown := span.min(grid)
	var at := (_country.get_center() - shown * 0.5).clamp(Vector2.ZERO, grid - shown)
	return Rect2(at, shown)


## Drawn in tile units: the transform does the scaling.
func _draw_borders(at: Vector2, cell: float) -> void:
	draw_set_transform(at, 0.0, Vector2(cell, cell))
	draw_multiline(_borders, MapPalette.DAY[MapPalette.INK], 2.0 / cell)
	if _edges.has(_next):
		draw_multiline(_edges[_next], Color(UiPalette.GOLD, 0.45 + 0.55 * absf(sin(_clock * 6.0))), 3.0 / cell)
	draw_set_transform(Vector2.ZERO)


## The capital's star and the towns' lit windows. A town under a region's words
## is left out, with room kept for two lines so none blinks out at a declaration.
func _draw_places(place: Callable, cell: float) -> void:
	var index := TileArt.index()
	var words: Array = captions().values().map(func(c: Dictionary) -> Rect2:
		var room := 3.0 + (2 - (c["lines"] as Array).size()) * LINE_H * 0.5
		return (c["box"] as Rect2).grow_individual(3.0, room, 3.0, room))
	for city in _geo.cities:
		var at: Array = index["capital" if city["capital"] else "house_lit"]
		var side := Vector2.ONE * cell * (2.6 if city["capital"] else 1.6)
		var where := Rect2(place.call(city["point"] * Vector2(TileBaker.GRID)) - side * 0.5, side)
		if not city["capital"] and words.any(func(w: Rect2) -> bool: return w.intersects(where)):
			continue
		draw_texture_rect_region(_sprites, where, Rect2(Vector2(at[0], at[1]) * _level, Vector2.ONE * _level))


func _draw_captions() -> void:
	var font := get_theme_font("font", "Label")
	for caption: Dictionary in captions().values():
		var box: Rect2 = caption["box"]
		var lines: Array = caption["lines"]
		for i in lines.size():
			var width := font.get_string_size(lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, CAPTION_PX).x
			var at := Vector2(box.get_center().x - width * 0.5, box.position.y + i * LINE_H + CAPTION_PX).floor()
			draw_string_outline(font, at, lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, CAPTION_PX, 6, MapPalette.DAY[MapPalette.INK])
			draw_string(font, at, lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, CAPTION_PX, UiPalette.TEXT)


## Each region's name and figure, and the box they are written in.
func captions() -> Dictionary:
	var out := {}
	if _overlay == null:
		return out
	var fit := _placing()
	var font := get_theme_font("font", "Label")
	for id in _middle:
		var lines: Array = [_names.get(id, id)]
		if String(_caption.get(id, "")) != "":
			lines.append(_caption[id])
		var width := 0.0
		for line in lines:
			width = maxf(width, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, CAPTION_PX).x)
		var extent := Vector2(width, lines.size() * LINE_H)
		var middle: Vector2 = fit["origin"] + (_middle[id] - (fit["view"] as Rect2).position) * float(fit["cell"])
		out[id] = {"lines": lines, "box": Rect2(middle - extent * 0.5, extent)}
	return out


## The caption a separatist region keeps: it casts no ballot.
func outside_caption(text: String) -> void:
	for id in _outside:
		_caption[id] = text


func _paint(id: String) -> void:
	if _overlay == null or not _cells.has(id):
		return
	if id in _outside:
		for cell: Vector2i in _cells[id]:
			_overlay.set_pixelv(cell, HATCH if (cell.x + cell.y) % 3 == 0 else Color(0, 0, 0, 0.5))
	else:
		var amount := float(_amount.get(id, 0.0))
		var colour: Color = _colour.get(id, WAITING)
		var reach: float = float(_reach[id]) * amount
		var middle: Vector2 = _middle[id]
		for cell: Vector2i in _cells[id]:
			var distance := (Vector2(cell) + Vector2(0.5, 0.5)).distance_to(middle)
			var tone := WAITING
			if amount >= 1.0 or (amount > 0.0 and distance <= reach):
				tone = Color(colour, FILL_ALPHA)
				if amount < 1.0 and distance > reach - FRONT:
					tone = Color(colour.lightened(0.55), 0.95)
			_overlay.set_pixelv(cell, tone)
	_repaint = true
	queue_redraw()


func _load_world() -> void:
	_geo = MapGeometry.load_world()
	if _geo == null:
		_jobs.clear()  # no map: the sea stays


func _load_tiles() -> void:
	_tiles = TileBaker.load_tiles()
	if _tiles.is_empty():
		_jobs.clear()


func _collect_row(y: int) -> void:
	for x in TileBaker.GRID.x:
		var region := TileBaker.region_at_tile(_tiles, Vector2i(x, y))
		if region >= _geo.region_ids.size():
			continue
		var id: String = _geo.region_ids[region]
		if not _cells.has(id):
			_cells[id] = []
			_edges[id] = PackedVector2Array()
		_cells[id].append(Vector2i(x, y))
		_bounds = Rect2(x, y, 1, 1) if _bounds.size == Vector2.ZERO else _bounds.merge(Rect2(x, y, 1, 1))
		for side in SIDES:
			if TileBaker.region_at_tile(_tiles, Vector2i(x, y) + side[0]) != region:
				_edges[id].append(Vector2(x, y) + side[1])
				_edges[id].append(Vector2(x, y) + side[2])


func _finish_collect() -> void:
	_country = _bounds.grow(MARGIN)
	for id in _edges:
		_borders.append_array(_edges[id])
	for id in _cells:
		var sum := Vector2.ZERO
		for cell: Vector2i in _cells[id]:
			sum += Vector2(cell) + Vector2(0.5, 0.5)
		_middle[id] = sum / _cells[id].size()
		var far := 0.0
		for cell: Vector2i in _cells[id]:
			far = maxf(far, (Vector2(cell) + Vector2(0.5, 0.5)).distance_to(_middle[id]))
		_reach[id] = far + FRONT
	_overlay = Image.create_empty(TileBaker.GRID.x, TileBaker.GRID.y, false, Image.FORMAT_RGBA8)
	_overlay.fill(Color(0, 0, 0, 0))
	for id in _cells:
		_paint(id)
	_overlay_texture = ImageTexture.create_from_image(_overlay)
	_repaint = false
	_fit_art()


## Screen pixels a tile: the country fits, and lands on the art's own size
## when that is close.
func _cell_size() -> float:
	var fit := minf(size.x / _country.size.x, size.y / _country.size.y)
	return float(_level) if fit >= _level and fit < _level * 1.15 else fit


## Bake the ground from the art size nearest the panel's, once per size.
func _fit_art() -> void:
	if _country.size == Vector2.ZERO or size.x <= 0.0 or size.y <= 0.0:
		return
	var fit := minf(size.x / _country.size.x, size.y / _country.size.y)
	var best: int = TileArt.SIZES[0]
	for level: int in TileArt.SIZES:
		if absf(log(fit / level)) < absf(log(fit / best)):
			best = level
	if best != _wanted:
		_wanted = best
		_jobs.clear()  # once the rows are read, only a bake can be left
		_jobs.append(_bake_atlas.bind(best))
		for y in TileBaker.GRID.y:
			_jobs.append(_bake_row.bind(y, best))
		_jobs.append(_finish_bake.bind(best))
		set_process(true)
	queue_redraw()


## The terrain, as the map draws it, under its night colours.
func _bake_atlas(level: int) -> void:
	_atlas = TileArt.dusk_atlas((load(TileArt.atlas_png(level)) as Texture2D).get_image())
	_ground = Image.create_empty(TileBaker.GRID.x * level, TileBaker.GRID.y * level, false, _atlas.get_format())


func _bake_row(y: int, level: int) -> void:
	var index := TileArt.index()
	var kinds: PackedByteArray = _tiles["kinds"]
	var variants: PackedByteArray = _tiles["variants"]
	for x in TileBaker.GRID.x:
		var i := y * TileBaker.GRID.x + x
		var kind := TileArt.KINDS[kinds[i]]
		var foreign := TileBaker.region_at_tile(_tiles, Vector2i(x, y)) == MapBaker.FOREIGN_REGION
		var at: Array = index[TileArt.foreign_key(kind, variants[i]) if foreign else TileArt.variant_key(kind, variants[i])]
		_ground.blit_rect(_atlas, Rect2i(Vector2i(at[0], at[1]) * level, Vector2i.ONE * level), Vector2i(x, y) * level)


func _finish_bake(level: int) -> void:
	_level = level
	_sprites = ImageTexture.create_from_image(_atlas)
	_base = ImageTexture.create_from_image(_ground)
	_atlas = null
	_ground = null
	queue_redraw()
