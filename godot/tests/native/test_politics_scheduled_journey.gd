extends SceneTree

const T = preload("res://scripts/native/testing/test_support.gd")
const NativeGameScript = preload("res://scripts/native/native_game.gd")
const SLOT := "test_politics_scheduled_journey"

func _initialize() -> void:
	var t := T.new()
	var game = NativeGameScript.new()
	root.add_child(game)
	var result: Dictionary = game.new_campaign({"country_id": "ardenia", "background_id": "none", "difficulty_id": "normal", "opening_role": "government", "seed": 1881, "interactive_elections": true})
	t.truth(result.get("ok", false), "interactive campaign starts")
	for index in 3:
		var s: GameState = game._state
		while s.turn < 47 + 48 * index:
			s.day = Calendar.days_in_month(s.year, s.month)
			game.advance_day()
		s.day = Calendar.days_in_month(s.year, s.month)
		var queued := ""
		if index == 0:
			queued = Agenda.schedule(s, s.day_index + 1, "move_reports", {"id": "price_watch", "gov": true})
		var advanced: Dictionary = game.advance_day()
		t.truth(advanced.get("ok", false) and advanced.get("month_rolled", false), "election %d arrives via the calendar and monthly close" % (index + 1))
		t.truth(advanced.get("stop", false), "election %d stops the clock" % (index + 1))
		t.equal(s.election_history.size(), index + 1, "election %d is counted once" % (index + 1))
		t.truth(not s.domestic.pending_formation.is_empty(), "election %d waits for a coalition choice" % (index + 1))
		if index == 0:
			t.truth(Agenda._beats(s).any(func(b): return String(b.id) == queued), "same-day queued report waits for coalition settlement")
		t.truth(not s.campaign_meta.has("epilogue"), "epilogue waits until election %d is settled" % (index + 1))
		var old_day := s.day_index
		t.truth(not game.advance_day().get("ok", true), "pending coalition blocks date advance")
		t.equal(s.day_index, old_day, "blocked date has not advanced")
		if index == 0:
			var before: Dictionary = s.domestic.pending_formation.duplicate(true)
			var saved: Dictionary = game.save(SLOT)
			t.truth(saved.get("ok", false), "pending coalition is saved to a real slot")
			if saved.get("ok", false):
				var loaded: Dictionary = game.load(SLOT)
				t.truth(loaded.get("ok", false), "pending coalition loads from the slot: %s" % loaded.get("error", ""))
				if loaded.get("ok", false):
					s = game._state
					t.equal(s.domestic.pending_formation, before, "the same unsettled election survives loading")
					t.truth(not game.advance_day().get("ok", true), "loaded pending coalition still blocks the clock")
				DirAccess.remove_absolute(String(saved.path))
		var settled: Dictionary = game.domestic_action("decline", {})
		t.truth(settled.get("ok", false), "election %d settles through the game controller" % (index + 1))
		t.truth(s.domestic.pending_formation.is_empty(), "settlement removes pending choice")
		if index == 0:
			game.advance_day()
			t.truth(not Agenda._beats(s).any(func(b): return String(b.id) == queued), "queued report runs after coalition settlement")
		if index == 2:
			t.truth(s.campaign_meta.has("epilogue"), "third settled election opens epilogue")
			var epilogue: Dictionary = s.campaign_meta.get("epilogue", {}).duplicate(true)
			t.truth(not game.domestic_action("decline", {}).get("ok", true), "duplicate settlement is refused")
			t.equal(s.campaign_meta.get("epilogue", {}), epilogue, "epilogue is unchanged by a duplicate settlement")
			t.equal(LegacySim.maybe_epilogue(s).size(), 0, "epilogue cannot fire twice")
	_test_single_party(t)
	_test_incumbent_coalition(t)
	_test_snap_at_horizon(t)
	game.queue_free()
	quit(t.finish())

