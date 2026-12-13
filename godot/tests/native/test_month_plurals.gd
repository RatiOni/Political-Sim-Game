extends SceneTree

## An effect line that counts months says "1 month" for one and "N months" for
## more (review, 18 November: the preview read "from 1 months on").

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")


func _state() -> GameState:
	return GameFactory.new_campaign(ContentRepository.load_all(), {"country_id": "ardenia",
		"background_id": "none", "difficulty_id": "normal", "opening_role": "government", "seed": 424242})


func _modifier_line(state: GameState, onset: int, hold: Variant) -> String:
	var option := {"effects": {"modifiers": [{"target": "gdp_growth", "magnitude": 0.01,
		"onset_delay": onset, "ramp_duration": 0, "hold_duration": hold, "decay_duration": 0}]}}
	return String(OptionPreview.rows(state, option, "")[0]["text"])


func _program_lines(state: GameState, months: int) -> String:
	var definition := {"duration": months, "monthly_cost": 10.0, "portfolio": "Economy", "effects": {"development": 0.01}}
	return "\n".join(RegionalProgramActions.preview(state, "", definition).map(func(r: Dictionary) -> String: return String(r["text"])))


func _initialize() -> void:
	var t = TestSupportScript.new()
	var state := _state()
	t.equal(OptionPreview.months(1), "1 month", "one month is singular")
	t.equal(OptionPreview.months(3), "3 months", "more are plural")
	t.truth(_modifier_line(state, 1, null).ends_with(", from 1 month on"), "a one-month delay reads singular (%s)" % _modifier_line(state, 1, null))
	t.truth(_modifier_line(state, 4, null).ends_with(", from 4 months on"), "a longer delay reads plural")
	t.truth(_modifier_line(state, 0, 1).ends_with(" for 1 month"), "a one-month effect reads singular (%s)" % _modifier_line(state, 0, 1))
	t.truth(_modifier_line(state, 0, 5).ends_with(" for 5 months"), "a longer effect reads plural")
	var one := _program_lines(state, 1)
	t.truth(one.contains("over 1 month") and one.contains("for 1 month)") and not one.contains("1 months"), "a one-month programme reads singular (%s)" % one)
	t.truth(_program_lines(state, 6).contains("over 6 months"), "a longer programme reads plural")
	quit(t.finish())
