extends SceneTree
## Probe, not a unit test (L3 review revision 4): what lobbying now costs. Per
## seed, one bill is tabled and its largest lobbied party's dominant bloc is
## lobbied to the cap; then real months. Three runs from the same start:
##   control  - no lobbying;
##   repaid   - lobbied, the favour repaid after REPAY_MONTHS months;
##   unpaid   - lobbied, never repaid (breaks at Favours.UNPAID_MONTHS).
## Prints the lean the lobbying bought on that bloc, the loyalty the favour
## itself cost (summed from the cause ledger), and the bloc's whole loyalty gap
## to the control run. Expected from the constants: repaid 3 x UNPAID_COST,
## unpaid UNPAID_MONTHS x UNPAID_COST + BROKEN_COST, against a lean of up to
## LOBBY_CAP. Calibration numbers are reported, never asserted.
## Run: godot --headless --path godot --script res://tests/native/favours_probe.gd
## (3 seeds x 3 runs x 14 months: about one to three minutes.)

const NativeGameScript = preload("res://scripts/native/native_game.gd")
const SEEDS := [424242, 7, 1993]
const REPAY_MONTHS := 3
const LABELS := ["favour_unpaid", "favour_broken"]


static func _state(seed: int) -> GameState:
	var state: GameState = GameFactory.new_campaign(ContentRepository.load_all(), {"country_id": "ardenia",
		"background_id": "none", "difficulty_id": "normal", "opening_role": "government", "seed": seed})
	state.player.political_capital = 1000.0
	return state


static func _propose(state: GameState) -> String:
	for law in LawActions.catalog_laws():
		if law.tier == "statutory" and LawActions.propose(state, law.id).get("ok", false):
			return law.id
	return ""


static func _lean(state: GameState, wing_id: String) -> float:
	for party in LawActions.projection(state, state.pending_law)["breakdown"]:
		for w in party["wings"]:
			if String(w["wing_id"]) == wing_id:
				return float(w["lean"])
	return 0.0


## The party with the most seats among those with two or more blocs.
static func _target(state: GameState) -> Faction:
	var best: Faction = null
	for f in state.country.factions:
		if f.wings.size() >= 2 and f.seats > 0 and (best == null or f.seats > best.seats):
			best = f
	return best


static func _favour_cost(state: GameState, wing: Faction.Wing) -> float:
	var total := 0.0
	for row in state.cause_ledger.get(CauseLedger.key_of(wing), {}).get("loyalty", {}).get("rows", []):
		if String(row["label_id"]) in LABELS:
			total += float(row["delta"])
	return -total


## [lean bought, favour cost, loyalty at the end, owed after the vote].
static func _run(seed: int, mode: String, months: int) -> Array:
	var state := _state(seed)
	var party := _target(state)
	var wing := party.dominant_wing()
	_propose(state)
	var lean_before := _lean(state, wing.id)
	if mode != "control":
		while LawActions.lobby(state, party.id).get("ok", false):
			pass
	var bought := _lean(state, wing.id) - lean_before
	LawActions.vote(state)
	var owed := not Favours.live(state, wing.id, Favours.YOU_OWE).is_empty()
	for i in months:
		if mode == "repaid" and i == REPAY_MONTHS:
			var row := Favours.live(state, wing.id, Favours.YOU_OWE)
			if not row.is_empty():
				Favours.repay(state, row)
		NativeGameScript.next_month(state)
	return [bought, _favour_cost(state, wing), wing.loyalty, owed]


func _initialize() -> void:
	var months := Favours.UNPAID_MONTHS + 2
	print("FAVOURS expected: repaid %.3f, unpaid %.3f, lean per lobby step %.2f capped at %.2f" % [
		REPAY_MONTHS * Favours.UNPAID_COST, Favours.UNPAID_MONTHS * Favours.UNPAID_COST + Favours.BROKEN_COST,
		LawActions.LOBBY_INCREMENT, LawActions.LOBBY_CAP])
	for seed in SEEDS:
		var control := _run(int(seed), "control", months)
		for mode in ["repaid", "unpaid"]:
			var r := _run(int(seed), mode, months)
			print("FAVOURS seed %d %-6s owed=%s lean_bought=%+.3f favour_cost=%.3f loyalty_gap_to_control=%+.3f" % [
				int(seed), mode, r[3], float(r[0]), float(r[1]), float(r[2]) - float(control[2])])
	quit(0)
