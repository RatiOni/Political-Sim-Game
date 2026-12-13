extends SceneTree

## Ten regions -> twelve: a fresh campaign opens
## with twelve regions and 72 household groups, and a genuine ten-region save
## is carved once, at load, before anything ticks: the national population is
## unchanged, the new regions take their people and their figures from the
## regions they were part of, and nothing already under way is lost or doubled.
##
## The fixture v7_ten_regions.json is a format-7 save written at 17057550 (the
## ten-region catalogue) by running a government campaign, seed 424242: public
## works in Sela and housing in Kelvet started in month 1, five months, a snap
## election (Elections.hold), three more months. v9_ten_regions.json is the
## same campaign written at 369fba32 (round 9: format 9, the 177-seat chamber):
## it is carved by the numbered 9 -> 10 step and must survive three loads.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const NativeGameScript = preload("res://scripts/native/native_game.gd")
const FIXTURE := "res://tests/native/fixtures/saves/v7_ten_regions.json"
const NEW := ["lower_kesla", "mining_basin"]


func _initialize() -> void:
	var t = TestSupportScript.new()
	_test_fresh_campaign(t)
	_test_ten_region_save(t)
	_test_v9_save_loaded_three_times(t)
	_test_split_leaves_others_alone(t)
	quit(t.finish())


static func _total(regions: Dictionary) -> float:
	var total := 0.0
	for r in regions.values():
		total += float(r.population) if r is RegionState else float(r["population"])
	return total


func _test_fresh_campaign(t) -> void:
	var content := ContentRepository.load_all()
	var state: GameState = GameFactory.new_campaign(content, {"country_id": "ardenia", "background_id": "none",
		"difficulty_id": "normal", "opening_role": "government", "seed": 424242})
	HouseholdsSim.ensure_households(state)
	t.equal(state.regions.size(), 12, "a fresh campaign opens with twelve regions")
	t.equal(state.households.size(), 72, "and six household groups in each: 72")
	var profiles: Dictionary = content["catalogs"]["regions_and_programs"]["region_profiles"]
	for id in state.regions:
		var share := 0.0
		var groups := 0
		for h: HouseholdGroupState in state.households.values():
			if h.region_id == id:
				share += h.population_share
				groups += 1
		t.truth(groups == 6 and absf(share - 1.0) < 1e-6, "%s has six groups covering its people (%d, %.4f)" % [id, groups, share])
		var support := 0.0
		for f in state.regions[id].party_support:
			support += float(state.regions[id].party_support[f])
		t.near(support, 1.0, 1e-6, "%s's party support is a full distribution" % id)
		t.near(RegionsSim.population_weight(state, id), float(profiles[id]["population_weight"]), 1e-9, "%s opens at its catalogue weight" % id)
	t.near(_total(state.regions) * 1000.0, float(state.country.population), 0.5, "the regions hold the country's 6.4 million")
	for id in NEW:
		t.equal(state.regions[id].control, String(profiles[id]["control"]), "%s opens under the catalogue's control" % id)
		t.truth(state.regions[id].issue_id != "" and content["catalogs"]["regions_and_programs"]["regional_issues"].has(state.regions[id].issue_id),
			"%s has its own defining issue" % id)
	t.truth(float(state.regions["mining_basin"].party_support["workers_front"]) > float(state.regions["vashtera"].party_support["workers_front"]) * 2.0,
		"the pit town leans to the Workers' Front")
	t.truth(SaveMigrations.split_twelve_regions(state).is_empty(), "a fresh twelve-region campaign is never carved")
	var seats := 0
	for f in state.country.factions:
		seats += f.seats
	var result := Elections.hold(state, false)
	t.equal(seats, _chamber(), "the chamber keeps the size its source gives it (%d seats): regions do not add seats" % _chamber())
	var after := 0
	for f in state.country.factions:
		after += f.seats
	t.equal(after, seats, "an election fills the same chamber")
	for id in NEW:
		t.truth(float(result.regional_turnout.get(id, 0.0)) > 0.0, "an election counts %s" % id)
	var lines := "\n".join(Elections.report(state, result))
	t.truth(lines.contains("Lower Kesla —") and lines.contains("Southern Mining Basin —"), "and the report names both")


