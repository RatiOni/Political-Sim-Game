extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t = TestSupportScript.new()
	var box := HBoxContainer.new()
	root.add_child(box)
	var plain := Button.new()
	plain.text = "Save"
	var nav := Button.new()
	nav.text = "Budget"
	nav.theme_type_variation = &"NavButton"
	nav.toggle_mode = true
	nav.button_pressed = true
	var pip := Button.new()
	pip.text = "3"
	pip.toggle_mode = true
	pip.button_pressed = true
	var cell := CellButton.new()
	cell.text = "Cell"
	var primary := Button.new()
	primary.text = "Launch"
	primary.theme_type_variation = &"PrimaryButton"
	primary.disabled = true
	var danger := Button.new()
	danger.text = "Withdraw"
	danger.theme_type_variation = &"DangerButton"
	var skinned: Array[Button] = [plain, nav, pip, primary, danger]
	for b in skinned + [cell]:
		box.add_child(b)
	var before := {}
	for b in skinned:
		before[b] = b.get_combined_minimum_size()
	ButtonSkin.adopt(box)
	t.truth(plain.has_meta("cell_skin"), "a plain button is skinned")
	t.truth(not cell.has_meta("cell_skin"), "a CellButton is left alone")
	t.equal(ButtonSkin.ink(nav), UiPalette.GOLD, "a pressed nav button inks gold")
	t.equal(ButtonSkin.ink(pip), UiPalette.GOLD, "a pressed speed pip inks gold")
	t.equal(ButtonSkin.ink(primary), UiPalette.TEXT_FAINT, "a disabled primary inks faint")
	t.truth(ButtonSkin.ink(danger) != UiPalette.BAD, "a danger button at rest is not red")
	t.equal(ButtonSkin.label_text(pip), "3", "a speed pip draws a bare digit")
	t.equal(ButtonSkin.label_text(plain), "[ Save ]", "a button draws its words in brackets, in their own case")
	for b in skinned:
		t.equal(b.get_combined_minimum_size(), before[b], "%s keeps its size" % b.text)
	var fired := [false]
	plain.pressed.connect(func() -> void: fired[0] = true)
	plain.pressed.emit()
	t.truth(fired[0], "a skinned button still fires pressed")
	# The app lights the open desk's nav entry with colour overrides.
	nav.button_pressed = false
	nav.add_theme_color_override("font_color", UiPalette.GOLD)
	ButtonSkin.tend(nav)
	t.equal(ButtonSkin.ink(nav), UiPalette.GOLD, "a nav entry the app lights inks gold")
	t.equal(nav.get_theme_color("font_color"), Color.TRANSPARENT, "the stock text stays hidden")
	nav.remove_theme_color_override("font_color")
	ButtonSkin.tend(nav)
	t.equal(ButtonSkin.ink(nav), UiPalette.TEXT, "an unlit nav entry inks text")
	# Bracket spacing is decided per row.
	var row := Control.new()
	root.add_child(row)
	var wide := Button.new()
	wide.text = "Budget"
	var narrow := Button.new()
	narrow.text = "Legislation"
	row.add_child(wide)
	row.add_child(narrow)
	ButtonSkin.adopt(row)
	wide.size = Vector2(400, 30)
	narrow.size = Vector2(110, 30)
	ButtonSkin.decide_row(row)
	t.truth(wide.get_meta("skin_tight", false), "one tight button makes its whole row tight")
	narrow.size = Vector2(400, 30)
	ButtonSkin.decide_row(row)
	t.truth(not wide.get_meta("skin_tight", false), "a row with room keeps spaced brackets")
	# Buttons over the map art.
	var art := Control.new()
	art.set_meta("over_art", true)
	root.add_child(art)
	var zoom := Button.new()
	zoom.text = "-"
	zoom.disabled = true
	art.add_child(zoom)
	ButtonSkin.adopt(art)
	t.truth(ButtonSkin.over_art(zoom), "a button inside over_art is over the art")
	t.equal(ButtonSkin.ink(zoom), UiPalette.TEXT_DIM, "a disabled button over the art stays legible")
	# The main action: of the enabled PrimaryButtons in one panel, only the
	# first is filled; a disabled one never is, and a button in no panel
	# (the header) never is.
	var holder := Control.new()
	root.add_child(holder)
	var desk := PanelContainer.new()
	holder.add_child(desk)
	var actions := HBoxContainer.new()
	desk.add_child(actions)
	var table := Button.new()
	table.text = "Table"
	table.theme_type_variation = &"PrimaryButton"
	var vote := Button.new()
	vote.text = "Call vote"
	vote.theme_type_variation = &"PrimaryButton"
	actions.add_child(table)
	actions.add_child(vote)
	var sizes := [table.get_combined_minimum_size(), vote.get_combined_minimum_size()]
	ButtonSkin.adopt(holder)
	t.truth(ButtonSkin.is_main(table), "the first primary in a desk is its main action")
	t.truth(not ButtonSkin.is_main(vote), "a second primary in the same desk is not filled")
	t.equal(ButtonSkin.ink(table), UiPalette.WINDOW, "the main action is dark ink on its amber block")
	t.truth(not ButtonSkin.is_here(table), "amber says this wants you, not where you are")
	t.equal([table.get_combined_minimum_size(), vote.get_combined_minimum_size()], sizes, "filling changes no size")
	table.grab_focus()
	t.equal(ButtonSkin.ink(table), UiPalette.WINDOW, "focused it keeps its ink")
	t.truth(absf(ButtonSkin.ring(table).get_luminance() - UiPalette.WARN.get_luminance()) > 0.25, "and the focus ring still shows on the amber")
	t.truth(absf(ButtonSkin.ring(vote).get_luminance() - UiPalette.PANEL.get_luminance()) > 0.25, "as it does on a button that is not filled")
	table.release_focus()
	table.disabled = true
	t.truth(not ButtonSkin.is_main(table), "a disabled primary is not filled")
	t.equal(ButtonSkin.ink(table), UiPalette.TEXT_FAINT, "and inks like any disabled button")
	t.truth(ButtonSkin.is_main(vote), "the next enabled primary takes the main action")
	var loose := Button.new()
	loose.text = "Play"
	loose.theme_type_variation = &"PrimaryButton"
	holder.add_child(loose)
	t.truth(not ButtonSkin.is_main(loose), "a primary in no panel (the header) is not filled")
	var late := Button.new()
	box.add_child(late)
	t.truth(late.has_meta("cell_skin"), "a button added later is skinned")
	quit(t.finish())
