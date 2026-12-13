extends SceneTree

## The four office-holders: every
## line present and within budget, and none promising what the game cannot do
## (no day count for the President, no rate for the Bank).

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const FIELDS := ["id", "office", "name", "gender", "position", "ask", "offer", "warm", "cool"]
const LINE := 88
const QUOTE := 75
const UNTRUE := ["days", "rate", "interest", "print"]


static func _bad(rows: Array) -> Array:
	var out := []
	for row in rows:
		for key in FIELDS:
			var text := String(row.get(key, ""))
			var budget := QUOTE if key in ["warm", "cool"] else LINE
			if text.is_empty() or text.length() > budget:
				out.append("%s.%s" % [row.get("id", "?"), key])
			for word in UNTRUE:
				if text.to_lower().contains(word):
					out.append("%s.%s: %s" % [row.get("id", "?"), key, word])
	return out


func _initialize() -> void:
	var t = TestSupportScript.new()
	var rows: Array = ContentRepository.load_all()["catalogs"].get("state_figures", {}).get("state_figures", [])
	t.equal(rows.map(func(r: Dictionary) -> String: return String(r["id"])), ["stanik", "lostane", "grast", "meletian"], "the four figures, by the spec's ids")
	t.equal(_bad(rows), [], "every line is there, fits, and promises nothing the game lacks")
	var stanik: Dictionary = rows[0].get("ideology", {})
	t.equal([float(stanik.get("economic", 9.0)), float(stanik.get("social", 9.0))], [0.0, 0.1], "Stanik stands where the spec reads him")
	t.truth(rows.all(func(r: Dictionary) -> bool: return r.get("ideology") is Dictionary and absf(float(r["ideology"].get("economic", 9.0))) <= 1.0 and absf(float(r["ideology"].get("social", 9.0))) <= 1.0), "every figure has an ideology point on the party scale")
	t.equal(_bad([{"id": "x", "office": "o", "name": "n", "gender": "m", "position": "p", "ask": "a",
		"offer": "A rate cut within fifteen days.", "warm": "w", "cool": ""}]), ["x.offer: days", "x.offer: rate", "x.cool"], "an untrue or missing line is caught")
	quit(t.finish())
