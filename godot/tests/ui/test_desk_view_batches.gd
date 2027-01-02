extends SceneTree

## The rooms' shapes in the forms the renderer draws cheaply cover the ground the
## engine's own polygon and circle calls do (the archive took 16 ms a frame).

const T = preload("res://scripts/native/testing/test_support.gd")


func _initialize() -> void:
	var t = T.new()
	var square := PackedVector2Array([Vector2(0, 0), Vector2(4, 0), Vector2(5, 3), Vector2(0, 2)])
	var back := square.duplicate()
	back.reverse()
	t.truth(DeskView._halves(square) and DeskView._halves(back), "a four-cornered face is batched, whichever way its corners run")
	var dart := PackedVector2Array([Vector2(0, 0), Vector2(-1, 1), Vector2(0, 4), Vector2(-4, 1)])
	t.truth(not DeskView._halves(dart), "a dart the cut would spill out of stays a polygon")
	var turned := PackedVector2Array([dart[1], dart[2], dart[3], dart[0]])
	t.truth(DeskView._halves(turned) and is_equal_approx(_halved(turned), _area(turned)), "and is batched where the cut runs through its notch")
	t.truth(not DeskView._halves(PackedVector2Array([Vector2(0, 0), Vector2(4, 4), Vector2(4, 0), Vector2(0, 4)])), "nor is a face whose edges cross")
	t.truth(not DeskView._halves(square.slice(0, 3)), "a triangle stays a polygon")
	t.truth(not DeskView._halves(PackedVector2Array([Vector2.ZERO, Vector2.RIGHT, Vector2.RIGHT * 2, Vector2.RIGHT * 3])), "a face seen edge on is not batched")

	var disc := PackedVector2Array()
	for i in 64:
		disc.append(Vector2.from_angle(i * TAU / 64.0))
	t.truth(absf(_mesh_area(DeskView._ring()) - _area(disc)) < 0.0001, "a disc covers what the engine's circle does")

	# The night: nothing by day, and only a room without windows is dark at noon.
	var view := DeskView.new()
	view.size = Vector2(640, 420)
	view.daylight = 1.0
	view.dusk()
	t.truth(is_zero_approx(view._night), "no night at noon")
	view.dusk(0.7, true)
	t.truth(is_equal_approx(view._night, 0.7), "save in a room without windows")
	view.daylight = 0.0
	view.dusk()
	t.truth(view._night > 0.8, "dark at midnight")
	view.light(Vector2(320, 210), Vector2(64, 42), 0.5)
	t.truth(view._lights[0].is_equal_approx(Vector4(0.5, 0.5, 0.1, 0.1)), "a lamp stands where it is put")
	t.truth(is_equal_approx(view._tones[0].x, 0.5), "at its own strength")
	view.size = Vector2.ZERO
	view.light(Vector2.ZERO, Vector2.ONE)
	t.equal(view._lights.size(), 1, "and a view with no room takes none")
	view.free()
	quit(t.finish())


func _area(p: PackedVector2Array) -> float:
	var sum := 0.0
	for i in p.size():
		sum += p[i].cross(p[(i + 1) % p.size()])
	return absf(sum) * 0.5


## The two triangles `draw_primitive` makes of four corners.
func _halved(q: PackedVector2Array) -> float:
	return _area(q.slice(0, 3)) + _area(PackedVector2Array([q[0], q[2], q[3]]))


func _mesh_area(mesh: ArrayMesh) -> float:
	var arrays := mesh.surface_get_arrays(0)
	var points: PackedVector2Array = arrays[Mesh.ARRAY_VERTEX]
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var sum := 0.0
	for i in range(0, index.size(), 3):
		sum += _area(PackedVector2Array([points[index[i]], points[index[i + 1]], points[index[i + 2]]]))
	return sum
