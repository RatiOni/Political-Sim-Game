extends SceneTree

## L2 (16-lessons-plan): a bloc leader reads as their bloc at a glance. Each
## of Ardenia's twelve blocs has one detail drawn into the generated bust (a
## cap, a collar, a ribbon); every leader of that bloc carries it, no leader
## of another bloc and nobody without a bloc does, and the bloc never moves
## the rest of the face.

const T = preload("res://scripts/native/testing/test_support.gd")
const COUNTRY := "res://data/native/countries/ardenia.json"
const IDS := 40
const SMALL_SIZE_MIN := {"ld_circle": 8, "nc_square": 12, "ld_bar": 10, "sd_reform": 6}


func _small_enough(pixels: int, minimum: int) -> bool:
	return pixels >= minimum


func _initialize() -> void:
	var t := T.new()
	var blocs := _bloc_ids(JSON.parse_string(FileAccess.get_file_as_string(COUNTRY)))
	t.equal(blocs.size(), 12, "Ardenia has twelve blocs")
	var looks := PortraitGen.BLOC_LOOKS.keys()
	looks.sort()
	var sorted := blocs.duplicate()
	sorted.sort()
	t.equal(looks, sorted, "one detail per bloc, keyed by the country's bloc ids")
	for bloc in blocs:
		var own := true
		var foreign := true
		for i in IDS:
			for gender in ["f", "m"]:
				var img := PortraitGen.generate("leader_%d" % i, Color(0.6, 0.2, 0.2), gender, bloc)
				own = own and _carries(img, bloc)
				for other in blocs:
					if other != bloc:
						foreign = foreign and not _carries(img, other)
		t.truth(own, "every %s leader carries the %s detail" % [bloc, bloc])
		t.truth(foreign, "no %s leader carries another bloc's detail" % bloc)
	var plain := true
	var unchanged := true
	for i in 200:
		var id := "minister_%d" % i
		var img := PortraitGen.generate(id, Color(0.2, 0.4, 0.6), "m")
		for bloc in blocs:
			plain = plain and not _carries(img, bloc)
		unchanged = unchanged and PortraitGen.features(id, "m", "") == PortraitGen.features(id, "m")
	t.truth(plain, "nobody without a bloc carries a bloc's detail")
	t.truth(unchanged, "without a bloc a face is as it was")
	# At 1x (the 32-40 px popover draws the 20x20 bust unscaled) a detail of a
	# pixel or two vanishes: these four must cover at least this many pixels.
	# Every leader carries its whole signature (above), so this is what shows.
	for bloc in SMALL_SIZE_MIN:
		var n := PortraitGen.bloc_signature(bloc).size()
		t.truth(n >= SMALL_SIZE_MIN[bloc], "%s's detail is %d pixels at 1x (needs %d)" % [bloc, n, SMALL_SIZE_MIN[bloc]])
	t.truth(not _small_enough(2, 6), "a 2-pixel pin would not count as surviving 1x")
	# Brass rims mean the Circle: every Circle leader wears them, nobody else draws them.
	var circle := true
	var random_brass := false
	for i in 200:
		for gender in ["f", "m"]:
			circle = circle and PortraitGen.features("leader_%d" % i, gender, "ld_circle")["frames"] == PortraitGen.BRASS
			var f := PortraitGen.features("minister_%d" % i, gender)
			random_brass = random_brass or (f["glasses"] and f["frames"] == PortraitGen.BRASS)
	t.truth(circle, "every Circle leader wears brass rims")
	t.truth(not random_brass, "no one else is drawn in brass rims")
	var a := PortraitGen.features("leader_3", "m", "sd_works")
	var b := PortraitGen.features("leader_3", "m")
	for key in ["skin", "face", "hair_colour", "eyes", "nose", "mouth"]:
		t.equal(a[key], b[key], "a bloc keeps the id's %s" % key)
	quit(t.finish())


func _carries(img: Image, bloc: String) -> bool:
	for p in PortraitGen.bloc_signature(bloc):
		var c: Color = img.get_pixel(p[0].x, p[0].y)
		if c.to_rgba32() != (p[1] as Color).to_rgba32() and absf(c.r - p[1].r) + absf(c.g - p[1].g) + absf(c.b - p[1].b) > 0.02:
			return false
	return true


func _bloc_ids(node: Variant) -> Array:
	var out := []
	if node is Dictionary:
		if node.get("kind", "") == "bloc" and node.has("id"):
			out.append(String(node["id"]))
		for v in node.values():
			out.append_array(_bloc_ids(v))
	elif node is Array:
		for v in node:
			out.append_array(_bloc_ids(v))
	return out
