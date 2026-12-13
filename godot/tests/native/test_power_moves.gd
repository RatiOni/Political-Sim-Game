extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const NativeGameScript = preload("res://scripts/native/native_game.gd")
const Leaders = preload("res://tests/native/test_leaders.gd")


static func _set_score(state: GameState, a: Country, b: Country, score: float) -> void:
	(a.relations[b.id] as Country.BilateralRelation).score = score
	(b.relations[a.id] as Country.BilateralRelation).score = score


static func _hostile_row(power: String, target: String, turn: int) -> Dictionary:
	return {"id": "x", "turn": turn, "day_index": 0, "power": power, "verb": "pressure", "target": target, "text": "", "line": "", "large": false}


func _test_what_matters_to_a_power(t) -> void:
	var state := Leaders._state()
	var contested := state.world_country("marisca")
	var theirs := state.world_country("ulgar")
	t.truth(PowerSim.importance(state, "concert", contested) > PowerSim.importance(state, "concert", theirs), "a contested state matters more than a rival's client")
	var calm := PowerSim.importance(state, "krasova", theirs)
	state.foreign.world_moves.append(_hostile_row("concert", "ulgar", state.turn))
	t.near(PowerSim.importance(state, "krasova", theirs), calm + PowerSim.HELD_WEIGHT, 1e-9, "a client under threat matters more")
	var before := PowerSim.importance(state, "concert", contested)
	state.foreign.world_moves.append(_hostile_row("concert", "marisca", state.turn))
	t.near(PowerSim.importance(state, "concert", contested), before - PowerSim.RECENCY_PENALTY, 1e-9, "a target just worked on matters less")
	state.foreign.world_moves.clear()
	state.turn += PowerSim.RECENT_MONTHS
	state.foreign.world_moves.append(_hostile_row("concert", "marisca", 0))
	t.near(PowerSim.importance(state, "concert", contested), before, 1e-9, "until the move is old")


func _test_no_player_bonus_after_a_recent_move(t) -> void:
	var state := Leaders._state()
	var me := state.country
	var plain := PowerSim.importance(state, "krasova", me)
	state.foreign.world_moves.append(_hostile_row("krasova", me.id, state.turn))
	t.near(PowerSim.importance(state, "krasova", me), plain - PowerSim.PLAYER_WEIGHT - PowerSim.RECENCY_PENALTY, 1e-9, "a recent move on Ardenia drops the player bonus")
	state.foreign.world_moves.clear()
	t.near(PowerSim.importance(state, "krasova", me), plain, 1e-9, "without one the bonus is back")


func _test_targets_move_around(t) -> void:
	var state := Leaders._state()
	var seen := {}
	for turn in range(2, 26):
		state.turn = turn
		var moved := PowerSim.act(state, "krasova")
		t.truth(moved.has("lines"), "a move reports its lines")
	for row in state.foreign.world_moves:
		seen[row["target"]] = int(seen.get(row["target"], 0)) + 1
	t.truth(seen.has("ardenia"), "Krasova works on Ardenia")
	t.truth(seen.size() >= 3, "and on others (%s)" % str(seen))
	t.truth(int(seen["ardenia"]) < 24, "not only Ardenia")


func _test_the_verb_follows_the_agenda(t) -> void:
	var state := Leaders._state()
	var marisca := state.world_country("marisca")
	_lean(state, "marisca", {})  # no power holds it: the ladder below is the relation alone
	var leaders := state.foreign.leaders
	var aldermark := PowerSim.lead_of(state, "concert")
	var krasova := PowerSim.lead_of(state, "krasova")
	leaders["concert"]["stance"] = "pragmatist"
	_set_score(state, aldermark, marisca, 0.3)
	t.equal(PowerSim.verb_for(state, "concert", marisca), "improve", "warm: Improve relations")
	_set_score(state, aldermark, marisca, -0.2)
	t.equal(PowerSim.verb_for(state, "concert", marisca), "pressure", "cool: pressure")
	leaders["concert"]["stance"] = "dove"
	t.equal(PowerSim.verb_for(state, "concert", marisca), "improve", "a dove holds off at the same warmth")
	leaders["concert"]["stance"] = "pragmatist"
	_set_score(state, aldermark, marisca, -0.6)
	t.equal(PowerSim.verb_for(state, "concert", marisca), "destabilise", "cold: conditions on aid")
	_set_score(state, aldermark, marisca, -0.9)
	t.equal(PowerSim.verb_for(state, "concert", marisca), "sanction", "colder still: sanctions")
	(aldermark.relations[marisca.id] as Country.BilateralRelation).sanctioned = true
	t.equal(PowerSim.verb_for(state, "concert", marisca), "destabilise", "not sanctions twice")
	leaders["krasova"]["stance"] = "pragmatist"
	_set_score(state, krasova, marisca, -0.35)
	t.equal(PowerSim.verb_for(state, "krasova", marisca), "destabilise", "Krasova reaches for destabilising first")
	_set_score(state, state.world_country("hanlin"), marisca, -0.9)
	t.equal(PowerSim.verb_for(state, "hanlin", marisca), "improve", "Hanlin only buys")


