extends SceneTree

## The world mask is Lorvaury's ownership, built from the
## export's cells: one flat colour per country, water clear. Beyond the
## register's areas and borders (tests/map/test_lorvaury.gd) it keeps the
## brief's world: Marisca an island across the Aster Sea from Ardenia with
## open water round it, Terand an island, Columbria and Nueva Costa sharing a
## frontier, Hanlin touching Temirsk, Ulgar and Ilmar, and every lake of the
## export (Lake Ulad on the western mainland, the south-eastern lake district)
## water where the export has it.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const MASK := "res://assets/maps/world_ids.png"
const DATA := "res://data/map/world_countries.json"
const EXTRACT := "res://data/map/lorvaury/source_extract.json"
const LAKE_ULAD := 48
const OWNERSHIP := "res://data/map/lorvaury/world-ownership.csv"
## The export's cells below this height are water.
const WATER_BELOW := 20


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t = TestSupportScript.new()
	var mask := Image.load_from_file(ProjectSettings.globalize_path(MASK))
	t.truth(mask != null, "the mask loads")
	if mask == null:
		quit(t.finish())
		return
	mask.convert(Image.FORMAT_RGBA8)
	t.equal(mask.get_size(), WorldProjection.WORLD_SIZE, "the mask is the world's size")
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DATA))
	var colours := {}
	for id in data:
		colours[Color.html(String(data[id]["colour"])).to_rgba32()] = String(id)
	t.equal(colours.size(), data.size(), "every country colour is unique")
	for file in DirAccess.get_files_at("res://data/native/countries"):
		if file.ends_with(".json"):
			t.truth(data.has(file.get_basename()), "%s has a place on the world map" % file.get_basename())
	var counts := {}
	var unknown := 0
	var w := mask.get_width()
	var bytes := mask.get_data()
	for i in w * mask.get_height():
		if bytes[i * 4 + 3] == 0:
			continue
		var key := (bytes[i * 4] << 24) | (bytes[i * 4 + 1] << 16) | (bytes[i * 4 + 2] << 8) | bytes[i * 4 + 3]
		if colours.has(key):
			counts[colours[key]] = int(counts.get(colours[key], 0)) + 1
		else:
			unknown += 1
	t.equal(unknown, 0, "every mask colour is a known id")
	for id in data:
		var label: Array = data[id]["label"]
		t.equal(_id_at(mask, colours, Vector2i(int(label[0]), int(label[1]))), id, "%s's name sits in %s" % [id, id])
		t.truth(int(counts.get(id, 0)) >= 200, "%s covers at least 200 pixels" % id)
	var touches := _touches(mask, colours)
	t.truth(not touches.has("marisca"), "Marisca is an island")
	t.truth(not touches.has("terand"), "and so is Terand")
	t.truth("nueva_costa" in touches.get("columbria", []), "Columbria and Nueva Costa share a land frontier")
	for id in ["temirsk", "ulgar", "ilmar"]:
		t.truth(id in touches.get("hanlin", []), "Hanlin touches %s" % id)
	var aster := Vector2i(WorldMap.SEAS[0][1])
	t.equal(mask.get_pixelv(aster).a8, 0, "the Aster Sea, between Marisca and Ardenia, is water")
	var water := _flood(mask, aster)
	t.truth(water[0] == 1, "and it opens to the outer ocean")
	var round_marisca := 0
	for y in mask.get_height():
		for x in w:
			if _id_at(mask, colours, Vector2i(x, y)) == "marisca":
				for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var n: Vector2i = Vector2i(x, y) + d
					if mask.get_pixelv(n).a8 == 0 and water[n.y * w + n.x] == 1:
						round_marisca += 1
	t.truth(round_marisca > 500, "Marisca's shore lies on that navigable water (%d shore pixels)" % round_marisca)
	_check_lakes(t, mask, colours)
	_check_cells(t, mask, colours)
	_check_edges(t, mask)
	var a := float(counts["ardenia"])
	var v := float(counts["vetrenka"])
	var domestic := _domestic_vetrenka_share()
	t.truth(absf(v / (v + a) - domestic) < 0.01, "Vetrenka's share of the home land agrees with the domestic map (%.4f vs %.4f)" % [v / (v + a), domestic])
	t.truth(float(counts["columbria"]) / a > 8.0, "Columbria reads as a continent beside Ardenia (%.1fx)" % (counts["columbria"] / a))
	t.truth(float(counts["nueva_costa"]) / a > 4.0, "Nueva Costa has continental, not island, scale (%.1fx)" % (counts["nueva_costa"] / a))
	_check_one_mainland(t, mask, Color.html(String(data["temirsk"]["colour"])).to_rgba32(), "Temirsk")
	_check_one_mainland(t, mask, Color.html(String(data["hanlin"]["colour"])).to_rgba32(), "Hanlin")
	quit(t.finish())


