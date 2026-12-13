extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t = TestSupportScript.new()
	var h = AppHarness.new(self, "test_legislation_extras")
	var app: Node = await h.fresh()
	var game: Node = root.get_node("NativeGame")
	game._state.player.political_capital = 90.0
	app.apply_snapshot(game.snapshot())
	app._open_legislation()
	await h.frames(3)
	var panel: Control = app.find_child("LegislationPanel", true, false)

	# Clauses: the bill's fitting clauses are offered; choosing them changes the cost.
	var clause_box: Node = panel.find_child("ClauseToggles", true, false)
	t.truth(clause_box != null and clause_box.get_child_count() > 0, "the selected bill offers its clauses")
	var table: Button = panel.find_child("ProposeBillButton", true, false)
	var base_text := table.text
	(clause_box.get_child(0) as BaseButton).button_pressed = true
	await h.frames(2)
	t.truth(table.text != base_text, "a clause changes the tabling cost (%s -> %s)" % [base_text, table.text])
	t.equal(app._selected_clauses.size(), 1, "the clause is held")
	for i in range(1, mini(4, clause_box.get_child_count())):
		(clause_box.get_child(i) as BaseButton).button_pressed = true
	await h.frames(1)
	t.truth(app._selected_clauses.size() <= 3, "no more than three clauses")
	if clause_box.get_child_count() > 3:
		t.truth((clause_box.get_child(clause_box.get_child_count() - 1) as BaseButton).disabled, "the rest are closed once three are chosen")
	var chosen: int = app._selected_clauses.size()
	table.pressed.emit()
	await h.frames(3)
	var pending: Variant = game.snapshot()["legislation"]["pending"]
	t.truth(pending is Dictionary and Array(pending.get("clause_ids", [])).size() == chosen, "tabling carries the clauses")
	t.truth((clause_box.get_child(0) as BaseButton).disabled, "a tabled bill's clauses are locked")

	# Repeal: an enacted law is listed with its cost and can be repealed.
	var vote: Button = panel.find_child("VoteBillButton", true, false)
	vote.pressed.emit()
	await h.frames(3)
	var bills: OptionButton = panel.find_child("BillChoice", true, false)
	var enacted_now: Array = game.snapshot()["legislation"]["enacted"]
	if not enacted_now.is_empty():
		var enacted_id := String(enacted_now[0]["id"])
		var offered := false
		for i in bills.item_count:
			if String(bills.get_item_metadata(i).get("id", "")) == enacted_id:
				offered = true
		t.truth(not offered, "a law in force is no longer offered as a bill")
		t.truth(not String(app.find_child("LegislationStatus", true, false).text).contains("already in force"), "and the desk does not land on it")
	var repeal_rows: Node = panel.find_child("RepealRows", true, false)
	var enacted: Array = game.snapshot()["legislation"]["enacted"]
	if not enacted.is_empty():
		t.equal(repeal_rows.get_child_count(), game.snapshot()["legislation"]["repeal"].size(), "each enacted law is listed for repeal")
		var row: Button = repeal_rows.get_child(0)
		t.truth(row.text.to_upper().contains("REPEAL"), "with the repeal verb and cost")
		if not row.disabled:
			row.pressed.emit()
			await h.frames(3)
			t.equal(game.snapshot()["legislation"]["enacted"].size(), enacted.size() - 1, "repealing removes the law")
	else:
		t.truth(true, "the bill failed, so there is nothing to repeal (%s)" % app.find_child("LegislationStatus", true, false).text)

	# Confidence: the tally and the reason it cannot be called yet.
	var confidence: Node = panel.find_child("ConfidenceRow", true, false)
	t.truth(confidence != null, "the desk shows the confidence tally")
	var tally: Dictionary = game.snapshot()["confidence"]["tally"]
	t.truth(String((confidence.find_child("ConfidenceTally", true, false) as Label).text).contains(str(int(tally["for"]))), "with the votes for")
	var call: Button = confidence.find_child("ConfidenceButton", true, false)
	t.equal(call.disabled, not bool(game.snapshot()["confidence"]["call_eligible"]), "the call follows eligibility")
	t.truth(call.tooltip_text != "" or not call.disabled, "a blocked call says why")
	h.finish()
	quit(t.finish())
