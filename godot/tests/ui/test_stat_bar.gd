extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t = TestSupportScript.new()
	var meter := StatBar.new()
	var fig := StatBar.new()
	root.add_child(meter)
	root.add_child(fig)
	meter.set_meter("Stability", 0.55, "55%", UiPalette.GOOD)
	fig.set_figure("Inflation", "2.1%")
	var h0 := meter.custom_minimum_size.y
	meter.size = Vector2(230, 22)
	fig.size = Vector2(230, 22)
	t.truth(meter.gauge_cells() >= 4, "a 230 px meter row keeps a gauge")
	t.truth(meter.gauge_cells() <= 12, "cells are capped at 12")
	t.equal(fig.gauge_cells(), 0, "a figure row has no gauge")
	t.equal(meter.custom_minimum_size.y, h0, "row height is unchanged")
	meter.size = Vector2(120, 22)
	t.equal(meter.gauge_cells(), 0, "too narrow: figure only")
	t.truth(not meter.shows_gauge(), "and shows_gauge agrees")
	quit(t.finish())