func _test_a_guarantee_goes_to_a_client_under_threat(t) -> void:
	var state := Leaders._state()
	var ulgar := state.world_country("ulgar")
	var lead := PowerSim.lead_of(state, "krasova")
	_set_score(state, lead, ulgar, 0.5)
	t.equal(PowerSim.verb_for(state, "krasova", ulgar), "improve", "no threat, no guarantee")
	state.foreign.world_moves.append(_hostile_row("concert", "ulgar", state.turn))
	t.equal(PowerSim.verb_for(state, "krasova", ulgar), "guarantee", "under threat, a guarantee")
	PowerSim._apply(state, "krasova", lead, ulgar, "guarantee")
	t.truth(WorldSim._has_treaty(lead, ulgar, "defense") and WorldSim._has_treaty(ulgar, lead, "defense"), "a defence treaty on both sides")
	t.equal(PowerSim.verb_for(state, "krasova", ulgar), "improve", "and only once")
	state.foreign.influence["ardenia"] = {"concert": 0.8, "columbria": 0.05, "krasova": 0.05, "hanlin": 0.05}
	state.foreign.world_moves.append(_hostile_row("krasova", "ardenia", state.turn))
	_set_score(state, PowerSim.lead_of(state, "concert"), state.country, 0.5)
	t.equal(PowerSim.verb_for(state, "concert", state.country), "improve", "no power guarantees Ardenia in this slice")


func _test_moves_move_influence(t) -> void:
	var state := Leaders._state()
	var marisca := state.world_country("marisca")
	var lead := PowerSim.lead_of(state, "concert")
	var f := state.foreign
	var share := func(p: String) -> float: return float(f.influence["marisca"][p])
	var a0 := float(f.influence_anchor["marisca"]["concert"]["share"])
	var s0: float = share.call("concert")
	var r0 := (lead.relations["marisca"] as Country.BilateralRelation).score
	PowerSim._apply(state, "concert", lead, marisca, "improve")
	t.truth(share.call("concert") > s0, "Improve relations raises the mover's share")
	t.near(float(f.influence_anchor["marisca"]["concert"]["share"]), a0 + PowerSim.IMPROVE_SHIFT, 1e-9, "for good: the anchor moves with it")
	t.truth((lead.relations["marisca"] as Country.BilateralRelation).score > r0, "and warms the relation")
	t.truth(float(f.offers["marisca"]["concert"]) > 0.0, "and goes on the ledger as an offer")
	var rival := PowerSim._top_rival(state, "concert", marisca)
	var own_before: float = share.call("concert")
	var rival_before: float = share.call(rival)
	PowerSim._apply(state, "concert", lead, marisca, "pressure")
	t.truth(share.call(rival) < rival_before, "pressure cuts the rival's share")
	t.near(share.call("concert"), own_before, 0.02, "and does not cost the mover its hold")
	t.truth(float(f.offers["marisca"]["concert"]) < PowerSim.OFFER, "and goes on the ledger as a threat")


