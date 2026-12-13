extends SceneTree

## The world map's real land borders: two countries
## are neighbours when their pixels touch in the baked country index (sea is
## 0, so a border across water does not count). Prints the adjacency as JSON
## and every difference from the `neighbours` lists in the country files.
## Usage: --headless --script res://tools/country_adjacency.gd


func _initialize() -> void:
	var ids: Array = (JSON.parse_string(FileAccess.get_file_as_string(WorldMap.DATA)) as Dictionary).keys()
	var nations := (load(WorldMap.NATIONS) as Texture2D).get_image()
	nations.convert(Image.FORMAT_L8)
	var w := nations.get_width()
	var h := nations.get_height()
	var data := nations.get_data()
	var pairs := {}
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
					pairs[Vector2i(mini(a, b), maxi(a, b))] = true
	var map_adj := {}
	for id in ids:
		map_adj[id] = []
	for p in pairs:
		var a: String = ids[p.x - 1]
		var b: String = ids[p.y - 1]
		map_adj[a].append(b)
		map_adj[b].append(a)
	for id in map_adj:
		map_adj[id].sort()
	print("MAP_ADJACENCY ", JSON.stringify(map_adj))
	for id in ids:
		var path := "res://data/native/countries/%s.json" % id
		if not FileAccess.file_exists(path):
			print("NO_FILE ", id)
			continue
		var row: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
		var listed := []
		for n in row.get("neighbours", []):
			listed.append(String(n.get("id", n)) if n is Dictionary else String(n))
		var missing: Array = map_adj[id].filter(func(n: String) -> bool: return not listed.has(n))
		var extra: Array = listed.filter(func(n: String) -> bool: return not map_adj[id].has(n))
		if not missing.is_empty() or not extra.is_empty():
			print("DIFF %s map_not_listed=%s listed_not_on_map=%s" % [id, missing, extra])
	quit(0)