func _test_ten_region_save(t) -> void:
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FIXTURE))
	var before: Dictionary = raw["state"]
	t.equal(int(raw["version"]), 7, "the fixture is a format-7 save")
	t.equal((before["regions"] as Dictionary).size(), 10, "with ten regions")
	t.equal((before["households"] as Dictionary).size(), 60, "and 60 household groups")
	t.equal((before["regional_programs"] as Array).size(), 2, "two programmes under way")
	t.equal((before["election_history"] as Array).size(), 1, "and one election behind it")
	var old_total := _total(before["regions"])
	var result := SaveStore._load_file(FIXTURE)
	t.truth(result.get("ok", false), "the ten-region save loads (%s)" % result.get("error", "ok"))
	if not result.get("ok", false):
		return
	var state: GameState = result["state"]
	t.truth(StateValidator.validate(state).is_empty(), "and validates")
	t.equal(state.regions.size(), 12, "it now has twelve regions")
	t.equal(state.households.size(), 72, "and 72 household groups, before any tick")
	t.near(_total(state.regions), old_total, 1e-6, "the national population is exactly what was saved (%.3f)" % old_total)
	# Each new region holds the stated fractions of its donors' saved people.
	for new_id in NEW:
		var expected := 0.0
		for donor in SaveMigrations.TWELVE_SPLIT[new_id]:
			expected += float(before["regions"][donor]["population"]) * float(SaveMigrations.TWELVE_SPLIT[new_id][donor])
		t.near(state.regions[new_id].population, expected, 1e-6, "%s takes its share of its donors' people" % new_id)
	for id in before["regions"]:
		var given := 0.0
		for new_id in NEW:
			given += float(before["regions"][id]["population"]) * float(SaveMigrations.TWELVE_SPLIT[new_id].get(id, 0.0))
		t.near(state.regions[id].population, float(before["regions"][id]["population"]) - given, 1e-6,
			"%s keeps everyone it did not give" % id)
		t.near(state.regions[id].unemployment, float(before["regions"][id]["unemployment"]), 1e-12, "%s's figures are untouched" % id)
	# The new regions are their donors, weighted by the people each gave.
	var takes: Dictionary = SaveMigrations.TWELVE_SPLIT["lower_kesla"]
	var kelvet_w := float(before["regions"]["kelvet"]["population"]) * float(takes["kelvet"])
	var sela_w := float(before["regions"]["sela"]["population"]) * float(takes["sela"])
	var lk: RegionState = state.regions["lower_kesla"]
	t.near(lk.unemployment, (float(before["regions"]["kelvet"]["unemployment"]) * kelvet_w + float(before["regions"]["sela"]["unemployment"]) * sela_w) / (kelvet_w + sela_w),
		1e-9, "Lower Kesla's unemployment is its donors', weighted")
	t.truth(lk.unemployment != float(before["regions"]["kelvet"]["unemployment"]) and lk.unemployment != float(ContentRepository.load_all()["catalogs"]["regions_and_programs"]["region_profiles"]["lower_kesla"]["initial_unemployment"]),
		"and neither one donor's nor the catalogue's opening figure")
	var rural_k: Dictionary = before["households"]["kelvet:rural_households"]
	var rural_s: Dictionary = before["households"]["sela:rural_households"]
	var wk := kelvet_w * float(rural_k["population_share"])
	var ws := sela_w * float(rural_s["population_share"])
	t.near(state.households["lower_kesla:rural_households"].hardship, (float(rural_k["hardship"]) * wk + float(rural_s["hardship"]) * ws) / (wk + ws),
		1e-9, "its rural families carry their donors' hardship, weighted by the families each gave")
	var shares: Dictionary = ContentRepository.load_all()["catalogs"]["household_groups"]["regional_shares"]
	for new_id in NEW:
		var sum := 0.0
		for gid in shares[new_id]:
			var h: HouseholdGroupState = state.households.get("%s:%s" % [new_id, gid])
			t.truth(h != null and absf(h.population_share - float(shares[new_id][gid])) < 1e-12, "%s:%s at the catalogue share" % [new_id, gid])
			sum += h.population_share if h != null else 0.0
		t.near(sum, 1.0, 1e-9, "%s's shares cover its people" % new_id)
		var support := 0.0
		for f in state.regions[new_id].party_support:
			support += float(state.regions[new_id].party_support[f])
		t.near(support, 1.0, 1e-9, "%s's support is a distribution" % new_id)
	# What was under way is still under way, and history is as it was recorded.
	t.equal(state.regional_programs.size(), 2, "both programmes survive")
	for i in state.regional_programs.size():
		var p: RegionState.RegionalProgram = state.regional_programs[i]
		t.equal([p.id, p.region_id, p.months_active], [String(before["regional_programs"][i]["id"]), String(before["regional_programs"][i]["region_id"]), int(before["regional_programs"][i]["months_active"])],
			"%s keeps its region and progress" % p.id)
	t.equal(state.trail.records.size(), (before["trail"]["records"] as Array).size(), "every commitment is still on the trail")
	for i in state.trail.records.size():
		t.equal(String(state.trail.records[i].status), String(before["trail"]["records"][i]["status"]), "commitment %d keeps its status" % i)
	var old_result: ElectionResult = state.election_history[0]
	t.equal(old_result.regional_vote_share.size(), 10, "the old election still reports its ten regions")
	t.truth(not old_result.regional_vote_share.has("lower_kesla"), "and is not back-filled")
	print("TWELVE before total %.4f after load %.4f lk %.4f mb %.4f kelvet %.4f->%.4f sela %.4f->%.4f kostrel %.4f->%.4f" % [
		old_total, _total(state.regions), state.regions["lower_kesla"].population, state.regions["mining_basin"].population,
		float(before["regions"]["kelvet"]["population"]), state.regions["kelvet"].population,
		float(before["regions"]["sela"]["population"]), state.regions["sela"].population,
		float(before["regions"]["kostrel"]["population"]), state.regions["kostrel"].population])

	# One month on: only natural growth changes the total; nothing is seeded twice.
	var migrated_total := _total(state.regions)
	var months_before: Array = state.regional_programs.map(func(p) -> int: return p.months_active)
	NativeGameScript.next_month(state)
	var growth := pow(1.0 + RegionsSim.NATURAL_GROWTH_PER_YEAR, 1.0 / 12.0)
	t.equal(state.regions.size(), 12, "a month on: still twelve regions")
	t.equal(state.households.size(), 72, "and 72 groups: nothing was seeded on the tick")
	t.near(_total(state.regions), migrated_total * growth, 1e-6, "the total moved by natural growth alone")
	var still: Array = state.regional_programs.filter(func(p) -> bool: return p.months_active == months_before[state.regional_programs.find(p)] + 1)
	t.equal(still.size(), state.regional_programs.size(), "and each programme ran its month")
	print("TWELVE one month %.4f (growth %.4f, x%.6f)" % [_total(state.regions), _total(state.regions) - migrated_total, growth])
	var month_result := Elections.hold(state, true)
	t.equal(month_result.regional_vote_share.size(), 12, "a new election reports twelve regions")
	t.equal(state.election_history[0].regional_vote_share.size(), 10, "while the old one still reports ten")

	# Save and load again: the carve does not run twice.
	var saved_pops := {}
	for id in state.regions:
		saved_pops[id] = state.regions[id].population
	var slot := "twelve_regions_test"
	var write := SaveStore.save_slot(slot, state)
	t.truth(write.get("ok", false), "the twelve-region campaign saves (%s)" % write.get("error", "ok"))
	var again := SaveStore.load_slot(slot)
	t.truth(again.get("ok", false), "and loads again (%s)" % again.get("error", "ok"))
	if again.get("ok", false):
		var reloaded: GameState = again["state"]
		var same := true
		for id in saved_pops:
			same = same and reloaded.regions.has(id) and absf(reloaded.regions[id].population - float(saved_pops[id])) < 1e-9
		t.truth(same and reloaded.regions.size() == 12, "every region's people are as saved: nobody is carved twice")
		t.equal(reloaded.households.size(), 72, "72 groups after the second load")
		t.equal(reloaded.regional_programs.size(), state.regional_programs.size(), "no programme is duplicated")
		t.equal(reloaded.trail.records.size(), state.trail.records.size(), "nor any commitment")
	for suffix in ["", ".bak"]:
		DirAccess.remove_absolute("%s/%s.json%s" % [SaveStore.SAVES_DIR, slot, suffix])


