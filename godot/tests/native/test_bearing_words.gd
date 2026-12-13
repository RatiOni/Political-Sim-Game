extends SceneTree

## The three bearings of the country's course (L5): a name, two poles, a reading
## "{n} toward {pole}" of 22 characters at most and a midpoint line, 40 at most.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const READING := 22
const LINE := 40


static func _bad(rows: Array, template: String) -> Array:
	var out := []
	for b in rows:
		for pole in [String(b.get("low", "")), String(b.get("high", ""))]:
			if pole.is_empty() or template.format({"n": 100, "pole": pole}).length() > READING:
				out.append("%s: %s" % [b.get("id", "?"), pole])
		for key in ["name", "even"]:
			if String(b.get(key, "")).is_empty() or String(b.get(key, "")).length() > LINE:
				out.append("%s: %s" % [b.get("id", "?"), key])
	return out


func _initialize() -> void:
	var t = TestSupportScript.new()
	var catalog: Dictionary = ContentRepository.load_all()["catalogs"].get("bearings", {})
	var rows: Array = catalog.get("bearings", [])
	t.equal(rows.map(func(b: Dictionary) -> String: return String(b["id"])), ["market_state", "centre_regions", "concert_krasova"], "three bearings")
	t.equal(_bad(rows, String(catalog.get("reading", ""))), [], "every reading and line fits")
	t.equal(String(catalog["reading"]).format({"n": 32, "pole": "state"}), "32 toward state", "the reading reads as agreed")
	var movers: Dictionary = catalog.get("movers", {})
	var short := ["state_administration", "concert_share", "krasova_share"].filter(func(k: String) -> bool:
		return String(movers.get(k, "")).is_empty() or String(movers[k]).length() > 30)
	t.equal(short, [], "the three non-law movers have labels of 30 characters or fewer")
	t.equal(_bad([{"id": "x", "low": "regional programmes", "high": "y", "name": "n", "even": ""}], "{n} toward {pole}"), ["x: regional programmes", "x: even"], "a long pole or missing line is caught")
	quit(t.finish())
