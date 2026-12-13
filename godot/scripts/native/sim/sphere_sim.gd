class_name SphereSim
extends RefCounted

## The four powers and their hold on everyone else (spec section 1). Slice 1
## moves no other number in the game and draws no random numbers: it watches
## the existing world and keeps score.

const POWERS: Array[String] = ["concert", "columbria", "krasova", "hanlin"]
const NON_ALIGNED := "non_aligned"
const NAMES := {"concert": "The Concert", "columbria": "Columbria", "krasova": "Krasova",
	"hanlin": "Hanlin", "non_aligned": "Non-aligned"}
## The Concert's three states act as one power. This is not the wider `concert`
## bloc in foreign_orientation.json, whose other members are small states here.
const MEMBERS := {"concert": ["aldermark", "valcourt", "brisca"], "columbria": ["columbria"],
	"krasova": ["krasova"], "hanlin": ["hanlin"]}

const ALIGNED_ABOVE := 0.5
const LEAD := 0.15
const CONTESTED_FLOOR := 0.25

const START_OVERRIDES := {"ardenia": {"concert": 0.30, "columbria": 0.10, "krasova": 0.30, "hanlin": 0.05}}
const BASE_SHARE := 0.05
const REGIME_LEAN := {
	"democracy": {"concert": 0.20, "columbria": 0.10, "krasova": 0.0, "hanlin": 0.0},
	"hybrid": {"concert": 0.20, "columbria": 0.0, "krasova": 0.20, "hanlin": 0.05},
	"autocracy": {"concert": 0.0, "columbria": 0.0, "krasova": 0.15, "hanlin": 0.10},
}
## Which existing bloc in `foreign.members` stands for each power.
const BLOC_OF := {"concert": "concert", "columbria": "meridian", "krasova": "union"}
const BLOC_SHARE := {"concert": 0.30, "columbria": 0.10, "krasova": 0.30}
const ALLY_SHARE := 0.40
const CHOSEN_BY_POWER_SHARE := 0.20
const ENEMY_OF_RIVAL_SHARE := 0.05


## A share moves this fraction of the way to where its pull puts it, each month.
const MONTHLY_RATE := 0.08
## Share gained per unit the pull has risen since the anchor was set.
const PULL_TO_SHARE := 0.35
const TRADE_PULL := 0.5
const TREATY_PULL := {"trade": 0.25, "defense": 0.5}
const SANCTION_PULL := 0.5
const BLOC_PULL := 0.3
const LOAN_PULL := 0.1
const COMMITMENT_PULL := 0.6
## A government at social -1 (nationalist) leans to Krasova, at +1 to the Concert.
const IDEOLOGY_PULL := 0.3

## WorldSim outcomes, as a share shift for the power involved.
const OUTCOME_SHIFT := {"trade_pact": 0.03, "courted": 0.01, "undermined": -0.01, "condemned": -0.02}
## A small state dealing with another small state moves this much of that.
const SECOND_HAND := 0.5


static func power_of(country_id: String) -> String:
	for p in POWERS:
		if country_id in MEMBERS[p]:
			return p
	return ""


## {status, sphere, rival}: status is "aligned", "contested" or "non_aligned".
## Ties go to the earlier power in POWERS, so the answer is stable.
static func classify(shares: Dictionary) -> Dictionary:
	var top := ""
	var second := ""
	for p in POWERS:
		var s := float(shares.get(p, 0.0))
		if top == "" or s > float(shares.get(top, 0.0)):
			second = top
			top = p
		elif second == "" or s > float(shares.get(second, 0.0)):
			second = p
	var a := float(shares.get(top, 0.0))
	var b := float(shares.get(second, 0.0))
	if a > ALIGNED_ABOVE and a - b >= LEAD:
		return {"status": "aligned", "sphere": top, "rival": ""}
	if a >= CONTESTED_FLOOR and b >= CONTESTED_FLOOR and a - b < LEAD:
		return {"status": "contested", "sphere": top, "rival": second}
	return {"status": NON_ALIGNED, "sphere": "", "rival": ""}


static func ensure(state: GameState) -> void:
	var f := state.foreign
	if not f.influence.is_empty():
		return
	for c in _everyone(state):
		if power_of(c.id) != "":
			continue
		var shares := starting_shares(state, c)
		f.influence[c.id] = shares
		var anchor := {}
		for p in POWERS:
			anchor[p] = {"share": float(shares[p]), "pull": pull(state, c, p)}
		f.influence_anchor[c.id] = anchor
	f.balance_start = balance(state)


static func _everyone(state: GameState) -> Array[Country]:
	var out: Array[Country] = [state.country]
	out.append_array(state.world)
	return out


