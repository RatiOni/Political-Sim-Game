extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const FIXTURE := "res://tests/native/fixtures/saves/v1_government.json"
const FIXTURE_V2 := "res://tests/native/fixtures/saves/v2_proposed_budget.json"
## Frozen from the format-3 schema and the pre-delivery law catalogue at 849160c.
const FIXTURE_V3 := "res://tests/native/fixtures/saves/v3_enacted_policies.json"
## A format-4 save from 502b6cc: the 100-seat chamber with one enacted vote.
const FIXTURE_V4 := "res://tests/native/fixtures/saves/v4_enacted_vote.json"
## A format-5 save from 75c8190d: twelve months of a government campaign at 8.5 million.
const FIXTURE_V5 := "res://tests/native/fixtures/saves/v5_campaign.json"
## A format-6 save from f51d6766 (seven months of government play, seed 424242)
## carrying the two shapes an older build could leave in a file of any format up
## to 6: a vote kept under campaign_meta.scheduled_vote, and a situation whose
## deadline is counted in months. No build writes them at format 6, so the
## generator wrote them in by hand, in the form the older builds used.
const FIXTURE_V6 := "res://tests/native/fixtures/saves/v6_legacy_shapes.json"
## A format-7 save from 4bf56de3 (S10): seven months of government play, seed 424242.
const FIXTURE_V7 := "res://tests/native/fixtures/saves/v7_campaign.json"
## A format-8 save from 94deef88 (L1): seven months of government play, seed
## 424242, at the 343-seat chamber, with the cause ledger.
const FIXTURE_V8 := "res://tests/native/fixtures/saves/v8_campaign.json"


func _test_a_v1_fixture_loads(t) -> void:
	var result := SaveStore._load_file(FIXTURE)
	t.truth(result.get("ok", false), "a frozen version-1 save loads (%s)" % result.get("error", "ok"))
	if result.get("ok", false):
		t.truth(StateValidator.validate(result["state"]).is_empty(), "and validates")


## A frozen format-2 save made mid-vote: a level tabled for next year, a failed
## year and a supplement on record. Format 3 has no vote.
func _test_a_v2_tabled_budget_becomes_the_live_level(t) -> void:
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FIXTURE_V2))
	var tabled: Dictionary = raw["state"]["pending_budget"]
	var old_active: Dictionary = raw["state"]["active_budget"]
	t.equal(int(raw["version"]), 2, "the fixture is format 2")
	t.equal(String(tabled["status"]), "proposed", "with a level before parliament")
	var result := SaveStore._load_file(FIXTURE_V2)
	t.truth(result.get("ok", false), "a frozen version-2 save loads (%s)" % result.get("error", "ok"))
	if not result.get("ok", false):
		return
	var state: GameState = result["state"]
	t.truth(StateValidator.validate(state).is_empty(), "and validates")
	t.near(state.active_budget.spending_level, float(tabled["spending_level"]), 1e-9, "the tabled level is now the live target")
	t.near(state.active_budget.level_actual, float(old_active["level_actual"]), 1e-9, "and the money still eases toward it")
	t.truth(state.active_budget.spending_level != float(old_active["spending_level"]), "which differs from the old running level")
	t.truth(not state.campaign_meta.has("budget_failed_year") and not state.campaign_meta.has("supplement_year"), "the vote's bookkeeping is gone")
	var saved := state.to_dict()
	t.truth(not saved.has("pending_budget"), "and a re-save has no pending budget")
	t.truth(not saved["active_budget"].has("votes_for") and not saved["active_budget"].has("supplement"), "nor vote fields")
	var steps: Dictionary = raw["state"].duplicate(true)
	for status in ["rejected", "draft"]:
		steps["pending_budget"]["status"] = status
		var migrated := SaveMigrations.v2_to_v3(steps)
		t.near(float(migrated["active_budget"]["spending_level"]), float(old_active["spending_level"]), 1e-12, "a %s level just clears" % status)
		t.truth(not migrated.has("pending_budget"), "leaving nothing pending (%s)" % status)
	t.equal(raw["state"]["pending_budget"]["status"], "proposed", "the input is not touched")


