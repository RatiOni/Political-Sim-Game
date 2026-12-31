extends SceneTree

## The campaign bus drives the drawn roads: every region city is joined to
## every other, and travel is a sensible number of days.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const Roads = preload("res://scripts/map/bus_roads.gd")
const Bus = preload("res://scripts/native/actions/stage/campaign_bus.gd")


func _initialize() -> void:
	var t = TestSupportScript.new()
	var geo := MapGeometry.load_world()
	t.equal(Roads.capital(), "vashtera", "the bus starts in the capital")
	var cut: Array[String] = []
	var off: Array[String] = []
	var longest := 0
	for city in geo.cities:
		var id := String(city.region)
		var here := Vector2(city.point) * Vector2(TileBaker.GRID)
		if Roads.city(id).distance_to(here) > 2.0:
			off.append(id)
		for other in geo.cities:
			var to := String(other.region)
			if to == id:
				continue
			var path := Roads.path(id, to)
			if path.size() < 2 or path[0].distance_to(Roads.city(id)) > 2.0 or path[-1].distance_to(Roads.city(to)) > 2.0:
				cut.append("%s-%s" % [id, to])
			elif id != "vetrenka" and to != "vetrenka":
				longest = maxi(longest, Bus.leg_days(id, to))
	t.equal(off, [] as Array[String], "every city stands on the road network")
	t.equal(cut, [] as Array[String], "every pair of cities is joined by road")
	t.truth(Roads.km("vashtera", "sela") < Roads.km("vashtera", "anera"), "a nearer city is a shorter drive")
	t.near(Roads.km("zavost", "darev"), Roads.km("darev", "zavost"), 0.5, "the drive back is as long")
	t.equal(Bus.leg_days("vashtera", "vashtera"), 1, "a rally at home still takes a day")
	t.truth(longest >= 3 and longest <= 10, "the longest open drive is %d days" % longest)
	quit(t.finish())
