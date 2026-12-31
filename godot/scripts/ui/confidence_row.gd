class_name ConfidenceRow
extends VBoxContainer

## The chamber's verdict on the government: the standing tally, the last
## vote, and the call — reasserting the mandate in government, a motion of no
## confidence in opposition. A lost vote brings the government down.

signal requested

var _tally := Label.new()
var _last := Label.new()
var _call := CellButton.new()


func _init() -> void:
	name = "ConfidenceRow"
	var heading := Label.new()
	heading.text = "Confidence"
	heading.theme_type_variation = &"Section"
	add_child(heading)
	_tally.name = "ConfidenceTally"
	_tally.focus_mode = Control.FOCUS_ALL  # F1 reaches the rules
	add_child(_tally)
	_last.name = "LastVote"
	_last.theme_type_variation = &"Muted"
	add_child(_last)
	_call.name = "ConfidenceButton"
	_call.custom_minimum_size = Vector2(0, 28)
	_call.pressed.connect(func() -> void: requested.emit())
	add_child(_call)


func show_model(model: Dictionary, in_government: bool) -> void:
	var tally: Dictionary = model.get("tally", {})
	_tally.text = "%d for · %d against · %d needed" % [int(tally.get("for", 0)), int(tally.get("against", 0)), int(tally.get("threshold", 0))]
	var last: Variant = model.get("last_vote")
	_last.text = ("Last vote: %s %d–%d%s" % ["survived" if bool(last.get("survived", false)) else "lost",
		int(last.get("for", 0)), int(last.get("against", 0)), " (forced)" if bool(last.get("forced", false)) else ""]) \
		if last is Dictionary else "No confidence vote this parliament."
	_call.text = "%s — %.0f PC" % ["Call a confidence vote" if in_government else "Move no confidence", float(model.get("call_cost", 15.0))]
	_call.disabled = not bool(model.get("call_eligible", false))
	# The rules say when a vote can come and who backs whom: on the call, and on
	# the tally, which still has them while the call is out of reach.
	var rules: Array = model.get("rules", [])
	EffectTooltip.attach(_call, "", String(model.get("call_reason", "")) if _call.disabled \
		else ("Losing brings the government down and calls an election." if in_government else "Winning brings the government down and calls an election."), rules)
	EffectTooltip.attach(_tally, "", "", rules)
