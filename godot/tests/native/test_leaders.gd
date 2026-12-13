extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const NativeGameScript = preload("res://scripts/native/native_game.gd")
const FIXTURE := "res://tests/native/fixtures/saves/v1_government.json"


static func _state(seed: int = 424242) -> GameState:
	var state: GameState = GameFactory.new_campaign(ContentRepository.load_all(), {
		"country_id": "ardenia", "background_id": "none", "difficulty_id": "normal",
		"opening_role": "government", "seed": seed})
	state.rng = SimRng.from_seed(seed)
	BudgetSim.ensure_budget_state(state)
	ForeignSim.ensure(state)
	return state


static func _score(state: GameState, id: String, value: float) -> void:
	(state.country.relations[id] as Country.BilateralRelation).score = value
	(state.world_country(id).relations[state.country.id] as Country.BilateralRelation).score = value


func _test_the_catalogue_covers_every_country(t) -> void:
	var state := _state()
	var bad: Array[String] = []
	for c in state.world:
		var row: Dictionary = LeaderSim.catalog().get(c.id, {})
		if not (String(row.get("gender", "")) in ["f", "m"]) or not (String(row.get("stance", "")) in LeaderSim.STANCES):
			bad.append(c.id)
			continue
		for person in row.get("successors", []):
			if String(person[0]) == c.leader_name or not (String(person[1]) in ["f", "m"]) or not (String(person[2]) in LeaderSim.STANCES):
				bad.append(c.id)
		if (row.get("successors", []) as Array).size() != 3:
			bad.append(c.id)
	t.equal(bad, [] as Array[String], "every world country has a gender, a stance and three real successors")
	for stance in LeaderSim.STANCES:
		for key in ["improve", "pressure", "sanction", "destabilise", "guarantee", "condemned", "sanctioned", "betrayed", "summit", "signed", "lent", "guaranteed"]:
			t.truth(not (LeaderSim.statements().get("%s_%s" % [key, stance], []) as Array).is_empty(), "%s has a %s line" % [stance, key])


func _test_seats_at_the_start(t) -> void:
	var state := _state()
	var leaders := state.foreign.leaders
	for seat in LeaderSim.FIXED_SEATS:
		t.truth(leaders.has(seat) and not bool(leaders[seat]["rotating"]), "%s is a fixed seat" % seat)
	var rotating: Array = leaders.values().filter(func(r: Dictionary) -> bool: return bool(r["rotating"]))
	t.truth(rotating.size() <= LeaderSim.ROTATING_SEATS, "at most three rotating seats (%d)" % rotating.size())
	t.equal(leaders["concert"]["country_id"], "aldermark", "the Concert's first president is Aldermark's")
	t.equal(leaders["veldoria"]["gender"], "f", "Katarina Ruys is a woman")
	t.equal(leaders["krasova"]["gender"], "m", "Chairman Valen is a man")


func _test_stance_want_and_trust(t) -> void:
	var state := _state()
	var valen: Dictionary = state.foreign.leaders["krasova"]
	t.equal([valen["stance"], valen["want"]], ["hawk", "territory"], "Krasova's hawk wants territory")
	t.equal(state.foreign.leaders["hanlin"]["want"], "trade", "Hanlin wants trade")
	t.equal(state.foreign.leaders["concert"]["want"], "alignment", "the Concert wants alignment")
	_score(state, "merova", 0.5)
	var warm := LeaderSim.starting_trust(state, "merova", "pragmatist")
	_score(state, "merova", -0.5)
	var cold := LeaderSim.starting_trust(state, "merova", "pragmatist")
	t.truth(warm > cold, "a warmer relation starts more trusting")
	t.truth(LeaderSim.starting_trust(state, "merova", "dove") > cold and LeaderSim.starting_trust(state, "merova", "hawk") < cold, "doves trust more, hawks less")


func _test_the_concert_speaks_with_one_seat(t) -> void:
	var state := _state()
	for id in SphereSim.MEMBERS["concert"]:
		t.equal(LeaderSim.for_country(state, String(id))["seat"], "concert", "%s answers through the Concert's seat" % id)
	t.equal(LeaderSim.for_country(state, "krasova")["seat"], "krasova", "a fixed seat answers for itself")
	t.truth(LeaderSim.for_country(state, "no_such_place").is_empty(), "nobody answers for an unknown country")


