extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")


static func _state() -> GameState:
	var state: GameState = GameFactory.new_campaign(ContentRepository.load_all(), {
		"country_id": "ardenia", "background_id": "none", "difficulty_id": "normal",
		"opening_role": "contextual", "seed": 424242})
	state.rng = SimRng.from_seed(424242)
	ForeignSim.ensure(state)
	return state


static func _shares(state: GameState, id: String) -> Dictionary:
	return state.foreign.influence[id]


func _test_classification_has_three_outcomes(t) -> void:
	var seen := SphereSim.classify({"concert": 0.6, "krasova": 0.3})
	t.equal(seen["status"], "aligned", "top above 0.5 and well ahead is aligned")
	t.equal(seen["sphere"], "concert", "aligned to the top share")
	t.equal(SphereSim.classify({"concert": 0.5, "krasova": 0.2})["status"], "non_aligned", "exactly 0.5 is not above it")
	t.equal(SphereSim.classify({"concert": 0.56, "krasova": 0.45})["status"], "contested", "above 0.5 but too close to the second is contested")
	seen = SphereSim.classify({"concert": 0.30, "krasova": 0.30})
	t.equal(seen["status"], "contested", "two shares of at least 0.25, close together, are contested")
	t.equal([seen["sphere"], seen["rival"]], ["concert", "krasova"], "a tie goes to the earlier power, naming both")
	t.equal(SphereSim.classify({"concert": 0.30, "krasova": 0.24})["status"], "non_aligned", "a second share under 0.25 is not contested")
	t.equal(SphereSim.classify({"concert": 0.45, "krasova": 0.26})["status"], "non_aligned", "0.25 and up but 0.15 or more apart is not contested")
	t.equal(SphereSim.classify({})["status"], "non_aligned", "no shares at all is non-aligned")


func _test_ardenia_starts_as_the_spec_says(t) -> void:
	var state := _state()
	t.equal(_shares(state, "ardenia"), {"concert": 0.30, "columbria": 0.10, "krasova": 0.30, "hanlin": 0.05}, "Ardenia's opening shares")
	t.equal(SphereSim.classify(_shares(state, "ardenia"))["status"], "contested", "and it starts contested")


func _test_clients_and_powers_at_the_start(t) -> void:
	var state := _state()
	for id in ["ulgar", "zelvany", "haravan"]:
		var seen := SphereSim.classify(_shares(state, id))
		t.equal([seen["status"], seen["sphere"]], ["aligned", "krasova"], "%s starts as Krasova's client" % id)
	t.truth(String(SphereSim.classify(_shares(state, "merova"))["sphere"]) != "krasova", "Merova is not")
	for power in SphereSim.POWERS:
		for id in SphereSim.MEMBERS[power]:
			t.truth(not state.foreign.influence.has(id), "%s is a power and holds no shares" % id)
	t.truth(state.foreign.influence.has("solheim"), "the wider Concert bloc's members are small states")


func _test_each_rule_moves_starting_shares(t) -> void:
	var state := _state()
	var merova: Country = state.world_country("merova")
	merova.agenda = {}
	var plain := SphereSim.starting_shares(state, merova)
	merova.agenda = {"ally": "krasova"}
	t.near(SphereSim.starting_shares(state, merova)["krasova"], plain["krasova"] + SphereSim.ALLY_SHARE, 1e-9, "an ally in a power adds its share")
	merova.agenda = {"rival": "krasova"}
	var hostile := SphereSim.starting_shares(state, merova)
	t.equal(hostile["krasova"], 0.0, "a rival power starts at nothing")
	t.near(hostile["concert"], plain["concert"] + SphereSim.ENEMY_OF_RIVAL_SHARE, 1e-9, "and the others gain a little")
	merova.agenda = {}
	merova.regime_type = "authoritarian"
	t.truth(SphereSim.starting_shares(state, merova)["krasova"] > plain["krasova"], "an autocracy leans further to Krasova")
	t.truth(SphereSim.starting_shares(state, merova)["concert"] < plain["concert"], "and less to the Concert")


func _test_shares_never_sum_past_one(t) -> void:
	var over := SphereSim._capped({"concert": 1.0, "krasova": 1.0})
	t.near(float(over["concert"]) + float(over["krasova"]), 1.0, 1e-9, "shares over one are scaled down")
	t.equal(SphereSim._capped({"concert": 0.2, "krasova": 0.1}), {"concert": 0.2, "krasova": 0.1}, "shares under one are left alone")
	var state := _state()
	for id in state.foreign.influence:
		var total := 0.0
		for p in SphereSim.POWERS:
			total += float(_shares(state, id)[p])
		t.truth(total <= 1.0 + 1e-9, "%s sums to at most one" % id)