func _test_sanctions_differ_for_ardenia(t) -> void:
	var state := Leaders._state()
	var marisca := state.world_country("marisca")
	PowerSim._apply(state, "concert", PowerSim.lead_of(state, "concert"), marisca, "sanction")
	for id in SphereSim.MEMBERS["concert"]:
		var member := state.world_country(String(id))
		t.truth((member.relations["marisca"] as Country.BilateralRelation).sanctioned, "%s joins the sanctions" % id)
		t.truth((marisca.relations[String(id)] as Country.BilateralRelation).sanctioned, "seen from both sides")
	var krasova := PowerSim.lead_of(state, "krasova")
	t.truth(not (krasova.relations["marisca"] as Country.BilateralRelation).sanctioned, "other powers do not")
	var modifiers := state.modifiers.size()
	PowerSim._apply(state, "krasova", krasova, state.country, "sanction")
	t.truth(not (state.country.relations["krasova"] as Country.BilateralRelation).sanctioned, "Ardenia's own flag means Ardenia imposed it, so it stays off")
	t.equal(state.modifiers.size(), modifiers + 1, "a sanction on Ardenia is a lasting penalty")
	t.truth(PowerSim._sanctioning(state, "krasova", krasova, state.country), "and counts as a sanction")
	t.equal(PowerSim.verb_for(state, "krasova", state.country) == "sanction", false, "so it is not imposed twice")


func _test_destabilising(t) -> void:
	var state := Leaders._state()
	var marisca := state.world_country("marisca")
	marisca.stability = 0.6
	PowerSim._apply(state, "krasova", PowerSim.lead_of(state, "krasova"), marisca, "destabilise")
	t.near(marisca.stability, 0.6 - PowerSim.UNSETTLE, 1e-9, "a small state is shaken")
	marisca.stability = PowerSim.UNSETTLE_FLOOR
	PowerSim._apply(state, "krasova", PowerSim.lead_of(state, "krasova"), marisca, "destabilise")
	t.near(marisca.stability, PowerSim.UNSETTLE_FLOOR, 1e-9, "but not past the floor")
	var before := state.insurgency_pressure
	PowerSim._apply(state, "krasova", PowerSim.lead_of(state, "krasova"), state.country, "destabilise")
	t.truth(state.insurgency_pressure > before, "Krasova funds Ardenia's separatists")
	var held := state.insurgency_pressure
	PowerSim._apply(state, "concert", PowerSim.lead_of(state, "concert"), state.country, "destabilise")
	t.near(state.insurgency_pressure, held, 1e-9, "the Concert's version is conditions on aid")


func _test_a_second_move_only_counters(t) -> void:
	var state := Leaders._state()
	var other := state.world_country("hanlin")
	t.truth(PowerSim._counter_target(state, "concert", other) == null, "nothing to counter, no second move")
	state.foreign.world_moves.append(_hostile_row("krasova", "marisca", state.turn))
	t.equal(PowerSim._counter_target(state, "concert", other).id, "marisca", "a rival's hostile move in a state it holds is countered")
	t.truth(PowerSim._counter_target(state, "krasova", other) == null, "not its own move")
	t.truth(PowerSim._counter_target(state, "concert", state.world_country("marisca")) == null, "not the target it already moved on")
	state.foreign.influence["marisca"]["concert"] = PowerSim.COUNTER_MIN_SHARE - 0.01
	t.truth(PowerSim._counter_target(state, "concert", other) == null, "not where it holds too little")
	state.foreign.influence["marisca"]["concert"] = 0.5
	state.foreign.world_moves[-1]["turn"] = state.turn - 1
	t.truth(PowerSim._counter_target(state, "concert", other) == null, "not last month's move")


func _test_powers_draw_no_random_numbers(t) -> void:
	var state := Leaders._state()
	state.turn = 5
	var before := state.rng.to_dict()
	for power in SphereSim.POWERS:
		PowerSim.act(state, power)
	t.equal(state.rng.to_dict(), before, "a month of power moves leaves the game's stream alone")


func _test_each_power_acts_on_its_own_day(t) -> void:
	var state := Leaders._state()
	PowerSim.schedule(state)
	var days := {}
	for b in Agenda._beats(state):
		if String(b["kind"]) == "power_moves":
			days[String(b["data"]["power"])] = int(b["day_index"]) - state.day_index + state.day
	t.equal(days, PowerSim.DAYS, "one beat per power, on its own day")


func _test_a_move_reaches_the_wire_with_a_name(t) -> void:
	var state := Leaders._state()
	state.turn = 5
	var moved := PowerSim.act(state, "krasova")
	t.truth(not (moved["lines"] as Array).is_empty(), "the move speaks")
	var row: Dictionary = state.foreign.world_moves[-1]
	var line := String(moved["lines"][0])
	t.truth(line.contains(String(row["speaker"])) and line.contains(String(row["statement"])), "one line, with a name and a sentence")
	t.truth(line.contains(String(row["target_name"])), "and it names the country moved on")
	t.equal(String(row["speaker"]), state.world_country("krasova").leader_name, "the speaker is the sitting leader")