func _test_rotating_seats_follow_involvement(t) -> void:
	var state := _state()
	var keep := ""
	for c in state.world:
		if not (c.id in SphereSim.MEMBERS["concert"]) and not (c.id in LeaderSim.FIXED_SEATS):
			(state.country.relations[c.id] as Country.BilateralRelation).score = 0.0
			(state.country.relations[c.id] as Country.BilateralRelation).trade_volume = 0.0
			(state.country.relations[c.id] as Country.BilateralRelation).treaties = []
			keep = c.id
	(state.country.relations[keep] as Country.BilateralRelation).score = 0.9
	LeaderSim.refresh_rotating(state)
	t.truth(state.foreign.leaders.has(keep), "the country most involved takes a seat")
	state.foreign.leaders[keep]["trust"] = 0.77
	LeaderSim.refresh_rotating(state)
	t.near(float(state.foreign.leaders[keep]["trust"]), 0.77, 1e-9, "a leader who stays keeps their trust")
	(state.country.relations[keep] as Country.BilateralRelation).score = 0.0
	LeaderSim.refresh_rotating(state)
	t.truth(not state.foreign.leaders.has(keep), "and loses the seat when no longer involved")


func _test_trust_and_memory(t) -> void:
	var state := _state()
	var leader: Dictionary = state.foreign.leaders["merova"]
	leader["trust"] = 0.5
	for i in range(LeaderSim.MEMORY_KEPT + 3):
		LeaderSim.adjust(state, leader, 0.01, "note %d" % i)
	t.near(float(leader["trust"]), 0.5 + 0.01 * (LeaderSim.MEMORY_KEPT + 3), 1e-9, "trust moves by each delta")
	t.equal((leader["memory"] as Array).size(), LeaderSim.MEMORY_KEPT, "memory is bounded")
	t.equal(leader["memory"][-1]["note"], "note %d" % (LeaderSim.MEMORY_KEPT + 2), "and keeps the newest")
	LeaderSim.adjust(state, leader, 5.0, "x")
	t.equal(float(leader["trust"]), 1.0, "trust stops at 1")
	LeaderSim.adjust(state, leader, -9.0, "x")
	t.equal(float(leader["trust"]), 0.0, "and at 0")


func _test_a_judgement_lands_on_rivals_too(t) -> void:
	var state := _state()
	var valen: Dictionary = state.foreign.leaders["krasova"]
	var president: Dictionary = state.foreign.leaders["concert"]
	var veldoria: Dictionary = state.foreign.leaders["veldoria"]
	(state.world_country("krasova").relations["aldermark"] as Country.BilateralRelation).score = -0.8
	(state.world_country("krasova").relations["veldoria"] as Country.BilateralRelation).score = 0.2
	var before := [float(valen["trust"]), float(president["trust"]), float(veldoria["trust"])]
	LeaderSim.judge(state, "krasova", 0.1, "test")
	t.near(float(valen["trust"]), before[0] + 0.1, 1e-9, "the leader judged moves")
	t.near(float(president["trust"]), before[1] - 0.1 * LeaderSim.RIVAL_SHARE, 1e-9, "a rival moves the other way")
	t.near(float(veldoria["trust"]), before[2], 1e-9, "someone who is not a rival does not move")


func _test_roll_is_local_and_repeatable(t) -> void:
	var state := _state()
	var rng_before := state.rng.to_dict()
	var a := LeaderSim.roll(state, "x")
	t.equal(LeaderSim.roll(state, "x"), a, "the same turn and salt give the same roll")
	t.truth(LeaderSim.roll(state, "y") != a, "another salt gives another")
	state.turn += 1
	t.truth(LeaderSim.roll(state, "x") != a, "another month gives another")
	t.equal(state.rng.to_dict(), rng_before, "and the game's stream is not touched")
	t.truth(_state(7).foreign.world_seed != _state(424242).foreign.world_seed, "each seed has its own world")


func _test_persistence(t) -> void:
	var state := _state()
	LeaderSim.adjust(state, state.foreign.leaders["hanlin"], 0.02, "kept")
	state.foreign.world_moves.append({"id": "x", "turn": 3, "day_index": 90, "large": true, "text": "t", "line": ""})
	state.foreign.offers["merova"] = {"concert": 1.5}
	state.foreign.approach_last_turn = 4
	# Through real JSON, where every number comes back a float.
	var wire: Variant = JSON.parse_string(JSON.stringify(state.foreign.to_dict(), "", true, true))
	var back := ForeignState.from_dict(wire)
	t.equal(back.leaders, state.foreign.leaders, "leaders, trust and memory survive a save")
	t.equal(back.world_moves, state.foreign.world_moves, "moves survive")
	t.equal(back.offers, state.foreign.offers, "offers survive")
	t.equal([back.world_seed, back.approach_last_turn], [state.foreign.world_seed, 4], "and so do the seed and the last approach")
	var bad: Dictionary = state.foreign.to_dict()
	bad["leaders"] = {"krasova": "nonsense"}
	t.truth(ForeignState.from_dict(bad) == null, "a malformed leader is refused")


