extends SceneTree

## The default option's name heads the lapse block, "If you do nothing: <label>."
## on its own line. Labels are complete and plain, and
## no longer than the longest one measured whole at 1280x720 in
## test_situation_720.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const MEASURED := 28


static func _too_long(labels: Array) -> Array:
	return labels.filter(func(l: String) -> bool: return l.length() > MEASURED)


func _initialize() -> void:
	var t = TestSupportScript.new()
	var defaults := []
	for event in EventsSim.catalog():
		for option in event.get("options", []):
			if String(option.get("id", "")) == String(event.get("default_option_id", "")):
				defaults.append(String(option["label"]))
	t.truth(defaults.size() > 50, "sanity: every event has a default (%d)" % defaults.size())
	t.equal(_too_long(defaults), [], "every default label fits the lapse line")
	t.truth(defaults.has("Leave it to the local police") and not defaults.has("Police matter"), "the cut labels are whole again")
	t.equal(_too_long(["Leave it to the local police, now"]), ["Leave it to the local police, now"], "and a longer one is caught")
	quit(t.finish())