func _test_large_moves_print_and_small_ones_do_not(t) -> void:
	var state := Leaders._state()
	var marisca := state.world_country("marisca")
	var moved := {"lines": [] as Array[String], "stop": false}
	var news := state.monthly_news.size()
	PowerSim._move(state, "concert", marisca, "improve", moved)
	t.equal(state.monthly_news.size(), news, "a routine move between others stays on the wire")
	PowerSim._move(state, "concert", marisca, "sanction", moved)
	t.equal(state.monthly_news[-1]["key"], "power_sanction", "a large one is news")
	var page := Press.front_page(state)
	t.equal(page["lead"]["key"], "power_sanction", "and can lead the paper")
	t.equal(page["lead"]["quote"], state.foreign.world_moves[-1]["statement"], "with the leader's words")
	t.equal(page["lead"]["speaker"], state.foreign.world_moves[-1]["speaker"], "and name")
	t.equal(page["lead"]["portrait"]["seed"], state.foreign.leaders["concert"]["id"], "and face")
	state.monthly_news.clear()
	PowerSim._move(state, "concert", state.country, "improve", moved)
	t.equal(state.monthly_news.size(), 1, "any move on Ardenia is news")
	t.equal(Press.front_page(state)["world_items"].size(), 1, "and the page counts it as naming a country")
	state.monthly_news.clear()
	t.equal(Press.front_page(state)["lead"]["quote"], "", "a quiet paper has no quote")


func _test_a_crowded_month_keeps_routine_moves_quiet(t) -> void:
	var state := Leaders._state()
	var marisca := state.world_country("marisca")
	for i in range(PowerSim.ROUTINE_LINE_CEILING):
		Agenda.note_world(state, "line %d" % i)
	var share := float(state.foreign.influence["marisca"]["concert"])
	var moved := {"lines": [] as Array[String], "stop": false}
	PowerSim._move(state, "concert", marisca, "improve", moved)
	t.equal((moved["lines"] as Array).size(), 0, "a routine move lands silently when the wire is full")
	t.truth(float(state.foreign.influence["marisca"]["concert"]) > share, "but it still happens")
	t.equal(String(state.foreign.world_moves[-1]["text"]), "", "and has no line to take a position on")
	PowerSim._move(state, "concert", marisca, "sanction", moved)
	t.equal((moved["lines"] as Array).size(), 1, "a large move still speaks")
	PowerSim._move(state, "concert", state.country, "improve", moved)
	t.equal((moved["lines"] as Array).size(), 2, "and so does any move on Ardenia")
	var rows := PowerSim.read_model(state)
	t.equal(rows.size(), 2, "the snapshot lists only moves that spoke")
	t.equal(rows[0]["target"], state.country.id, "newest first")


func _test_the_beat_runs_through_the_day(t) -> void:
	var state := Leaders._state()
	state.turn = 5
	var out := {"ran": false, "stop": false, "situation_arrived": false}
	NativeGameScript._run_beat(state, {"kind": "power_moves", "data": {"power": "krasova"}}, out)
	t.truth(bool(out["ran"]), "a move that speaks rebuilds the snapshot")
	t.truth(not Agenda.world_lines(state).is_empty(), "and reaches the ticker")
	state.turn = PowerSim.FIRST_TURN - 1
	var quiet := {"ran": false, "stop": false, "situation_arrived": false}
	NativeGameScript._run_beat(state, {"kind": "power_moves", "data": {"power": "concert"}}, quiet)
	t.truth(not bool(quiet["ran"]), "the opening months are quiet")


func _test_the_stop_is_for_real_blows(t) -> void:
	var state := Leaders._state()
	var moved := {"lines": [] as Array[String], "stop": false}
	PowerSim._move(state, "krasova", state.country, "pressure", moved)
	t.truth(not bool(moved["stop"]), "pressure on Ardenia does not stop the clock")
	PowerSim._move(state, "krasova", state.country, "destabilise", moved)
	t.truth(bool(moved["stop"]), "destabilising it does")


