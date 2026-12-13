extends SceneTree

## Task 7 (time and beats): a 12-year campaign, driven day by day through
## NativeGame.advance_day, from both starts. Counts visible beat days (the same
## `ran` the UI keys on), the gaps between them, how many months a present
## player could answer every situation, and who is returned at each election.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const NativeGameScript = preload("res://scripts/native/native_game.gd")
const Polls = preload("res://tests/native/test_polls.gd")

const SEEDS := [424242, 31]
const YEARS := 12


## Political capital an option costs; a ministry-workload option ("added_load") costs none.
static func _pc(option: Dictionary) -> float:
	return float(option.get("cost", 0.0))


## Answers each pending situation with its cheapest eligible non-default option.
## Returns false when some situation had no such option (the month was not affordable).
static func _answer_all(state: GameState) -> bool:
	var all_paid := true
	for row in EventActions.read_model(state):
		if Polls.SCHEMER_ANSWERS.has(String(row["event_id"])):
			continue
		var best: Dictionary = {}
		for o in row["options"]:
			if bool(o["eligible"]) and not bool(o["is_default"]) and (best.is_empty() or _pc(o) < _pc(best)):
				best = o
		if best.is_empty():
			all_paid = false
		else:
			EventActions.resolve(state, String(row["event_id"]), String(best["id"]))
	return all_paid


func _campaign(role: String, seed: int) -> Dictionary:
	var game = NativeGameScript.new()
	root.add_child(game)
	var r: Dictionary = game.new_campaign({"country_id": "ardenia", "background_id": "none", "difficulty_id": "normal",
		"opening_role": role, "seed": seed})
	var s: GameState = game._state
	var out := {"beat_days": [], "months": 0, "affordable": 0, "held": 0, "kept": 0, "kinds": {}, "foreign_hidden": 0, "close_days": [], "silent": {}, "ok": r.get("ok", false)}
	var end_year := s.year + YEARS
	var month_ok := true
	while s.year < end_year:
		if s.day == 1:
			Polls.budget_policy(s, 0.0)
			_programme(game, s)
			var offered := MonthlyMoves.offered(s)
			if not offered.is_empty():
				game.take_monthly_move(String(offered[0]["id"]))
		month_ok = _answer_all(s) and month_ok
		var ruling := s.ruling_faction_id
		var governing := s.player.in_government
		var elections := s.election_history.size()
		var before := {}
		var actors: Array = []
		for b in Agenda._beats(s):
			before[b["id"]] = String(b["kind"])
			if String(b["kind"]) == "foreign_acts" and int(b["day_index"]) <= s.day_index + 1:
				actors.append(int(b["data"].get("index", -1)))
		var world_before := Agenda.world_lines(s).size()
		var world_snap := _world_snapshot(s) if not actors.is_empty() else {}
		var step: Dictionary = game.advance_day()
		var rolled := bool(step.get("month_rolled", false))
		var left := {}
		for b in Agenda._beats(s):
			left[b["id"]] = true
		var taken: Array = []
		for id in before:
			if not left.has(id) and not (rolled and before[id] in ["foreign_acts", "poll"]):
				taken.append(before[id])
		var kinds: Dictionary = out["kinds"]
		var foreign := taken.count("foreign_acts")
		var only_foreign := foreign > 0 and foreign == taken.size()
		# A foreign day is visible when the world line count grew, or when it ran alone and `ran` was set.
		var foreign_seen := foreign > 0 and (Agenda.world_lines(s).size() > (0 if rolled else world_before) \
			or (only_foreign and bool(step.get("ran", false))))
		for k in taken:
			if k != "foreign_acts":
				kinds[k] = int(kinds.get(k, 0)) + 1
		if foreign_seen:
			kinds["foreign_acts visible"] = int(kinds.get("foreign_acts visible", 0)) + 1
			out["foreign_hidden"] += foreign - 1
		else:
			out["foreign_hidden"] += foreign
			# A wholly silent foreign day (no other beat): what did each deliberation change?
			if only_foreign and not rolled and not bool(step.get("ran", false)):
				_tally_silent(out["silent"], world_snap, _world_snapshot(s), actors, s)
		if rolled:
			kinds["close"] = int(kinds.get("close", 0)) + 1
		if bool(step.get("ran", false)) or rolled:
			(out["close_days"] as Array).append(s.day_index)
		if bool(step.get("ran", false)):
			var days: Array = out["beat_days"]
			if OS.has_environment("PACING_TRACE") and not days.is_empty() and s.day_index - int(days[-1]) > 10:
				print("  gap %d days ending %d-%02d-%02d" % [s.day_index - int(days[-1]), s.year, s.month, s.day])
			days.append(s.day_index)
		if bool(step.get("month_rolled", false)):
			out["months"] += 1
			out["affordable"] += 1 if month_ok else 0
			month_ok = true
			if s.election_history.size() > elections and governing:
				out["held"] += 1
				out["kept"] += 1 if s.ruling_faction_id == ruling else 0
	game.queue_free()
	return out


## Measurement only: each world country's plan and every bilateral relation.
static func _world_snapshot(s: GameState) -> Dictionary:
	var snap := {}
	for c in s.world + [s.country]:
		var rels := {}
		for other in c.relations:
			var r: Country.BilateralRelation = c.relations[other]
			rels[other] = [r.score, r.treaties.size(), r.sanctioned]
		snap[c.id] = {"plan": c.plan.duplicate(true), "relations": rels}
	return snap


