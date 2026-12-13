extends SceneTree

## Lesson L2, phase 1: bloc leaders who remember. Names looked up from the
## catalogue, a stance that follows loyalty with a band, the cause ledger's
## memory, and one rebellion line per vote naming the leader. Both branches.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const NativeGameScript = preload("res://scripts/native/native_game.gd")
const SLOT := "l2test-leaders"


static func _state(role := "government") -> GameState:
	var state: GameState = GameFactory.new_campaign(ContentRepository.load_all(), {"country_id": "ardenia",
		"background_id": "none", "difficulty_id": "normal", "opening_role": role, "seed": 424242})
	BudgetSim.ensure_budget_state(state)
	ForeignSim.ensure(state)
	return state


static func _wing(state: GameState, wing_id: String) -> Array:
	for f in state.country.factions:
		for w in f.wings:
			if w.id == wing_id:
				return [f, w]
	return []


func _test_every_bloc_has_its_leader(t) -> void:
	var state := _state()
	var table := BlocLeaders.rows()
	var wings := 0
	var named := true
	for f in state.country.factions:
		for w in f.wings:
			wings += 1
			named = named and table.has(w.id)
	t.truth(wings == 12 and named, "all twelve Ardenia blocs have a leader")
	t.truth(table.keys().all(func(id: String) -> bool: return not _wing(state, id).is_empty()), "and no leader names a bloc that is not there")
	var rows := DomesticPolitics.counterpart_rows(state)
	var wing_rows := rows.filter(func(r: Dictionary) -> bool: return String(r["wing_id"]) != "")
	t.truth(wing_rows.all(func(r: Dictionary) -> bool: return String(r["name"]) == String(table[String(r["wing_id"])]["name"])),
		"every bloc counterpart is its leader")
	var party_rows := rows.filter(func(r: Dictionary) -> bool: return String(r["wing_id"]) == "")
	t.truth(party_rows.all(func(r: Dictionary) -> bool: return not table.values().any(func(l: Dictionary) -> bool: return String(l["name"]) == String(r["name"]))),
		"a party row keeps the party's own negotiator")
	# An old save holds the stock names it was given; the lookup replaces them.
	DomesticPolitics.ensure(state)
	for row in state.domestic.counterparts:
		if String(row["wing_id"]) != "":
			row["name"] = "Mira Radek"
	var back := DomesticPolitics.counterpart_rows(state)
	t.truth(back.filter(func(r: Dictionary) -> bool: return String(r["wing_id"]) != "").all(
		func(r: Dictionary) -> bool: return String(r["name"]) != "Mira Radek"), "an old save's stored stock names give way to the leaders")
	t.equal(DomesticPolitics._named([{"wing_id": "nowhere", "name": "Pavel Kolar"}] as Array[Dictionary])[0]["name"], "Pavel Kolar",
		"a bloc with no catalogue row keeps its stock name")


func _test_the_stance_band(t) -> void:
	var state := _state()
	var opening_ok := true
	for f in state.country.factions:
		for w in f.wings:
			opening_ok = opening_ok and BlocLeaders.form(state, w.id) == String(BlocLeaders.row_for(w.id)["opening"])
	t.truth(opening_ok, "a new campaign shows each leader's opening form")
	var pair := _wing(state, "sd_works")
	var f: Faction = pair[0]
	var w: Faction.Wing = pair[1]
	var cases := [[0.40, "restive"], [0.60, "loyal"], [0.50, "loyal"], [0.30, "restive"], [0.50, "restive"], [0.56, "loyal"]]
	for c in cases:
		w.loyalty = float(c[0])
		BlocLeaders.update(state)
		t.equal(BlocLeaders.form(state, w.id), String(c[1]), "loyalty %.2f reads %s" % [float(c[0]), String(c[1])])
	var stance := BlocLeaders.stance(state, f, w)
	t.truth(stance == String(BlocLeaders.row_for(w.id)["stance_loyal"]).format({"leader": BlocLeaders.party_leader_surname(state, f)}),
		"the stance is the current form's line")
	t.truth(not stance.contains("{"), "with the party leader's name filled in: %s" % stance)
	var own: Faction = EffectBundle.resolve_faction(state, state.player.faction_id)
	t.equal(BlocLeaders.party_leader_surname(state, own), String(state.player.name).split(" ")[-1], "the player's own party is led by the player")
	t.equal(BlocLeaders.party_leader_surname(state, f) if f != own else "skip", String(f.leader).split(" ")[-1] if f != own else "skip",
		"another party is led by its own leader")