func _test_split_leaves_others_alone(t) -> void:
	var content := ContentRepository.load_all()
	var state: GameState = GameFactory.new_campaign(content, {"country_id": "ardenia", "background_id": "none",
		"difficulty_id": "normal", "opening_role": "government", "seed": 7})
	var empty := GameState.from_dict(state.to_dict())
	empty.regions.clear()
	t.truth(SaveMigrations.split_twelve_regions(empty).is_empty(), "a state with no regions is left to ordinary seeding")
	var other := GameState.from_dict(state.to_dict())
	other.country.id = "krasova"
	other.regions.erase("lower_kesla")
	t.truth(SaveMigrations.split_twelve_regions(other).is_empty(), "another country is never carved")
	var one := GameState.from_dict(state.to_dict())
	one.regions.erase("mining_basin")
	var kostrel: float = one.regions["kostrel"].population
	var lk: float = one.regions["lower_kesla"].population
	var took := SaveMigrations.split_twelve_regions(one)
	t.equal(took.keys(), ["mining_basin"], "with one new region present, only the other is carved")
	t.near(one.regions["lower_kesla"].population, lk, 1e-12, "and the present one is untouched")
	t.near(one.regions["kostrel"].population, kostrel * (1.0 - float(SaveMigrations.TWELVE_SPLIT["mining_basin"]["kostrel"])), 1e-9, "its donors give their share")