## The world mask is the export's cells (what test_world_fill once checked of
## the painted map's fill): every land cell's site is its world-ownership.csv
## owner, so no land is left unowned and no country, Ardenia included, grows
## over another's cell; every water cell's site is clear.
func _check_cells(t, mask: Image, colours: Dictionary) -> void:
	var owner := {}
	for line in FileAccess.get_file_as_string(OWNERSHIP).split("\n").slice(1):
		var p := line.strip_edges().split(",")
		if p.size() == 2:
			owner[int(p[0])] = p[1]
	var doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(EXTRACT))
	var land := 0
	var water := 0
	var wrong := []
	var i := 0
	for row: Array in doc["cells"]:
		var got := _id_at(mask, colours, Vector2i(WorldProjection.drawing_to_world(Vector2(float(row[2][0]), float(row[2][1])))))
		var want := "" if int(row[3]) < WATER_BELOW else String(owner.get(i, "unowned"))
		if want == "":
			water += 1
		else:
			land += 1
		if got != want and wrong.size() < 5:
			wrong.append("cell %d: %s, wanted %s" % [i, got, want])
		i += 1
	t.truth(land > 10000 and water > 1000, "the export has land and water cells to check (%d, %d)" % [land, water])
	t.equal(wrong, [], "every land cell is its owner's and every water cell is clear")


## The drawing's outer edge is open sea all round, and nothing is drawn in the
## world's margin above and below it.
func _check_edges(t, mask: Image) -> void:
	var w := mask.get_width()
	var top := int(ceil(WorldProjection.WORLD_OFFSET.y))
	var bottom := int(floor(WorldProjection.WORLD_OFFSET.y + WorldProjection.DRAWING.y * WorldProjection.WORLD_SCALE)) - 1
	var edge := 0
	for x in w:
		edge += int(mask.get_pixel(x, top).a8 != 0) + int(mask.get_pixel(x, bottom).a8 != 0)
	for y in range(top, bottom + 1):
		edge += int(mask.get_pixel(0, y).a8 != 0) + int(mask.get_pixel(w - 1, y).a8 != 0)
	t.equal(edge, 0, "the world's outer edge is open sea all round")
	var margin := 0
	for y in mask.get_height():
		if y < top or y > bottom:
			for x in w:
				margin += int(mask.get_pixel(x, y).a8 != 0)
	t.equal(margin, 0, "and the margin beyond the drawing is empty")


## One body of land, and any other piece an island: water on every side, so
## no exclave sits inside another country.
func _check_one_mainland(t, mask: Image, code: int, name: String) -> void:
	var w := mask.get_width()
	var h := mask.get_height()
	var bytes := mask.get_data()
	var seen := PackedByteArray()
	seen.resize(w * h)
	var pieces := []
	for s in w * h:
		if seen[s] != 0 or bytes[s * 4 + 3] == 0 or _rgba(bytes, s) != code:
			continue
		seen[s] = 1
		var queue: Array[int] = [s]
		var size := 0
		var foreign := 0
		while not queue.is_empty():
			var i: int = queue.pop_back()
			size += 1
			var x := i % w
			for j in [i - 1 if x > 0 else -1, i + 1 if x < w - 1 else -1, i - w, i + w]:
				if j < 0 or j >= w * h or seen[j] != 0 or bytes[j * 4 + 3] == 0:
					continue
				if _rgba(bytes, j) != code:
					foreign += 1
					continue
				seen[j] = 1
				queue.append(j)
		pieces.append([size, foreign])
	pieces.sort_custom(func(p: Array, q: Array) -> bool: return p[0] > q[0])
	var enclaves := pieces.slice(1).filter(func(p: Array) -> bool: return int(p[1]) > 0).size()
	t.truth(not pieces.is_empty() and int(pieces[0][1]) > 0, "%s's mainland has land frontiers (%d pieces)" % [name, pieces.size()])
	t.equal(enclaves, 0, "and every other piece of %s is an island, not an exclave" % name)


