extends SceneTree

## U7 (18 Nov review): the Foreign Affairs gauge drew its fill behind its words,
## which read as a half-selected line ("a gold highlighted bar covers half of
## FOREIGN AFFAIRS IS AT 40%"). The fill is a strip below the words; the gauge
## keeps its fixed height whatever the load.

const T = preload("res://scripts/native/testing/test_support.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t = T.new()
	var gauge := CapacityGauge.new()
	gauge.size = Vector2(600, CapacityGauge.HEIGHT)
	root.add_child(gauge)
	await process_frame
	for load in [0.4, 1.3]:
		gauge.show_model({"load": load, "text": "Foreign Affairs is at %d%% of capacity." % roundi(load * 100.0)})
		await process_frame
		var text: Control = gauge.find_child("CapacityText", true, false)
		var bar := gauge.bar_rect()
		t.truth(bar.size.y > 0.0 and bar.position.y >= text.position.y + text.size.y - 0.5, "%.1f: the fill sits below the words, not behind them (bar %s, text %s)" % [load, bar, Rect2(text.position, text.size)])
		t.near(gauge.get_combined_minimum_size().y, CapacityGauge.HEIGHT, 0.01, "%.1f: the gauge keeps its height" % load)
	quit(t.finish())
