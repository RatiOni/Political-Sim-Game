extends SceneTree

## No developer word reaches a player through the content files (18 November
## review, W6). Script strings are checked by their owners' tests.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const BANNED := ["authored", "ledger", "slice", "as designed", "state breakdown", "pipeline"]


static func _strings(value, out: Array) -> void:
	if value is String:
		out.append(value)
	elif value is Array:
		for v in value:
			_strings(v, out)
	elif value is Dictionary:
		for k in value:
			_strings(value[k], out)


static func hits(texts: Array) -> Array:
	var out := []
	for text in texts:
		var lower := String(text).to_lower()
		for word in BANNED:
			if RegEx.create_from_string("\\b%s\\b" % word).search(lower) != null:
				out.append("%s: %s" % [word, String(text).left(80)])
	return out


func _initialize() -> void:
	var t = TestSupportScript.new()
	var content := ContentRepository.load_all()
	for section in ["catalogs", "lore"]:
		var texts := []
		_strings(content[section], texts)
		t.truth(texts.size() > 100, "the %s give strings to check" % section)
		t.equal(hits(texts), [], "no developer word in the %s" % section)
	t.equal(hits(["The starting position as designed."]).size(), 1, "and the check finds one")
	t.equal(hits(["The Sliced Bread Act"]), [], "while whole words only are banned")
	quit(t.finish())
