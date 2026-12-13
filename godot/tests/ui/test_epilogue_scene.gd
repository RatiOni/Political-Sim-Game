extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")

const VETRENKA := {
	"settled": "vetrenka_bridge", "partitioned": "vetrenka_fence",
	"partitioned_contested": "vetrenka_fence_alarm", "retaken": "vetrenka_monument",
	"routed": "vetrenka_lost", "unresolved": "vetrenka_line",
}
const VASCA := {
	"unresolved": "vasca_light", "isolated": "vasca_light", "captured": "vasca_dark",
	"dead": "vasca_stone", "exiled": "vasca_boat",
}


func _initialize() -> void:
	_run.call_deferred()


func _colours(img: Image) -> int:
	var seen := {}
	var data := img.get_data()
	for i in range(0, data.size(), 4):
		seen[data.decode_u32(i)] = true
	return seen.size()


## Pixels within `tol` (per channel, 0..255) of colour c.
func _near(img: Image, c: Color, tol: int) -> int:
	var probe := Image.create_empty(1, 1, false, Image.FORMAT_RGBA8)
	probe.set_pixel(0, 0, c)
	var want := probe.get_data()
	var data := img.get_data()
	var n := 0
	for i in range(0, data.size(), 4):
		if absi(data[i] - want[0]) <= tol and absi(data[i + 1] - want[1]) <= tol and absi(data[i + 2] - want[2]) <= tol:
			n += 1
	return n


func _data(vet: String, vas: String, score := 0.0) -> Dictionary:
	return {"year": 2005, "stats": {"average_score": score}, "arcs": {"vetrenka": vet, "vasca": vas}}


func _run() -> void:
	var t = TestSupportScript.new()
	var scene := EpilogueScene.new()
	scene.set_epilogue(null)  # before the tree, as the epilogue overlay does
	t.truth(scene.picture() != null, "null data still paints a picture before the tree")
	root.add_child(scene)
	t.equal(scene.get_combined_minimum_size(), Vector2(640, 288), "the scene is a fixed 640x288")
	t.equal(scene.mouse_filter, Control.MOUSE_FILTER_IGNORE, "the scene never takes input")
	t.equal(scene.picture().get_size(), Vector2i(640, 240), "the picture sits above the 48 px year band")
	t.truth("vetrenka_line" in scene.layers() and "vasca_light" in scene.layers(), "null reads as unresolved")

	for vet in VETRENKA:
		scene.set_epilogue(_data(vet, "captured"))
		t.truth(VETRENKA[vet] in scene.layers(), "vetrenka %s draws %s" % [vet, VETRENKA[vet]])
		var img := scene.picture()
		t.truth(_colours(img) >= 12, "vetrenka %s: at least 12 colours (%d)" % [vet, _colours(img)])
		var red := _near(img, UiPalette.BAD, 0)
		if vet in ["routed", "partitioned_contested"]:
			t.truth(red > 0, "%s: alarm red present" % vet)
		else:
			t.equal(red, 0, "%s: no alarm red" % vet)
	for vas in VASCA:
		scene.set_epilogue(_data("settled", vas))
		t.truth(VASCA[vas] in scene.layers(), "vasca %s draws %s" % [vas, VASCA[vas]])
		t.truth(_colours(scene.picture()) >= 12, "vasca %s: at least 12 colours" % vas)
		t.equal(_near(scene.picture(), UiPalette.BAD, 0), 0, "vasca %s: no alarm red" % vas)
	scene.set_epilogue(_data("nonsense", "nonsense"))
	t.truth("vetrenka_line" in scene.layers(), "unknown vetrenka is unresolved")
	t.truth("vasca_light" in scene.layers(), "unknown vasca is unresolved")

	scene.set_epilogue(_data("settled", "captured", 0.15))
	var bright := _near(scene.picture(), RegionBake.LIT, 24)
	scene.set_epilogue(_data("settled", "captured", -0.15))
	var dim := _near(scene.picture(), RegionBake.LIT, 24)
	t.truth(bright > dim, "a strong record lights more windows (%d > %d)" % [bright, dim])

	scene.set_epilogue(_data("retaken", "dead", 0.05))
	var a := scene.picture().get_data()
	scene.set_epilogue(_data("retaken", "dead", 0.05))
	t.equal(scene.picture().get_data(), a, "the same ending always draws the same picture")
	quit(t.finish())