func _test_a_newer_save_is_refused_plainly(t) -> void:
	var result := SaveStore.migrate({"version": SaveStore.SAVE_FORMAT_VERSION + 1, "state": {}})
	t.truth(not result.get("ok", true) and String(result["error"]).contains("newer version"), "a save from a newer build says so: %s" % result.get("error", ""))
	t.truth(not SaveStore.migrate({"version": "one", "state": {}}).get("ok", true), "a garbled version is refused")


func _test_v3_policies_upgrade_once_through_real_save(t) -> void:
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FIXTURE_V3))
	t.equal(int(raw.version), 3, "the frozen enacted-policy fixture is format 3")
	var old: Dictionary = raw.state
	var result := SaveStore._load_file(FIXTURE_V3)
	t.truth(result.get("ok", false), "the actual loader upgrades the v3 save")
	if not result.get("ok", false):
		return
	var state: GameState = result.state
	var validation := StateValidator.validate(state)
	t.truth(validation.is_empty(), "the upgraded v3 campaign validates: %s" % str(validation))
	t.near(state.country.economy.structural_inflation, float(old.country.economy.structural_inflation), 0.000001, "migration preserves observed structural inflation")
	t.near(state.country.economy.inflation, float(old.country.economy.inflation), 0.000001, "migration preserves observed headline inflation")
	t.near(state.country.economy.public_debt, float(old.country.economy.public_debt), 0.000001, "migration does not borrow or replay land purchases")
	t.near(state.country.factions[0].loyalty, float(old.country.factions[0].loyalty), 0.000001, "migration does not replay passage loyalty")
	t.truth(not state.campaign_meta.has("_policy_delivery_upgrade"), "the upgrade marker is consumed")
	for law in state.enacted_laws:
		t.equal(int(law.effects.get("_policy_delivery_version", 0)), PolicyConsequences.VERSION, "%s receives current delivery effects" % law.id)
	var titles := 0.0
	for household in state.households.values():
		titles += household.land_transfer_share
	t.near(titles, 0.0, 0.000001, "migration awards no retroactive land titles")
	var expected := state.to_dict()
	var slot := "test_v3_policy_%s" % str(Time.get_ticks_usec())
	var save := SaveStore.save_slot(slot, state)
	t.truth(save.get("ok", false), "the upgraded campaign writes a real current-version save")
	if not save.get("ok", false):
		return
	var resaved: Variant = SaveStore._read_payload(String(save.path))
	t.equal(int(resaved.version), SaveStore.SAVE_FORMAT_VERSION, "the new save records the current format")
	var again := SaveStore.load_slot(slot)
	t.truth(again.get("ok", false), "the upgraded campaign reloads from its real save")
	if again.get("ok", false):
		t.equal(again.state.to_dict(), expected, "reload does not repeat the policy upgrade")
	DirAccess.remove_absolute(String(save.path))


func _test_migrations_chain_in_order(t) -> void:
	var steps := {
		1: func(s: Dictionary) -> Dictionary: s["trail"] = String(s.get("trail", "")) + "a"; return s,
		2: func(s: Dictionary) -> Dictionary: s["trail"] = String(s.get("trail", "")) + "b"; return s,
	}
	var result := SaveStore.migrate({"version": 1, "state": {}}, 3, steps)
	t.truth(result.get("ok", false), "a version-1 save migrates to version 3")
	t.equal(result["state"].get("trail", ""), "ab", "through every step, in order")
	var gap := SaveStore.migrate({"version": 1, "state": {}}, 3, {1: steps[1]})
	t.truth(not gap.get("ok", true) and String(gap["error"]).contains("2"), "a missing step is an error, not a silent skip")
	var current := SaveStore.migrate({"version": SaveStore.SAVE_FORMAT_VERSION, "state": {"x": 1}})
	t.equal(current["state"], {"x": 1}, "a current save passes through untouched")


