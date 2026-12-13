extends SceneTree

## A narrow span must not print the same axis figure on several gridlines.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t = TestSupportScript.new()
	var chart := PixelChart.new()
	root.add_child(chart)
	chart.plot_lines([{"name": "x", "color": Color.WHITE, "points": [0.2, 0.6]}], ["a", "b"])
	var labels: Array = chart.axis_labels()
	var shown := labels.filter(func(l: String) -> bool: return l != "")
	var unique := {}
	for l in shown:
		unique[l] = true
	t.equal(unique.size(), shown.size(), "a narrow span shows each figure once (%s)" % [labels])
	chart.plot_lines([{"name": "x", "color": Color.WHITE, "points": [0.0, 80.0]}], ["a", "b"])
	t.truth(not chart.axis_labels().has(""), "a wide span labels every gridline (%s)" % [chart.axis_labels()])
	quit(t.finish())
