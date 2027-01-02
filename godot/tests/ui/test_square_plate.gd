extends SceneTree

## The square's standing picture: painted once, sky above the roofs, and no
## window lit through whatever stands before it.

const T = preload("res://scripts/native/testing/test_support.gd")
const Plate = preload("res://scripts/ui/stage/square_plate.gd")


func _initialize() -> void:
	var t = T.new()
	var wide := Plate.of(-115.0, 755.0, 420.0)
	t.truth(Plate.of(-115.0, 755.0, 420.0)["texture"] == wide["texture"], "the same window paints it once")
	var picture: Image = (wide["texture"] as Texture2D).get_image()
	t.equal(picture.get_size(), Vector2i(870, 420), "a pixel to the unit, as far as the window shows")
	var line: Image = (wide["skyline"] as Texture2D).get_image()
	var over_dome := line.get_pixel(320 + 115, 0).r * 420.0
	var over_street := line.get_pixel(5, 0).r * 420.0
	t.truth(over_dome < 40.0 and over_street > 170.0 and over_street < 282.0, "the sky stops on the lantern (%d) and on the roofs (%d)" % [over_dome, over_street])
	var gaps := 0
	for x in range(266, 374):
		for y in range(50, 281):
			if picture.get_pixel(x + 115, y).a < 0.5 and line.get_pixel(x + 115, 0).r * 420.0 < y:
				gaps += 1
	t.equal(gaps, 0, "the dome stands on the building, with no sky beneath it")
	var lit: Image = (wide["lit"] as Texture2D).get_image()
	var shining := 0
	var through := 0
	for y in 282:
		for x in lit.get_width():
			if lit.get_pixel(x, y).a > 0.5:
				shining += 1
				var c := picture.get_pixel(x, y)
				through += 0 if c.b > c.r and c.b > c.g else 1
	t.truth(shining > 2000, "windows burn after dark (%d pixels)" % shining)
	t.equal(through, 0, "and only where glass shows, never through a tree or a wall")
	t.truth(lit.get_pixel(320 + 115 + 4, 198).a > 0.5, "the light over the great door among them")
	var narrow := Plate.of(0.0, 640.0, 420.0)
	t.truth(narrow["texture"] != wide["texture"] and (narrow["at"] as Rect2).size.x == 640.0, "another window paints its own")
	quit(t.finish())
