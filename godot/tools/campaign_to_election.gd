extends SceneTree

## A normal government campaign through both new regions to the first general
## election (2026-11-21 brief), headless, on the real clock: NativeGame plays
## day by day; the Kesla flood and the Haldovo pit arrive by their own dice
## (nothing is staged) and are answered with the chosen options; every other
## situation takes its default answer, as a player who waves it through.
## Prints when each decision arrived, what the region's people carried, and
## how the two regions voted. Run once per choice to compare:
##   Godot --headless --path godot --script res://tools/campaign_to_election.gd -- --seed=424242 --flood=resettle --pit=managed_closure

const NativeGameScript = preload("res://scripts/native/native_game.gd")
const WATCH := {"kesla_spring_flood": "lower_kesla", "haldovo_pit_failing": "mining_basin"}
const PARTY := {"lower_kesla": "agrarian_union", "mining_basin": "workers_front"}
const MAX_TURN := 60

var seed_value := 424242
var choice := {"kesla_spring_flood": "resettle", "haldovo_pit_failing": "managed_closure"}


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seed="):
			seed_value = int(arg.trim_prefix("--seed="))
		elif arg.begins_with("--flood="):
			choice["kesla_spring_flood"] = arg.trim_prefix("--flood=")
		elif arg.begins_with("--pit="):
			choice["haldovo_pit_failing"] = arg.trim_prefix("--pit=")
	var game = NativeGameScript.new()
	root.add_child(game)
	var started: Dictionary = game.new_campaign({"country_id": "ardenia", "background_id": "none",
		"difficulty_id": "normal", "opening_role": "government", "seed": seed_value})
	if not started.get("ok", false):
		push_error("campaign did not start: %s" % started.get("error", ""))
		quit(1)
		return
	var s: GameState = game._state
	print("seed %d, %d regions, chosen %s" % [seed_value, s.regions.size(), choice])
	_people(s, "opening")
	var answered := {}
	while s.election_history.is_empty() and s.turn < MAX_TURN:
		game.advance_day()
		for situation: Situation in s.pending_situations.duplicate():
			var id := situation.event_id
			var option := String(choice.get(id, _default(id)))
			var done: Dictionary = game.resolve_situation(id, option)
			if WATCH.has(id):
				print("%04d-%02d  %s arrived; answered %s -> %s" % [s.year, s.month, id, option,
					"ok" if done.get("ok", false) else String(done.get("error", ""))])
			if not done.get("ok", false):
				option = _default(id)
				done = game.resolve_situation(id, option)
				print("%04d-%02d  %s fell back to %s -> %s" % [s.year, s.month, id, option, done.get("ok", false)])
			if WATCH.has(id):
				answered[id] = answered.get(id, 0) + 1
				_people(s, "just after " + id)
	for id in WATCH:
		if not answered.has(id):
			print("NOT ARRIVED before the election: %s" % id)
	if s.election_history.is_empty():
		print("no election by turn %d" % s.turn)
		quit(1)
		return
	var result: ElectionResult = s.election_history[0]
	print("%04d-%02d  general election: ruling %s (was %s), player in government %s" % [result.year, result.month,
		result.ruling_faction_id, result.previous_ruling_faction_id, result.player_in_government])
	for region in PARTY:
		var share: Dictionary = result.regional_vote_share.get(region, {})
		print("  %s: turnout %.3f, %s %.3f, top %s" % [region, float(result.regional_turnout.get(region, 0.0)),
			PARTY[region], float(share.get(PARTY[region], 0.0)), _top(share)])
	_people(s, "at the election")
	for region in PARTY:
		for row: Dictionary in RegionDecisions.log_for(s, region):
			print("  dossier %s t%d: %s" % [region, int(row.turn), row.text])
		print("  map state %s: %s" % [region, RegionDecisions.map_state(s, region)])
	game.queue_free()
	quit(0)


func _default(event_id: String) -> String:
	return String(EventsSim.event_by_id(event_id).get("default_option_id", ""))


func _top(share: Dictionary) -> String:
	var best := ""
	for party in share:
		if best == "" or float(share[party]) > float(share[best]):
			best = party
	return best


## Who carries it: each new region's unemployment and its household groups.
func _people(s: GameState, when: String) -> void:
	for region in PARTY:
		var r: RegionState = s.regions[region]
		var groups := PackedStringArray()
		for h: HouseholdGroupState in s.households.values():
			if h.region_id == region:
				groups.append("%s hardship %.3f security %.3f access %.3f" % [h.group_id, h.hardship, h.employment_security, h.service_access])
		print("  [%s] %s unemployment %.4f | %s" % [when, region, r.unemployment, "; ".join(groups)])
