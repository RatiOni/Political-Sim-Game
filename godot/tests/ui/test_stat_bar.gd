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
	# What a fall took stays marked a while, then goes; a rise marks nothing.
	meter.set_meter("Stability", 0.25, "25%", UiPalette.GOOD)
	var n := meter.gauge_cells()
	var lost := range(n).filter(func(i: int) -> bool: return meter.is_lost(i, n))
	t.equal([lost.front(), lost.back()], [ceili(0.25 * n), ceili(0.55 * n) - 1], "the cells between now and before are marked lost (%s of %d)" % [lost, n])
	meter.set_meter("Stability", 0.25, "25%", UiPalette.GOOD)
	t.truth(meter.lost_from > 0.5, "a refresh with the same figure keeps the mark")
	meter._process(StatBar.LOST_SECONDS + 0.1)
	t.truth(meter.lost_from < 0.0, "the mark goes after a while")
	meter.set_meter("Stability", 0.9, "90%", UiPalette.GOOD)
	t.truth(meter.lost_from < 0.0, "a rise marks nothing")
	# Another save is not a fall, and the fall after it still is.
	get_root().get_tree().call_group(&"stat_bars", "forget")
	meter.set_meter("Stability", 0.3, "30%", UiPalette.GOOD)
	t.truth(meter.lost_from < 0.0, "the first figure of a loaded game marks nothing")
	meter.set_meter("Stability", 0.1, "10%", UiPalette.GOOD)
	t.truth(meter.lost_from > 0.0, "the next fall is marked")
	# One slot, two claims: only a claim's own fall is marked.
	meter.subject = "jobs"
	meter.set_meter("Stability", 0.8, "80%", UiPalette.GOLD)
	meter.subject = "prices"
	meter.set_meter("Stability", 0.4, "40%", UiPalette.GOLD)
	t.truth(meter.lost_from < 0.0, "another claim in the slot marks nothing")
	meter.subject = "prices"
	meter.set_meter("Stability", 0.2, "20%", UiPalette.GOLD)
	t.truth(meter.lost_from > 0.0, "the same claim fading is marked")
	var tension := StatBar.new()
	root.add_child(tension)
	tension.rising_is_bad = true
	tension.set_meter("Tension", 0.8, "80%", UiPalette.TEXT)
	tension.set_meter("Tension", 0.2, "20%", UiPalette.TEXT)
	t.truth(tension.lost_from < 0.0, "easing tension is not a loss")
	var short := StatBar.new()
	root.add_child(short)
	short.label_column = 190.0
	meter.label_column = 190.0
	short.set_meter("Reach", 0.5, "50%", UiPalette.GOOD)
	t.equal(short._label_w(), meter._label_w(), "rows with one label column start their bars together")
	meter.label_column = 0.0
	meter.size = Vector2(120, 22)
	t.equal(meter.gauge_cells(), 0, "too narrow: figure only")
	t.truth(not meter.shows_gauge(), "and shows_gauge agrees")
	quit(t.finish())
