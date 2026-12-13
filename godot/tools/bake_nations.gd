extends SceneTree

## Bakes which country owns each patch of foreign ground around Ardenia,
## from the world mask (built from the Lorvaury export's cells by
## tools/build_lorvaury.gd), through WorldProjection: every foreign sample of the
## padded map grid reads the country under it, and samples that land on
## Ardenia or open sea take the nearest neighbour (breadth-first). Output:
## data/map/baked/nations.png (L8, index into world_countries.json order + 1,
## 0 none) at PER_TILE samples per tile over the grid plus AsciiTerrain.PAD,
## and nations.json with the ids and a label point per country in view.
## Run: --headless --path godot --script res://tools/bake_nations.gd

const MASK := "res://assets/maps/world_ids.png"
const DATA := "res://data/map/world_countries.json"
const OUT_PNG := "res://data/map/baked/nations.png"
const OUT_JSON := "res://data/map/baked/nations.json"
const PER_TILE := 4
## Frontier smoothing, in samples (see `_smooth`): about one tile, enough to
## hide the world mask's pixel steps without moving a border off its cells.
const BLUR := 4
const HOME := ["ardenia", "vetrenka"]
## A country is labelled when this many samples of it lie inside the frame
## (the grid proper, about 25 tiles).
const LABEL_MIN := 400


func _initialize() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DATA))
	var ids: Array = data.keys()
	var by_colour := {}
	for i in ids.size():
		by_colour[Color.html(String(data[ids[i]]["colour"])).to_rgba32()] = i + 1
	var mask: Image = Image.load_from_file(ProjectSettings.globalize_path(MASK))
	mask.convert(Image.FORMAT_RGBA8)
	var home_codes := HOME.map(func(id: String) -> int: return ids.find(id) + 1)
	var pad := AsciiTerrain.PAD
	var cells := TileBaker.GRID + pad * 2
	var w := cells.x * PER_TILE
	var h := cells.y * PER_TILE
	var owner := PackedByteArray()
	owner.resize(w * h)
	var queue: Array[int] = []
	var direct := PackedByteArray()
	direct.resize(w * h)
	for y in h:
		for x in w:
			# Sample centre in map-normalised units (0..1 across the grid proper).
			var u := ((x + 0.5) / PER_TILE - pad.x) / TileBaker.GRID.x
			var v := ((y + 0.5) / PER_TILE - pad.y) / TileBaker.GRID.y
			var at := WorldProjection.to_world(Vector2(u, v))
			var code := 0
			if Rect2(Vector2.ZERO, Vector2(mask.get_size())).has_point(at):
				code = int(by_colour.get(mask.get_pixelv(Vector2i(at)).to_rgba32(), 0))
			if code in home_codes:
				code = 0
			owner[y * w + x] = code
			direct[y * w + x] = code
			if code > 0:
				queue.append(y * w + x)
	# Nearest foreign country for every sample left over.
	var head := 0
	while head < queue.size():
		var i := queue[head]
		head += 1
		var px := i % w
		for j in [i - 1 if px > 0 else -1, i + 1 if px < w - 1 else -1, i - w, i + w]:
			if j >= 0 and j < owner.size() and owner[j] == 0:
				owner[j] = owner[i]
				queue.append(j)
	owner = _smooth(owner, w, h)
	Image.create_from_data(w, h, false, Image.FORMAT_L8, owner).save_png(ProjectSettings.globalize_path(OUT_PNG))
	var labels := _labels(direct, w, h, ids, pad)
	var doc := {"per_tile": PER_TILE, "pad": [pad.x, pad.y], "ids": ids, "labels": labels}
	var file := FileAccess.open(OUT_JSON, FileAccess.WRITE)
	file.store_string(JSON.stringify(doc, "  "))
	file.close()
	print("nations: ", labels.keys())
	quit(0)


## The painting's borders are pixel-stepped: blur each country's footprint
## (shrink then regrow the image) and give every sample to the strongest,
## so frontiers between neighbours run as smooth curves.
func _smooth(owner: PackedByteArray, w: int, h: int) -> PackedByteArray:
	var present := {}
	for code in owner:
		present[code] = true
	var fields: Array[PackedByteArray] = []
	var codes: Array = present.keys()
	for code in codes:
		var ink := PackedByteArray()
		ink.resize(w * h)
		for i in owner.size():
			ink[i] = 255 if owner[i] == code else 0
		var img := Image.create_from_data(w, h, false, Image.FORMAT_L8, ink)
		img.resize(w / BLUR, h / BLUR, Image.INTERPOLATE_LANCZOS)
		img.resize(w, h, Image.INTERPOLATE_CUBIC)
		fields.append(img.get_data())
	var out := PackedByteArray()
	out.resize(owner.size())
	for i in owner.size():
		var best := -1
		var pick := 0
		for k in codes.size():
			if fields[k][i] > best:
				best = fields[k][i]
				pick = codes[k]
		out[i] = pick
	return out


## A label point per country: its deepest sample inside the domestic frame
## (farthest, in sample steps, from the frame's edge and from any other
## owner), reading the world map straight (not the nearest-fill), when it has
## enough samples there. A country wholly beyond the frame is not named
## (Borynia, north of Veldoria, used to be clamped onto Veldoria's name), and a
## name keeps clear of the frame's corners, where the map's buttons sit.
func _labels(owner: PackedByteArray, w: int, h: int, ids: Array, pad: Vector2i) -> Dictionary:
	var window := Rect2i(pad * PER_TILE, TileBaker.GRID * PER_TILE)
	var counts := {}
	var depth := PackedInt32Array()
	depth.resize(w * h)
	depth.fill(-1)
	var queue: Array[int] = []
	for y in range(window.position.y, window.end.y):
		for x in range(window.position.x, window.end.x):
			var i := y * w + x
			var code := owner[i]
			if code == 0:
				continue
			counts[code] = int(counts.get(code, 0)) + 1
			var rim := x == window.position.x or y == window.position.y or x == window.end.x - 1 or y == window.end.y - 1
			if rim or owner[i - 1] != code or owner[i + 1] != code or owner[i - w] != code or owner[i + w] != code:
				depth[i] = 0
				queue.append(i)
	var head := 0
	while head < queue.size():
		var i := queue[head]
		head += 1
		for j in [i - 1, i + 1, i - w, i + w]:
			if depth[j] < 0 and owner[j] == owner[i] and window.has_point(Vector2i(j % w, j / w)):
				depth[j] = depth[i] + 1
				queue.append(j)
	var best := {}
	for i in queue:
		var code := owner[i]
		if not best.has(code) or depth[i] > depth[int(best[code])]:
			best[code] = i
	var out := {}
	for code in counts:
		if counts[code] < LABEL_MIN:
			continue
		var i: int = best[code]
		var c := Vector2((i % w) + 0.5, (i / w) + 0.5) / PER_TILE - Vector2(pad)
		out[ids[code - 1]] = [snappedf(c.x / TileBaker.GRID.x, 0.0001), snappedf(c.y / TileBaker.GRID.y, 0.0001)]
	return out
