extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")

const FACE := {"seed": "krasova:Chairman Valen", "gender": "m", "sphere": "krasova"}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t = TestSupportScript.new()
	var panel := NeedsPanel.new()
	panel.size = Vector2(420, 300)
	root.add_child(panel)
	await process_frame
	var row: Button = panel._rows[0]
	var face: DossierPortrait = row.find_child("Portrait", true, false)
	panel.show_items([{"title": "Plain", "detail": "d", "due_text": "3 days left"}], 0)
	await process_frame
	t.truth(not face.visible, "a row with no speaker has no face")
	var before := row.size
	var plain_offset: float = (face.get_parent().get_child(0) as Control).offset_left
	panel.show_items([{"title": "Chairman Valen demands", "detail": "d", "due_text": "3 days left", "portrait": FACE}], 0)
	await process_frame
	t.truth(face.visible, "an approach shows its speaker")
	t.equal(row.size, before, "and the row does not change size")
	t.truth((face.get_parent().get_child(0) as Control).offset_left > plain_offset, "the text moves over for the face")
	panel.show_items([], 0)
	await process_frame
	t.truth(not face.visible, "an empty row has no face")
	root.remove_child(panel)
	panel.free()

	var h = AppHarness.new(self, "test_approach_face")
	var app: Node = await h.fresh()
	var situation := {"event_id": "approach_territory_demand", "title": "Chairman Valen demands the border districts", "description": "d",
		"category": "Approach", "days_left": 20, "target_country": "Krasova", "options": [], "leader_id": "krasova:Chairman Valen",
		"leader_name": "Chairman Valen", "approach_kind": "demand", "portrait": FACE}
	app.snapshot["situations"] = [situation]
	app._selected_event_id = "approach_territory_demand"
	app._refresh_situation()
	var big: DossierPortrait = app.find_child("SituationFace", true, false)
	t.truth(big != null and big.visible, "the situation shows who is asking")
	t.truth(String(app.find_child("SituationMeta", true, false).text).contains("from Chairman Valen"), "and says so")
	app.snapshot["situations"] = [situation.merged({"portrait": {}, "leader_name": ""}, true)]
	app._refresh_situation()
	t.truth(not big.visible, "an ordinary situation has no face")
	quit(t.finish())
