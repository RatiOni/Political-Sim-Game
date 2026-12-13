extends SceneTree

## Guide text states no count the data owns without checking it, and reads right at 0, 1 and 2
## (18 November review, W7).

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const GuideRulesScript = preload("res://scripts/ui/guide/guide_rules.gd")


static func _snapshot(unrest: int) -> Dictionary:
	var regions := []
	for i in 3:
		regions.append({"control": "government", "pressure": 0.99 if i < unrest else 0.0})
	return {"regions": regions, "player": {}, "economy": {}, "factions": [], "date": {"year": 1993}}


static func _texts(value = null, out: Array = []) -> Array:
	if value == null:
		value = GuideRulesScript.load_content()
	if value is Dictionary:
		if value.has("text"):
			out.append(String(value["text"]))
		for k in value:
			_texts(value[k], out)
	elif value is Array:
		for v in value:
			_texts(v, out)
	return out


func _initialize() -> void:
	var t = TestSupportScript.new()
	var texts := _texts()
	t.truth(texts.size() > 3, "the guide has steps to read")
	var fixed := []
	var lines_stated := -1
	var wrong := []
	for text in texts:
		if text.contains("343") or text.contains("177"):
			fixed.append(text.left(40))
		if text.begins_with("Twelve lines"):
			lines_stated = 12
		for n in [0, 1, 2]:
			var filled := GuideRulesScript.fill(text, _snapshot(n))
			if RegEx.create_from_string("\\b1 (regions|are)\\b").search(filled) != null or filled.contains("; 0 are"):
				wrong.append(filled.left(60))
	t.equal(fixed, [], "no guide step hard-codes the seat count")
	var envelopes: Array = ContentRepository.load_all()["catalogs"]["budget"]["envelopes"]
	t.equal(lines_stated, envelopes.size(), "the budget tour counts the budget lines there are")
	t.equal(wrong, [], "no guide step reads '1 regions' or '1 are'")
	t.truth(GuideRulesScript.fill("{unrest_count} regions", _snapshot(1)) == "1 regions", "and the check would see it")
	quit(t.finish())