## The 343-seat assembly, since cut to 177: an old
## 100-seat save comes back with every party's share, its passed vote and its
## recorded elections rescaled, through both steps.
func _test_v4_chamber_grows_to_343(t) -> void:
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FIXTURE_V4))
	t.equal(int(raw.version), 4, "the fixture is format 4")
	var old_total := 0
	for f in raw.state.country.factions:
		old_total += int(f.seats)
	t.equal(old_total, 100, "with the old 100-seat chamber")
	var result := SaveStore._load_file(FIXTURE_V4)
	t.truth(result.get("ok", false), "the v4 save loads (%s)" % result.get("error", "ok"))
	if not result.get("ok", false):
		return
	var state: GameState = result.state
	var errors := StateValidator.validate(state)
	t.truth(errors.is_empty(), "and validates: %s" % str(errors))
	var total := 0
	for f in state.country.factions:
		total += f.seats
	t.equal(total, SaveMigrations.CHAMBER_177, "the chamber now holds 177")
	t.equal(state.country.factions.map(func(f): return f.seats), [67, 57, 32, 14, 7], "each party keeps its share")
	var law: Law = state.law_history[0]
	t.equal(law.votes_for + law.votes_against, 177, "the recorded vote fills the new chamber")
	t.truth(law.votes_for >= 89, "and still clears the 89 majority (%d)" % law.votes_for)
	var step: Dictionary = SaveMigrations.v4_to_v5(raw.state)
	t.equal(step.country.factions.map(func(f): return int(f.seats)), [130, 110, 62, 27, 14], "the 4 -> 5 step itself still makes the 343-seat chamber")
	var current := SaveStore.migrate({"version": 4, "state": {"country": {"factions": [{"id": "a", "seats": 200}, {"id": "b", "seats": 143}]}}}, 5)
	t.equal(current.state.country.factions[0].seats, 200, "a chamber already at 343 is left alone")
	var election := {"country": {"factions": [{"id": "a", "seats": 60}, {"id": "b", "seats": 40}]},
		"election_history": [{"final_seats": {"a": 60, "b": 40}, "seat_changes": {"a": 10, "b": -10}}]}
	var moved: Dictionary = SaveMigrations.v4_to_v5(election)
	t.equal(moved.election_history[0].final_seats, {"a": 206, "b": 137}, "a recorded result is rescaled")
	t.equal(moved.election_history[0].seat_changes, {"a": 34, "b": -34}, "and its swing (old 50-50 → 172-171) is measured in new seats")
	t.equal(election.election_history[0].final_seats.a, 60, "the input is not touched")


func _test_apportion_keeps_shares(t) -> void:
	t.equal(SaveMigrations.apportion({"x": 51, "y": 49}, 343), {"x": 175, "y": 168}, "a 51-49 vote stays a majority")
	t.equal(SaveMigrations.apportion({"x": 1, "y": 1, "z": 1}, 343), {"x": 115, "y": 114, "z": 114}, "a tie goes to the earlier key")
	t.equal(SaveMigrations.apportion({"x": 0, "y": 0}, 343), {"x": 0, "y": 0}, "an empty chamber stays empty")

## Ardenia's population becomes 6.4 million.
## An old save keeps its map: every stored region is scaled by the same ratio,
## so region / ratio (the map's basis) is what it was before.
func _test_v5_population_rescaled(t) -> void:
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FIXTURE_V5))
	t.equal(int(raw["version"]), 5, "the fixture is a format-5 save")
	var before: Dictionary = raw["state"]
	t.equal(int(before.country.population), SaveMigrations.OLD_ARDENIA_POPULATION, "it holds the old 8.5 million")
	var after: Dictionary = SaveMigrations.v5_to_v6(before)
	var content_population := int(ContentRepository.load_all()["countries"]["ardenia"]["population"])
	t.equal(int(after.country.population), content_population, "the country takes the content's population")
	var ratio := float(content_population) / float(SaveMigrations.OLD_ARDENIA_POPULATION)
	var same_map := true
	var old_total := 0.0
	var new_total := 0.0
	for id in before.regions:
		var old := float(before.regions[id].population)
		var now := float(after.regions[id].population)
		old_total += old
		new_total += now
		same_map = same_map and absf(now / ratio - old) < 0.0001
	t.truth(same_map, "every region divided by the ratio is its stored population: the map is unchanged")
	t.near(new_total, old_total * ratio, 0.01, "the national total scales by the same ratio")
	t.truth(new_total < old_total, "and it really did shrink (%.1f from %.1f)" % [new_total, old_total])
	t.equal(int(before.country.population), SaveMigrations.OLD_ARDENIA_POPULATION, "the input is not touched")
	var loaded := SaveStore.migrate(raw)
	t.truth(loaded.get("ok", false), "the frozen save loads through the chain")
	var other := {"country": {"id": "krasova", "population": 8500000}, "regions": {"r": {"population": 100.0}}}
	t.equal(SaveMigrations.v5_to_v6(other).regions.r.population, 100.0, "another country is left alone")
	var done := {"country": {"id": "ardenia", "population": 6400000}, "regions": {"r": {"population": 100.0}}}
	t.equal(SaveMigrations.v5_to_v6(done).regions.r.population, 100.0, "a save already at 6.4 million is left alone")


