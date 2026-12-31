extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")

const LEADER := {"id": "krasova:Chairman Valen", "seat": "krasova", "country_id": "krasova", "country_name": "Krasova",
	"name": "Chairman Valen", "gender": "m", "portrait_seed": "krasova:Chairman Valen", "stance": "hawk", "want": "territory",
	"trust": 0.2, "rotating": false, "sphere": "krasova", "memory": [{"turn": 3, "delta": -0.1, "note": "Condemn publicly"}]}
const OPEN_MOVE := {"id": "m1", "date_text": "6 Mar", "text": "Krasova puts tariffs on Marisca. Chairman Valen: \"Marisca has been warned.\"",
	"line": "", "line_open": true, "options": [{"id": "praise", "label": "Praise", "preview": [{"text": "Chairman Valen trust +4", "tone": 1}]},
		{"id": "criticise", "label": "Criticise", "preview": []}, {"id": "quiet", "label": "Stay quiet", "preview": []}]}
const CLOSED_MOVE := {"id": "m2", "date_text": "2 Feb", "text": "The Concert offers Drevnia credit.", "line": "praise", "line_open": false, "options": []}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t = TestSupportScript.new()
	var desk := WorldDesk.new()
	desk.size = Vector2(1200, 700)
	desk.theme = load("res://theme/ardenia_theme.tres")  # the game's font, which the labels must fit
	root.add_child(desk)
	var chosen: Array = []
	desk.public_line_chosen.connect(func(move_id: String, line: String) -> void: chosen.append([move_id, line]))
	desk.refresh_people([LEADER], [OPEN_MOVE, CLOSED_MOVE])
	await process_frame
	var people := desk.find_child("LeaderRows", true, false)
	var moves := desk.find_child("MoveRows", true, false)
	t.equal(people.get_child_count(), 1, "a row per leader")
	var face: DossierPortrait = people.get_child(0).find_child("Face", true, false)
	t.truth(face != null and face.picture() != null, "with a portrait")
	var row_text := ""
	for label in people.get_child(0).find_children("*", "Label", true, false):
		row_text += (label as Label).text + " "
	for piece in ["Chairman Valen", "Krasova", "Hawk", "Territory", "20%"]:
		t.truth(row_text.contains(piece), "the row says %s (%s)" % [piece, row_text])
	t.equal(moves.get_child_count(), 2, "a row per move")
	t.truth(not desk.find_child("WorldScroll", true, false).is_ancestor_of(moves), "the moves have their own place, never below the leaders")
	t.truth((moves.get_child(0).find_child("MoveText", true, false) as Label).text.begins_with("6 Mar · Krasova"), "dated, and in full")
	var buttons := moves.get_child(0).find_children("*", "BaseButton", true, false)
	t.equal(buttons.size(), 3, "an open move offers three lines")
	t.truth((buttons[0] as BaseButton).has_meta("effect_hover"), "each with its effects on hover")
	for b: CellButton in buttons:
		var w := b.get_theme_font("font", "Label").get_string_size(b.label_text(), HORIZONTAL_ALIGNMENT_LEFT, -1, b.get_theme_font_size("font_size", "Label")).x
		t.truth(w <= b.custom_minimum_size.x, "%s fits its button (%.0f of %.0f px)" % [b.label_text(), w, b.custom_minimum_size.x])
	(buttons[0] as BaseButton).pressed.emit()
	t.equal(chosen, [["m1", "praise"]], "choosing says which line on which move")
	t.equal(moves.get_child(1).find_children("*", "BaseButton", true, false).size(), 0, "a closed move offers none")
	var first := people.get_child(0)
	desk.refresh_people([LEADER], [OPEN_MOVE, CLOSED_MOVE])
	t.truth(people.get_child(0) == first, "an unchanged day rebuilds nothing")
	var changed: Dictionary = LEADER.duplicate(true)
	changed["trust"] = 0.9
	desk.refresh_people([changed], [OPEN_MOVE, CLOSED_MOVE])
	t.truth(people.get_child(0) != first, "a change does")
	desk.refresh_people([], [])
	await process_frame
	t.equal(people.get_child_count(), 0, "an unseeded game shows no people")
	t.truth(desk.find_child("WorldScroll", true, false) != null, "the page scrolls rather than grows")
	root.remove_child(desk)
	desk.free()
	quit(t.finish())
