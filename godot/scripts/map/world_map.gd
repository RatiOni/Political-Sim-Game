class_name WorldMap
extends Control

## The world in the Ardenia map's style (the world map
## is in the same style as the Ardenia map): Lorvaury, the
## Azgaar export, baked from its own cells into terrain kinds and
## country ownership (`tools/build_lorvaury.gd`), drawn by the Ardenia map's
## own animated character-grid shader. Each country is its colour over its terrain; the
## view (relations, treaties, ...) recolours them; hover lifts a country and
## the selection is edged in white. Names and tags sit on top in the map's
## pixel lettering. The layout frame follows the baked painting dimensions.

signal country_selected(id: String)
## Vetrenka is an Ardenian region, not a foreign country.
signal region_clicked(id: String)

const VIEWS: Array[String] = ["political", "physical", "relations", "treaties", "sanctions", "tension"]
## The political view colours spheres of influence (and stripes contested
## alignment); "Spheres" is its compact form where the full name will not fit.
## The internal key and saved preferences stay "political".
const TITLES := {"political": "Spheres", "relations": "Relations", "treaties": "Treaties",
	"sanctions": "Sanctions", "tension": "Tension", "physical": "Terrain"}
const FULL_TITLES := {"political": "Spheres of influence"}
const DATA := "res://data/map/world_countries.json"
const REGIONS := ["vetrenka"]
const HOVER_LIFT := 0.12
## Tags hang this many painting pixels below the painted name's centre.
const TAG_DROP := 16.0
const TAG_SIZE := 13
const TENSION_RUNGS := ["calm", "routine", "crisis", "clash"]

const CELLS := "res://data/map/baked/world_cells.png"
const NATIONS := "res://data/map/baked/world_nations.png"
## Painting pixels per terrain cell and per country-index sample.
const CELL_PX := 4
const NATION_PX := 2
## How strongly each country's colour shows over its land.
const TINT := 0.9
## Texels (two per world cell) over which country edges are softened.
const FRONTIER_SOFT := 2.0
## Country names in the map's pixel lettering, sized like the Ardenia map's
## region names and never below its readable size (visual polish item 8).
const NAME_SIZE := 52.0
const NAME_MIN := 18
const NAME_MAX := 28
## Room kept round a name; a name that would touch another is left for the zoom.
const NAME_GAP := 3.0
## Cells of open sea drawn round the painting so the world fills its panel.
const SEA_PAD := 160
## How strongly the countries' colours lie over their land in the political
## view: strong (the colours must read at a glance); the relief
## shows as light and shade within each colour (shader `world_flag`).
const POLITICAL_TINT := 0.8
const DRAG_THRESHOLD := 5.0
var view := "political"
## Dusk writes so far; a hidden map or a steady light writes none.
var dusk_writes := 0
var _dusk_last := -1.0
var selected_id := ""
var hovered_id := ""
var blink_on := true

var _ids: Array[String] = []
var _entries: Dictionary = {}
var _index := PackedByteArray()
var _image_size := Vector2i.ZERO
var _nation_size := Vector2i.ZERO
var _names: Dictionary = {}
## Each country's land in nation samples; bigger countries are named first.
var _areas: Dictionary = {}
## The names drawn last frame: id -> Rect2 on the panel.
var named: Dictionary = {}
var _rows: Dictionary = {}
var _spheres: Dictionary = {}
var _escalation: Dictionary = {}
var _tags: Dictionary = {}
var _terrain := ColorRect.new()
var _labels := Control.new()
var _material := ShaderMaterial.new()
var _blink := Timer.new()
var _scale := 1.0
var _origin := Vector2.ZERO
var _zoom := 1.0
var _pan := Vector2.ZERO
var _panning := false
var _left_pressed := false
var _left_dragging := false
var _left_press_at := Vector2.ZERO


static func title(v: String) -> String:
	return String(TITLES.get(v, ""))


## The view's full name, for tooltips and anywhere with room.
static func full_title(v: String) -> String:
	return String(FULL_TITLES.get(v, title(v)))


