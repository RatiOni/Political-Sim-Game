class_name TileArt
extends RefCounted

const CELL := 8
const VARIANTS := 4
const COLUMNS := 16
const KINDS: Array[String] = ["deep_sea", "sea", "shallows", "sand", "grass", "farm", "fallow", "forest", "hills", "mountain", "snow", "river"]
const SPRITES: Array[String] = ["house", "house_lit", "tower", "capital", "road", "paved", "rail", "barricade", "fire_0", "fire_1", "fire_2", "smoke_mid_0", "smoke_mid_1", "smoke_mid_2", "smoke_top_0", "smoke_top_1", "smoke_top_2", "road_v", "road_d1", "road_d2", "paved_v", "paved_d1", "paved_d2", "rail_v", "rail_d1", "rail_d2"]
const HALF := 4
## The middle level: 8 px art resampled to 6 px (see `resample`), so the
## overview can frame the country larger and stay crisp.
const MID := 6
const SIZES: Array[int] = [CELL, MID, HALF]
const ATLAS_PNG := "res://data/map/tile_atlas.png"
const ATLAS_JSON := "res://data/map/tile_atlas.json"
const HALF_ATLAS_PNG := "res://data/map/tile_atlas_4.png"
const HALF_ATLAS_JSON := "res://data/map/tile_atlas_4.json"
const MID_ATLAS_PNG := "res://data/map/tile_atlas_6.png"
const MID_ATLAS_JSON := "res://data/map/tile_atlas_6.json"
const REDRAWN := ["farm", "fallow", "mountain", "snow"]
const FIELD_TONES := {
	"farm": [[MapPalette.FARM, MapPalette.FARM_GREEN], MapPalette.FARM_DARK],
	"fallow": [[MapPalette.FARM_DARK, MapPalette.SAND_DARK], MapPalette.TRUNK],
}
const MICRO_SHEET := "res://assets/pixel/kenney_micro_roguelike.png"
const MICRO_BACKGROUND := Color8(34, 35, 35)
const FOREIGN_DIM := 0.2

const KENNEY := {
	"house": [Vector2i(5, 7), [MapPalette.ROOF, MapPalette.ROOF, MapPalette.INK, MapPalette.WALL]],
	"house_lit": [Vector2i(5, 7), [MapPalette.ROOF, MapPalette.ROOF, MapPalette.LIT, MapPalette.WALL]],
	"tower": [Vector2i(6, 7), [MapPalette.ROCK_DARK, MapPalette.ROCK, MapPalette.WALL]],
	"barricade": [Vector2i(12, 2), [MapPalette.ROAD, MapPalette.ROAD, MapPalette.CEASEFIRE]],
}

const DRAWN_LEGEND := {
	"g": MapPalette.GOLD, "d": MapPalette.GOLD_DARK, "r": MapPalette.ROAD, "k": MapPalette.ROCK_DARK,
	"l": MapPalette.ROCK_LIGHT, "m": MapPalette.ROCK, "#": MapPalette.RAIL, "i": MapPalette.INK, "f": MapPalette.CEASEFIRE, "y": MapPalette.LIT,
}

const DRAWN := {
	"capital": ["...g....", "..gdg...", ".g.d.g..", "gdddddg.", ".g.d.g..", "..gdg...", "...g....", "........"],
	"road": ["........", "........", "........", "........", "........", "rr.rr.rr", "........", "........"],
	"paved": ["........", "........", "........", "kkkkkkkk", "kllkkllk", "kkkkkkkk", "........", "........"],
	"rail": ["........", "#..#..#.", "########", "#..#..#.", "........", "........", "........", "........"],
	"fire_0": ["..ik....", "..ikk...", "..y.y.y.", ".yfyfyf.", ".fyfffyf", "yfyfyfyf", ".fffyff.", ".fyfyfy."],
	"fire_1": ["...ik...", "..ikk...", ".y.y.y..", ".fyfyfy.", "yfffyfyf", "fyfyfyfy", ".ffyfff.", "yfyfyfy."],
	"fire_2": ["....ik..", "...ikk..", "..y.y.y.", "..fyfyf.", ".yfyfffy", "yfyfyfyf", "fffyfyf.", ".yfyfyfy"],
	"smoke_mid_0": ["...iki..", "..ikkmi.", ".ikkkmi.", ".ikkmmli", "..ikmmi.", ".ikkmmi.", "..ikmi..", "...iki.."],
	"smoke_mid_1": ["..iki...", ".ikkmi..", ".ikkkmi.", "..ikmmli", ".ikkmmi.", "..ikkmi.", "..ikmi..", "..iki..."],
	"smoke_mid_2": ["...iki..", "..ikmki.", "..ikkmi.", ".ikkmmi.", ".ikmmlli", "..ikkmi.", ".ikkmmi.", "..iki..."],
	"smoke_top_0": ["..illi..", ".imllmi.", ".imllmi.", "..immi..", ".illmli.", ".imllmi.", "..iimi..", "........"],
	"smoke_top_1": ["........", "..illi..", ".imllli.", ".imllmi.", "..ilmi..", ".imllmi.", ".illlmi.", "..iimi.."],
	"smoke_top_2": ["...ii...", "..illmi.", ".imlllmi", ".imllmi.", "..ilmi..", "..imlli.", ".imllmi.", "..iimi.."],
	"road_d1": ["r.......", ".r......", "........", "...r....", "....r...", "........", "......r.", ".......r"],
	"paved_d1": ["lk......", "kkk.....", ".klk....", "..kkk...", "...klk..", "....kkk.", ".....klk", "......kl"],
	"rail_d1": ["#.#.....", ".#......", "#.#.....", "...#.#..", "....#...", "...#.#..", "......#.", ".......#"],
}