func _test_an_old_save_gains_leaders(t) -> void:
	var on_disk: Variant = (JSON.parse_string(FileAccess.get_file_as_string(FIXTURE))["state"] as Dictionary).get("foreign")
	t.truth(not on_disk is Dictionary or (on_disk.get("leaders", {}) as Dictionary).is_empty(), "it has no leaders on disk")
	var result := SaveStore._load_file(FIXTURE)
	t.truth(result.get("ok", false), "the frozen save loads")
	var old: GameState = result["state"]
	# Review S10: an old file is completed once, by the loader, not when a desk first opens.
	t.equal(old.foreign.leaders["krasova"]["country_id"], "krasova", "and gains them when it is read")
	var arrived := old.to_dict()
	ForeignSim.ensure(old)
	t.equal(old.to_dict(), arrived, "so opening it afterwards changes nothing")
	t.truth(StateValidator.validate(old).is_empty(), "and validates")


func _test_validator(t) -> void:
	var state := _state()
	t.truth(StateValidator.validate(state).is_empty(), "a fresh campaign is valid")
	var cases := {"trust": 1.5, "stance": "bored", "want": "cake", "gender": "x", "country_id": "nowhere"}
	for field in cases:
		var broken := _state()
		broken.foreign.leaders["hanlin"][field] = cases[field]
		t.truth(not StateValidator.validate(broken).is_empty(), "a leader with a bad %s is refused" % field)
	var crowded := _state()
	for id in ["azhara", "beyta", "borynia", "drevnia"]:
		crowded.foreign.leaders[id] = (crowded.foreign.leaders["hanlin"] as Dictionary).merged({"country_id": id, "rotating": true}, true)
	t.truth(not StateValidator.validate(crowded).is_empty(), "more than three rotating seats are refused")


func _test_snapshot_row(t) -> void:
	var rows: Array = NativeGameScript._build_snapshot(_state())["leaders"]
	t.equal(String(rows[0]["seat"]), "concert", "fixed seats come first, in order")
	var keys: Array = rows[0].keys()
	keys.sort()
	t.equal(keys, ["country_id", "country_name", "gender", "id", "memory", "name", "portrait_seed", "rotating", "seat", "sphere", "stance", "trust", "want"], "the row is the contract")
	t.equal(String(rows[2]["sphere"]), "krasova", "a power's leader carries its sphere")


## A turn on which `c` votes. `term` odd holds a sitting leader, even ends their second term.
static func _vote_turn(c: Country, term: int) -> int:
	return LeaderSim.ELECTION_MONTHS * term - absi(c.id.hash()) % LeaderSim.ELECTION_MONTHS


func _test_who_loses_an_election(t) -> void:
	var state := _state()
	var merova := state.world_country("merova")
	merova.stability = 0.9
	state.turn = _vote_turn(merova, 1)
	t.truth(not LeaderSim._election_lost(state, merova), "a stable first term holds")
	state.turn += 1
	merova.stability = 0.1
	t.truth(not LeaderSim._election_lost(state, merova), "no vote this month, however unstable")
	state.turn -= 1
	t.truth(LeaderSim._election_lost(state, merova), "an unstable government loses")
	merova.stability = 0.9
	state.turn = _vote_turn(merova, 2)
	t.truth(LeaderSim._election_lost(state, merova), "a second term ends even when stable")
	var marisca := state.world_country("marisca")
	state.turn = _vote_turn(marisca, 2)
	marisca.stability = 0.6
	t.truth(not LeaderSim._election_lost(state, marisca), "a hybrid regime holds its votes")
	marisca.stability = LeaderSim.HYBRID_LOSES_BELOW - 0.01
	t.truth(LeaderSim._election_lost(state, marisca), "unless it is failing")
	var krasova := state.world_country("krasova")
	state.turn = _vote_turn(krasova, 2)
	krasova.stability = 0.01
	t.truth(not LeaderSim._election_lost(state, krasova), "an autocracy holds no election to lose")


