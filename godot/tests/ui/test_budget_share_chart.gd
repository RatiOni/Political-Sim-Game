extends SceneTree

## The share-over-time chart reads budget_shares rows and never resizes.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")


func _initialize() -> void:
	_run.call_deferred()


func _rows(count: int) -> Array:
	var out: Array = []
	for y in count:
		var shares := {}
		for i in 12:
			shares["line_%02d" % i] = (1.0 / 12.0) + (0.01 if i == 0 else -0.01 if i == 1 else 0.0) * y
		out.append({"year": 1993 + y, "month": 1, "shares": shares})
	return out


func _run() -> void:
	var t = TestSupportScript.new()
	var chart := BudgetShareChart.new()
	root.add_child(chart)
	chart.size = BudgetShareChart.CHART_SIZE
	var fixed := chart.size
	chart.set_series([])
	await process_frame
	t.equal(chart.years, [], "no history draws nothing")
	t.equal(chart._get_tooltip(Vector2(10, 10)), "", "and has no hover")
	for count in [1, 12]:
		chart.set_series(_rows(count))
		await process_frame
		t.equal(chart.years.size(), count, "%d years plot" % count)
		t.equal(chart.size, fixed, "size holds at %d years" % count)
	t.equal(chart.ids.size(), BudgetShareChart.COLOURS.size(), "one colour per line")
	var distinct := {}
	for colour in BudgetShareChart.COLOURS:
		distinct[colour] = true
	t.equal(distinct.size(), 12, "no two lines share a colour")

	var last := chart._get_tooltip(Vector2(fixed.x, 10))
	t.truth(last.begins_with("2004") and last.split("\n").size() == 13, "the hover gives the year and twelve shares")
	t.truth(chart._get_tooltip(Vector2(0, 10)).begins_with("1993"), "the left edge is the first year")

	var crowded := {}
	for i in 12:
		crowded["line_%02d" % i] = 0.89 if i == 0 else 0.01
	chart.set_series([{"year": 1993, "shares": crowded}])
	var rows := chart.label_rows()
	var plot_h := fixed.y - BudgetShareChart.AXIS
	var sorted := rows.duplicate()
	sorted.sort()
	var apart := true
	for i in range(1, sorted.size()):
		apart = apart and sorted[i] - sorted[i - 1] >= BudgetShareChart.LABEL_ROW - 0.001
	t.equal(rows.size(), 12, "every line is named")
	t.truth(apart, "twelve crowded labels are nudged apart")
	t.truth(sorted[0] >= BudgetShareChart.LABEL_ROW * 0.5 - 0.001 and sorted[-1] <= plot_h - BudgetShareChart.LABEL_ROW * 0.5 + 0.001, "and stay inside the chart")
	t.equal(chart.size, fixed, "labels leave the size alone")
	t.equal(BudgetShareChart.spread([40.0, 120.0], 16.0, 8.0, 200.0), [40.0, 120.0], "labels with room sit on their bands")
	t.equal(BudgetShareChart.spread([50.0, 52.0], 16.0, 8.0, 200.0), [50.0, 66.0], "close labels are pushed apart")
	t.equal(BudgetShareChart.spread([199.0, 198.0], 16.0, 8.0, 200.0), [200.0, 184.0], "labels at the floor are pushed up")
	t.equal(BudgetShareChart.short_name("healthcare"), "Healthcare", "a line has a short name")
	t.equal(BudgetShareChart.short_name("new_line"), "New Line", "an unknown line still reads")

	var a := {"year": 1993, "shares": {"x": 0.2}}
	var b := {"year": 1994, "shares": {"x": 0.4}}
	t.truth(is_equal_approx(BudgetShareChart.shares_at([a, b], 0.5)["x"], 0.3), "between years the bands ease")
	t.truth(is_equal_approx(BudgetShareChart.shares_at([a], 0.5)["x"], 0.2), "a single year is flat")
	var thin := BudgetShareChart.yearly([{"year": 1993, "shares": {"x": 0.2}}, {"year": 1993, "shares": {"x": 0.4}}, {"year": 1994, "shares": {}}])
	t.equal(thin.size(), 1, "an old sample with no shares is skipped")
	t.truth(is_equal_approx(thin[0]["shares"]["x"], 0.3), "months of one year are averaged")
	quit(t.finish())
