extends SceneTree

## The dossier picture follows the region's state (bug hunt on 4f27099:
## Vetrenka at 5% development, 4% reach, 90% pressure showed a bright busy
## harbour under a working lighthouse). A town the state has lost is hazed,
## its lighthouse dark, its harbour near empty, its windows mostly shuttered;
## a quiet town keeps a clear sky, a lit lamp and boats at work.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")


func _initialize() -> void:
	_run.call_deferred()


func _scene(region: Dictionary) -> RegionScene:
	var s := RegionScene.new()
	s.setup(region, 480, 180)
	return s


func _boarded(img: Image, s: RegionScene) -> int:
	var count := 0
	for y in range(s.ground - 60, s.ground):
		for x in s.cols:
			var c := img.get_pixel(x, y)
			if absf(c.r - RegionBake.BOARD.r) + absf(c.g - RegionBake.BOARD.g) + absf(c.b - RegionBake.BOARD.b) < 0.03:
				count += 1
	return count


func _run() -> void:
	var t = TestSupportScript.new()
	var lost := {"id": "vetrenka", "development": 0.05, "state_reach": 0.04, "pressure": 0.9, "unemployment": 0.22, "population_share": 0.08}
	var calm := {"id": "vetrenka", "development": 0.6, "state_reach": 0.7, "pressure": 0.1, "unemployment": 0.22, "population_share": 0.08}
	var a := _scene(lost)
	var b := _scene(calm)
	t.truth(a.abandoned, "a region the state has lost reads as abandoned")
	t.truth(not b.abandoned, "a quiet region does not")
	t.truth(a.gloom > 0.5, "the lost town's daylight is hazed (%.2f)" % a.gloom)
	t.equal(b.gloom, 0.0, "the quiet town's sky stays clear")
	t.equal(a.boats.size(), 1, "one boat is left tied up in a harbour in revolt")
	t.equal(b.boats.size(), 3, "three boats work a quiet harbour")
	var img_a := RegionBake.bake(a)
	var img_b := RegionBake.bake(b)
	t.truth(a.beacons.is_empty(), "the lighthouse lamp is out")
	t.truth(not b.beacons.is_empty(), "a quiet town's lighthouse is lit")
	t.truth(_boarded(img_a, a) > _boarded(img_b, b), "more of the lost town is shuttered (%d vs %d)" % [_boarded(img_a, a), _boarded(img_b, b)])
	quit(t.finish())
