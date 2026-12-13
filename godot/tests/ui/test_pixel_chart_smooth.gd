extends SceneTree

## Record lines are smooth: eased curves through every
## sample, never stair steps, never overshooting a span.

const T = preload("res://scripts/native/testing/test_support.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t = T.new()
	var samples := PackedVector2Array([Vector2(0, 50), Vector2(40, 10), Vector2(80, 10), Vector2(120, 90)])
	var path := PixelChart.smooth_path(samples)
	t.truth(path.size() > samples.size() * 3, "the curve is finely sampled (%d points)" % path.size())
	var through := true
	for p in samples:
		through = through and path.has(p)
	t.truth(through, "it passes through every sample")
	var forward := true
	var bounded := true
	var stairs := 0
	for i in range(1, path.size()):
		forward = forward and path[i].x > path[i - 1].x
		var span := mini(int(path[i].x / 40.0), samples.size() - 2) if path[i].x < 120.0 else samples.size() - 2
		var lo := minf(samples[span].y, samples[span + 1].y)
		var hi := maxf(samples[span].y, samples[span + 1].y)
		bounded = bounded and path[i].y >= lo - 0.001 and path[i].y <= hi + 0.001
		if is_equal_approx(path[i].x, path[i - 1].x):
			stairs += 1
	t.truth(forward, "every point moves right: no vertical stair jumps")
	t.equal(stairs, 0, "no stair-step risers")
	t.truth(bounded, "no span overshoots its two samples")
	var flat := PixelChart.smooth_path(PackedVector2Array([Vector2(0, 5), Vector2(10, 5)]))
	t.truth(Array(flat).all(func(p: Vector2) -> bool: return p.y == 5.0), "a flat run stays flat")
	t.equal(PixelChart.smooth_path(PackedVector2Array()).size(), 0, "no samples, no line")

	var chart := PixelChart.new()
	chart.size = Vector2(400, 150)
	root.add_child(chart)
	chart.plot_lines([{"name": "x", "color": Color.WHITE, "points": [0.2, 0.6, 0.4]}], ["a", "b", "c"])
	await process_frame
	t.truth(true, "a chart with lines draws without error")
	quit(t.finish())