func _test_seeding_happens_once(t) -> void:
	var state := _state()
	state.foreign.influence["merova"]["concert"] = 0.77
	ForeignSim.ensure(state)
	t.equal(state.foreign.influence["merova"]["concert"], 0.77, "ensure leaves existing influence alone")
	state.foreign.influence.clear()
	ForeignSim.ensure(state)
	t.truth(not state.foreign.influence.is_empty(), "and fills it when empty")


func _test_an_unchanged_world_holds_still(t) -> void:
	var state := _state()
	var before: Dictionary = state.foreign.influence.duplicate(true)
	SphereSim.monthly(state)
	for id in before:
		for p in SphereSim.POWERS:
			t.near(float(_shares(state, id)[p]), float(before[id][p]), 1e-9, "%s/%s holds when nothing has changed" % [id, p])


func _test_relations_pull_shares_both_ways(t) -> void:
	for direction in [1.0, -1.0]:
		var state := _state()
		var merova: Country = state.world_country("merova")
		var concert_before := float(_shares(state, "merova")["concert"])
		var krasova_before := float(_shares(state, "merova")["krasova"])
		for id in SphereSim.MEMBERS["concert"]:
			var rel: Country.BilateralRelation = merova.relations[id]
			rel.score = clampf(rel.score + 0.5 * direction, -1.0, 1.0)
		SphereSim.monthly(state)
		var moved := float(_shares(state, "merova")["concert"]) - concert_before
		t.truth(moved * direction > 0.0, "relations moved by %+.1f move the Concert's share the same way (%+.4f)" % [direction, moved])
		t.near(float(_shares(state, "merova")["krasova"]), krasova_before, 1e-9, "and leave Krasova's alone")


func _test_treaties_and_sanctions_pull_opposite_ways(t) -> void:
	var state := _state()
	var merova: Country = state.world_country("merova")
	var before := SphereSim.pull(state, merova, "krasova")
	(merova.relations["krasova"] as Country.BilateralRelation).treaties.append({"type": "trade"})
	var treaty := SphereSim.pull(state, merova, "krasova")
	t.near(treaty - before, SphereSim.TREATY_PULL["trade"], 1e-9, "a trade treaty adds its pull")
	(merova.relations["krasova"] as Country.BilateralRelation).sanctioned = true
	t.near(SphereSim.pull(state, merova, "krasova") - treaty, -SphereSim.SANCTION_PULL, 1e-9, "sanctions take it away")


func _test_the_governing_ideology_pulls_ardenia(t) -> void:
	var results := {}
	for social in [-1.0, 1.0]:
		var state := _state()
		var before := float(_shares(state, "ardenia")["krasova"])
		for faction in state.country.factions:
			if faction.id == state.ruling_faction_id:
				faction.ideology.social = social
		SphereSim.monthly(state)
		results[social] = float(_shares(state, "ardenia")["krasova"]) - before
	t.truth(float(results[-1.0]) > 0.0, "a nationalist government drifts towards Krasova (%+.4f)" % results[-1.0])
	t.truth(float(results[1.0]) < float(results[-1.0]), "a liberal one does not")


func _test_drift_stays_bounded_and_draws_nothing(t) -> void:
	var state := _state()
	var rng_before: Dictionary = state.rng.to_dict()
	for c in state.world:
		if c.relations.has("krasova"):
			(c.relations["krasova"] as Country.BilateralRelation).score = 1.0
	for _month in range(144):
		SphereSim.monthly(state)
	t.equal(state.rng.to_dict(), rng_before, "the drift draws no random numbers")
	for id in state.foreign.influence:
		var total := 0.0
		for p in SphereSim.POWERS:
			var share := float(_shares(state, id)[p])
			t.truth(share >= 0.0 and share <= 1.0, "%s/%s stays in range" % [id, p])
			total += share
		t.truth(total <= 1.0 + 1e-9, "%s still sums to at most one" % id)


static func _weight(state: GameState, c: Country) -> float:
	var stability := state.stability_value if c == state.country else c.stability
	return c.economy.gdp * (0.5 + 0.5 * stability)


static func _world_weight(state: GameState) -> float:
	var total := _weight(state, state.country)
	for c in state.world:
		total += _weight(state, c)
	return total