func _init() -> void:
	custom_minimum_size = Vector2(480, 260)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	clip_contents = true
	tooltip_text = "Scroll to zoom · Left-drag to pan · Click a country · Home to fit"
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_material.shader = AsciiTerrain.SHADER
	_load()
	_material.set_shader_parameter("lift", HOVER_LIFT)
	_material.set_shader_parameter("world_relief", true)
	_material.set_shader_parameter("glyphs", ImageTexture.create_from_image(AsciiGlyphs.strip()))
	_material.set_shader_parameter("glyph_count", float(AsciiGlyphs.ROWS.size()))
	_material.set_shader_parameter("world_tint", TINT)
	_material.set_shader_parameter("frontier_soft", FRONTIER_SOFT)
	AsciiTerrain.use_pixels(_material)
	_terrain.material = _material
	_terrain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_terrain)
	_labels.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_labels.set_anchors_preset(Control.PRESET_FULL_RECT)
	_labels.draw.connect(_draw_tags)
	add_child(_labels)
	_blink.wait_time = 0.5  # 1 Hz: half a second on, half off
	_blink.timeout.connect(func() -> void: blink_on = not blink_on; _labels.queue_redraw())
	add_child(_blink)
	_push_washes()


func _ready() -> void:
	resized.connect(_layout)
	mouse_exited.connect(func() -> void: _set_hover(""))
	_layout()
	_sync_blink()
	var settings := get_node_or_null("/root/Settings")
	if settings != null:
		settings.changed.connect(func(_key: String) -> void: _sync_motion())
	_sync_motion()


## The baked terrain and the smoothed country index (1-based in DATA order;
## 0 is sea): the index is uploaded for the shader and kept as bytes for
## `country_at`, so what is drawn and what is clicked agree.
func _load() -> void:
	_entries = JSON.parse_string(FileAccess.get_file_as_string(DATA))
	for id in _entries:
		_ids.append(String(id))
	var cells := (load(CELLS) as Texture2D).get_image()
	var nations := (load(NATIONS) as Texture2D).get_image()
	nations.convert(Image.FORMAT_L8)
	_image_size = cells.get_size() * CELL_PX
	_nation_size = nations.get_size()
	_index = nations.get_data()
	_material.set_shader_parameter("cells", ImageTexture.create_from_image(sea_padded(cells)))
	_material.set_shader_parameter("grid", Vector2(cells.get_size() + Vector2i.ONE * SEA_PAD * 2))
	var pad_samples := SEA_PAD * CELL_PX / NATION_PX
	var index := Image.create_empty(_nation_size.x + pad_samples * 2, _nation_size.y + pad_samples * 2, false, Image.FORMAT_L8)
	index.blit_rect(nations, Rect2i(Vector2i.ZERO, _nation_size), Vector2i.ONE * pad_samples)
	_material.set_shader_parameter("nations", ImageTexture.create_from_image(index))
	_material.set_shader_parameter("has_nations", true)
	_material.set_shader_parameter("home_nation", _ids.find("ardenia") + 1)
	# Land per country from every fourth sample each way: enough to rank them.
	for id in _ids:
		_areas[id] = 0
	for y in range(0, _nation_size.y, 4):
		for x in range(0, _nation_size.x, 4):
			var i := _index[y * _nation_size.x + x]
			if i > 0:
				_areas[_ids[i - 1]] += 1


## The world's cells with `SEA_PAD` cells of open sea round every side, so a
## panel of another shape shows more ocean instead of black bars. The
## painting's edges are deep sea all round, so the margin is deep sea too
## (kind 0, home flag set as the painting's own cells are).
static func sea_padded(cells: Image) -> Image:
	var size := cells.get_size()
	var out := Image.create_empty(size.x + SEA_PAD * 2, size.y + SEA_PAD * 2, false, cells.get_format())
	out.fill(Color8(0, 0, 0, 255))
	out.blit_rect(cells, Rect2i(Vector2i.ZERO, size), Vector2i.ONE * SEA_PAD)
	return out