static func _rgba(bytes: PackedByteArray, i: int) -> int:
	return (bytes[i * 4] << 24) | (bytes[i * 4 + 1] << 16) | (bytes[i * 4 + 2] << 8) | bytes[i * 4 + 3]


func _domestic_vetrenka_share() -> float:
	var geo := MapGeometry.load_world()
	var regions := Image.load_from_file(ProjectSettings.globalize_path("res://data/map/baked/region_ids.png"))
	regions.convert(Image.FORMAT_R8)
	var land := 0
	var vetrenka := 0
	var vi := geo.region_ids.find("vetrenka")
	for b in regions.get_data():
		if b < geo.region_ids.size():
			land += 1
			vetrenka += int(b == vi)
	return float(vetrenka) / maxi(land, 1)


func _check_lakes(t, mask: Image, colours: Dictionary) -> void:
	var doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(EXTRACT))
	var lakes := {}
	for i in doc["lakes"]:
		lakes[int(i)] = true
	var dry := 0
	var total := 0
	var ulad := Vector2.ZERO
	var ulad_cells := 0
	for row: Array in doc["cells"]:
		if not lakes.has(int(row[5])):
			continue
		var at := WorldProjection.drawing_to_world(Vector2(float(row[2][0]), float(row[2][1])))
		total += 1
		dry += 1 if mask.get_pixelv(Vector2i(at)).a8 != 0 else 0
		if int(row[5]) == LAKE_ULAD:
			ulad += at
			ulad_cells += 1
	t.truth(total > 300 and dry == 0, "every lake cell of the export is water on the world map (%d cells)" % total)
	t.truth(ulad_cells > 100, "Lake Ulad is the export's great lake (%d cells)" % ulad_cells)
	ulad /= maxi(ulad_cells, 1)
	t.truth(ulad.x < WorldProjection.WORLD_SIZE.x / 2.0, "on the western mainland (x %.0f)" % ulad.x)
	var shore := {}
	for k in 64:
		var dir := Vector2.from_angle(TAU * k / 64.0)
		for r in range(1, 400):
			var id := _id_at(mask, colours, Vector2i(ulad + dir * r))
			if id != "":
				shore[id] = true
				break
	t.truth(shore.size() >= 1 and not shore.has(""), "and ringed by land (%s)" % [shore.keys()])


func _id_at(mask: Image, colours: Dictionary, p: Vector2i) -> String:
	if not Rect2i(Vector2i.ZERO, mask.get_size()).has_point(p):
		return ""
	var c := mask.get_pixelv(p)
	return "" if c.a8 == 0 else String(colours.get(c.to_rgba32(), "?"))


func _touches(mask: Image, colours: Dictionary) -> Dictionary:
	var out := {}
	for y in range(0, mask.get_height() - 1):
		for x in range(0, mask.get_width() - 1):
			var a := _code(mask, x, y, colours)
			if a == "":
				continue
			for b in [_code(mask, x + 1, y, colours), _code(mask, x, y + 1, colours)]:
				if b != "" and b != a:
					if not (b in out.get(a, [])):
						out[a] = out.get(a, []) + [b]
					if not (a in out.get(b, [])):
						out[b] = out.get(b, []) + [a]
	return out


static func _code(mask: Image, x: int, y: int, colours: Dictionary) -> String:
	var c := mask.get_pixel(x, y)
	return "" if c.a8 == 0 else String(colours.get(c.to_rgba32(), ""))


## Water reachable from `start` (1), with the map's corner as the outer ocean.
func _flood(mask: Image, start: Vector2i) -> PackedByteArray:
	var w := mask.get_width()
	var h := mask.get_height()
	var seen := PackedByteArray()
	seen.resize(w * h)
	var queue: Array[int] = [start.y * w + start.x]
	seen[queue[0]] = 1
	var head := 0
	var bytes := mask.get_data()
	while head < queue.size():
		var i := queue[head]
		head += 1
		var x := i % w
		for j in [i - 1 if x > 0 else -1, i + 1 if x < w - 1 else -1, i - w, i + w]:
			if j >= 0 and j < w * h and seen[j] == 0 and bytes[j * 4 + 3] == 0:
				seen[j] = 1
				queue.append(j)
	return seen