func _test_powers_and_foreshadowing_leave_the_wire(t) -> void:
	var state := Leaders._state()
	var krasova := state.world_country("krasova")
	krasova.plan = {"objective": "undermine", "target": "marisca", "matures_turn": state.turn, "foreshadowed": false}
	var index := state.world.find(krasova)
	var heard: Array = WorldSim.act(state, index)["lines"]
	t.equal(heard.size(), 0, "a power's own plan on a small state says nothing: PowerSim speaks for it")
	krasova.plan = {"objective": "undermine", "target": state.country.id, "matures_turn": state.turn, "foreshadowed": false}
	t.truth(not (WorldSim.act(state, index)["lines"] as Array).is_empty(), "but its plan on Ardenia still does")
	var terand := state.world_country("terand")
	var i := state.world.find(terand)
	terand.plan = {"objective": "undermine", "target": "solheim", "matures_turn": state.turn + 1, "foreshadowed": false}
	t.equal((WorldSim.act(state, i)["lines"] as Array).size(), 0, "weighing a move against someone else is not a move")
	t.truth(bool(terand.plan["foreshadowed"]), "though the plan still advances")
	terand.plan = {"objective": "undermine", "target": "solheim", "matures_turn": state.turn, "foreshadowed": true}
	t.truth(not (WorldSim.act(state, i)["lines"] as Array).is_empty(), "the move itself is on the wire")


func _test_replays_and_saves(t) -> void:
	var run := func(seed: int, reload: bool) -> GameState:
		var state := Leaders._state(seed)
		for m in range(24):
			NativeGameScript.next_month(state)
			if reload and m == 11:
				state = GameState.from_dict(state.to_dict())
		return state
	var a: GameState = run.call(424242, false)
	var b: GameState = run.call(424242, false)
	t.equal(a.foreign.world_moves, b.foreign.world_moves, "a seed replays the same moves")
	t.equal(a.foreign.leaders, b.foreign.leaders, "and the same leaders")
	var c: GameState = run.call(424242, true)
	t.equal(c.foreign.world_moves, a.foreign.world_moves, "a save in the middle changes nothing")
	t.equal(c.foreign.influence, a.foreign.influence, "nor who holds what")
	t.truth(not a.foreign.world_moves.is_empty(), "and the moves are real")


func _test_small_states_lean_to_who_offers_and_away_from_who_threatens(t) -> void:
	var state := Leaders._state()
	var f := state.foreign
	var before: Dictionary = (f.influence["marisca"] as Dictionary).duplicate()
	f.offers["marisca"] = {"concert": 2.0, "krasova": -2.0}
	PowerSim.respond(state)
	t.truth(float(f.influence["marisca"]["concert"]) > float(before["concert"]), "towards the one offering")
	t.truth(float(f.influence["marisca"]["krasova"]) < float(before["krasova"]), "away from the one threatening")
	t.near(float(f.offers["marisca"]["concert"]), 2.0 * PowerSim.OFFER_DECAY, 1e-9, "and the ledger fades")
	var alone: Dictionary = (f.influence["merova"] as Dictionary).duplicate()
	f.offers["merova"] = {"krasova": -3.0}
	PowerSim.respond(state)
	t.equal(f.influence["merova"], alone, "a state with only threats and nowhere to go stays put")


func _test_who_governs_changes_the_lean(t) -> void:
	var a := Leaders._state()
	var b := Leaders._state()
	a.world_country("marisca").regime_type = "parliamentary_democracy"
	b.world_country("marisca").regime_type = "authoritarian"
	for state in [a, b]:
		state.foreign.offers["marisca"] = {"concert": 1.0, "krasova": 1.0}
		PowerSim.respond(state)
	t.truth(float(a.foreign.influence["marisca"]["concert"]) > float(b.foreign.influence["marisca"]["concert"]), "a democracy takes the Concert's offer")
	t.truth(float(a.foreign.influence["marisca"]["krasova"]) < float(b.foreign.influence["marisca"]["krasova"]), "an autocracy takes Krasova's")


func _test_ardenia_answers_for_itself(t) -> void:
	var state := Leaders._state()
	var before: Dictionary = (state.foreign.influence["ardenia"] as Dictionary).duplicate()
	state.foreign.offers["ardenia"] = {"concert": 5.0}
	PowerSim.respond(state)
	t.equal(state.foreign.influence["ardenia"], before, "the player's position is not decided by the response step")