static func variant_key(kind: String, variant: int) -> String:
	return "%s_%d" % [kind, variant]


static func foreign_key(kind: String, variant: int) -> String:
	return "foreign_%s_%d" % [kind, variant]


static func cell_names() -> Array[String]:
	var names: Array[String] = []
	for kind in KINDS:
		for v in VARIANTS:
			names.append(variant_key(kind, v))
	names.append_array(SPRITES)
	for kind in KINDS:
		for v in VARIANTS:
			names.append(foreign_key(kind, v))
	return names


static var _index: Dictionary = {}


static func index() -> Dictionary:
	if _index.is_empty():
		var names := cell_names()
		for i in names.size():
			_index[names[i]] = [i % COLUMNS, i / COLUMNS]
	return _index


static func atlas_png(tile_px: int = CELL) -> String:
	return ATLAS_PNG if tile_px == CELL else (MID_ATLAS_PNG if tile_px == MID else HALF_ATLAS_PNG)


static func atlas_json(tile_px: int = CELL) -> String:
	return ATLAS_JSON if tile_px == CELL else (MID_ATLAS_JSON if tile_px == MID else HALF_ATLAS_JSON)


static func build_atlas(tile_px: int = CELL) -> Image:
	assert(tile_px in SIZES, "unsupported tile size %d" % tile_px)
	var names := cell_names()
	var rows := ceili(float(names.size()) / COLUMNS)
	var atlas := Image.create_empty(COLUMNS * tile_px, rows * tile_px, false, Image.FORMAT_RGBA8)
	atlas.fill(Color(0, 0, 0, 0))
	var sheet: Image = load(MICRO_SHEET).get_image()
	sheet.convert(Image.FORMAT_RGBA8)
	var kind_count := KINDS.size() * VARIANTS
	var foreign_start := kind_count + SPRITES.size()
	for i in names.size():
		var origin := Vector2i(i % COLUMNS, i / COLUMNS) * tile_px
		if i < kind_count:
			_blit(atlas, ground(KINDS[i / VARIANTS], i % VARIANTS, tile_px), origin, tile_px)
		elif i >= foreign_start:
			var k := i - foreign_start
			_blit_foreign(atlas, ground(KINDS[k / VARIANTS], k % VARIANTS, tile_px), origin, tile_px)
		elif KENNEY.has(names[i]):
			_blit(atlas, _sized(recolour(sheet, KENNEY[names[i]][0], KENNEY[names[i]][1]), tile_px), origin, tile_px)
		else:
			_blit(atlas, _sized(drawn(sprite_rows(names[i])), tile_px), origin, tile_px)
	return atlas


static func load_tileset(tile_px: int = CELL) -> TileSet:
	var texture: Texture2D = load(atlas_png(tile_px)) if ResourceLoader.exists(atlas_png(tile_px)) else null
	if texture == null:
		return null
	var source := TileSetAtlasSource.new()
	source.texture = texture
	source.texture_region_size = Vector2i(tile_px, tile_px)
	for coords in index().values():
		source.create_tile(Vector2i(coords[0], coords[1]))
	var tileset := TileSet.new()
	tileset.tile_size = Vector2i(tile_px, tile_px)
	tileset.add_source(source)
	return tileset


static func _blit(atlas: Image, cell: PackedInt32Array, origin: Vector2i, tile_px: int) -> void:
	for p in tile_px * tile_px:
		if cell[p] >= 0:
			atlas.set_pixelv(origin + Vector2i(p % tile_px, p / tile_px), MapPalette.DAY[cell[p]])


