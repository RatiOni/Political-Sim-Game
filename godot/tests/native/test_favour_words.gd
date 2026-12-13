extends SceneTree

## The words around favours (L3 spec, review revisions 18 Nov): a heading for
## each direction, a reason for each way a favour is made, the call-in and ask
## actions, the refusals, the trail titles naming {bloc}, and the month-report
## lines for a favour you owe (round 12). Each fits its slot.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const SLOTS := {"headings": [["owed_to_you", "you_owe"], 16],
	"reasons": [["promise_kept", "budget_won", "challenge_accommodated", "lobbied", "asked"], 44],
	"actions": [["call_in_vote", "call_in_appointment", "ask"], 44],
	"refusals": [["you_owe", "none_owed", "opposition", "already_owed", "no_bill"], 60],
	"trail": [["owed_to_you", "you_owe"], 40],
	"digest": [["unpaid_month", "broken"], 60]}
## The lines that name the bloc they are about.
const NAMES_BLOC := ["trail.owed_to_you", "trail.you_owe", "refusals.already_owed", "digest.unpaid_month", "digest.broken"]
## The longest wing name, "The Reform Wing".
const BLOC := 15


static func _bad(catalog: Dictionary) -> Array:
	var out := []
	for section in SLOTS:
		for key in SLOTS[section][0]:
			var line := String((catalog.get(section, {}) as Dictionary).get(key, ""))
			if line.is_empty() or line.replace("{bloc}", "x".repeat(BLOC)).length() > int(SLOTS[section][1]):
				out.append("%s.%s" % [section, key])
			if NAMES_BLOC.has("%s.%s" % [section, key]) and not line.contains("{bloc}"):
				out.append("%s.%s: no {bloc}" % [section, key])
	return out


func _initialize() -> void:
	var t = TestSupportScript.new()
	var catalog: Dictionary = ContentRepository.load_all()["catalogs"].get("favours", {})
	t.equal(_bad(catalog), [], "every favour line is there and fits its slot")
	var lines := 0
	for section in SLOTS:
		lines += (SLOTS[section][0] as Array).size()
	t.equal(_bad({}).size(), lines + NAMES_BLOC.size(), "and a missing catalogue is caught line by line")
	var broken := catalog.duplicate(true)
	broken["digest"]["broken"] = "They have given up waiting for the favour you owe."
	broken["refusals"]["no_bill"] = "x".repeat(61)
	t.equal(_bad(broken), ["refusals.no_bill", "digest.broken: no {bloc}"], "a line too long or a digest line without {bloc} is caught")
	quit(t.finish())