func _test_a_lean_makes_one_line_a_month(t) -> void:
	var state := Leaders._state()
	state.foreign.offers["marisca"] = {"concert": 1.0}
	t.equal(PowerSim.respond(state).size(), 0, "a small lean says nothing")
	state.foreign.offers["marisca"] = {"concert": 9.0}
	state.foreign.offers["merova"] = {"concert": 8.0}
	var said := PowerSim.respond(state)
	t.equal(said.size(), 1, "a big one is one line, however many leaned")
	t.truth(said[0].contains("Marisca") and said[0].contains("The Concert"), "the biggest, by name")


func _test_a_power_does_not_move_against_its_own_observer(t) -> void:
	var state := Leaders._state()
	_set_score(state, PowerSim.lead_of(state, "krasova"), state.country, -0.5)
	t.equal(PowerSim.verb_for(state, "krasova", state.country), "destabilise", "Krasova works against a cold outsider")
	state.foreign.reached["union_observer"] = state.turn
	t.equal(PowerSim.verb_for(state, "krasova", state.country), "improve", "but courts one seated at its table")
	_set_score(state, PowerSim.lead_of(state, "concert"), state.country, -0.5)
	t.truth(PowerSim.verb_for(state, "concert", state.country) != "improve", "the seat binds no other power")


func _initialize() -> void:
	var t = TestSupportScript.new()
	_test_a_power_does_not_move_against_its_own_observer(t)
	_test_what_matters_to_a_power(t)
	_test_targets_move_around(t)
	_test_the_verb_follows_the_agenda(t)
	_test_a_contest_sours_the_mood(t)
	_test_a_guarantee_goes_to_a_client_under_threat(t)
	_test_moves_move_influence(t)
	_test_sanctions_differ_for_ardenia(t)
	_test_destabilising(t)
	_test_a_second_move_only_counters(t)
	_test_powers_draw_no_random_numbers(t)
	_test_each_power_acts_on_its_own_day(t)
	_test_a_move_reaches_the_wire_with_a_name(t)
	_test_large_moves_print_and_small_ones_do_not(t)
	_test_a_crowded_month_keeps_routine_moves_quiet(t)
	_test_the_beat_runs_through_the_day(t)
	_test_the_stop_is_for_real_blows(t)
	_test_powers_and_foreshadowing_leave_the_wire(t)
	_test_replays_and_saves(t)
	_test_small_states_lean_to_who_offers_and_away_from_who_threatens(t)
	_test_who_governs_changes_the_lean(t)
	_test_ardenia_answers_for_itself(t)
	_test_a_lean_makes_one_line_a_month(t)
	quit(t.finish())


static func _lean(state: GameState, id: String, shares: Dictionary) -> void:
	var out := {}
	for p in SphereSim.POWERS:
		out[p] = float(shares.get(p, 0.05))
	state.foreign.influence[id] = out


func _test_a_contest_sours_the_mood(t) -> void:
	var state := Leaders._state()
	var marisca := state.world_country("marisca")
	var aldermark := PowerSim.lead_of(state, "concert")
	state.foreign.leaders["concert"]["stance"] = "pragmatist"
	_set_score(state, aldermark, marisca, 0.1)
	_lean(state, "marisca", {"concert": 0.1})
	t.equal(PowerSim.verb_for(state, "concert", marisca), "improve", "a small state no power holds: Improve relations")
	_lean(state, "marisca", {"concert": 0.65})
	t.equal(PowerSim.verb_for(state, "concert", marisca), "improve", "one aligned to the Concert itself: still Improve")
	_lean(state, "marisca", {"concert": 0.35, "columbria": 0.40})
	t.equal(PowerSim.verb_for(state, "concert", marisca), "pressure", "contested with Columbria: pressure")
	_lean(state, "marisca", {"columbria": 0.35, "krasova": 0.40})
	t.equal(PowerSim.verb_for(state, "concert", marisca), "improve", "a contest between two others is not the Concert's")
	_lean(state, "marisca", {"columbria": 0.65})
	t.equal(PowerSim.verb_for(state, "concert", marisca), "pressure", "aligned to Columbria: pressure")
	_set_score(state, aldermark, marisca, -0.3)
	t.equal(PowerSim.verb_for(state, "concert", marisca), "destabilise", "and colder: destabilise")
	_set_score(state, aldermark, state.country, 0.1)
	state.foreign.leaders["concert"]["trust"] = 0.5
	_lean(state, state.country.id, {"columbria": 0.65})
	t.equal(PowerSim.verb_for(state, "concert", state.country), "improve", "Ardenia aligned to a rival keeps its own mood")
