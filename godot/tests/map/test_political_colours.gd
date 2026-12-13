extends SceneTree

## The political colours read at a glance (they were once too faint):
## every country's colour is saturated, none is Ardenia's purple, and no two
## countries that share a frontier on the world map are close in colour.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
## Smallest RGB distance between two neighbours' colours.
const APART := 0.25
const SATURATED := 0.5


func _initialize() -> void:
	_run.call_deferred()


static func apart(a: Color, b: Color) -> float:
	return Vector3(a.r - b.r, a.g - b.g, a.b - b.b).length()


func _run() -> void:
	var t = TestSupportScript.new()
	var world: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(WorldMap.DATA))
	var ids: Array = world.keys()
	var colour := func(id: String) -> Color: return Color.html(String(world[id]["paint"]))

	# The measure itself tells one colour from a clearly different one.
	t.truth(apart(Color("#c23b34"), Color("#c23b34")) < APART, "a colour is not apart from itself")
	t.truth(apart(Color("#c23b34"), Color("#3d9a4a")) >= APART, "red and green are apart")

	for id in ids:
		t.truth(colour.call(id).s >= SATURATED, "%s is saturated" % id)
		if id != "ardenia":
			t.truth(apart(colour.call(id), colour.call("ardenia")) >= APART, "%s is not Ardenia's colour" % id)

	var img := (load(WorldMap.NATIONS) as Texture2D).get_image()
	img.convert(Image.FORMAT_L8)
	var pairs := {}
	for y in img.get_height() - 1:
		for x in img.get_width() - 1:
			var a := int(img.get_pixel(x, y).r8)
			for b in [int(img.get_pixel(x + 1, y).r8), int(img.get_pixel(x, y + 1).r8)]:
				if a > 0 and b > 0 and a != b:
					pairs[Vector2i(mini(a, b), maxi(a, b))] = true
	t.truth(pairs.size() > 40, "the world has its frontiers")
	for p: Vector2i in pairs:
		var one := String(ids[p.x - 1])
		var other := String(ids[p.y - 1])
		t.truth(apart(colour.call(one), colour.call(other)) >= APART, "%s and %s differ" % [one, other])
	quit(t.finish())