func _test_memory(t) -> void:
	var game = NativeGameScript.new()
	game.new_campaign({"country_id": "ardenia", "background_id": "none", "difficulty_id": "normal", "opening_role": "government", "seed": 424242})
	var state: GameState = game._state
	var cp := DomesticPolitics.counterpart(state, "wing:sd_works")
	var made := false
	for offer in DomesticPolitics.offers(state, cp):
		if game.domestic_action("promise", {"counterpart_id": cp["id"], "offer_id": offer["id"]}).get("ok", false):
			made = true
			break
	t.truth(made, "sanity: a promise to the Works was made")
	var pair := _wing(state, "sd_works")
	var block := BlocLeaders.leader_block(state, pair[0], pair[1])
	t.truth((block["memory"] as Array).size() == 1 and String(block["memory"][0]["kind"]) == "promised", "the leader remembers the promise")
	var untouched := BlocLeaders.leader_block(state, _wing(state, "nc_line")[0], _wing(state, "nc_line")[1])
	t.equal(untouched["memory"], [], "a leader never dealt with remembers nothing")
	t.equal(block.keys(), ["id", "bloc_id", "name", "gender", "stance", "memory"], "the block carries what the desk reads")
	for i in range(DomesticPolitics.PROMISE_MONTHS + 1):
		NativeGameScript.next_month(state)
	var after := CauseLedger.memory(state, pair[1])
	t.truth(after.size() == 2 and String(after[0]["kind"]) in ["kept", "broke"], "when the promise comes due, how it ended is remembered too")
	var saved := SaveStore.save_slot(SLOT, state)
	var loaded := SaveStore.load_slot(SLOT)
	t.truth(saved.get("ok", false) and loaded.get("ok", false), "sanity: save and load")
	if loaded.get("ok", false):
		t.equal(CauseLedger.memory(loaded["state"], _wing(loaded["state"], "sd_works")[1]), after, "the memory survives save and load")
	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists("user://saves/%s.json%s" % [SLOT, suffix]):
			DirAccess.remove_absolute("user://saves/%s.json%s" % [SLOT, suffix])
	game.invalidate_snapshot()
	var snap: Dictionary = game.snapshot()
	var rows: Array = snap["domestic"]["counterparts"]
	t.truth(rows.filter(func(r: Dictionary) -> bool: return String(r["wing_id"]) != "").all(func(r: Dictionary) -> bool: return r.has("leader")),
		"every bloc row in the snapshot carries its leader")
	t.truth(rows.filter(func(r: Dictionary) -> bool: return String(r["wing_id"]) == "").all(func(r: Dictionary) -> bool: return not r.has("leader")),
		"and a party row does not")
	game.free()


func _test_the_rebellion_line(t) -> void:
	var state := _state()
	var law: Law = LawActions.catalog_laws()[0]
	var before := state.monthly_news.size()
	t.equal(BlocLeaders.rebellion_line(state, law, []), "", "a vote with no rebellion has no line")
	t.equal(state.monthly_news.size(), before, "and posts nothing")
	var rebels := [{"faction_id": "workers_front", "wing_id": "wf_shopfloor", "seats": 6, "direction": "against"},
		{"faction_id": "social_democrats", "wing_id": "sd_works", "seats": 9, "direction": "against"},
		{"faction_id": "agrarian_union", "wing_id": "ag_leftout", "seats": 9, "direction": "for"}]
	var line := BlocLeaders.rebellion_line(state, law, rebels)
	t.equal(state.monthly_news.size(), before + 1, "one rebellion line per vote, however many blocs broke ranks")
	var news: Dictionary = state.monthly_news[-1]
	t.equal(String(news["fields"]["leader"]), String(BlocLeaders.row_for("ag_leftout")["name"]),
		"the largest rebellion is named, a tie going to the lower bloc id (ag_leftout before sd_works)")
	t.truth(line != "" and String(news["key"]) == "vote_rebellion", "on the rebellion wire: %s" % line)
	var again := BlocLeaders.rebellion_line(_state(), law, rebels)
	t.equal(again, line, "the same vote names the same bloc every time")

## The name chosen at setup leads the player's own party in every stance; the
## other parties keep their own leaders; no rebellion line names the player.
func _test_a_chosen_name(t) -> void:
	var state: GameState = GameFactory.new_campaign(ContentRepository.load_all(), {"country_id": "ardenia",
		"background_id": "none", "difficulty_id": "normal", "opening_role": "government", "seed": 424242, "player_name": "Ana Petrovic"})
	BudgetSim.ensure_budget_state(state)
	t.equal(state.player.name, "Ana Petrovic", "sanity: the chosen name reached the player")
	var own_ok := true
	var others_ok := true
	var own_seen := 0
	for f in state.country.factions:
		for w in f.wings:
			var stance := BlocLeaders.stance(state, f, w)
			if stance == "":
				continue
			if f.id == state.player.faction_id:
				own_seen += 1
				own_ok = own_ok and stance.contains("Petrovic") and not stance.contains(String(f.leader).split(" ")[-1])
			else:
				others_ok = others_ok and not stance.contains("Petrovic") and stance.contains(String(f.leader).split(" ")[-1])
	t.truth(own_seen > 0 and own_ok, "the player's own party's stances name the chosen surname (%d)" % own_seen)
	t.truth(others_ok, "every other party's stances name its own leader, never the player")
	var rebels := [{"faction_id": state.player.faction_id, "wing_id": state.country.factions.filter(
		func(f: Faction) -> bool: return f.id == state.player.faction_id)[0].wings[0].id, "seats": 5, "direction": "against"}]
	var line := BlocLeaders.rebellion_line(state, LawActions.catalog_laws()[0], rebels)
	t.truth(line != "" and not line.contains("Petrovic"), "a rebellion line names the bloc's own leader, not the player: %s" % line)



func _initialize() -> void:
	var t = TestSupportScript.new()
	_test_every_bloc_has_its_leader(t)
	_test_the_stance_band(t)
	_test_memory(t)
	_test_the_rebellion_line(t)
	_test_a_chosen_name(t)
	quit(t.finish())
