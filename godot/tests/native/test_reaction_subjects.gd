extends SceneTree

## Review S8: reactions name their real subject, never a stock phrase, and the
## rival party's leader adds a jibe on the same subject (6 November ruling).

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const NativeGameScript = preload("res://scripts/native/native_game.gd")

const STOCK := ["the government decision", "the government's latest move", "withdrawing the bill"]


static func _state(role: String) -> GameState:
	var state: GameState = GameFactory.new_campaign(ContentRepository.load_all(), {"country_id": "ardenia",
		"background_id": "none", "difficulty_id": "normal", "opening_role": role, "seed": 424242})
	BudgetSim.ensure_budget_state(state)
	return state


static func _faction(state: GameState, id: String) -> Faction:
	for f in state.country.factions:
		if f.id == id:
			return f
	return null


func _test_phrases(t) -> void:
	t.equal(ReactionSubject.phrase("Land Reform Act", "x"), "the Land Reform Act", "a name gains \"the\"")
	t.equal(ReactionSubject.phrase("The Zavost settlement", "x"), "the Zavost settlement", "a leading \"The\" is lower-cased")
	t.equal(ReactionSubject.phrase("", "the vote"), "the vote", "no name falls back")
	t.equal(ReactionSubject.phrase("A".repeat(41), "the vote"), "the vote", "a name over 40 characters falls back")
	t.equal(ReactionSubject.of("the repeal of", "Land Act", "the repeal"), "the repeal of the Land Act", "a head phrase joins")
	t.equal(ReactionSubject.of("the repeal of", "B".repeat(30), "the repeal"), "the repeal", "and falls back when too long")
	t.equal(ReactionSubject.situation(_state("government"), "no_such_event"), "the answer to the crisis", "an unknown situation falls back")


func _test_a_named_bill_is_named(t) -> void:
	var game = NativeGameScript.new()
	game.new_campaign({"country_id": "ardenia", "background_id": "none", "difficulty_id": "normal",
		"opening_role": "government", "seed": 424242})
	var named := ""
	for law in LawActions.catalog_laws():
		var r: Dictionary = game.propose_law(law.id)
		if r.get("ok", false):
			named = law.name
			break
	t.truth(named != "", "sanity: some bill can be proposed")
	var feed: Array = game._state.campaign_meta.get("reactions", [])
	var hit := false
	for line in feed:
		hit = hit or String(line["text"]).contains(named)
	t.truth(hit, "a reaction to the bill names it (%s)" % named)
	var stock := ""
	for line in feed:
		for phrase in STOCK:
			if String(line["text"]).contains(phrase):
				stock = String(line["text"])
	t.equal(stock, "", "no reaction uses a stock subject")
	game.free()


func _test_rival_jibes(t) -> void:
	var state := _state("government")
	var rival := ReactionsSim._rival(state)
	t.truth(rival != null and not rival.in_coalition, "in government the rival sits outside the coalition")
	# Praise and criticism come from two other parties, so the rival jibes.
	var others: Array = []
	for f in state.country.factions:
		if f != rival and f.seats > 0:
			others.append(f)
	var before := ReactionsSim.capture(state)
	(others[0] as Faction).loyalty += 0.10
	(others[1] as Faction).loyalty -= 0.08
	var lines := ReactionsSim.react(state, "the Land Reform Act", before)
	var jibes := lines.filter(func(l): return l["party_id"] == rival.id)
	t.equal(jibes.size(), 1, "the rival adds one line")
	t.truth(String(jibes[0]["text"]).contains("the Land Reform Act") and String(jibes[0]["text"]).contains(rival.leader),
		"naming the subject and the rival: %s" % jibes[0]["text"])
	# The rival is itself the critic: no second line from it.
	var s2 := _state("government")
	var r2 := ReactionsSim._rival(s2)
	var b2 := ReactionsSim.capture(s2)
	r2.loyalty -= 0.10
	var l2 := ReactionsSim.react(s2, "the Land Reform Act", b2)
	t.equal(l2.filter(func(l): return l["party_id"] == r2.id).size(), 1, "a rival that already criticised does not jibe as well")
	# A quiet move stays one press line.
	var s3 := _state("government")
	t.equal(ReactionsSim.react(s3, "a summit", ReactionsSim.capture(s3)).size(), 1, "a quiet move draws no jibe")


func _test_rival_in_opposition(t) -> void:
	var state := _state("opposition")
	var rival := ReactionsSim._rival(state)
	t.truth(rival != null and rival.id == state.ruling_faction_id, "in opposition the rival is the ruling party")
	t.truth(rival.id != state.player.faction_id, "and never the player's own")


func _initialize() -> void:
	var t = TestSupportScript.new()
	_test_phrases(t)
	_test_a_named_bill_is_named(t)
	_test_rival_jibes(t)
	_test_rival_in_opposition(t)
	quit(t.finish())