static func _beat(meta: Dictionary, kind: String) -> Dictionary:
	for b in meta.get("agenda", []):
		if String(b["kind"]) == kind:
			return b
	return {}


## Review S10, the step itself: both shapes, both branches, on plain dictionaries.
func _test_v6_step_folds_the_lazy_upgrades(t) -> void:
	# A vote kept in the old place, no verdicts yet: two beats, in the agenda's own format.
	var old := {"campaign_meta": {"agenda_seq": 4, "agenda": [], "scheduled_vote": {"bill_id": "land_reform_act",
		"tabled_day_index": 10, "verdict_day_index": 17, "vote_day_index": 19, "partner_verdicts": []}}}
	var moved: Dictionary = SaveMigrations.v6_to_v7(old)
	t.truth(not moved.campaign_meta.has("scheduled_vote"), "the old schedule is consumed")
	var twin := GameFactory.new_campaign(ContentRepository.load_all(), {"country_id": "ardenia", "background_id": "none",
		"difficulty_id": "normal", "opening_role": "government", "seed": 424242})
	twin.campaign_meta[Agenda.SEQ_KEY] = 4
	twin.campaign_meta[Agenda.KEY] = []
	Agenda.schedule(twin, 17, "bill_verdicts", {"bill_id": "land_reform_act"})
	Agenda.schedule(twin, 19, "bill_vote", {"bill_id": "land_reform_act"})
	t.equal(moved.campaign_meta["agenda"], twin.campaign_meta[Agenda.KEY], "and becomes the beats the agenda itself would write")
	t.equal(int(moved.campaign_meta["agenda_seq"]), int(twin.campaign_meta[Agenda.SEQ_KEY]), "with the counter moved on")
	t.truth(old.campaign_meta.has("scheduled_vote"), "the input is not touched")
	# With the partners' verdicts already in: they are kept, and only the vote is dated.
	var heard := {"campaign_meta": {"scheduled_vote": {"bill_id": "land_reform_act", "verdict_day_index": 17,
		"vote_day_index": 19, "partner_verdicts": [{"faction_id": "social_democrats", "verdict": "for"}]}}}
	var kept: Dictionary = SaveMigrations.v6_to_v7(heard)
	t.equal(kept.campaign_meta.get(LawActions.VERDICTS_KEY), heard.campaign_meta.scheduled_vote.partner_verdicts, "verdicts already given are kept")
	t.truth(_beat(kept.campaign_meta, "bill_verdicts").is_empty() and int(_beat(kept.campaign_meta, "bill_vote")["day_index"]) == 19,
		"and only the vote is dated")
	# No old schedule: the agenda is left exactly as it was.
	var current := {"campaign_meta": {"agenda_seq": 2, "agenda": [{"id": "poll:2", "day_index": 5, "kind": "poll", "seq": 2, "data": {}}]}}
	t.equal(SaveMigrations.v6_to_v7(current), current, "a save with no old schedule passes through untouched")
	# A deadline counted in months becomes the last day of that month; one already in days is left alone.
	var dated := {"year": 1993, "month": 11, "day": 12, "day_index": 315, "turn": 10, "pending_situations": [
		{"event_id": "a", "arrived_turn": 10, "deadline_turn": 12, "target_country_id": ""},
		{"event_id": "b", "arrived_turn": 10, "deadline_day_index": 320, "target_country_id": ""},
		{"event_id": "c", "arrived_turn": 10, "target_country_id": ""}]}
	var days: Dictionary = SaveMigrations.v6_to_v7(dated)
	var end_of_month := 315 + Calendar.days_in_month(1993, 11) - 12
	t.equal(int(days.pending_situations[0]["deadline_day_index"]),
		end_of_month + Calendar.days_in_month(1993, 12) + Calendar.days_in_month(1994, 1), "two months on is the last day of that month, across the new year")
	t.truth(not (days.pending_situations[0] as Dictionary).has("deadline_turn"), "and the month count is gone")
	t.equal(int(days.pending_situations[1]["deadline_day_index"]), 320, "a deadline already in days is left alone")
	t.equal(int(days.pending_situations[2]["deadline_day_index"]), end_of_month, "a row with no deadline at all gets the end of this month")


