extends SceneTree

## Review ruling 6b8e349a: L2 adds two campaign_meta keys that a default covers
## (bloc_stance, epilogue_record), so the save stays at format 9 with no step.
## This loads a frozen format-9 save written before L2, which has neither key,
## and checks both defaults through the real loader and the real monthly tick.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const NativeGameScript = preload("res://scripts/native/native_game.gd")
const FIXTURE := "res://tests/native/fixtures/saves/v9_campaign.json"


## The largest settled promise of each verdict, read from the file itself.
static func _largest_in_file(raw: Dictionary, verdict: String) -> String:
	var best := ""
	var size := -1.0
	for r in raw["state"]["trail"]["records"]:
		if String(r.get("verdict", "")) == verdict:
			var s := absf(float(r.get("cost", {}).get("money_m", 0.0)))
			if s >= size:
				size = s
				best = String(r["title"])
	return best


func _initialize() -> void:
	var t = TestSupportScript.new()
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FIXTURE))
	t.equal(int(raw["version"]), 9, "the fixture is a format-9 save")
	t.truth(not raw["state"]["campaign_meta"].has(BlocLeaders.STANCE_KEY), "with no bloc stances")
	t.truth(not raw["state"]["campaign_meta"].has(Trail.ENDING_KEY), "and no ending record")
	var result := SaveStore._load_file(FIXTURE)
	t.truth(bool(result.get("ok", false)), "it loads (%s)" % result.get("error", "ok"))
	var state: GameState = result["state"]
	var table := BlocLeaders.rows()
	var opening_ok := true
	var seen := 0
	for f in state.country.factions:
		for w in f.wings:
			if table.has(w.id):
				seen += 1
				opening_ok = opening_ok and BlocLeaders.form(state, w.id) == String(table[w.id].get("opening", "loyal"))
	t.truth(seen > 0 and opening_ok, "before a tick, every bloc shows the catalogue's opening form (%d)" % seen)

	NativeGameScript.close_month(state)
	var wrong: Array = []
	var forms := {}
	for f in state.country.factions:
		for w in f.wings:
			if not table.has(w.id):
				continue
			var want := String(table[w.id].get("opening", "loyal"))
			if w.loyalty < BlocLeaders.RESTIVE_BELOW:
				want = "restive"
			elif w.loyalty > BlocLeaders.LOYAL_ABOVE:
				want = "loyal"
			var got := BlocLeaders.form(state, w.id)
			forms[got] = int(forms.get(got, 0)) + 1
			if got != want:
				wrong.append("%s at %.3f shows %s, wants %s" % [w.id, w.loyalty, got, want])
	t.equal(wrong, [], "after the first tick, every bloc's form follows its loyalty")
	t.truth(state.campaign_meta.has(BlocLeaders.STANCE_KEY), "and the tick writes the stances")
	t.truth(int(forms.get("loyal", 0)) > 0 and int(forms.get("restive", 0)) > 0,
		"sanity: the save holds both loyal and restive blocs (%s)" % [forms])

	var promises := LegacySim.ending_promises(state)
	var kept := _largest_in_file(raw, "kept")
	var broken := _largest_in_file(raw, "broken")
	t.truth(kept != "" and broken != "", "sanity: the file holds a kept and a broken promise (%s, %s)" % [kept, broken])
	t.equal(String(promises.get("kept", {}).get("title", "")), kept, "the ending cites the largest kept promise from the archive")
	t.equal(String(promises.get("broken", {}).get("title", "")), broken, "and the largest broken one")

	# Play goes on: a smaller promise settles after the load. The larger one the
	# archive held before L2 must still be the one cited, for either verdict.
	for verdict in ["kept", "broken"]:
		var row := Trail.open_record(state, "programme", "after_load_%s" % verdict, "Small %s" % verdict, {}, {"money_m": 1.0}, {})
		Trail.settle(state, row, verdict, "")
	promises = LegacySim.ending_promises(state)
	t.equal(String(promises.get("kept", {}).get("title", "")), kept, "a smaller kept promise settled after the load does not replace it")
	t.equal(String(promises.get("broken", {}).get("title", "")), broken, "nor a smaller broken one")
	var big := Trail.open_record(state, "programme", "after_load_big", "Big kept", {}, {"money_m": 100000.0}, {})
	Trail.settle(state, big, "kept", "")
	t.equal(String(LegacySim.ending_promises(state)["kept"]["title"]), "Big kept", "a larger one settled after the load does")
	quit(t.finish())