func _test_incumbent_coalition(t) -> void:
	var game = NativeGameScript.new()
	root.add_child(game)
	game.new_campaign({"country_id": "ardenia", "background_id": "none", "difficulty_id": "normal", "opening_role": "government", "seed": 1881, "interactive_elections": true})
	var s: GameState = game._state
	for f in s.country.factions:
		f.support = 1.0 / s.country.factions.size()
		for r in s.regions.values():
			r.party_support[f.id] = f.support
			r.support_anchor[f.id] = f.support
	Elections.hold(s, false)
	var options := Elections.coalition_options(s).filter(func(o: Dictionary) -> bool: return o.willing)
	t.truth(not options.is_empty(), "a willing coalition exists to agree")
	var chosen: Array = options[0].faction_ids
	var excluded: Array[String] = []
	for f in s.country.factions:
		if not chosen.has(f.id):
			excluded.append(f.id)
	t.truth(excluded.size() >= 2, "fixture has an outgoing partner and an outside wildcard")
	if excluded.size() >= 2:
		for f in s.country.factions:
			f.in_coalition = f.id in [s.player.faction_id, excluded[0]]
		var own: Minister = s.ministers[0]
		var outgoing: Minister = s.ministers[1]
		var wildcard: Minister = s.ministers[2]
		own.faction_id = s.player.faction_id
		outgoing.faction_id = excluded[0]
		wildcard.faction_id = excluded[1]
		var outcome := game.domestic_action("coalition", {"faction_ids": chosen})
		t.truth(outcome.get("ok", false), "incumbent can agree a new coalition")
		t.truth(not s.ministers.has(outgoing), "minister of outgoing coalition partner is replaced")
		t.truth(s.ministers.has(own), "incumbent minister from player party remains")
		t.truth(s.ministers.has(wildcard), "deliberately appointed outside wildcard remains")
	game.queue_free()

func _test_single_party(t) -> void:
	var game = NativeGameScript.new()
	root.add_child(game)
	game.new_campaign({"country_id": "ardenia", "background_id": "none", "difficulty_id": "normal", "opening_role": "government", "seed": 51, "interactive_elections": true})
	var s: GameState = game._state
	for f in s.country.factions:
		f.support = 1.0 if f.id == s.player.faction_id else 0.0
		for r in s.regions.values():
			r.party_support[f.id] = f.support
			r.support_anchor[f.id] = maxf(f.support, 0.0001)
	Elections.hold(s, false)
	var player := Elections._faction(s, s.player.faction_id)
	t.equal(player.seats, 177, "single-party election gives the player every seat")
	var refused: Dictionary = game.domestic_action("decline", {})
	t.truth(not refused.get("ok", true), "declining office is refused when no other party has seats")
	t.truth(not s.domestic.pending_formation.is_empty(), "refusal keeps the election pending")
	var choices := Elections.coalition_options(s)
	t.truth(not choices.is_empty(), "player can still form the single-party government")
	if not choices.is_empty():
		t.truth(game.domestic_action("coalition", {"faction_ids": choices[0].faction_ids}).get("ok", false), "single-party government settles successfully")
	game.queue_free()

func _test_snap_at_horizon(t) -> void:
	var game = NativeGameScript.new()
	root.add_child(game)
	game.new_campaign({"country_id": "ardenia", "background_id": "none", "difficulty_id": "normal", "opening_role": "government", "seed": 611, "interactive_elections": true})
	var s: GameState = game._state
	for turn in [48, 120]:
		s.turn = turn
		Elections.hold(s, false)
		Elections.settle(s, [], true)
	s.turn = 143
	s.year = 2005
	s.month = 2
	s.day = 28
	s.stability_value = 0.0
	var queued := Agenda.schedule(s, s.day_index + 1, "move_reports", {"id": "price_watch", "gov": false})
	var result: Dictionary = game.advance_day()
	t.truth(result.get("stop", false), "forced snap election stops the clock")
	t.equal(s.election_history.size(), 3, "forced snap is the third election")
	t.truth(s.election_history.back().was_snap, "the third election is identified as snap")
	t.truth(not s.domestic.pending_formation.is_empty(), "snap election waits for government formation")
	t.truth(not s.campaign_meta.has("epilogue"), "snap election does not open the epilogue before settlement")
	t.truth(Agenda._beats(s).any(func(b): return String(b.id) == queued), "same-day report remains queued during snap formation")
	t.truth(game.domestic_action("decline", {}).get("ok", false), "snap election settles")
	t.truth(s.campaign_meta.has("epilogue"), "settled third snap election opens the epilogue")
	var epilogue: Dictionary = s.campaign_meta.epilogue.duplicate(true)
	t.truth(not game.domestic_action("decline", {}).get("ok", true), "snap settlement cannot repeat")
	t.equal(s.campaign_meta.epilogue, epilogue, "duplicate snap settlement does not replay the epilogue")
	game.advance_day()
	t.truth(not Agenda._beats(s).any(func(b): return String(b.id) == queued), "queued report resumes after snap settlement")
	game.queue_free()
