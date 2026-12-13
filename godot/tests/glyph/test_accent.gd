extends SceneTree

## Pictures are pixel art with a light glyph accent (the same
## rule everywhere): the converter prints only where a picture marks it, the
## desk rooms and the menu default to that, and "printed" keeps the old
## all-glyph print with no accent.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for _i in n:
		await process_frame


static func _window_room(v: DeskView, _t: float, _d: Dictionary) -> void:
	v.rect(0, 0, 640, 420, DeskView.WALL)
	v.accent(100, 50, 64, 84)


func _mat(c: AsciiConvert) -> ShaderMaterial:
	return c.material as ShaderMaterial if c != null else null


func _run() -> void:
	var t = TestSupportScript.new()
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED

	# The converter: places become UV rects, capped at 16; pixel art is coarse.
	var host := Control.new()
	host.size = Vector2(400, 300)
	root.add_child(host)
	var cover := AsciiConvert.cover(host)
	var many: Array = []
	for i in 20:
		many.append(Rect2(0.01 * i, 0.0, 0.01, 0.1))
	cover.set_accent(many, 100)
	await _frames(2)
	var m := _mat(cover)
	t.truth(bool(m.get_shader_parameter("masked")) and bool(m.get_shader_parameter("accent")), "set_accent turns on the accent print")
	t.equal(m.get_shader_parameter("accent_count"), 16, "at most 16 accent places reach the shader")
	t.equal((m.get_shader_parameter("accent_rects") as PackedVector4Array)[3], Vector4(0.03, 0.0, 0.01, 0.1), "a place arrives as its UV rect")
	t.truth(float(m.get_shader_parameter("pixel")) >= 2.0, "a smooth source is sampled in blocks of at least 2 pixels")
	var plain := AsciiConvert.cover(host)
	await _frames(1)
	t.truth(_mat(plain).get_shader_parameter("accent") != true, "a converter without set_accent prints every cell")
	host.queue_free()

	# A desk room: the window it marks is the only accent place.
	var room := DeskView.new()
	room.painter = _window_room
	room.size = Vector2(640, 420)
	root.add_child(room)
	await _frames(3)
	var rm := _mat(room.ascii)
	t.equal(room.look, "accent", "a desk room defaults to pixel art with an accent")
	t.equal(rm.get_shader_parameter("accent_count"), 1, "the room's one marked window is its accent")
	var r := (rm.get_shader_parameter("accent_rects") as PackedVector4Array)[0]
	t.truth(absf(r.x - room.at(Vector2(100, 50)).x / 640.0) < 0.001 and r.z > 0.0, "the window's place is where the room drew it")
	room.queue_free()
	var old := DeskView.new()
	old.look = "printed"
	old.painter = _window_room
	old.size = Vector2(640, 420)
	root.add_child(old)
	await _frames(3)
	t.truth(_mat(old.ascii).get_shader_parameter("accent") != true, "the printed look keeps the all-glyph print")
	old.queue_free()

	# The menu: sky and bay only.
	var menu := MenuBackdrop.new()
	menu.size = Vector2(800, 450)
	root.add_child(menu)
	await _frames(2)
	var mm := _mat(menu._ascii)
	t.equal(menu.look, "accent", "the menu defaults to pixel art with an accent")
	t.equal(mm.get_shader_parameter("accent_count"), 1, "the menu's accent place is its sky")
	t.truth(float(mm.get_shader_parameter("water_from")) < 1.0, "and the bay below the horizon")
	var old_menu := MenuBackdrop.new()
	old_menu.look = "printed"
	old_menu.size = Vector2(800, 450)
	root.add_child(old_menu)
	await _frames(2)
	t.truth(_mat(old_menu._ascii).get_shader_parameter("accent") != true, "the printed menu keeps the all-glyph print")
	quit(t.finish())