func _test_the_balance_counts_members_and_aligned_only(t) -> void:
	var state := _state()
	var start := SphereSim.balance(state)
	var total := 0.0
	for key in start:
		total += float(start[key])
	t.near(total, 1.0, 1e-9, "the balance adds up to the whole world")
	var merova: Country = state.world_country("merova")
	var share_of_world := _weight(state, merova) / _world_weight(state)
	t.equal(SphereSim.segment_of(state, "merova"), SphereSim.NON_ALIGNED, "Merova starts outside every sphere")
	state.foreign.influence["merova"] = {"concert": 0.7, "columbria": 0.1, "krasova": 0.1, "hanlin": 0.1}
	t.near(float(SphereSim.balance(state)["concert"]) - float(start["concert"]), share_of_world, 1e-9, "aligning it adds its whole weight to the Concert")
	state.foreign.influence["merova"] = {"concert": 0.35, "columbria": 0.0, "krasova": 0.3, "hanlin": 0.0}
	t.equal(SphereSim.segment_of(state, "merova"), SphereSim.NON_ALIGNED, "a contested country counts as non-aligned")
	t.near(float(SphereSim.balance(state)["concert"]), float(start["concert"]), 1e-9, "and adds nothing to a sphere")
	t.equal(SphereSim.segment_of(state, "brisca"), "concert", "a member is always its power's")


func _test_the_balance_reads_the_players_real_stability(t) -> void:
	var state := _state()
	var before := SphereSim.balance(state)
	state.country.stability = 0.0
	t.equal(SphereSim.balance(state), before, "the country object's own stability is ignored for the player")
	state.stability_value = 0.0
	t.truth(float(SphereSim.balance(state)["non_aligned"]) < float(before["non_aligned"]), "the live stability figure is the one used")


func _test_the_starting_balance_is_remembered(t) -> void:
	var state := _state()
	t.equal(state.foreign.balance_start, SphereSim.balance(state), "the opening balance is kept as the baseline")
	state.foreign.influence["merova"] = {"concert": 0.7, "columbria": 0.1, "krasova": 0.1, "hanlin": 0.1}
	t.truth(state.foreign.balance_start != SphereSim.balance(state), "and does not follow later changes")


func _test_a_power_moves_its_targets_share(t) -> void:
	var state := _state()
	var krasova: Country = state.world_country("krasova")
	var before := float(_shares(state, "merova")["krasova"])
	SphereSim.on_outcome(state, krasova, "merova", "courted")
	t.near(float(_shares(state, "merova")["krasova"]) - before, SphereSim.OUTCOME_SHIFT["courted"], 1e-9, "improving relations raises the power's share")
	before = float(_shares(state, "merova")["krasova"])
	SphereSim.on_outcome(state, krasova, "merova", "undermined")
	t.near(float(_shares(state, "merova")["krasova"]), before, 1e-9, "a power undermining a country keeps its own share")
	before = float(_shares(state, "merova")["krasova"])
	SphereSim.on_outcome(state, state.world_country("merova"), "krasova", "undermined")
	t.near(float(_shares(state, "merova")["krasova"]) - before, SphereSim.OUTCOME_SHIFT["undermined"], 1e-9, "a small state undermining a power does lower that power's share")
	before = float(_shares(state, "ardenia")["krasova"])
	SphereSim.on_outcome(state, krasova, "ardenia", "shelved")
	t.near(float(_shares(state, "ardenia")["krasova"]), before, 1e-9, "a shelved move changes nothing")


func _test_a_move_outlasts_the_monthly_easing(t) -> void:
	var state := _state()
	var before := float(_shares(state, "merova")["krasova"])
	SphereSim.on_outcome(state, state.world_country("krasova"), "merova", "trade_pact")
	for _month in range(24):
		SphereSim.monthly(state)
	t.near(float(_shares(state, "merova")["krasova"]) - before, SphereSim.OUTCOME_SHIFT["trade_pact"], 1e-6, "the gain is still there two years on")