## Ardenia's shares are authored. Everyone else's are read from who they are,
## in this order: base + regime + bloc + ally + chosen by a power; a declared
## rival's power then goes to zero and every other power gains a little.
static func starting_shares(state: GameState, c: Country) -> Dictionary:
	if START_OVERRIDES.has(c.id):
		return (START_OVERRIDES[c.id] as Dictionary).duplicate()
	var family := String(Country.REGIME_FAMILIES.get(c.regime_type, "hybrid"))
	var ally := String(c.agenda.get("ally", ""))
	var raw := {}
	for p in POWERS:
		var share := BASE_SHARE + float(REGIME_LEAN[family][p])
		if BLOC_OF.has(p) and c.id in state.foreign.members.get(BLOC_OF[p], []):
			share += float(BLOC_SHARE[p])
		if ally in MEMBERS[p]:
			share += ALLY_SHARE
		for member_id in MEMBERS[p]:
			var member := state.world_country(String(member_id))
			if member != null and String(member.agenda.get("ally", "")) == c.id:
				share += CHOSEN_BY_POWER_SHARE
		raw[p] = share
	var rival_power := power_of(String(c.agenda.get("rival", "")))
	if rival_power != "":
		for p in POWERS:
			raw[p] = 0.0 if p == rival_power else float(raw[p]) + ENEMY_OF_RIVAL_SHARE
	return _capped(raw)


static func _capped(shares: Dictionary) -> Dictionary:
	var total := 0.0
	for p in shares:
		total += float(shares[p])
	var out := {}
	for p in shares:
		out[p] = float(shares[p]) / total if total > 1.0 else float(shares[p])
	return out


## How much `c` is drawn to `power` today, from what the world already tracks.
static func pull(state: GameState, c: Country, power: String) -> float:
	var warmth := 0.0
	var trade := 0.0
	var treaties := 0.0
	var sanctioned := false
	var seen := 0
	for id in MEMBERS[power]:
		var rel: Country.BilateralRelation = c.relations.get(id)
		if rel == null:
			continue
		seen += 1
		warmth += rel.score
		trade += rel.trade_volume
		sanctioned = sanctioned or rel.sanctioned
		for tr in rel.treaties:
			if tr is Dictionary:
				treaties += float(TREATY_PULL.get(String(tr.get("type", "")), 0.0))
	var out := treaties + TRADE_PULL * minf(1.0, trade / DiplomacySim.TRADE_CEILING)
	if seen > 0:
		out += warmth / seen
	if sanctioned:
		out -= SANCTION_PULL
	if BLOC_OF.has(power) and c.id in state.foreign.members.get(BLOC_OF[power], []):
		out += BLOC_PULL
	return out + _player_pull(state, c, power) if c == state.country else out


static func _player_pull(state: GameState, c: Country, power: String) -> float:
	var out := 0.0
	for loan in c.economy.loans:
		if String(loan.get("lender_id", "")) in MEMBERS[power]:
			out += LOAN_PULL
	if BLOC_OF.has(power):
		out += COMMITMENT_PULL * ForeignSim.commitment(state, String(BLOC_OF[power]))
	var social := _ruling_social(state)
	if power == "krasova":
		out -= IDEOLOGY_PULL * social
	elif power == "concert":
		out += IDEOLOGY_PULL * social
	return out


static func _ruling_social(state: GameState) -> float:
	for faction in state.country.factions:
		if faction.id == state.ruling_faction_id:
			return faction.ideology.social
	return 0.0


## The close's step: every share eases towards anchor + what has changed since.
static func monthly(state: GameState) -> void:
	var f := state.foreign
	for id in f.influence:
		var c := WorldSim.country_by_id(state, String(id))
		if c == null:
			continue
		var moved := {}
		for p in POWERS:
			var anchor: Dictionary = f.influence_anchor[id][p]
			var target := clampf(float(anchor["share"]) + PULL_TO_SHARE * (pull(state, c, p) - float(anchor["pull"])), 0.0, 1.0)
			var now := float(f.influence[id][p])
			moved[p] = now + (target - now) * MONTHLY_RATE
		f.influence[id] = _capped(moved)


## Each segment's share of the world's weight; contested countries are nobody's
## yet, so they count with the non-aligned. Sums to 1.
static func balance(state: GameState) -> Dictionary:
	return _balance_over(state, _everyone(state))


## The same sum over Ardenia, Krasova and every country bordering either: the
## world bar alone would hide Krasova, which holds about 2% of the world's weight.
static func regional_balance(state: GameState) -> Dictionary:
	var near := neighbourhood(state)
	var here: Array[Country] = []
	for c in _everyone(state):
		if c.id in near:
			here.append(c)
	return _balance_over(state, here)


## Ardenia, Krasova and everyone bordering either. Country files don't list
## borders symmetrically, so a border counts if either side names it.
## Other great powers appear only through the countries aligned to them.
static func neighbourhood(state: GameState) -> Array[String]:
	var data: Dictionary = ContentRepository.load_all().get("countries", {})
	var core: Array[String] = [state.country.id, "krasova"]
	var out: Array[String] = core.duplicate()
	for id in data:
		var theirs: Array = (data[id] as Dictionary).get("neighbours", [])
		var borders := false
		for c in core:
			borders = borders or c in theirs or String(id) in (data.get(c, {}) as Dictionary).get("neighbours", [])
		if borders and power_of(String(id)) == "" and not (String(id) in out):
			out.append(String(id))
	return out