## The world fills the panel at the largest scale that shows all of it;
## the characters stay one size (AsciiTerrain.GLYPH_PX), so a bigger panel
## shows more of them, as on the Ardenia map.
func _layout() -> void:
	_scale = minf(size.x / _image_size.x, size.y / _image_size.y) * _zoom
	var drawn := Vector2(_image_size) * _scale
	var centred := (size - drawn) / 2.0
	_origin = centred + _pan
	for axis in 2:
		_origin[axis] = clampf(_origin[axis], size[axis] - drawn[axis], 0.0) if drawn[axis] > size[axis] else centred[axis]
	_pan = _origin - centred
	# The sea round the painting reaches past the panel's edges.
	var sea := Vector2.ONE * SEA_PAD * CELL_PX * _scale
	_terrain.position = _origin - sea
	_terrain.size = drawn + sea * 2.0
	var screen := get_viewport().get_final_transform().get_scale().x if is_inside_tree() else 1.0
	# Smaller world symbols imply much more land per visible tree or peak.
	_material.set_shader_parameter("sub", Vector2.ONE * CELL_PX * _scale * screen / (AsciiTerrain.cell_px(_material) * 0.55))
	queue_redraw()
	_labels.queue_redraw()


## Night falls on the world with the shared clock, as on the Ardenia map.
## Idle path: nothing is set while hidden or while the light holds still.
func _process(_delta: float) -> void:
	if not is_visible_in_tree():
		return
	var dusk := 1.0 - DayCycle.daylight()
	if absf(dusk - _dusk_last) < 0.0005:
		return
	_dusk_last = dusk
	dusk_writes += 1
	_material.set_shader_parameter("dusk", dusk)


## Reduced motion stills the terrain shader's own motion (the sea, fires).
func _sync_motion() -> void:
	if is_inside_tree():
		_material.set_shader_parameter("motion", 0.0 if Overlay.reduced_motion(self) else 1.0)


func _draw() -> void:
	# Under the sea, should a very tall panel ever reach past it.
	draw_rect(Rect2(Vector2.ZERO, size), MapPalette.DAY[MapPalette.DEEP_SEA])


func set_view(v: String) -> void:
	if not VIEWS.has(v) or v == view:
		return
	view = v
	_push_washes()


func select_country(id: String) -> void:
	if not _ids.has(id):
		return
	if REGIONS.has(id):
		region_clicked.emit(id)
		return
	selected_id = id
	_material.set_shader_parameter("selected", _ids.find(id) + 1)
	_labels.queue_redraw()
	country_selected.emit(id)


## `world` is the snapshot (or any dict carrying its "diplomacy" rows and
## "escalation" model). Changes only colours and tags, never the size.
func apply_snapshot(world: Dictionary, selected: String) -> void:
	_rows.clear()
	for row in world.get("diplomacy", []):
		_rows[String(row.get("id", ""))] = row
		_names[String(row.get("id", ""))] = String(row.get("name", ""))
	_escalation = world.get("escalation", {})
	_spheres = world.get("spheres", {}).get("countries", {})
	_tags = _build_tags()
	selected_id = selected if _ids.has(selected) else ""
	_material.set_shader_parameter("selected", _ids.find(selected_id) + 1)
	_push_washes()
	_sync_blink()
	_labels.queue_redraw()


func country_at(local: Vector2) -> String:
	if _scale <= 0.0:
		return ""
	var p := ((local - _origin) / _scale / NATION_PX).floor()
	if p.x < 0 or p.y < 0 or p.x >= _nation_size.x or p.y >= _nation_size.y:
		return ""
	var i := _index[int(p.y) * _nation_size.x + int(p.x)]
	return _ids[i - 1] if i > 0 else ""


func _get_tooltip(at: Vector2) -> String:
	var id := country_at(at)
	return _name(id) if id != "" else ""


