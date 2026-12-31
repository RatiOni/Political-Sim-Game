extends SceneTree

## Election night's read model: the last result region by region, safest first
## and closest last, with a running count that ends on the real result.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const NativeGameScript = preload("res://scripts/native/native_game.gd")
const Model = preload("res://scripts/native/presentation/stage/election_night.gd")


func _initialize() -> void:
	var t = TestSupportScript.new()
	var game = NativeGameScript.new()
	root.add_child(game)
	game.new_campaign({"country_id": "ardenia", "background_id": "none", "difficulty_id": "normal",
		"opening_role": "government", "seed": 424242, "interactive_elections": true})
	var state: GameState = game._state
	t.equal(Model.read_model(state), {}, "no election yet, nothing to show")
	t.equal(game.snapshot()["stage"].get("election_night", {}), {}, "and the snapshot says so")

	state.turn = 47
	var result := Elections.hold(state, false)
	var before := state.to_dict()
	var model: Dictionary = Model.read_model(state)
	t.equal(state.to_dict(), before, "reading the result changes nothing")
	t.equal(model.count, 1, "one election so far")
	t.equal(model.outside, ["vetrenka"], "the separatist region casts no ballot")
	var rows: Array = model.declarations
	t.equal(rows.size(), state.regions.size() - 1, "every other region declares")
	var margins := rows.map(func(r: Dictionary) -> float:
		var shares: Array = r.shares.values()
		shares.sort()
		return shares[-1] - shares[-2])
	var safest_first := margins.duplicate()
	safest_first.sort()
	safest_first.reverse()
	t.equal(margins, safest_first, "safest first, closest last")

	var chamber := 0
	for seats in result.final_seats.values():
		chamber += int(seats)
	t.equal(model.seats, chamber, "the chamber is the result's chamber")
	t.equal(Model.running(model, 0).seats.values().filter(func(v: int) -> bool: return v > 0), [], "nothing before the first declaration")
	var all_cast := 0.0
	var summed := {}  # party -> its votes, added up region by region
	for row: Dictionary in rows:
		all_cast += float(row.cast)
		for id in row.shares:
			summed[id] = float(summed.get(id, 0.0)) + float(row.shares[id]) * float(row.cast)
	var counted := 0.0
	var off := []
	var false_majority := []
	for n in range(1, rows.size() + 1):
		counted += float(rows[n - 1].cast)
		var seats: Dictionary = Model.running(model, n).seats
		var total := 0
		for id in seats:
			total += int(seats[id])
			if int(seats[id]) * 2 > chamber and int(result.final_seats.get(id, 0)) * 2 <= chamber:
				false_majority.append([n, id, seats[id]])
		if total != roundi(chamber * counted / all_cast):
			off.append([n, total])
	t.equal(off, [], "the chamber fills as the regions declare: only the seats counted so far")
	t.equal(false_majority, [], "no count along the way shows a majority the result does not")
	t.equal(Model.running(model, rows.size()).seats, result.final_seats, "the last frame is the real result")
	var short := result.votes.keys().filter(func(id: String) -> bool:
		return absf(float(summed.get(id, 0.0)) - float(result.votes[id])) >= 1.0)
	t.equal(short, [], "the declarations add up to the count")
	var last: Dictionary = Model.running(model, rows.size())
	var halfway: Dictionary = Model.running(model, rows.size() / 2)
	t.truth(float(halfway.total) > 0.0 and float(halfway.total) < float(last.total), "the running vote climbs")
	t.equal(Model.running(model, rows.size() / 2), halfway, "and is the same on a second read")

	model.final_seats[state.player.faction_id] = -1
	model.declarations[0].shares.clear()
	t.truth(int(result.final_seats.get(state.player.faction_id, -1)) >= 0 and not (result.regional_vote_share[rows[0].id] as Dictionary).is_empty(),
		"the model hands out copies, never the state's own")

	var order: Array = Model.read_model(state).order
	t.equal(order.size(), state.country.factions.size(), "every party has a place in the chamber")
	t.equal(order[0], "workers_front", "left to right by economics")
	t.equal(game.snapshot()["stage"]["election_night"]["count"], 1, "the snapshot carries it")
	game.free()
	quit(t.finish())