static func _balance_over(state: GameState, countries: Array[Country]) -> Dictionary:
	var weights := {NON_ALIGNED: 0.0}
	for p in POWERS:
		weights[p] = 0.0
	var total := 0.0
	for c in countries:
		var stability := state.stability_value if c == state.country else c.stability
		var weight := c.economy.gdp * (0.5 + 0.5 * stability)
		var segment := segment_of(state, c.id)
		weights[segment] = float(weights[segment]) + weight
		total += weight
	var out := {}
	for key in weights:
		out[key] = 0.0 if total <= 0.0 else float(weights[key]) / total
	return out


static func segment_of(state: GameState, country_id: String) -> String:
	var own := power_of(country_id)
	if own != "":
		return own
	var seen := classify(state.foreign.influence.get(country_id, {}))
	return String(seen["sphere"]) if String(seen["status"]) == "aligned" else NON_ALIGNED


## A matured WorldSim plan moves influence for good: the anchor shifts with the
## share, or the monthly easing would quietly undo it.
static func on_outcome(state: GameState, actor: Country, target_id: String, outcome: String) -> void:
	var delta := float(OUTCOME_SHIFT.get(outcome, 0.0))
	if delta == 0.0 or state.foreign.influence.is_empty():
		return
	var actor_power := power_of(actor.id)
	var target_power := power_of(target_id)
	if actor_power != "" and target_power == "":
		if delta > 0.0: # A power's hostility never costs it its own hold (plan, decision 6).
			_shift(state, target_id, actor_power, delta)
	elif actor_power == "" and target_power != "":
		_shift(state, actor.id, target_power, delta)
	elif actor_power == "" and target_power == "":
		var seen := classify(state.foreign.influence.get(target_id, {}))
		if String(seen["status"]) == "aligned":
			_shift(state, actor.id, String(seen["sphere"]), delta * SECOND_HAND)


## The shares after one power's share moves by `delta` and the total is brought back under one.
static func shifted(shares: Dictionary, power: String, delta: float) -> Dictionary:
	var out: Dictionary = shares.duplicate()
	out[power] = clampf(float(out[power]) + delta, 0.0, 1.0)
	return _capped(out)


static func _shift(state: GameState, country_id: String, power: String, delta: float) -> void:
	var f := state.foreign
	if not f.influence.has(country_id):
		return
	f.influence[country_id] = shifted(f.influence[country_id], power, delta)
	var anchor: Dictionary = f.influence_anchor[country_id][power]
	anchor["share"] = clampf(float(anchor["share"]) + delta, 0.0, 1.0)


## The `spheres` section of the snapshot.
static func read_model(state: GameState) -> Dictionary:
	var f := state.foreign
	if f.influence.is_empty():
		return {"segments": [], "regional_balance": [], "powers": [], "countries": {}, "player": {}}
	var now := balance(state)
	var keys: Array = POWERS.duplicate()
	keys.append(NON_ALIGNED)
	var segments: Array = []
	for key in keys:
		segments.append({"id": key, "name": NAMES[key], "share": now[key],
			"change": float(now[key]) - float(f.balance_start.get(key, now[key]))})
	var player_shares: Dictionary = f.influence[state.country.id]
	var rows := {}
	for p in POWERS:
		rows[p] = {"id": p, "name": NAMES[p], "share": now[p],
			"change": float(now[p]) - float(f.balance_start.get(p, now[p])),
			"members": [], "clients": [], "contested": [], "player_share": float(player_shares[p])}
	var countries := {}
	var everyone := _everyone(state)
	everyone.sort_custom(func(a: Country, b: Country) -> bool: return a.name < b.name)
	for c in everyone:
		var own := power_of(c.id)
		if own != "":
			countries[c.id] = {"status": "power", "sphere": own, "rival": "", "shares": {}}
			rows[own]["members"].append(c.name)
			continue
		var seen := classify(f.influence[c.id])
		countries[c.id] = {"status": seen["status"], "sphere": seen["sphere"], "rival": seen["rival"],
			"shares": (f.influence[c.id] as Dictionary).duplicate()}
		match String(seen["status"]):
			"aligned":
				rows[seen["sphere"]]["clients"].append(c.name)
			"contested":
				rows[seen["sphere"]]["contested"].append(c.name)
				rows[seen["rival"]]["contested"].append(c.name)
	var powers: Array = []
	var shares: Array = []
	for p in POWERS:
		powers.append(rows[p])
		shares.append({"id": p, "name": NAMES[p], "share": float(player_shares[p])})
	var player: Dictionary = countries[state.country.id]
	var regional := regional_balance(state)
	var regional_rows: Array = []
	for key in keys:
		regional_rows.append({"id": key, "name": NAMES[key], "share": regional[key]})
	return {"segments": segments, "regional_balance": regional_rows, "powers": powers, "countries": countries,
		"player": {"status": player["status"], "sphere": player["sphere"], "rival": player["rival"], "shares": shares}}