func _name(id: String) -> String:
	return String(_names.get(id, id.replace("_", " ").capitalize()))


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_RIGHT:
			_panning = event.pressed
			accept_event()
			return
		if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			zoom_at(event.position, 1.25 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 0.8)
			accept_event()
			return
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_left_pressed = true
				_left_dragging = false
				_left_press_at = event.position
				grab_focus()
			else:
				var was_click := _left_pressed and not _left_dragging
				_left_pressed = false
				_left_dragging = false
				if was_click:
					var id := country_at(event.position)
					if id != "":
						select_country(id)
			accept_event()
			return
	if event is InputEventMouseMotion:
		if _left_pressed and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
			if not _left_dragging and event.position.distance_to(_left_press_at) >= DRAG_THRESHOLD:
				_left_dragging = true
			if _left_dragging:
				_pan += event.relative
				_layout()
				accept_event()
		elif _panning and event.button_mask & MOUSE_BUTTON_MASK_RIGHT:
			_pan += event.relative
			_layout()
		_set_hover(country_at(event.position))
	elif event is InputEventKey and event.pressed:
		if event.keycode == KEY_HOME:
			_zoom = 1.0
			_pan = Vector2.ZERO
			_layout()
			accept_event()
			return
		var step := 0
		match event.keycode:
			KEY_RIGHT, KEY_DOWN: step = 1
			KEY_LEFT, KEY_UP: step = -1
		if step != 0:
			var countries := _ids.filter(func(id: String) -> bool: return not REGIONS.has(id))
			var at := countries.find(selected_id)
			at = (0 if step > 0 else countries.size() - 1) if at < 0 else posmod(at + step, countries.size())
			select_country(countries[at])
			accept_event()


func zoom_at(anchor: Vector2, factor: float) -> void:
	var place := (anchor - _origin) / _scale
	_zoom = clampf(_zoom * factor, 1.0, 4.0)
	_layout()
	if is_equal_approx(_zoom, 1.0):
		_pan = Vector2.ZERO
		_layout()
		_set_hover(country_at(anchor))
		return
	_pan += anchor - (_origin + place * _scale)
	_layout()
	_set_hover(country_at(anchor))


func _set_hover(id: String) -> void:
	if id == hovered_id:
		return
	hovered_id = id
	_material.set_shader_parameter("hovered", _ids.find(id) + 1)
	# A name held back for room comes forward while its country is pointed at.
	_labels.queue_redraw()


## Each country's colour under the view: its sphere in the political view,
## striped when contested; in the others a muted version of its own colour,
## recoloured where the view washes that country.
func _push_washes() -> void:
	# Terrain remains available without diplomatic colour; data lenses keep
	# their stronger contrast, while political colours reveal more ground.
	_material.set_shader_parameter("physical", view == "physical")
	_material.set_shader_parameter("world_tint", POLITICAL_TINT if view == "political" else TINT)
	var tints := PackedColorArray()
	var stripes := PackedColorArray()
	tints.resize(40)
	stripes.resize(40)
	# A resized PackedColorArray holds opaque black, which would stripe everything.
	stripes.fill(Color(0, 0, 0, 0))
	for i in _ids.size():
		var paint := Color.html(String(_entries[_ids[i]]["paint"]))
		var c := wash(view, _rows.get(_ids[i], {}), _escalation, _ids[i])
		var own := paint.lerp(Color(0.45, 0.45, 0.45), 0.7)
		if view == "political":
			var fill := sphere_fill(_spheres.get(_ids[i], {}), paint)
			own = fill[0]
			stripes[i + 1] = fill[1]
		var tint := own.lerp(Color(c, 1.0), minf(1.0, c.a * 1.6))
		tints[i + 1] = Color(tint, 1.0)
	_material.set_shader_parameter("nation_tint", tints)
	_material.set_shader_parameter("nation_stripe", stripes)


