class_name CrisisStrength
extends RefCounted

## How strong each side of a crisis is, who stands behind it, and who wins
## (spec section 2: "computed from the two countries' strength and their
## backers, off screen"). This is the only place those numbers are read. The
## military design replaces the body of `side_strength`, or sets
## `military_hook`, and nothing else changes. No random numbers.

const POWER_BACK := 0.6
const SMALL_BACK := 0.25
const SMALL_BACK_CAP := 0.3
const BACK_MIN := 0.2
const BACK_GAP := 0.12
const RELATION_PULL := 0.3
const DECISIVE := 1.15

## The military design's door: Callable(state, row, side) -> float. Unset today.
static var military_hook: Callable = Callable()


## The same weight SphereSim.balance gives a country: GDP x (0.5 + 0.5 x stability).
static func base(state: GameState, c: Country) -> float:
	var stability := state.stability_value if c == state.country else c.stability
	return c.economy.gdp * (0.5 + 0.5 * stability)


## A side's weight with the backers recorded on the row: each great power adds
## POWER_BACK of it, smaller backers add SMALL_BACK of their own weight, capped.
static func side_strength(state: GameState, row: Dictionary, side: String) -> float:
	if military_hook.is_valid():
		return float(military_hook.call(state, row, side))
	var own := base(state, state.world_country(String(row[side])))
	var powers := 0
	var small := 0.0
	var backs: Dictionary = row.get("backs", {})
	for id in backs:
		if String(backs[id]) != side:
			continue
		if String(id) in SphereSim.POWERS:
			powers += 1
		else:
			small += base(state, WorldSim.country_by_id(state, String(id)))
	return own * (1.0 + POWER_BACK * powers + minf(SMALL_BACK_CAP, SMALL_BACK * small / maxf(own, 1.0)))


## {side: "a" | "b" | "draw", ratio, a, b}. A draw unless one side is at least DECISIVE times the other.
static func verdict(state: GameState, row: Dictionary) -> Dictionary:
	var a := side_strength(state, row, "a")
	var b := side_strength(state, row, "b")
	var ratio := maxf(a, b) / maxf(minf(a, b), 1.0)
	var side := "draw"
	if ratio >= DECISIVE:
		side = "a" if a > b else "b"
	return {"side": side, "ratio": ratio, "a": a, "b": b}


static func share_of_a(state: GameState, row: Dictionary) -> float:
	var a := side_strength(state, row, "a")
	var b := side_strength(state, row, "b")
	return a / maxf(a + b, 1.0)


## How close `c` is to `power`: its share held plus a third of the power's lead state's relation.
static func pull(state: GameState, power: String, c: Country) -> float:
	var shares: Dictionary = state.foreign.influence.get(c.id, {})
	var lead := PowerSim.lead_of(state, power)
	var rel: Country.BilateralRelation = lead.relations.get(c.id) if lead != null else null
	return float(shares.get(power, 0.0)) + RELATION_PULL * (0.0 if rel == null else rel.score)


## Who stands behind which side right now: a power backs the side it is closer
## to if that pull is at least BACK_MIN and BACK_GAP ahead; a party's ally (a
## smaller state) backs it; Ardenia backs the side the player chose, else a
## partner of a defence pact.
static func backers(state: GameState, row: Dictionary) -> Dictionary:
	var out := {}
	var a := state.world_country(String(row["a"]))
	var b := state.world_country(String(row["b"]))
	for power in SphereSim.POWERS:
		var pa := pull(state, power, a)
		var pb := pull(state, power, b)
		if maxf(pa, pb) >= BACK_MIN and absf(pa - pb) >= BACK_GAP:
			out[power] = "a" if pa > pb else "b"
	for side in ["a", "b"]:
		var party := a if side == "a" else b
		var other := b if side == "a" else a
		var friend_id := String(party.agenda.get("ally", ""))
		var friend := state.world_country(friend_id)
		if friend != null and friend != other and SphereSim.power_of(friend_id) == "" \
				and not friend.in_civil_war and not out.has(friend_id):
			out[friend_id] = side
	var player := String(row.get("player_side", ""))
	if player == "":
		player = _pact_side(state, a, b)
	if player != "":
		out[state.country.id] = player
	return out


static func _pact_side(state: GameState, a: Country, b: Country) -> String:
	for entry in [["a", a], ["b", b]]:
		var rel: Country.BilateralRelation = state.country.relations.get((entry[1] as Country).id)
		if rel == null:
			continue
		for tr in rel.treaties:
			if tr is Dictionary and String(tr.get("type", "")) == "defense":
				return String(entry[0])
	return ""