## The frozen file: read through the whole chain, it arrives in today's shape.
func _test_v6_fixture_loads_complete(t) -> void:
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FIXTURE_V6))
	t.equal(int(raw["version"]), 6, "the fixture is a format-6 save")
	var before: Dictionary = raw["state"]
	var schedule: Variant = (before["campaign_meta"] as Dictionary).get("scheduled_vote")
	t.truth(schedule is Dictionary, "it holds a vote in the old place")
	var month_rows: Array = (before["pending_situations"] as Array).filter(func(r: Dictionary) -> bool:
		return r.has("deadline_turn") and not r.has("deadline_day_index"))
	t.equal(month_rows.size(), 1, "and one situation with a deadline counted in months")
	var result := SaveStore._load_file(FIXTURE_V6)
	t.truth(result.get("ok", false), "the frozen save loads (%s)" % result.get("error", "ok"))
	if not result.get("ok", false) or not schedule is Dictionary:
		return
	var state: GameState = result["state"]
	t.truth(not state.campaign_meta.has("scheduled_vote"), "the old schedule is consumed")
	t.equal(int(_beat(state.campaign_meta, "bill_vote")["day_index"]), int(schedule["vote_day_index"]), "the vote keeps its day")
	t.equal(String(_beat(state.campaign_meta, "bill_vote")["data"]["bill_id"]), String(schedule["bill_id"]), "and its bill")
	t.equal(int(_beat(state.campaign_meta, "bill_verdicts")["day_index"]), int(schedule["verdict_day_index"]), "the partners' verdicts keep theirs")
	var row: Dictionary = month_rows[0]
	var expected := int(before["day_index"]) + Calendar.days_in_month(int(before["year"]), int(before["month"])) - int(before["day"])
	var y := int(before["year"])
	var m := int(before["month"])
	for _i in range(int(row["deadline_turn"]) - int(before["turn"])):
		m += 1
		if m > 12:
			m = 1
			y += 1
		expected += Calendar.days_in_month(y, m)
	var found: Situation = null
	for s in state.pending_situations:
		if s.event_id == String(row["event_id"]):
			found = s
	t.truth(found != null and found.deadline_day_index == expected, "the month deadline is the last day of its month")
	t.equal(Array(StateValidator.validate(state)), [], "the loaded state validates")
	t.truth((result.get("warnings", ["missing"]) as Array).is_empty(), "a clean save carries no warnings")
	var arrived := state.to_dict()
	BudgetSim.ensure_budget_state(state)
	ForeignSim.ensure(state)
	t.equal(state.to_dict(), arrived, "it arrives complete: the game's ensure calls at load change nothing")


## SaveMigrations.finish: an older file gains the state a later build added; a current one is left as written.
func _test_finish_completes_only_older_files(t) -> void:
	var config := {"country_id": "ardenia", "background_id": "none", "difficulty_id": "normal", "opening_role": "government", "seed": 424242}
	var older := GameFactory.new_campaign(ContentRepository.load_all(), config)
	t.truth(older.active_budget == null and not older.foreign.seeded, "sanity: a bare state has no budget and no foreign state")
	SaveMigrations.finish(older, 6)
	t.truth(older.active_budget != null and older.foreign.seeded, "a file from before format 7 gains both in the loader")
	var current := GameFactory.new_campaign(ContentRepository.load_all(), config)
	var written := current.to_dict()
	SaveMigrations.finish(current, 7)
	t.equal(current.to_dict(), written, "a current file is left exactly as it was written")
	var flagged := GameFactory.new_campaign(ContentRepository.load_all(), config)
	flagged.campaign_meta["_policy_delivery_upgrade"] = true
	SaveMigrations.finish(flagged, 7)
	t.truth(not flagged.campaign_meta.has("_policy_delivery_upgrade"), "the delivery upgrade flag is consumed here and nowhere else")