static func _blit_foreign(atlas: Image, cell: PackedInt32Array, origin: Vector2i, tile_px: int) -> void:
	for p in tile_px * tile_px:
		var day := MapPalette.DAY[cell[p]]
		atlas.set_pixelv(origin + Vector2i(p % tile_px, p / tile_px), MapPalette.FOREIGN[MapPalette.nearest_foreign(day.darkened(FOREIGN_DIM))])


static func _sized(cell: PackedInt32Array, tile_px: int) -> PackedInt32Array:
	if tile_px == CELL:
		return cell
	return halve(cell) if tile_px == HALF else resample(cell, tile_px)


static func halve(cell: PackedInt32Array) -> PackedInt32Array:
	var totals := {}
	for value in cell:
		totals[value] = totals.get(value, 0) + 1
	var out := PackedInt32Array()
	for y in HALF:
		for x in HALF:
			var counts := {}
			for d in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
				var value := cell[(y * 2 + d.y) * CELL + x * 2 + d.x]
				counts[value] = counts.get(value, 0) + 1
			var best: int = counts.keys()[0]
			for value in counts:
				if counts[value] > counts[best] or (counts[value] == counts[best] and (totals[value] < totals[best] or (totals[value] == totals[best] and value < best))):
					best = value
			out.append(best)
	return out


## An 8 px cell at `size` px by area-weighted majority: each output pixel takes
## the source colour covering most of its footprint, ties going to the rarer
## colour so thin detail (a wave, a road dash) survives. Transparent counts too.
static func resample(cell: PackedInt32Array, size: int) -> PackedInt32Array:
	var totals := {}
	for value in cell:
		totals[value] = totals.get(value, 0) + 1
	var step := float(CELL) / size
	var out := PackedInt32Array()
	for y in size:
		for x in size:
			var weights := {}
			for sy in range(floori(y * step), ceili((y + 1) * step)):
				var wy := minf((y + 1) * step, sy + 1) - maxf(y * step, sy)
				for sx in range(floori(x * step), ceili((x + 1) * step)):
					var w := wy * (minf((x + 1) * step, sx + 1) - maxf(x * step, sx))
					var value := cell[sy * CELL + sx]
					weights[value] = weights.get(value, 0.0) + w
			var best: int = weights.keys()[0]
			for value in weights:
				var a: float = weights[value]
				var b: float = weights[best]
				if a > b + 1e-6 or (absf(a - b) <= 1e-6 and (totals[value] < totals[best] or (totals[value] == totals[best] and value < best))):
					best = value
			out.append(best)
	return out


static func dusk_atlas(day: Image) -> Image:
	var to_dusk := {}
	for i in MapPalette.DAY.size():
		to_dusk[MapPalette.DAY[i].to_rgba32()] = MapPalette.DUSK[i]
	for i in MapPalette.FOREIGN.size():
		to_dusk[MapPalette.FOREIGN[i].to_rgba32()] = MapPalette.FOREIGN_DUSK[i]
	var out := day.duplicate() as Image
	for y in out.get_height():
		for x in out.get_width():
			var c := out.get_pixel(x, y)
			if c.a > 0.0:
				out.set_pixel(x, y, to_dusk.get(c.to_rgba32(), c))
	return out


static func recolour(sheet: Image, at: Vector2i, ramp: Array) -> PackedInt32Array:
	var source: Array[Color] = []
	var tones := {}
	for p in CELL * CELL:
		var c := sheet.get_pixelv(at * CELL + Vector2i(p % CELL, p / CELL))
		source.append(c)
		if c.a > 0.5 and not c.is_equal_approx(MICRO_BACKGROUND):
			tones[c.to_rgba32()] = c.get_luminance()
	var ranked: Array = tones.keys()
	ranked.sort_custom(func(a: int, b: int) -> bool: return tones[a] < tones[b] or (tones[a] == tones[b] and a < b))
	var out := PackedInt32Array()
	for c in source:
		var rank := ranked.find(c.to_rgba32())
		out.append(-1 if rank < 0 else int(ramp[rank * ramp.size() / ranked.size()]))
	return out


static func drawn(rows: Array) -> PackedInt32Array:
	var out := PackedInt32Array()
	for y in CELL:
		for x in CELL:
			out.append(int(DRAWN_LEGEND.get(rows[y][x], -1)))
	return out