func _test_a_change_of_leader_is_news_and_resets_the_seat(t) -> void:
	var state := _state()
	var merova := state.world_country("merova")
	var seat: Dictionary = state.foreign.leaders["merova"]
	seat["trust"] = 0.95
	var old_name := merova.leader_name
	var notes: Array[String] = []
	state.turn = 20
	LeaderSim.take_over(state, merova, "election", notes)
	t.truth(merova.leader_name != old_name, "the country has a new leader")
	var fresh: Dictionary = state.foreign.leaders["merova"]
	t.equal(fresh["name"], merova.leader_name, "the seat follows")
	t.equal(int(fresh["since_turn"]), 20, "from this month")
	t.near(float(fresh["trust"]), LeaderSim.starting_trust(state, "merova", String(fresh["stance"])), 1e-9, "trust starts from stance and relation, not the old leader's")
	t.equal((fresh["memory"] as Array).size(), 0, "and remembers nothing")
	t.equal(notes.size(), 1, "the news says so")
	t.truth(notes[0].contains("Merova") and notes[0].contains(merova.leader_name), "naming the country and the new leader")
	t.equal(state.monthly_news[-1]["key"], "leader_election", "and it is on the news record")
	var unseated := state.world_country("azhara")
	state.foreign.leaders.erase("azhara")
	var quiet: Array[String] = []
	LeaderSim.take_over(state, unseated, "death", quiet)
	t.truth(not state.foreign.leaders.has("azhara"), "a country with no seat gets none")
	t.equal(quiet.size(), 1, "but its news is still news")


func _test_a_coup(t) -> void:
	var state := _state()
	var marisca := state.world_country("marisca")
	marisca.stability = 0.2
	marisca.civil_war_risk = 0.0
	t.truth(ForeignArcs._fragile(marisca), "sanity: a fragile state")
	var name := marisca.leader_name
	var notes: Array[String] = []
	LeaderSim.coup(state, marisca, notes)
	t.equal(marisca.regime_type, ForeignArcs.COUP_REGIME, "the army takes over")
	t.truth(marisca.stability >= ForeignArcs.COUP_ORDER, "and imposes order")
	t.truth(marisca.leader_name != name, "with a new leader")
	t.truth(not ForeignArcs._fragile(marisca), "and there is no second coup")
	var answered := _state()
	var other := answered.world_country("marisca")
	other.stability = 0.2
	other.civil_war_risk = 0.0
	var before := other.leader_name
	ForeignArcs._coup(answered, "marisca")
	t.truth(other.leader_name != before, "the neighbour_coup situation uses the same coup")


func _test_the_presidency_passes_every_second_january(t) -> void:
	var state := _state()
	state.month = 1
	state.year = 1995
	LeaderSim._pass_presidency(state, [] as Array[String])
	t.equal(state.foreign.leaders["concert"]["country_id"], "aldermark", "an odd year keeps it")
	state.year = 1996
	var notes: Array[String] = []
	LeaderSim._pass_presidency(state, notes)
	t.equal(state.foreign.leaders["concert"]["country_id"], "valcourt", "an even year passes it on")
	t.equal(notes.size(), 1, "and says so")


func _test_trust_eases_towards_where_it_rests(t) -> void:
	var state := _state()
	var leader: Dictionary = state.foreign.leaders["merova"]
	var rest := LeaderSim.starting_trust(state, "merova", String(leader["stance"]))
	leader["trust"] = rest + 0.2
	LeaderSim._ease_trust(state)
	t.near(float(leader["trust"]), rest + 0.2 - 0.2 * LeaderSim.TRUST_EASE, 1e-9, "high trust fades")
	leader["trust"] = rest - 0.2
	LeaderSim._ease_trust(state)
	t.near(float(leader["trust"]), rest - 0.2 + 0.2 * LeaderSim.TRUST_EASE, 1e-9, "low trust recovers")


func _test_a_decade_of_turnover(t) -> void:
	var state := _state()
	var rng_before := state.rng.to_dict()
	var changed := 0
	for turn in range(1, 145):
		state.turn = turn
		state.month = 1 + (turn - 1) % 12
		state.year = 1993 + (turn - 1) / 12
		changed += LeaderSim.monthly(state).size()
	t.truth(changed >= 10 and changed <= 120, "leaders change, but not constantly (%d)" % changed)
	t.equal(state.rng.to_dict(), rng_before, "and the game's stream is untouched")
	t.equal(Array(StateValidator.validate(state)).filter(func(e: String) -> bool: return e.contains("leader")), [], "and the leader seats stay valid")


func _initialize() -> void:
	var t = TestSupportScript.new()
	_test_the_catalogue_covers_every_country(t)
	_test_seats_at_the_start(t)
	_test_stance_want_and_trust(t)
	_test_the_concert_speaks_with_one_seat(t)
	_test_rotating_seats_follow_involvement(t)
	_test_trust_and_memory(t)
	_test_a_judgement_lands_on_rivals_too(t)
	_test_roll_is_local_and_repeatable(t)
	_test_persistence(t)
	_test_an_old_save_gains_leaders(t)
	_test_validator(t)
	_test_snapshot_row(t)
	_test_who_loses_an_election(t)
	_test_a_change_of_leader_is_news_and_resets_the_seat(t)
	_test_a_coup(t)
	_test_the_presidency_passes_every_second_january(t)
	_test_trust_eases_towards_where_it_rests(t)
	_test_a_decade_of_turnover(t)
	quit(t.finish())
