class_name TermReport
extends Overlay

## The verdict on a term, shown once when an election closes it: the grade
## stamped large, the headline, and the reasons the grade was given.

const STAMP_SCRIPT := "res://scripts/ui/ascii/grade_stamp.gd"
const STAMP_SIZE := Vector2(112, 112)
const WIDTH := 760.0


static func open(host: Node, report: Dictionary) -> TermReport:
	var screen := TermReport.new()
	var role := "IN GOVERNMENT" if String(report.get("role", "")) == "government" else "IN OPPOSITION"
	screen.set_title("TERM REPORT / %s / %s" % [str(report.get("year", "")), role])
	screen.body.custom_minimum_size.x = WIDTH
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	row.add_child(EndingParts.grade_stamp(STAMP_SCRIPT, STAMP_SIZE, String(report.get("grade", ""))))
	var text := VBoxContainer.new()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.add_child(EndingParts.label(String(report.get("headline", "")), &"Title", true))
	for reason in report.get("reasons", []):
		text.add_child(EndingParts.label(String(reason), &"", true))
	row.add_child(text)
	screen.body.add_child(row)
	screen.body.add_child(EndingParts.continue_row(screen.close))
	host.add_child(screen)
	screen.find_child("ContinueButton", true, false).grab_focus.call_deferred()
	return screen
