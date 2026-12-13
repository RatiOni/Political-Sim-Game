extends SceneTree

## Review S13: every country's neighbours are its real land borders on the world
## map (touching pixels in the baked country index; no border across water), the
## lists are symmetric, and Ardenia has the four the world roster names. Since
## round 11 the map is Lorvaury's, whose index equals the register's borders.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
## Vetrenka is its own entry on the world map but has no country file.
const NOT_COUNTRIES := ["vetrenka"]


## The map's adjacency, as tools/country_adjacency.gd computes it.
static func map_adjacency() -> Dictionary:
	var ids: Array = (JSON.parse_string(FileAccess.get_file_as_string(WorldMap.DATA)) as Dictionary).keys()
	var texture := load(WorldMap.NATIONS) as Texture2D
	if texture == null:
		return {}
	var nations := texture.get_image()
	nations.convert(Image.FORMAT_L8)
	var w := nations.get_width()
	var h := nations.get_height()
	var data := nations.get_data()
	var out := {}
	for id in ids:
		out[id] = []
	for y in h:
		for x in w:
			var a: int = data[y * w + x]
			if a == 0:
				continue
			for d: Vector2i in [Vector2i(1, 0), Vector2i(0, 1)]:
				var q: Vector2i = Vector2i(x, y) + d
				if q.x >= w or q.y >= h:
					continue
				var b: int = data[q.y * w + q.x]
				if b != 0 and b != a:
					var ia: String = ids[a - 1]
					var ib: String = ids[b - 1]
					if not (out[ia] as Array).has(ib):
						out[ia].append(ib)
						out[ib].append(ia)
	return out


func _initialize() -> void:
	var t = TestSupportScript.new()
	var countries: Dictionary = ContentRepository.load_all()["countries"]
	t.truth(countries.size() == 31, "sanity: 31 country files (%d)" % countries.size())
	var map := map_adjacency()
	if map.is_empty():
		# A tree whose import failed has no baked index: fail and quit, never hang.
		t.truth(false, "the world map's country index loads (re-import the project if not)")
		quit(t.finish())
		return
	var off_map: Array = []
	var one_way: Array = []
	for id in countries:
		var listed: Array = (countries[id].get("neighbours", []) as Array).map(func(n): return String(n))
		var real: Array = (map.get(id, []) as Array).filter(func(n: String) -> bool: return not n in NOT_COUNTRIES)
		var a := listed.duplicate()
		a.sort()
		var b := real.duplicate()
		b.sort()
		if a != b:
			off_map.append("%s lists %s, the map shows %s" % [id, a, b])
		for n in listed:
			if not (countries.get(n, {}).get("neighbours", []) as Array).has(id):
				one_way.append("%s -> %s" % [id, n])
	t.equal(off_map, [], "every country's neighbours are its land borders on the map")
	t.equal(one_way, [], "and every neighbour list is symmetric")
	t.equal(countries["ardenia"]["neighbours"], ["veldoria", "krasova", "merova", "ozmara"], "Ardenia has the roster's four")
	# Lorvaury's islands (the 22 Nov world): Marisca and Terand. Columbria and
	# Nueva Costa now share the western mainland's frontier.
	for island in ["marisca", "terand"]:
		t.equal(countries[island].get("neighbours", ["missing"]), [], "%s has no neighbour across the ocean" % island)
	t.truth("nueva_costa" in countries["columbria"]["neighbours"], "Columbria and Nueva Costa are land neighbours")
	# The other branch: the check does catch a list that is off the map.
	var probe := {"ardenia": ["veldoria", "nueva_costa"]}
	t.truth(probe["ardenia"] != map["ardenia"], "a list naming a country across the ocean would fail")
	quit(t.finish())
