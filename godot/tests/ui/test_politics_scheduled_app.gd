extends SceneTree

const T = preload("res://scripts/native/testing/test_support.gd")
const Harness = preload("res://tests/ui/app_harness.gd")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var t = T.new()
	var h = Harness.new(self, "test_politics_scheduled_app")
	var app: Node = await h.fresh("government")
	root.size = Vector2i(1280, 720)
	app._resize_layout()
	var game: Node = app._game
	var s: GameState = game._state
	t.truth(s.domestic.interactive_elections, "real application enables interactive elections")
	s.turn = 47
	s.year = 1997
	s.month = 2
	s.day = 28
	var r: Dictionary = game.advance_day()
	app._apply_day_result(r)
	await h.frames(8)
	await _past_election_night(h)
	await _leave_the_table(h)
	t.truth(not s.domestic.pending_formation.is_empty(), "real app has an unsettled election")
	t.truth(is_instance_valid(app._politics_desk), "election opens the politics desk automatically")
	if is_instance_valid(app._politics_desk):
		t.truth((app._politics_desk.find_child("CloseDomesticPolitics", true, false) as Button).disabled, "close explains that a pending government must be chosen")
		var formation: Node = app._politics_desk.find_child("FormationOptions", true, false)
		t.truth(formation != null and formation.get_child_count() > 0, "formation choices appear in the open desk")
		var decline: Button = app._politics_desk.find_child("DeclineOffice", true, false)
		t.truth(decline != null, "decline office choice appears")
		if decline != null:
			decline.pressed.emit()
			await h.frames(3)
			t.truth(s.domestic.pending_formation.is_empty(), "decline button settles the election through the app")
			t.truth(not s.player.in_government, "decline places the player in opposition")
			app._politics_overlay.close()
			await h.frames(6)
			var term = _overlay_of_type("term")
			t.truth(term != null, "term report appears after closing the politics desk")
			if term != null:
				term.close()
				await h.frames(6)
			# Seed the second settled election, then let the third arrive through
			# the same real app/controller path as above.
			s.turn = 96
			Elections.hold(s, false)
			Elections.settle(s, [], true)
			s.turn = 143
			s.year = 2005
			s.month = 2
			s.day = 28
			app._apply_day_result(game.advance_day())
			await h.frames(8)
			await _past_election_night(h)
			await _leave_the_table(h)
			t.truth(is_instance_valid(app._politics_desk), "third election opens the politics desk")
			if is_instance_valid(app._politics_desk):
				var third_decline: Button = app._politics_desk.find_child("DeclineOffice", true, false)
				if third_decline != null:
					third_decline.pressed.emit()
					await h.frames(3)
					app._politics_overlay.close()
					await h.frames(6)
					var final_term = _overlay_of_type("term")
					t.truth(final_term != null, "third term report appears before the epilogue")
					if final_term != null:
						final_term.close()
						await h.frames(6)
						t.truth(_overlay_of_type("epilogue") != null, "epilogue appears after the third report closes")
	h.finish()
	quit(t.finish())

## Election night comes first: close it, as Escape twice would.
func _past_election_night(h) -> void:
	for node in get_nodes_in_group(Overlay.GROUP):
		if node.get("moment") != null:
			node.close()
	await h.frames(6)

## The morning-after table comes before the desk; leaving it (Escape) opens
## the list as before.
func _leave_the_table(h) -> void:
	for node in get_nodes_in_group(Overlay.GROUP):
		if node.get("moment") != null:
			node.close()
	await h.frames(3)

func _overlay_of_type(kind: String):
	for node in get_nodes_in_group(Overlay.GROUP):
		if (kind == "term" and node is TermReport) or (kind == "epilogue" and node is EpilogueScreen):
			return node
	return null
