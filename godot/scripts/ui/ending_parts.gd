class_name EndingParts
extends RefCounted

## Pieces the term report and the epilogue share.

const CONTINUE_SIZE := Vector2(160, 44)


static func label(text: String, variation: StringName, wraps: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.theme_type_variation = variation
	if wraps:
		ReadingText.mark(l)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


## The large grade: the stamp art when it exists, else the letter.
static func grade_stamp(script_path: String, size: Vector2, grade: String) -> Control:
	if ResourceLoader.exists(script_path):
		var stamp: Control = load(script_path).new()
		stamp.name = "GradeStamp"
		stamp.custom_minimum_size = size
		stamp.call("set_grade", grade)
		return stamp
	var letter := label(grade, &"Title")
	letter.name = "GradeStamp"
	letter.custom_minimum_size = size
	letter.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	letter.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	letter.add_theme_color_override("font_color", UiPalette.GOLD)
	return letter


static func continue_row(on_press: Callable) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	var button := CellButton.new()
	button.name = "ContinueButton"
	button.text = "Continue"
	button.custom_minimum_size = CONTINUE_SIZE
	button.pressed.connect(on_press)
	row.add_child(button)
	return row
