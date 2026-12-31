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
	# People at home: a named minister and the media owner have faces too.
	var minister: Dictionary = {}
	for post in app.snapshot["cabinet"]["portfolios"]:
		if post["incumbent"] is Dictionary:
			minister = post["incumbent"]
			break
	var plot := {"event_id": "a_schemer_moves", "title": "The Numbers Are Real", "description": "The candidate is %s." % minister["name"], "category": "Political"}
	t.equal(SituationLook.person(plot, app.snapshot).get("seed"), String(minister["id"]), "a minister named in the story shows the face the cabinet desk shows")
	var factions: Array = app.snapshot["factions"]
	var party := factions.map(func(f: Dictionary) -> String: return String(f["id"])).find(String(minister["faction_id"]))
	t.truth(party >= 0, "sanity: the minister belongs to a party")
	t.equal(SituationLook.backdrop(SituationLook.person(plot, app.snapshot), factions), UiPalette.party_colors(factions.map(func(f: Dictionary) -> String: return String(f.get("color", ""))))[party], "on the party's colour, as the cabinet desk draws them")
	t.equal(SituationLook.backdrop({"seed": "media_owner", "gender": "m"}, factions), UiPalette.EDGE, "someone with no party or power keeps the plain ground")
	t.equal(SituationLook.person({"event_id": "media_empire", "title": "The Chairman's Offer"}, app.snapshot).get("seed"), "media_owner", "the media owner has one")
	t.truth(SituationLook.person({"event_id": "bumper_harvest", "title": "Bumper Harvest"}, app.snapshot).is_empty(), "a harvest has none")
	# The room fits the story.
	for category in ["Political", "Economic", "Diplomatic", "Approach", "Opposition", "Wildcard", ""]:
		t.truth(ResourceLoader.exists(SituationLook.room({"category": category})), "a room for %s" % category)
	t.truth(SituationLook.room({"category": "Economic"}).contains("treasury") and SituationLook.room({"category": "Wildcard"}).contains("situation"), "money at the treasury, the unforeseen in the control room")
	quit(t.finish())