## [fill, stripe] for one country's row in `spheres.countries`. A place with
## no row (Vetrenka, or before the first snapshot) keeps its own paint.
static func sphere_fill(row: Dictionary, paint: Color) -> Array:
	var none := Color(0, 0, 0, 0)
	var sphere := String(row.get("sphere", ""))
	match String(row.get("status", "")):
		"power", "aligned":
			return [MapModes.SPHERE_COLOURS[sphere], none]
		"contested":
			return [MapModes.SPHERE_COLOURS[sphere], MapModes.SPHERE_COLOURS[String(row["rival"])]]
		"non_aligned":
			return [MapModes.SPHERE_COLOURS["non_aligned"], none]
	return [paint, none]


## The colour one country is washed in under `v` (alpha 0 = clear); the
## scales live in `MapModes`.
static func wash(v: String, row: Dictionary, escalation: Dictionary, id: String) -> Color:
	match v:
		"relations":
			if not row.is_empty():
				return Color(MapModes.step(MapModes.RELATIONS_RAMP, (clampf(float(row.get("score", 0.0)), -1.0, 1.0) + 1.0) * 0.5), MapModes.WORLD_ALPHA)
		"treaties":
			if not (row.get("treaties", []) as Array).is_empty():
				return Color(MapModes.TREATY_GOLD, MapModes.WORLD_ALPHA)
		"sanctions":
			if bool(row.get("sanctioned", false)):
				return Color(MapModes.SANCTION_VIOLET, MapModes.WORLD_ALPHA)
		"tension":
			var incident: Variant = escalation.get("incident")
			if incident is Dictionary and String(incident.get("actor", "")) == id:
				var rung: int = TENSION_RUNGS.find(String(escalation.get("rung", "calm")))
				if rung > 0:
					return Color(MapModes.step(MapModes.TENSION_RAMP, rung / 3.0), MapModes.WORLD_ALPHA)
	return Color(0, 0, 0, 0)


## id -> [[word, colour, critical], ...]
func _build_tags() -> Dictionary:
	var tags := {}
	for id in _rows:
		var row: Dictionary = _rows[id]
		var list: Array = []
		if bool(row.get("sanctioned", false)):
			list.append(["SANCTIONED", UiPalette.WARN, false])
		for tr in row.get("treaties", []):
			if String(tr.get("type", "")) == "defense":
				list.append(["PACT", UiPalette.GOOD, false])
				break
		if bool(_escalation.get("clash", false)):
			var incident: Variant = _escalation.get("incident")
			if incident is Dictionary and String(incident.get("actor", "")) == id:
				list.append(["CLASH", UiPalette.BAD, true])
		if not list.is_empty():
			tags[id] = list
	return tags


func _sync_blink() -> void:
	var critical := false
	for id in _tags:
		for tag in _tags[id]:
			critical = critical or bool(tag[2])
	if critical and not (is_inside_tree() and Overlay.reduced_motion(self)):
		if _blink.is_stopped() and _blink.is_inside_tree():
			_blink.start()
	else:
		_blink.stop()
		blink_on = true


## Country names in the Ardenia map's lettering, where the painting had them:
## Ardenia first, then the rest from the largest down; a name that would touch
## one already drawn waits for the zoom. Letters are spaced once the name has
## the room, as on the Ardenia map.
func _draw_names() -> void:
	var font := MapLabels.crisp(MapLabels.REGION_FONT)
	var font_size := clampi(roundi(NAME_SIZE * _scale), NAME_MIN, NAME_MAX)
	named.clear()
	# The distance bar's corner is taken before any name.
	var bar := ScaleBar.rect(Vector2(16, size.y - 14), _scale * WorldProjection.WORLD_SCALE).grow(NAME_GAP)
	for id in name_order():
		var label: Array = _entries[id]["label"]
		var at := _origin + Vector2(float(label[0]), float(label[1])) * _scale
		var word := _name(id).to_upper()
		var text := " ".join(word.split("")) if _zoom > 1.5 else word
		var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		var baseline := (at + Vector2(-width / 2.0, font.get_ascent(font_size) / 2.0)).round()
		var box := Rect2(baseline - Vector2(0, font.get_ascent(font_size)), Vector2(width, font.get_height(font_size))).grow(NAME_GAP)
		if id != "ardenia" and (box.intersects(bar) or named.values().any(func(r: Rect2) -> bool: return r.intersects(box))):
			continue
		named[id] = box
		for o in MapLabels.OUTLINE:
			_labels.draw_string(font, baseline + o, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, MapPalette.DAY[MapPalette.INK])
		var colour: Color = MapPalette.DAY[MapPalette.GOLD] if id == "ardenia" else UiPalette.TEXT
		_labels.draw_string(font, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, colour)
	_draw_seas()