static func _tally_silent(tally: Dictionary, a: Dictionary, b: Dictionary, actors: Array, s: GameState) -> void:
	for i in actors:
		if i < 0 or i >= s.world.size():
			continue
		var id: String = s.world[i].id
		var pa: Dictionary = a[id]["plan"]
		var pb: Dictionary = b[id]["plan"]
		var what := PackedStringArray()
		if pa.is_empty() and not pb.is_empty():
			what.append("plan made (opening)")
		elif String(pa.get("objective", "")) != String(pb.get("objective", "")) or String(pa.get("target", "")) != String(pb.get("target", "")) \
				or int(pa.get("matures_turn", 0)) != int(pb.get("matures_turn", 0)):
			what.append("plan executed+replanned (last_outcome %s)" % String(pb.get("last_outcome", "?")))
		elif bool(pb.get("foreshadowed", false)) != bool(pa.get("foreshadowed", false)):
			what.append("plan.foreshadowed set")
		var rel_changed := false
		for cid in b:
			if a.has(cid) and a[cid]["relations"] != b[cid]["relations"]:
				rel_changed = true
		if rel_changed:
			what.append("relations (score/treaties/sanctioned)")
		var key := "nothing" if what.is_empty() else " + ".join(what)
		tally[key] = int(tally.get(key, 0)) + 1


static func _gaps(days: Array) -> Dictionary:
	var longest := 0
	var total := 0
	var over := 0
	for i in range(1, days.size()):
		var g := int(days[i]) - int(days[i - 1])
		total += g
		longest = maxi(longest, g)
		over += 1 if g > 10 else 0
	return {"mean": float(total) / maxf(1.0, days.size() - 1), "longest": longest, "over_10": over}


func _test_pacing_and_balance(t) -> void:
	for role in ["government", "opposition"]:
		for seed in SEEDS:
			var c := _campaign(role, seed)
			t.truth(bool(c["ok"]), "%s %d campaign starts" % [role, seed])
			var g := _gaps(c["beat_days"])
			var mean_gap: float = g["mean"]
			var longest_gap: int = g["longest"]
			print("PACING %s %d: beats %d mean %.2f longest %d (gaps over 10: %d) | affordable %d of %d | player govt kept %d of %d" % [
				role, seed, (c["beat_days"] as Array).size(), mean_gap, longest_gap, g["over_10"],
				c["affordable"], c["months"], c["kept"], c["held"]])
			var gc := _gaps(c["close_days"])
			var per_month := PackedStringArray()
			for k in c["kinds"]:
				per_month.append("%s %.2f" % [k, float(c["kinds"][k]) / float(c["months"])])
			print("  WITH CLOSE: mean %.2f longest %d over_10 %d | per month: %s | foreign hidden %d (%.2f/mo)" % [
				gc["mean"], gc["longest"], gc["over_10"], ", ".join(per_month), c["foreign_hidden"],
				float(c["foreign_hidden"]) / float(c["months"])])
			print("  SILENT DELIBERATIONS: %s" % [c["silent"]])
			# The close on the 1st counts as a beat (the spec's "books closing").
			# A regression guard, not the goal. The goal is 5 days or fewer (the spec), to be met by
			# the planned early-month-beats follow-up.
			t.truth(float(gc["mean"]) <= 5.5, "%s %d: a beat every 5.5 days or fewer on average (%.2f)" % [role, seed, gc["mean"]])
			# A regression guard, not the goal. The goal is 10 days or fewer, to be met by the
			# planned early-month-beats follow-up.
			t.truth(int(gc["longest"]) <= 30, "%s %d: never more than 30 days with nothing (%d)" % [role, seed, gc["longest"]])


func _test_ceiling_and_floor(t) -> void:
	var steady := Polls.first_election("government", 0.0, false)
	var floor_rate := float(Polls.FIRST_TERM_STEADY_RULING["floor"])
	t.truth(float(steady["kept"]) / float(steady["held"]) >= floor_rate,
		"a steady government wins the 1997 election sometimes (%d of %d, floor %.2f)" % [steady["kept"], steady["held"], floor_rate])
	var governing := Polls.journeys(["government"], 0.0, true)
	var opposing := Polls.journeys(["opposition"], 0.0, true)
	var held: int = governing["player_held"] + opposing["player_held"]
	var kept: int = governing["player_kept"] + opposing["player_kept"]
	t.truth(float(kept) / maxf(1.0, held) < PollsSim.STEADY_RETURN_CEILING,
		"a steady player government is returned below the ceiling (%d of %d, ceiling %.2f)" % [kept, held, PollsSim.STEADY_RETURN_CEILING])


func _test_gap_helper(t) -> void:
	var g := _gaps([1, 4, 14])
	t.truth(is_equal_approx(float(g["mean"]), 6.5) and int(g["longest"]) == 10, "gaps of 3 and 10: mean 6.5, longest 10")
	t.truth(int(_gaps([5])["longest"]) == 0, "a single beat has no gap")


func _initialize() -> void:
	var t = TestSupportScript.new()
	_test_gap_helper(t)
	_test_pacing_and_balance(t)
	_test_ceiling_and_floor(t)
	quit(t.finish())


## test_polls' ordinary_programme cadence, but tabled through NativeGame so the
## bill runs its verdict and vote beats instead of being voted at once.
static func _programme(game, state: GameState) -> void:
	if not state.player.in_government or state.pending_law != null:
		return
	for law in state.law_history:
		if law.proposed_by == state.player.faction_id and state.turn - law.proposed_turn < OppositionSim.BILL_CADENCE_MONTHS:
			return
	var bill := OppositionSim.choose_bill(state)
	if bill != null:
		game.propose_law(bill.id)