static func ground(kind: String, variant: int, tile_px: int = CELL) -> PackedInt32Array:
	if tile_px != CELL and kind not in REDRAWN:
		return _sized(ground(kind, variant), tile_px)
	var salt := KINDS.find(kind) * 16 + variant
	var v := variant * 0.25 + 0.125
	var out := PackedInt32Array()
	for y in tile_px:
		for x in tile_px:
			out.append(_ground_pixel(kind, variant, v, x, y, float(TileBaker.cell_hash(Vector2i(x + salt * CELL, y), 3)) / TileBaker.HASH_MASK, tile_px))
	return out


static func _wave(x: int, v: float, threshold: float) -> bool:
	return (x + int(v * 8)) % 8 < 3 and v > threshold


static func _ground_pixel(kind: String, variant: int, v: float, x: int, y: int, h: float, size: int = CELL) -> int:
	match kind:
		"deep_sea":
			if y == 3 and _wave(x, v, 0.8):
				return MapPalette.SEA
			return MapPalette.DEEP_SEA if h > 0.08 else MapPalette.SEA
		"sea":
			if y == 3 and _wave(x, v, 0.6):
				return MapPalette.WAVE
			return MapPalette.DEEP_SEA if variant % 2 == 0 or h > 0.2 else MapPalette.SEA
		"shallows":
			if y == 4 and _wave(x, v, 0.5):
				return MapPalette.WAVE
			return MapPalette.SHALLOWS if h > 0.15 else MapPalette.SEA
		"sand":
			return MapPalette.SAND if h > 0.2 else MapPalette.SAND_DARK
		"farm":
			return _field(variant, x, y, FIELD_TONES["farm"][0], FIELD_TONES["farm"][1], size)
		"fallow":
			return _field(variant, x, y, FIELD_TONES["fallow"][0], FIELD_TONES["fallow"][1], size)
		"forest":
			return _forest(variant, x, y)
		"hills":
			if (y == 5 and x > 1 and x < 7) or (y == 4 and x > 2 and x < 6):
				return MapPalette.HILL_DARK
			return MapPalette.HILL if h > 0.25 else MapPalette.GRASS_DARK
		"mountain":
			return _peak(x, y, false, h, size)
		"snow":
			return _peak(x, y, true, h, size)
		"river":
			if absi(x - 3) <= 1 or (absi(y - 3) <= 1 and x > 1 and x < 6):
				return MapPalette.RIVER
	return MapPalette.GRASS if h > 0.18 else (MapPalette.GRASS_DARK if h > 0.06 else MapPalette.GRASS_LIGHT)


static func _field(variant: int, x: int, y: int, crops: Array, furrow: int, size: int = CELL) -> int:
	if x == size - 1 or y == size - 1:
		return MapPalette.GRASS_DARK
	var checkered := variant % 2 == 1
	var stripe := (y + (x if checkered else 0)) % 2 == 0
	var crop: int = crops[variant / 2]
	return crop if stripe else furrow


const TREE := [[0, 0, 0, 1, 1, 0, 0, 0], [0, 0, 1, 1, 1, 1, 0, 0], [0, 1, 1, 1, 1, 1, 1, 0], [0, 0, 0, 2, 2, 0, 0, 0]]


static func _forest(variant: int, x: int, y: int) -> int:
	var top := 1 if variant % 2 == 0 else 3
	if y < top or y >= top + 4:
		return MapPalette.FOREST_DARK
	var t: int = TREE[y - top][(x + variant * 2) % 8]
	return MapPalette.FOREST if t == 1 else (MapPalette.TRUNK if t == 2 else MapPalette.FOREST_DARK)


static func _peak(x: int, y: int, snowcap: bool, h: float, size: int = CELL) -> int:
	var apex := size / 2
	if y < 1 or absi(x - apex) > y / 2 or (y == size - 1 and not snowcap):
		return MapPalette.ROCK if h < 0.1 else MapPalette.ROCK_DARK
	if snowcap and y < size * 5 / 8:
		return MapPalette.SNOW if x <= apex else MapPalette.SNOW_SHADE
	return MapPalette.ROCK if x >= apex else MapPalette.ROCK_LIGHT


static func sprite_rows(name: String) -> Array:
	if DRAWN.has(name):
		return DRAWN[name]
	if name.ends_with("_d2"):
		return sprite_rows(name.trim_suffix("_d2") + "_d1").map(func(row: String) -> String: return row.reverse())
	return _transposed(sprite_rows(name.trim_suffix("_v")))


static func _transposed(rows: Array) -> Array:
	var out := []
	for x in rows.size():
		var column := ""
		for y in rows.size():
			column += rows[y][x]
		out.append(column)
	return out