## Records that cannot be read are left out, and the load says so (never in silence).
func _test_a_dropped_record_is_reported(t) -> void:
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FIXTURE_V6))
	var clean := SaveStore._load_file(FIXTURE_V6)
	var broken: Dictionary = raw.duplicate(true)
	var state: Dictionary = broken["state"]
	(state["world"] as Array).append("not a country")
	(state["regions"] as Dictionary)["nowhere"] = 7
	(state["regional_programs"] as Array).append("not a programme")
	(state["ministries"] as Dictionary)["Ghosts"] = "not a ministry"
	(state["ministers"] as Array).append(12)
	(state["modifiers"] as Array).append("not an effect")
	var path := "user://s10_dropped_records.json"
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(broken))
	file.close()
	var result := SaveStore._load_file(path)
	DirAccess.remove_absolute(path)
	t.truth(result.get("ok", false), "a save with records that cannot be read still loads (%s)" % result.get("error", "ok"))
	if not result.get("ok", false) or not clean.get("ok", false):
		return
	var warnings: Array = result["warnings"]
	t.equal(warnings.size(), 6, "and each record left out is reported: %s" % [warnings])
	for word in ["country", "region 'nowhere'", "regional programme", "ministry 'Ghosts'", "minister", "effect"]:
		t.truth(warnings.any(func(w: String) -> bool: return w.contains(word)), "one names the %s" % word)
	var loaded: GameState = result["state"]
	var whole: GameState = clean["state"]
	t.truth(loaded.world.size() == whole.world.size() and loaded.modifiers.size() == whole.modifiers.size()
		and loaded.ministers.size() == whole.ministers.size() and loaded.ministries.size() == whole.ministries.size(),
		"nothing readable was lost with them")
	t.truth((clean["warnings"] as Array).is_empty(), "the same file without them carries no warnings")


## Lesson L1: a format-7 file has no cause ledger. It gains one when read, with
## every figure opened at the value the file holds, and no reason invented.
func _test_v7_gains_an_empty_ledger(t) -> void:
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FIXTURE_V7))
	t.equal(int(raw["version"]), 7, "the fixture is a format-7 save")
	t.truth(not (raw["state"] as Dictionary).has("cause_ledger"), "with no cause ledger")
	t.equal(SaveMigrations.v7_to_v8({"x": 1}), {"x": 1, "cause_ledger": {}}, "the step adds an empty ledger")
	var kept := {"cause_ledger": {"faction:a": {"memory": [], "dealings": 2}}}
	t.equal(SaveMigrations.v7_to_v8(kept), kept, "and leaves one that is already there")
	var result := SaveStore._load_file(FIXTURE_V7)
	t.truth(result.get("ok", false), "the frozen save loads (%s)" % result.get("error", "ok"))
	if not result.get("ok", false):
		return
	var state: GameState = result["state"]
	t.truth((result["warnings"] as Array).is_empty(), "with nothing to report")
	var opened := true
	for row in CauseLedger.actors(state):
		for field in row[2]:
			var entry: Dictionary = state.cause_ledger.get(row[0], {}).get(field, {})
			opened = opened and not entry.is_empty() and float(entry["opening"]) == float((row[1] as Object).get(field)) \
				and (entry["rows"] as Array).is_empty()
	t.truth(opened, "every figure opens at the value the file holds, with no cause")
	t.equal(CauseLedger.gaps(state), [], "and adds up")