func _test_who_moves_whom(t) -> void:
	var state := _state()
	var merova: Country = state.world_country("merova")
	var before := float(_shares(state, "merova")["hanlin"])
	SphereSim.on_outcome(state, merova, "hanlin", "courted")
	t.truth(float(_shares(state, "merova")["hanlin"]) > before, "a small state courting a power moves its own share")
	var snapshot: Dictionary = state.foreign.influence.duplicate(true)
	SphereSim.on_outcome(state, state.world_country("brisca"), "krasova", "undermined")
	t.equal(state.foreign.influence, snapshot, "two powers quarrelling moves no one")
	before = float(_shares(state, "merova")["krasova"])
	SphereSim.on_outcome(state, merova, "ulgar", "courted")
	t.near(float(_shares(state, "merova")["krasova"]) - before, SphereSim.OUTCOME_SHIFT["courted"] * SphereSim.SECOND_HAND, 1e-9, "dealing with an aligned small state moves you a little towards its power")
	before = float(_shares(state, "merova")["concert"])
	var krasova_before := float(_shares(state, "merova")["krasova"])
	SphereSim.on_outcome(state, merova, "beyta", "courted")
	t.near(float(_shares(state, "merova")["concert"]), before, 1e-9, "dealing with a non-aligned one moves nothing")
	t.near(float(_shares(state, "merova")["krasova"]), krasova_before, 1e-9, "on either side")


func _test_a_matured_plan_reaches_influence_without_touching_the_stream(t) -> void:
	var with := _state()
	var without := _state()
	without.foreign.influence.clear()
	without.foreign.influence_anchor.clear()
	for state in [with, without]:
		for i in state.world.size():
			if state.world[i].id == "temirsk":
				state.world[i].plan = {"objective": "court", "target": "hanlin", "matures_turn": state.turn, "last_acted_turn": -1, "foreshadowed": false}
				WorldSim.act(state, i)
	var start := SphereSim.starting_shares(with, with.world_country("temirsk"))
	t.truth(float(_shares(with, "temirsk")["hanlin"]) > float(start["hanlin"]), "Temirsk's matured move towards Hanlin raised Hanlin's share")
	t.equal(with.rng.to_dict(), without.rng.to_dict(), "influence draws nothing from the seeded stream")
	t.equal(with.world_country("temirsk").plan, without.world_country("temirsk").plan, "and the next plan is the same either way")


func _test_the_player_reads_improve_relations(t) -> void:
	var state := _state()
	var merova: Country = state.world_country("merova")
	merova.plan = {"objective": "court", "target": "veldoria"}
	var line := DiplomacyActions.plan_line(state, merova)
	t.truth(line.contains("improving relations with") and not line.contains("court"), "a plan reads as improving relations (%s)" % line)
	merova.plan = {"objective": "undermine", "target": "veldoria"}
	t.truth(not DiplomacyActions.plan_line(state, merova).contains("improving"), "other plans keep their own words")
	t.equal(DiplomacyActions.LABELS["improve_relations"], "Improve relations", "and the move has that name")


const FIXTURE := "res://tests/native/fixtures/saves/v1_government.json"


func _test_influence_round_trips(t) -> void:
	var state := _state()
	SphereSim.on_outcome(state, state.world_country("krasova"), "merova", "trade_pact")
	var back: GameState = GameState.from_dict(state.to_dict())
	t.equal(back.foreign.influence, state.foreign.influence, "shares survive a save")
	t.equal(back.foreign.influence_anchor, state.foreign.influence_anchor, "anchors survive a save")
	t.equal(back.foreign.balance_start, state.foreign.balance_start, "and so does the opening balance")
	SphereSim.monthly(back)
	SphereSim.monthly(state)
	t.equal(back.foreign.influence, state.foreign.influence, "and a loaded game carries on identically")


func _test_an_old_save_gains_influence_on_load(t) -> void:
	var on_disk: Variant = (JSON.parse_string(FileAccess.get_file_as_string(FIXTURE))["state"] as Dictionary).get("foreign")
	t.truth(not on_disk is Dictionary or (on_disk.get("influence", {}) as Dictionary).is_empty(), "it has no influence on disk")
	var result := SaveStore._load_file(FIXTURE)
	t.truth(result.get("ok", false), "the frozen version-1 save loads")
	var old: GameState = result["state"]
	# Review S10: an old file is completed once, by the loader, not when a desk first opens.
	t.truth(old.foreign.influence.has(old.country.id), "and gains it when it is read")
	var arrived := old.to_dict()
	ForeignSim.ensure(old)
	t.equal(old.to_dict(), arrived, "so opening it afterwards changes nothing")
	t.equal(old.foreign.balance_start.size(), SphereSim.POWERS.size() + 1, "with a baseline for every segment")
	t.truth(StateValidator.validate(old).is_empty(), "and it validates")


