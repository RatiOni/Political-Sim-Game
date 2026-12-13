extends SceneTree

## Ardenia's population is 6.4 million, not 8.5: a
## Codex number, not a sparser map. Every region's towns, hamlets, houses and
## lights on day one, and at each multiple of day one as it grows, are what
## they were at 8.5 million (baseline written by tools/growth_baseline.gd
## before the change).

const T = preload("res://scripts/native/testing/test_support.gd")
const Baseline = preload("res://tools/growth_baseline.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t := T.new()
	var want: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Baseline.OUT))
	var rows := Baseline.day_one_rows(self)
	var total := 0.0
	for row in rows:
		total += float(row["population"])
	t.truth(absf(total - 6400.0) < 1.0, "the regions add up to 6.4 million (%.0f thousand)" % total)
	var country: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/native/countries/ardenia.json"))
	t.truth(is_equal_approx(GrowthLayers.POPULATION_RATIO, float(country["population"]) / 8500000.0),
		"the map's ratio is the country's population over the 8.5 million it was tuned at")
	var got := Baseline.measure(rows)
	t.equal(got.keys().size(), want.keys().size(), "every region measured")
	for rid in want:
		for s in want[rid].size():
			var a: Dictionary = got.get(rid, [])[s] if got.has(rid) else {}
			var b: Dictionary = want[rid][s]
			var label := "%s at %.2fx day one" % [rid, Baseline.GROWTH[s]]
			t.equal(a.get("towns"), b["towns"].map(func(v): return int(v)), "%s: town tiles" % label)
			t.equal(a.get("hamlets"), int(b["hamlets"]), "%s: hamlets" % label)
			t.equal(a.get("houses"), b["houses"].map(func(v): return int(v)), "%s: houses per hamlet" % label)
			t.truth(absf(float(a.get("lit", -1.0)) - float(b["lit"])) < 0.0002, "%s: lit share" % label)
	# The other branch: the same day-one rows read without the rescale would
	# draw a different map, so the rescale is what keeps it.
	var raw := 0
	for row in rows:
		raw += GrowthLayers.hamlet_count(float(row["population"]) * GrowthLayers.POPULATION_RATIO)
	var kept := 0
	for rid in got:
		kept += int(got[rid][0]["hamlets"])
	t.truth(raw != kept, "unscaled thresholds would draw %d hamlets instead of %d" % [raw, kept])
	_check_old_save(t)
	quit(t.finish())


## A save from before the change stores 8.5-million region populations; once
## loaded (the save migration rescales them) it draws the map it drew then.
func _check_old_save(t) -> void:
	var path := "res://tests/native/fixtures/saves/v5_campaign.json"
	var stored: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))["state"]["regions"]
	var loaded := SaveStore._load_file(path)
	t.truth(loaded.get("ok", false), "the old save loads (%s)" % loaded.get("error", "ok"))
	if not loaded.get("ok", false):
		return
	# Loading also carves Lower Kesla and the Southern Mining Basin out of their
	# donors (SaveMigrations.TWELVE_SPLIT). Every region the carve leaves alone
	# draws exactly what it drew; the carved people are all still there.
	var carved := {}
	for new_id in SaveMigrations.TWELVE_SPLIT:
		carved[new_id] = true
		for donor in SaveMigrations.TWELVE_SPLIT[new_id]:
			carved[donor] = true
	var then := []
	var now := []
	var before := 0.0
	var after := 0.0
	var regions: Dictionary = loaded["state"]["regions"]
	for rid in stored:
		if carved.has(rid):
			before += float(stored[rid]["population"]) * GrowthLayers.POPULATION_RATIO
			continue
		then.append({"id": rid, "population": float(stored[rid]["population"]) * GrowthLayers.POPULATION_RATIO})
		now.append({"id": rid, "population": float(regions[rid]["population"])})
	for rid in regions:
		if carved.has(rid):
			after += float(regions[rid]["population"])
	t.truth(then.size() >= 7, "most regions are untouched by the carve (%d)" % then.size())
	t.equal(Baseline.measure(now), Baseline.measure(then), "the old save's map is the map it drew at 8.5 million, region for region")
	t.truth(absf(after - before) < 0.01, "the carved regions keep every person between them (%.2f vs %.2f thousand)" % [after, before])
	var unmigrated := []
	for row in then:
		unmigrated.append({"id": row["id"], "population": row["population"] / GrowthLayers.POPULATION_RATIO})
	t.truth(Baseline.measure(unmigrated) != Baseline.measure(then), "read without the migration it would draw a bigger map")
