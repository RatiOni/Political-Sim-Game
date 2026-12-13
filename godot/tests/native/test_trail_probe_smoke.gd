extends SceneTree

const T = preload("res://scripts/native/testing/test_support.gd")
const Probe = preload("res://tests/native/trail_probe.gd")


func _initialize() -> void:
	var t := T.new()
	var rows := Probe.run([818181, 424242], 9)
	t.equal(rows.size(), 2, "the probe returns a row per seed")
	for r in rows:
		t.truth(float(r[1]) >= 0.0 and float(r[1]) <= 1.0, "seed %d: a share between none and all" % r[0])
		t.truth(String(r[2]) != "pending", "seed %d: the bill passed and the clock ran" % r[0])
		t.truth(float(r[4]) <= float(r[6]), "seed %d: lowest region is not above the highest" % r[0])
		t.equal(int(r[12]), LawDelivery.completion_months("minimum_wage_act"), "seed %d: the review falls when the law's own delivery is complete" % r[0])
		t.truth(is_equal_approx(float(r[9]), 1.0), "seed %d: and by then the ramp has run its course" % r[0])
	t.equal(Probe.run([818181], 9), Probe.run([818181], 9), "the probe is deterministic")
	quit(t.finish())