func _test_malformed_influence_is_refused(t) -> void:
	t.truth(ForeignState.from_dict({"influence": []}) == null, "influence that is not a table is refused")
	t.truth(ForeignState.from_dict({"influence": {"merova": 0.3}}) == null, "as is a row that is not a table")
	t.truth(ForeignState.from_dict({"influence": {}}) != null, "an empty one is fine")


func _test_the_validator_catches_bad_influence(t) -> void:
	var state := _state()
	var errors: Array[String] = []
	StateValidator._validate_influence(state, errors)
	t.equal(errors, [] as Array[String], "good influence passes")
	state.foreign.influence["merova"]["concert"] = 1.5
	StateValidator._validate_influence(state, errors)
	t.truth(not errors.is_empty(), "a share over one fails")
	state = _state()
	errors = []
	state.foreign.influence["brisca"] = state.foreign.influence["merova"].duplicate()
	StateValidator._validate_influence(state, errors)
	t.truth(errors.size() >= 1, "a power holding shares fails")
	state = _state()
	errors = []
	state.foreign.influence["nowhere"] = state.foreign.influence["merova"].duplicate()
	StateValidator._validate_influence(state, errors)
	t.truth(errors.size() >= 1, "an unknown country fails")
	state = _state()
	errors = []
	state.foreign.influence_anchor.erase("merova")
	StateValidator._validate_influence(state, errors)
	t.truth(errors.size() >= 1, "a country without an anchor fails")


const NativeGameScript = preload("res://scripts/native/native_game.gd")


func _test_the_read_model_describes_the_world(t) -> void:
	var state := _state()
	var model := SphereSim.read_model(state)
	t.equal((model["segments"] as Array).map(func(s): return s["id"]), ["concert", "columbria", "krasova", "hanlin", "non_aligned"], "five segments in a fixed order")
	var total := 0.0
	for s in model["segments"]:
		total += float(s["share"])
		t.equal(s["change"], 0.0, "%s has not moved yet" % s["id"])
	t.near(total, 1.0, 1e-9, "the bar adds up")
	t.equal([model["player"]["status"], model["player"]["sphere"], model["player"]["rival"]], ["contested", "concert", "krasova"], "Ardenia reads as contested between the Concert and Krasova")
	t.equal(model["countries"]["brisca"]["status"], "power", "a member reads as a power")
	t.equal(model["countries"]["ulgar"]["status"], "aligned", "a client reads as aligned")
	var krasova: Dictionary = (model["powers"] as Array).filter(func(p): return p["id"] == "krasova")[0]
	t.truth("Ulgar" in krasova["clients"] and "Ardenia" in krasova["contested"], "a power lists clients and contested countries")
	t.truth(not ("Krasova" in krasova["clients"]) and "Krasova" in krasova["members"], "its own state is a member, not a client")
	t.equal(krasova["player_share"], 0.30, "and its share of the player")


func _test_the_read_model_shows_movement(t) -> void:
	var state := _state()
	state.foreign.influence["merova"] = {"concert": 0.7, "columbria": 0.1, "krasova": 0.1, "hanlin": 0.1}
	var model := SphereSim.read_model(state)
	t.truth(float(model["segments"][0]["change"]) > 0.0, "the Concert shows a gain")
	t.truth(float(model["segments"][4]["change"]) < 0.0, "the non-aligned show the loss")


func _test_an_unseeded_state_reads_empty(t) -> void:
	var state := _state()
	state.foreign.influence.clear()
	t.equal(SphereSim.read_model(state)["segments"], [], "no influence, no bar, no crash")


func _test_the_snapshot_carries_spheres(t) -> void:
	var state := _state()
	BudgetSim.ensure_budget_state(state)
	var snap: Dictionary = NativeGameScript._build_snapshot(state)
	t.equal(snap["spheres"]["player"]["status"], "contested", "the snapshot has the spheres section")


func _test_every_segment_has_a_colour(t) -> void:
	for id in SphereSim.NAMES:
		t.truth(MapModes.SPHERE_COLOURS.has(id), "%s has a colour" % id)
	var seen := {}
	for id in MapModes.SPHERE_COLOURS:
		seen[MapModes.SPHERE_COLOURS[id]] = true
	t.equal(seen.size(), MapModes.SPHERE_COLOURS.size(), "and no two share one")