## The 177-seat chamber: a 343-seat save comes back at
## 177 with every share, passed vote and recorded result kept; any other size
## (a 100-seat neighbour's, one already at 177) is left alone.
func _test_v8_chamber_shrinks_to_177(t) -> void:
	var chamber := {"country": {"factions": [{"id": "ld", "seats": 130}, {"id": "nc", "seats": 110},
		{"id": "sd", "seats": 62}, {"id": "au", "seats": 27}, {"id": "wf", "seats": 14}]},
		"law_history": [{"votes_for": 192, "votes_against": 151}, {"votes_for": 80, "votes_against": 40}],
		"election_history": [{"final_seats": {"ld": 130, "nc": 110, "sd": 62, "au": 27, "wf": 14},
			"seat_changes": {"ld": 10, "nc": -10, "sd": 0, "au": 0, "wf": 0}}]}
	var out: Dictionary = SaveMigrations.v8_to_v9(chamber)
	t.equal(out.country.factions.map(func(f): return int(f.seats)), [67, 57, 32, 14, 7], "a 343-seat chamber becomes 177, each party keeping its share")
	t.equal([out.law_history[0].votes_for, out.law_history[0].votes_against], [99, 78], "a recorded 343-seat vote is rescaled and still passes")
	t.equal([out.law_history[1].votes_for, out.law_history[1].votes_against], [80, 40], "a vote of another size is left alone")
	t.equal(out.election_history[0].final_seats, {"ld": 67, "nc": 57, "sd": 32, "au": 14, "wf": 7}, "a recorded result is rescaled")
	var swing := 0
	for v in out.election_history[0].seat_changes.values():
		swing += int(v)
	t.equal(swing, 0, "and its seat changes still net to zero")
	t.equal(chamber.country.factions[0].seats, 130, "the input is not touched")
	var neighbour := {"country": {"factions": [{"id": "a", "seats": 60}, {"id": "b", "seats": 40}]}}
	t.equal(SaveMigrations.v8_to_v9(neighbour), neighbour, "a 100-seat chamber is left alone")
	var done := {"country": {"factions": [{"id": "a", "seats": 99}, {"id": "b", "seats": 78}]}}
	t.equal(SaveMigrations.v8_to_v9(done), done, "a chamber already at 177 is left alone")
	t.equal(SaveStore.SAVE_FORMAT_VERSION, 10, "saves are now format 10: the twelve-region step (9 -> 10) follows the chamber step")
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FIXTURE_V8))
	t.equal(int(raw["version"]), 8, "the frozen save is format 8")
	t.equal((raw["state"]["country"]["factions"] as Array).map(func(f): return int(f["seats"])), [130, 110, 62, 27, 14], "at the 343-seat chamber")
	var result := SaveStore._load_file(FIXTURE_V8)
	t.truth(result.get("ok", false), "it loads (%s)" % result.get("error", "ok"))
	if not result.get("ok", false):
		return
	var state: GameState = result["state"]
	t.truth((result["warnings"] as Array).is_empty(), "with nothing to report")
	var errors := StateValidator.validate(state)
	t.truth(errors.is_empty(), "and validates: %s" % str(errors))
	t.equal(state.country.factions.map(func(f): return f.seats), [67, 57, 32, 14, 7], "at 177 seats, each party keeping its share")
	var whole := true
	for law in state.law_history:
		if law.votes_for + law.votes_against > 0:
			whole = whole and law.votes_for + law.votes_against == 177
	t.truth(whole, "every recorded division now counts 177 members")
	t.equal(CauseLedger.gaps(state), [], "and the cause ledger still adds up")


func _initialize() -> void:
	var t = TestSupportScript.new()
	_test_a_v1_fixture_loads(t)
	_test_a_v2_tabled_budget_becomes_the_live_level(t)
	_test_v3_policies_upgrade_once_through_real_save(t)
	_test_a_newer_save_is_refused_plainly(t)
	_test_migrations_chain_in_order(t)
	_test_v4_chamber_grows_to_343(t)
	_test_v8_chamber_shrinks_to_177(t)
	_test_apportion_keeps_shares(t)
	_test_v5_population_rescaled(t)
	_test_v6_step_folds_the_lazy_upgrades(t)
	_test_v6_fixture_loads_complete(t)
	_test_finish_completes_only_older_files(t)
	_test_a_dropped_record_is_reported(t)
	_test_v7_gains_an_empty_ledger(t)
	quit(t.finish())
