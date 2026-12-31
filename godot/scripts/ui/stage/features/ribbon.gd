extends RefCounted

## The ribbon-cutting: when a regional programme finishes, the map glides to its
## building, which goes up out of its scaffold, the lights come on, a date stamp
## lands, and the view goes back. About four seconds; Escape or a click skips it.
## It reads the snapshot and changes nothing in the game. Only what finishes
## after the first snapshot counts: a load or a new campaign starts from
## whatever it already holds.

var _seen := {}  # "region|programme|month" already counted
var _baselined := false


func on_snapshot(stage: Node, snapshot: Dictionary) -> void:
	var news := _baselined
	_baselined = true
	for row: Dictionary in snapshot.get("regions", []):
		for done: Dictionary in row.get("programmes_done", []):
			var region_id := String(row.get("id", ""))
			var program_id := String(done.get("program_id", ""))
			var month := int(done.get("month", 0))
			var key := "%s|%s|%d" % [region_id, program_id, month]
			if _seen.has(key):
				continue
			_seen[key] = true
			if news:
				stage.show_moment(Ceremony.new(stage.host, region_id, program_id, month,
					RegionHistory.month_year(snapshot.get("date", {}), month)))


func reset() -> void:
	_seen.clear()
	_baselined = false


## The map underneath does the work (the camera, its scaffold, the finished
## building); this draws the close-up, the lights and the stamp on a layer cut
## to the map's panel. It moves the view but never the map's zoom: a new level
## means new road and line images, seconds of work, and the close-up does its own
## magnifying.
class Ceremony extends Control:
	signal finished

	const GLIDE_S := 0.8
	const RISE_AT := 0.9
	const RISE_S := 1.0
	const LIGHTS_AT := 2.0
	const STAMP_AT := 2.5
	const BACK_AT := 3.4
	const END_S := 4.0
	const CALM_S := 2.5  # reduced motion: the finished picture, held, then back
	const UNIT := 8.0  # screen pixels to a sprite pixel close up (the map's is 2)
	const BULBS := 7
	const STAMP_PX := 32
	const SCAFFOLD_SPRITE := 14
	const OUTLINE := Color(0.05, 0.04, 0.05)
	const WARM := Color(1.0, 0.86, 0.46)
	const DARK := Color(0.13, 0.12, 0.12)
	const SPARKS: Array[Vector2] = [Vector2(-3.5, -1), Vector2(9.5, 0.5), Vector2(-3, 5), Vector2(9, 5.5)]
	## Inks as the terrain shader paints them (pixel_colour): shadow, body, light.
	const SCAFFOLD := [Color(0.32, 0.24, 0.16), Color(0.56, 0.43, 0.27), Color(0.84, 0.70, 0.46)]
	const INKS := {
		"factory": [Color(0.40, 0.17, 0.13), Color(0.72, 0.30, 0.20), Color(0.98, 0.80, 0.42)],
		"office": [Color(0.12, 0.12, 0.16), Color(0.30, 0.38, 0.58), Color(0.94, 0.92, 0.84)],
		"customs": [Color(0.14, 0.13, 0.13), Color(0.90, 0.20, 0.16), Color(0.96, 0.94, 0.88)],
		"barracks": [Color(0.12, 0.14, 0.08), Color(0.86, 0.18, 0.14), Color(0.62, 0.66, 0.38)],
		"works": [Color(0.14, 0.14, 0.17), Color(0.98, 0.76, 0.16), Color(0.90, 0.88, 0.84)],
		"clinic": [DARK, Color(0.86, 0.16, 0.14), Color(0.96, 0.95, 0.92)],
		"school": [DARK, Color(0.92, 0.70, 0.22), Color(0.90, 0.80, 0.58)],
		"survey": [DARK, Color(0.94, 0.42, 0.14), Color(0.70, 0.62, 0.40)],
		"university": [DARK, Color(0.36, 0.56, 0.52), Color(0.92, 0.90, 0.82)],
		"port": [DARK, Color(0.24, 0.42, 0.66), Color(0.66, 0.62, 0.56)],
		"depot": [DARK, Color(0.50, 0.32, 0.22), Color(0.82, 0.70, 0.50)],
		"pylon": [DARK, Color(0.98, 0.86, 0.30), Color(0.86, 0.88, 0.92)],
		"watchtower": [DARK, Color(0.98, 0.80, 0.30), Color(0.62, 0.58, 0.46)],
		"academy": [DARK, Color(0.20, 0.32, 0.70), Color(0.82, 0.84, 0.88)],
		"housing": [DARK, Color(0.30, 0.36, 0.48), Color(0.84, 0.82, 0.78)],
	}
	## Close up, the map sprite's centred chimney reads as a raised finger, so the
	## ribbon's factory has it at the side, with a saw roof.
	const FACTORY_ROWS := ["dd....", "dm....", "dm....", "dm.d.d", "dmdmdm", "dmlmlm", "dmmmmm", "dddddd"]
	## Buildings whose light pixels are windows (the shader's list).
	const WINDOWS := ["factory", "works", "school", "university", "academy", "housing"]

	var stamp: String
	var _host: Control
	var _map: ArdeniaMap
	var _region_id: String
	var _program_id: String
	var _month: int  # the turn it finished
	var _art := Control.new()
	var _born := Engine.get_process_frames()
	var _t := 0.0
	var _calm := false
	var _borrowed := false  # the view is the ceremony's until it is given back
	var _home := Vector2.ZERO  # the middle of the player's view
	var _there := Vector2.ZERO  # and of the site's, as near as the map's edges allow
	var _site := Vector2.ZERO
	var _cell := Vector2i.ZERO
	var _sprite := ""
	var _stamped := false

	func _init(host: Control, region_id: String, program_id: String, month: int, date_text: String) -> void:
		name = "RibbonCeremony"
		stamp = date_text
		_host = host
		_map = host.get_node("%ArdeniaMap")
		_region_id = region_id
		_program_id = program_id
		_month = month
		# Added here, not in _ready, so a ceremony dropped unseen takes it along.
		_art.clip_contents = true
		_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_art.draw.connect(_draw_art)
		add_child(_art)

	## A frame late, so whatever the same snapshot opens (the month's paper, a
	## term report) goes first; and only with the map on screen.
	func can_show() -> bool:
		return Engine.get_process_frames() > _born and _map.is_visible_in_tree() and not _map.unavailable

	func _ready() -> void:
		var date: Dictionary = (_host.get("snapshot") as Dictionary).get("date", {})
		if int(date.get("turn", _month)) - _month > 1:
			# It finished while the map was away: old news, over at once.
			_art.hide()
			set_process(false)
			skip.call_deferred()
			return
		_calm = Overlay.reduced_motion(self)
		_site = _map.programme_point(_region_id, _program_id)
		if _site.x < 0.0:  # no room for a building: the region's middle will do
			_site = _map._centres.get(_region_id, Vector2(0.5, 0.5))
		_cell = Vector2i((_site * Vector2(TileBaker.GRID)).floor())
		_sprite = String(_map.programme_sites.get(_cell, ProgrammeSites.BUILDING.get(_program_id, "office")))
		if _sprite == "factory_idle":  # a plant opens working; the map idles it later
			_sprite = "factory"
		_home = _view_middle()
		_borrowed = true
		_map.centre_on(_site)
		_there = _view_middle()
		if _calm:
			_clear_scaffold()
		else:
			_map.centre_on(_home)
			if _map.programme_sites.has(_cell):
				_map.construction[_cell] = ["scaffold", Time.get_ticks_msec() + 60000]
				_map.ascii.refresh()
		_cover_map()

	func _process(delta: float) -> void:
		if not _borrowed:
			return
		_t += delta
		if not _stamped and (_calm or _t >= STAMP_AT):
			_stamped = true
			_host.call("_sfx_cue", "confirm")
		if _t >= (CALM_S if _calm else END_S):
			skip()
			return
		if not _calm:
			if _t >= RISE_AT + RISE_S and _map.construction.has(_cell):
				_clear_scaffold()  # built: the map underneath says so too
			# The camera moves here, ahead of the redraw, so the close-up never trails it.
			if _t - delta < GLIDE_S or _t > BACK_AT:
				_map.centre_on(_home.lerp(_there, smoothstep(0.0, 1.0, _near())))
		_cover_map()

	## Escape, a click or the end: the view goes back and the building stands.
	func skip() -> void:
		_give_back()
		finished.emit()

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			accept_event()
			skip()

	func _exit_tree() -> void:
		_give_back()  # dropped by a load: the view is still the player's

	func _give_back() -> void:
		if not _borrowed:
			return
		_borrowed = false
		_art.hide()
		if _map.is_inside_tree():
			_clear_scaffold()
			_map.centre_on(_home)

	func _clear_scaffold() -> void:
		_map.construction.erase(_cell)
		_map.ascii.refresh()  # now, not on the map's next tick

	func _view_middle() -> Vector2:
		return _map.local_to_map(_map.size / 2.0)

	## 0 as the dashboard had it, 1 close up: in over the glide, out from BACK_AT.
	func _near() -> float:
		return minf(_t / GLIDE_S, 1.0) * (1.0 - _leaving())

	func _leaving() -> float:
		return clampf((_t - BACK_AT) / (END_S - BACK_AT), 0.0, 1.0)

	func _cover_map() -> void:
		_art.global_position = _map.global_position
		_art.size = _map.size
		_art.modulate.a = 1.0 if _calm else 1.0 - _leaving()
		_art.queue_redraw()

	func _draw_art() -> void:
		var at := _map.map_to_local(_site)  # the layer shares the map's corner
		var u := float(maxi(2, roundi(lerpf(2.0, UNIT, 1.0 if _calm else _near()))))  # grows out of the map's tile
		var origin := (at - Vector2(3.0, 4.0) * u).round()
		var ground := origin.y + 8.0 * u
		_art.draw_rect(Rect2(origin.x - 3.0 * u, ground, 12.0 * u, u), Color(0.44, 0.34, 0.22))
		_art.draw_rect(Rect2(origin.x - 3.0 * u, ground + u, 12.0 * u, maxf(1.0, u / 3.0)), Color(0.24, 0.17, 0.10))

		var rise := 1.0 if _calm else clampf((_t - RISE_AT) / RISE_S, 0.0, 1.0)
		var lit := _calm or _t >= LIGHTS_AT + 0.3
		var inks: Array = INKS.get(_sprite, INKS["office"])
		var rows: Array = FACTORY_ROWS if _sprite == "factory" else MapSprites.SPRITES[_sprite_index(_sprite)]
		_draw_sprite(rows, origin, u, [inks[0], inks[1], WARM if lit and _sprite in WINDOWS else inks[2]],
			rows.size() - ceili(rise * rows.size()), true)
		if not _calm:
			var gone := clampf((_t - RISE_AT - RISE_S) / 0.3, 0.0, 1.0)  # the scaffold comes down
			_draw_sprite(MapSprites.SPRITES[SCAFFOLD_SPRITE], origin, u, SCAFFOLD, int(gone * 8.0), false)

		if _calm or _t >= RISE_AT + RISE_S:
			_draw_lights(origin, u, ground)
		if lit:
			_draw_sparks(origin, u)
		if _calm or _t >= STAMP_AT:
			_draw_stamp(at.x, ground, origin.y - 4.0 * u)

	## A 6x8 map sprite at `u` pixels to its pixel, rows from `from_row` down.
	func _draw_sprite(rows: Array, origin: Vector2, u: float, inks: Array, from_row: int, outlined: bool) -> void:
		var cells: Array = []
		for y in range(from_row, rows.size()):
			var line: String = rows[y]
			for x in line.length():
				var tone: int = MapSprites.LEVELS[line[x]]
				if tone > 0:
					var cell := Rect2(origin + Vector2(x, y) * u, Vector2(u, u))
					if outlined:
						_art.draw_rect(cell.grow(maxf(1.0, u / 4.0)), OUTLINE)
					cells.append([cell, inks[tone - 1]])
		for c in cells:
			_art.draw_rect(c[0], c[1])

	## A string of lamps on two poles, lighting one by one.
	func _draw_lights(origin: Vector2, u: float, ground: float) -> void:
		var left := origin + Vector2(-2.5, -2.5) * u
		var span := 11.0 * u
		var thin := maxf(1.0, u / 4.0)
		for x in [left.x, left.x + span]:
			_art.draw_rect(Rect2(x - thin / 2.0, left.y, thin, ground - left.y), DARK)
		var wire := PackedVector2Array()
		for i in 13:
			wire.append(left + Vector2(span * i / 12.0, _sag(i / 12.0) * u))
		_art.draw_polyline(wire, DARK, thin)
		for i in BULBS:
			var s := (i + 0.5) / BULBS
			var bulb := Rect2((left + Vector2(span * s, _sag(s) * u)).round() - Vector2(u, u) * 0.375, Vector2(u, u) * 0.75)
			var on := _calm or _t >= LIGHTS_AT + i * 0.07
			if on:
				_art.draw_rect(bulb.grow(u * 0.5), Color(WARM, 0.25))
			_art.draw_rect(bulb.grow(maxf(1.0, u / 8.0)), OUTLINE)
			_art.draw_rect(bulb, WARM if on else Color(0.42, 0.34, 0.22))

	## The light glyph accent: a few plus-shaped twinkles round the site.
	func _draw_sparks(origin: Vector2, u: float) -> void:
		var thin := maxf(1.0, u / 4.0)
		var arm := u * 0.6
		for i in SPARKS.size():
			var at := (origin + SPARKS[i] * u).round()
			var ink := Color(WARM, 1.0 if _calm else 0.55 + 0.45 * sin(_t * 9.0 + i * 1.7))
			_art.draw_rect(Rect2(at - Vector2(thin / 2.0, arm), Vector2(thin, arm * 2.0)), ink)
			_art.draw_rect(Rect2(at - Vector2(arm, thin / 2.0), Vector2(arm * 2.0, thin)), ink)

	## A rubber stamp with the month and year; it lands a little large and settles.
	func _draw_stamp(x: float, ground: float, above: float) -> void:
		var font := MapLabels.crisp(MapLabels.REGION_FONT)
		var text := stamp.to_upper()
		var words := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, STAMP_PX)
		var box := words + Vector2(24.0, 12.0)
		var centre := Vector2(x, ground + 24.0 + box.y / 2.0)
		if centre.y + box.y / 2.0 > _art.size.y - 4.0:  # no room below: over the lamps
			centre.y = above - box.y / 2.0
		var side := box.x / 2.0 + 4.0
		centre.x = clampf(centre.x, side, maxf(side, _art.size.x - side))
		var land := 1.0 if _calm else lerpf(1.5, 1.0, clampf((_t - STAMP_AT) / 0.15, 0.0, 1.0))
		_art.draw_set_transform(centre.round(), 0.0, Vector2(land, land))
		var frame := Rect2(-box / 2.0, box)
		var red := MapPalette.DAY[MapPalette.CEASEFIRE]
		_art.draw_rect(frame, Color(MapPalette.DAY[MapPalette.INK], 0.88))
		_art.draw_rect(frame, red, false, 3.0)
		_art.draw_rect(frame.grow(-5.0), red, false, 1.0)
		_art.draw_string(font, Vector2(-words.x / 2.0, font.get_ascent(STAMP_PX) - words.y / 2.0), text,
			HORIZONTAL_ALIGNMENT_LEFT, -1, STAMP_PX, MapPalette.DAY[MapPalette.SNOW])
		_art.draw_set_transform(Vector2.ZERO)

	static func _sag(s: float) -> float:
		return 6.0 * s * (1.0 - s)  # sprite pixels, 1.5 at the middle

	## The terrain shader's overlay code is the sprite's index plus ten.
	static func _sprite_index(sprite: String) -> int:
		var code := AsciiTerrain.overlay_code(sprite)
		return 16 if code <= 26 else code - 10