func _test_the_regional_bar_covers_the_neighbourhood_only(t) -> void:
	var state := _state()
	var near := SphereSim.neighbourhood(state)
	t.truth("ardenia" in near and "krasova" in near and "veldoria" in near and "merova" in near, "the neighbourhood names them")
	t.truth(not ("beyta" in near), "Beyta is outside it")
	t.truth("ozmara" in near, "a country that names Ardenia as a neighbour is inside, though Ardenia does not list it")
	t.truth(not ("hanlin" in near), "Hanlin borders Krasova but a great power's own country is left out")
	var without_hanlin_gdp := SphereSim.regional_balance(state)
	state.world_country("hanlin").economy.gdp *= 3.0
	t.equal(SphereSim.regional_balance(state), without_hanlin_gdp, "so Hanlin's own economy does not move the regional bar")
	state.foreign.influence["temirsk"] = {"concert": 0.1, "columbria": 0.1, "krasova": 0.1, "hanlin": 0.7}
	t.truth(float(SphereSim.regional_balance(state)["hanlin"]) > float(without_hanlin_gdp["hanlin"]), "while a neighbour aligned to Hanlin counts for it")
	state.foreign.influence["temirsk"] = SphereSim.starting_shares(state, state.world_country("temirsk"))
	var start := SphereSim.regional_balance(state)
	var total := 0.0
	for key in start:
		total += float(start[key])
	t.near(total, 1.0, 1e-9, "the regional bar adds up to the whole neighbourhood")
	t.truth(float(start["krasova"]) > float(SphereSim.balance(state)["krasova"]), "Krasova weighs more here than in the world")
	var world_start := SphereSim.balance(state)
	state.foreign.influence["beyta"] = {"concert": 0.7, "columbria": 0.1, "krasova": 0.1, "hanlin": 0.1}
	t.equal(SphereSim.regional_balance(state), start, "a country outside the neighbourhood changing sphere leaves the regional bar alone")
	t.truth(SphereSim.balance(state) != world_start, "though the world bar moves")
	state.foreign.influence["merova"] = {"concert": 0.7, "columbria": 0.1, "krasova": 0.1, "hanlin": 0.1}
	t.truth(float(SphereSim.regional_balance(state)["concert"]) > float(start["concert"]), "one inside it moves the regional bar")


func _test_the_snapshot_carries_the_regional_bar(t) -> void:
	var model := SphereSim.read_model(_state())
	var rows: Array = model["regional_balance"]
	t.equal(rows.map(func(r): return r["id"]), ["concert", "columbria", "krasova", "hanlin", "non_aligned"], "the regional bar has the same five segments")
	var total := 0.0
	for r in rows:
		total += float(r["share"])
	t.near(total, 1.0, 1e-9, "and adds up")
	var state := _state()
	state.foreign.influence.clear()
	t.equal(SphereSim.read_model(state)["regional_balance"], [], "an unseeded state has none")


func _initialize() -> void:
	var t = TestSupportScript.new()
	_test_classification_has_three_outcomes(t)
	_test_ardenia_starts_as_the_spec_says(t)
	_test_clients_and_powers_at_the_start(t)
	_test_each_rule_moves_starting_shares(t)
	_test_shares_never_sum_past_one(t)
	_test_seeding_happens_once(t)
	_test_an_unchanged_world_holds_still(t)
	_test_relations_pull_shares_both_ways(t)
	_test_treaties_and_sanctions_pull_opposite_ways(t)
	_test_the_governing_ideology_pulls_ardenia(t)
	_test_drift_stays_bounded_and_draws_nothing(t)
	_test_the_balance_counts_members_and_aligned_only(t)
	_test_the_balance_reads_the_players_real_stability(t)
	_test_the_starting_balance_is_remembered(t)
	_test_a_power_moves_its_targets_share(t)
	_test_a_move_outlasts_the_monthly_easing(t)
	_test_who_moves_whom(t)
	_test_a_matured_plan_reaches_influence_without_touching_the_stream(t)
	_test_the_player_reads_improve_relations(t)
	_test_influence_round_trips(t)
	_test_an_old_save_gains_influence_on_load(t)
	_test_malformed_influence_is_refused(t)
	_test_the_validator_catches_bad_influence(t)
	_test_the_read_model_describes_the_world(t)
	_test_the_read_model_shows_movement(t)
	_test_an_unseeded_state_reads_empty(t)
	_test_the_snapshot_carries_spheres(t)
	_test_every_segment_has_a_colour(t)
	_test_the_regional_bar_covers_the_neighbourhood_only(t)
	_test_the_snapshot_carries_the_regional_bar(t)
	quit(t.finish())
