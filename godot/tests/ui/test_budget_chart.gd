extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t = TestSupportScript.new()
	t.equal(BudgetChart.MODE_NAMES, ["BARS", "STACKED BAR", "PIE"], "bars, a stacked bar and the pie")
	var spread := BudgetChart.spread([10.0, 11.0, 12.0, 200.0], 16.0, 8.0, 100.0)
	t.equal(spread, [10.0, 26.0, 42.0, 100.0], "crowded labels are pushed a row apart and kept inside the chart")
	t.equal(BudgetChart.spread([20.0, 60.0], 16.0, 8.0, 100.0), [20.0, 60.0], "labels with room stay where their part is")
	t.equal(BudgetChart.tones().size(), 4, "four tones at most")
	var distinct := {}
	for i in 8:
		distinct[BudgetChart.color_for(i)] = true
	t.truth(distinct.size() <= 4, "eight envelopes still use four tones")
	t.equal(BudgetChart.cell_row(0.5, 10), "▓▓▓▓▓░░░░░", "a half bar is five dense cells then five light")
	t.equal(BudgetChart.cell_row(0.25, 4), "▓░░░", "a quarter of four cells is one")
	t.equal(BudgetChart.cell_row(0.35, 4), "▓▒░░", "the leading cell passes through partial density")
	var chart := BudgetChart.new()
	chart.custom_minimum_size = Vector2(400, 120)
	root.add_child(chart)
	chart.set_items([{"name": "a", "value": 1.0}])
	var before := chart.get_combined_minimum_size()
	chart.set_items([{"name": "a much longer envelope name", "value": 5.0}, {"name": "b", "value": 2.0}])
	t.equal(chart.get_combined_minimum_size(), before, "new figures never resize the chart")
	chart.size = Vector2(400, 200)
	chart.set_items([{"name": "Defence", "value": 300.0}, {"name": "Health", "value": 100.0}])
	chart.mode = BudgetChart.Mode.STACKED
	t.equal(chart._get_tooltip(Vector2(10, 50)), "Defence: 300 M, 75.0%", "the stacked column's hover gives the money and the share")
	t.equal(chart._get_tooltip(Vector2(10, 190)), "Health: 100 M, 25.0%", "and the part under the pointer")
	t.equal(chart._get_tooltip(Vector2(390, 50)), "", "the label column is not a part")
	chart.mode = BudgetChart.Mode.PIE
	t.equal(chart._get_tooltip(Vector2(220, 60)), "Defence: 300 M, 75.0%", "a pie slice reads out too")
	t.equal(chart._get_tooltip(Vector2(180, 80)), "Health: 100 M, 25.0%", "the last quarter, nine to twelve, is the smaller line")
	t.equal(chart._get_tooltip(Vector2(5, 5)), "", "outside the pie is nothing")
	quit(t.finish())