## Which names are drawn first: Ardenia, the country selected, the one under
## the cursor, the countries the current view marks, then the rest by land,
## largest first. A name that would touch one already drawn waits for zoom,
## hover or selection to bring it forward.
func name_order() -> Array[String]:
	var order: Array[String] = _ids.duplicate()
	order.sort_custom(func(a: String, b: String) -> bool:
		var ra := _name_rank(a)
		var rb := _name_rank(b)
		if ra != rb:
			return ra < rb
		return int(_areas.get(a, 0)) > int(_areas.get(b, 0)))
	return order


func _name_rank(id: String) -> int:
	if id == "ardenia":
		return 0
	if id == selected_id:
		return 1
	if id == hovered_id:
		return 2
	if _tags.has(id):
		return 3
	return 4


## The seas, named quietly where no country's name or tag needs the room:
## painting-pixel anchors, never hit by a click (the label layer ignores the
## mouse and `country_at` reads the nation index, which has no water names).
const SEAS := [["ASTER SEA", Vector2(1798, 802)]]


func _draw_seas() -> void:
	var font := MapLabels.crisp(MapLabels.REGION_FONT)
	var font_size := clampi(roundi(NAME_SIZE * 0.8 * _scale), NAME_MIN - 4, NAME_MAX - 6)
	var ink := Color(UiPalette.TEXT, 0.45)
	for sea in SEAS:
		var word := String(sea[0])
		var text := " ".join(word.split(""))
		var at: Vector2 = _origin + Vector2(sea[1]) * _scale
		var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		var baseline := (at + Vector2(-width / 2.0, font.get_ascent(font_size) / 2.0)).round()
		var box := Rect2(baseline - Vector2(0, font.get_ascent(font_size)), Vector2(width, font.get_height(font_size)))
		if named.values().any(func(r: Rect2) -> bool: return r.intersects(box)):
			continue
		_labels.draw_string(font, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, ink)


func _draw_tags() -> void:
	_draw_names()
	# Miles at the current zoom (world pixels are WorldProjection.WORLD_SCALE a mile).
	ScaleBar.draw(_labels, Vector2(16, size.y - 14), _scale * WorldProjection.WORLD_SCALE)
	var font := MapLabels.mono()
	var h := font.get_height(TAG_SIZE) + 2.0
	for id in _ids:
		if not _tags.has(id):
			continue
		var label: Array = _entries[id]["label"]
		var anchor := _origin + (Vector2(float(label[0]), float(label[1]) + TAG_DROP)) * _scale
		var tags: Array = _tags[id]
		var widths: Array[float] = []
		var total := -4.0
		for tag in tags:
			widths.append(font.get_string_size(String(tag[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, TAG_SIZE).x + 8.0)
			total += widths[-1] + 4.0
		var at := (anchor - Vector2(total / 2.0, 0.0)).round()
		for i in tags.size():
			var colour: Color = tags[i][1]
			var box := Rect2(at, Vector2(widths[i], h))
			var filled := bool(tags[i][2]) and blink_on
			_labels.draw_rect(box.grow(1), MapPalette.DAY[MapPalette.INK])
			if filled:
				_labels.draw_rect(box, colour)
			_labels.draw_rect(box, colour, false, 1.0)
			var ink: Color = MapPalette.DAY[MapPalette.INK] if filled else colour
			_labels.draw_string(font, (box.position + Vector2(4, 1 + font.get_ascent(TAG_SIZE))).round(), String(tags[i][0]), HORIZONTAL_ALIGNMENT_LEFT, -1, TAG_SIZE, ink)
			at.x += widths[i] + 4.0