## The chamber's size as its source gives it: the seats in ardenia.json.
static func _chamber() -> int:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/native/countries/ardenia.json"))
	var seats := 0
	for f in data["factions"]:
		seats += int(f["seats"])
	return seats


## A genuine format-9 ten-region save (round 9) goes through the numbered
## 9 -> 10 step: carved once on the first load, then saved and loaded twice
## more without a second carve, a lost programme or a doubled record.
func _test_v9_save_loaded_three_times(t) -> void:
	var path := "res://tests/native/fixtures/saves/v9_ten_regions.json"
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	t.equal(int(raw["version"]), 9, "the round-9 fixture is a format-9 save")
	t.equal((raw["state"]["regions"] as Dictionary).size(), 10, "with ten regions")
	var saved_seats := 0
	for f in raw["state"]["country"]["factions"]:
		saved_seats += int(f["seats"])
	t.equal(saved_seats, _chamber(), "at the chamber's own size")
	t.truth(SaveStore.MIGRATIONS.has(9), "format 9 has a numbered step to 10")
	var old_total := _total(raw["state"]["regions"])
	var tmp := "user://twelve_regions_reload.json"
	var totals: Array[float] = []
	var counts: Array = []
	for pass_number in 3:
		var result := SaveStore._load_file(path if pass_number == 0 else tmp)
		t.truth(result.get("ok", false), "load %d succeeds (%s)" % [pass_number + 1, result.get("error", "ok")])
		if not result.get("ok", false):
			return
		var state: GameState = result["state"]
		t.truth(StateValidator.validate(state).is_empty(), "load %d validates" % [pass_number + 1])
		totals.append(_total(state.regions))
		counts.append([state.regions.size(), state.households.size(), state.regional_programs.size(), state.election_history.size(), state.trail.records.size()])
		var file := FileAccess.open(tmp, FileAccess.WRITE)
		file.store_string(JSON.stringify({"version": SaveStore.SAVE_FORMAT_VERSION, "meta": {}, "state": state.to_dict()}, "", false, true))
		file.close()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp))
	for i in 3:
		t.near(totals[i], old_total, 1e-6, "load %d keeps the saved national population (%.3f)" % [i + 1, old_total])
	t.equal(counts[0], [12, 72, 2, 1, 3], "the first load has twelve regions, 72 groups, both programmes, the election and three commitments")
	t.equal(counts[1], counts[0], "the second load changes nothing")
	t.equal(counts[2], counts[0], "nor does the third")
