class_name CauseLedger
extends RefCounted
## Why a loyalty or support figure stands where it does (lesson L1). Every change
## to a party's, bloc's or minister's loyalty or support goes through shift() or
## set_value(): they apply the change exactly as the caller computed it and
## record what was applied, with its cause. This file explains a figure; it never
## moves one.

## Kinds the bloc leaders remember (L2): written even when no figure moved.
const MEMORY_KINDS := ["promised", "refused", "gave", "kept", "broke", "withdrew"]
const OTHER_KINDS := ["event", "vote", "drift"]
## Real causes kept per actor per figure; one more folds the oldest into `earlier`.
const MAX_ROWS := 16
## Memory items kept per actor once their rows have folded away.
const MAX_MEMORY := 16
const DRIFT_MONTHS := 12
## Causes shown under a figure, newest first.
const SHOWN := 6
const TOLERANCE := 1e-6
## Figures are shown in whole points: a loyalty of 0.42 reads 42.
const POINTS := 100.0


static func key_of(target: Object) -> String:
	if target is Faction:
		return "faction:%s" % (target as Faction).id
	if target is Faction.Wing:
		return "wing:%s" % (target as Faction.Wing).id
	if target is Minister:
		return "minister:%s" % (target as Minister).id
	return ""


## A cause: its kind, the catalogue line it reads (causes.json `labels`), the id
## of the thing it was about, and that thing's name where the line names it.
static func cause(kind: String, label_id: String, ref := "", what := "") -> Dictionary:
	return {"kind": kind, "label_id": label_id, "ref": ref, "what": what}


## old + delta, clamped as the caller says, applied and recorded. Returns what was applied.
static func shift(state: GameState, target: Object, field: String, delta: float, why: Dictionary,
		lo := -1.0, hi := 1.0) -> float:
	return set_value(state, target, field, clampf(float(target.get(field)) + delta, lo, hi), why)


## The caller's own new value, applied and recorded. Returns what was applied.
static func set_value(state: GameState, target: Object, field: String, value: float, why: Dictionary) -> float:
	var old := float(target.get(field))
	target.set(field, value)
	var applied := float(target.get(field)) - old
	_record(state, key_of(target), field, old, applied, why)
	return applied


## Something to remember that moved no figure (a promise made, a bill withdrawn).
## Memory kinds only; the figure is not touched.
static func note(state: GameState, target: Object, field: String, why: Dictionary) -> void:
	if String(why.get("kind", "")) in MEMORY_KINDS:
		_record(state, key_of(target), field, float(target.get(field)), 0.0, why)


static func _record(state: GameState, key: String, field: String, old: float, applied: float, why: Dictionary) -> void:
	if state == null or key == "":
		return
	var kind := String(why.get("kind", "event"))
	var remembered := kind in MEMORY_KINDS
	if applied == 0.0 and not remembered:
		return
	var entry := _entry(state, key, field, old)
	if kind == "drift":
		_roll_drift(state, entry)
		entry["drift"] = float(entry["drift"]) + applied
		entry["drift_months"][0] = float(entry["drift_months"][0]) + applied
		return
	if remembered:
		var actor: Dictionary = state.cause_ledger[key]
		actor["dealings"] = int(actor.get("dealings", 0)) + 1
	var label_id := String(why.get("label_id", ""))
	var ref := String(why.get("ref", ""))
	var rows: Array = entry["rows"]
	for row in rows:
		if int(row["turn"]) == state.turn and String(row["kind"]) == kind \
				and String(row["label_id"]) == label_id and String(row["ref"]) == ref:
			row["delta"] = float(row["delta"]) + applied
			return
	rows.append({"turn": state.turn, "kind": kind, "label_id": label_id, "ref": ref,
		"what": String(why.get("what", "")), "delta": applied})
	while rows.size() > MAX_ROWS:
		var oldest: Dictionary = rows.pop_front()
		entry["earlier"] = float(entry["earlier"]) + float(oldest["delta"])
		if String(oldest["kind"]) in MEMORY_KINDS:
			var kept: Array = state.cause_ledger[key]["memory"]
			kept.append({"turn": oldest["turn"], "kind": oldest["kind"], "label_id": oldest["label_id"],
				"ref": oldest["ref"], "what": oldest.get("what", "")})
			while kept.size() > MAX_MEMORY:
				kept.pop_front()


static func _entry(state: GameState, key: String, field: String, opening: float) -> Dictionary:
	if not state.cause_ledger.has(key):
		state.cause_ledger[key] = {"memory": [], "dealings": 0}
	var actor: Dictionary = state.cause_ledger[key]
	if not actor.has(field):
		var months: Array = []
		months.resize(DRIFT_MONTHS)
		months.fill(0.0)
		actor[field] = {"opening": opening, "opened_turn": state.turn, "earlier": 0.0, "drift": 0.0,
			"drift_months": months, "drift_turn": state.turn, "rows": []}
	return actor[field]


static func _roll_drift(state: GameState, entry: Dictionary) -> void:
	var gap := state.turn - int(entry["drift_turn"])
	if gap <= 0:
		return
	var months: Array = entry["drift_months"]
	for _i in range(mini(gap, DRIFT_MONTHS)):
		months.push_front(0.0)
		months.pop_back()
	entry["drift_turn"] = state.turn


## Everyone whose figures the ledger explains: [key, object, fields] rows.
static func actors(state: GameState) -> Array:
	var out: Array = []
	if state == null or state.country == null:
		return out
	for f in state.country.factions:
		out.append([key_of(f), f, ["loyalty", "support"]])
		for w in f.wings:
			out.append([key_of(w), w, ["loyalty"]])
	for m in state.ministers:
		out.append([key_of(m), m, ["loyalty"]])
	return out


## Writes each actor's opening value where it has none (the end of new_campaign,
## and each month for anyone who has arrived since), and forgets anyone who has
## left the state. Changes no figure.
static func sync(state: GameState) -> void:
	var present := {}
	for row in actors(state):
		present[row[0]] = true
		for field in row[2]:
			_entry(state, String(row[0]), String(field), float((row[1] as Object).get(field)))
	for key in state.cause_ledger.keys():
		if not present.has(key):
			state.cause_ledger.erase(key)


## What the invariant says a figure should be: opening + earlier + drift + rows.
static func explained(entry: Dictionary) -> float:
	var total := float(entry.get("opening", 0.0)) + float(entry.get("earlier", 0.0)) + float(entry.get("drift", 0.0))
	for row in entry.get("rows", []):
		total += float(row["delta"])
	return total


## [key.field, gap] for every figure the ledger does not add up to. Empty when sound.
static func gaps(state: GameState) -> Array:
	var out: Array = []
	for row in actors(state):
		var actor: Dictionary = state.cause_ledger.get(row[0], {})
		for field in row[2]:
			if actor.has(field):
				var gap := float((row[1] as Object).get(field)) - explained(actor[field])
				if absf(gap) > TOLERANCE:
					out.append(["%s.%s" % [row[0], field], gap])
	return out


## The ledger never costs a save: where a figure and its reasons have come apart
## (a change that did not pass through here), the opening value is moved so they
## add up again, and a plain line says so. Called on save and on load.
static func rebase(state: GameState) -> Array[String]:
	var warnings: Array[String] = []
	if state == null or state.country == null:
		return warnings
	for row in actors(state):
		var actor: Dictionary = state.cause_ledger.get(row[0], {})
		var moved := false
		for field in row[2]:
			if not actor.has(field):
				continue
			var entry: Dictionary = actor[field]
			var gap := float((row[1] as Object).get(field)) - explained(entry)
			if absf(gap) > TOLERANCE:
				entry["opening"] = float(entry["opening"]) + gap
				moved = true
		if moved:
			warnings.append("The reasons recorded for %s did not add up and were reset to match." % _name_of(row[1]))
	return warnings


static func _name_of(target: Object) -> String:
	if target is Faction:
		return (target as Faction).name
	if target is Faction.Wing:
		return (target as Faction.Wing).name
	if target is Minister:
		return (target as Minister).name
	return "someone"


## The list under a figure, in whole points, already rounded so that
## start + causes + drift + earlier == now exactly as shown:
## {start: {value, day}, causes: [{amount, day, label}], drift, earlier, now}.
## `day` is an ISO month ("1994-03"). Up to SHOWN causes, newest first; a cause
## too small to show a point joins drift, and older ones join earlier.
static func explain(state: GameState, target: Object, field: String) -> Dictionary:
	var now := roundi(float(target.get(field)) * POINTS)
	var entry: Dictionary = state.cause_ledger.get(key_of(target), {}).get(field, {})
	if entry.is_empty():
		return {"start": {"value": now, "day": _month(state, state.turn)}, "causes": [], "drift": 0, "earlier": 0, "now": now}
	var drift := float(entry["drift"]) * POINTS
	var shown: Array = []
	var rows: Array = entry["rows"]
	for i in range(rows.size() - 1, -1, -1):
		var points := float(rows[i]["delta"]) * POINTS
		if absf(points) < 0.5:
			drift += points
		elif shown.size() < SHOWN:
			shown.append(rows[i])
	var parts: Array[float] = [float(entry["opening"]) * POINTS]
	for row in shown:
		parts.append(float(row["delta"]) * POINTS)
	parts.append(drift)
	# The rest is earlier: the stored sum, the causes older than those shown, and
	# anything the reasons do not cover (that is re-based at the next save).
	var covered := 0.0
	for p in parts:
		covered += p
	parts.append(float(target.get(field)) * POINTS - covered)
	var whole := _whole(parts, now)
	var causes: Array = []
	for i in shown.size():
		if whole[i + 1] != 0:
			causes.append({"amount": whole[i + 1], "day": _month(state, int(shown[i]["turn"])), "label": label(shown[i])})
	return {"start": {"value": whole[0], "day": _month(state, int(entry["opened_turn"]))}, "causes": causes,
		"drift": whole[parts.size() - 2], "earlier": whole[parts.size() - 1], "now": now}


## Largest-remainder rounding: whole numbers that sum to `total`.
static func _whole(parts: Array[float], total: int) -> Array[int]:
	var out: Array[int] = []
	var order: Array = []
	var sum := 0
	for i in parts.size():
		var low := floorf(parts[i])
		out.append(int(low))
		sum += int(low)
		order.append([parts[i] - low, i])
	order.sort_custom(func(a: Array, b: Array) -> bool:
		return float(a[0]) > float(b[0]) or (float(a[0]) == float(b[0]) and int(a[1]) < int(b[1])))
	var left := total - sum
	var n := parts.size()
	var k := 0
	while left > 0:
		out[int(order[k % n][1])] += 1
		left -= 1
		k += 1
	while left < 0:
		out[int(order[n - 1 - (k % n)][1])] -= 1
		left += 1
		k += 1
	return out


## The month `turn` fell in, as "YYYY-MM", counted back from today's date.
static func _month(state: GameState, turn: int) -> String:
	var months := state.year * 12 + (state.month - 1) - (state.turn - turn)
	@warning_ignore("integer_division")
	return "%04d-%02d" % [months / 12, months % 12 + 1]


## The catalogue line for a row: its own (labels), else its kind's (causes).
static func label(row: Dictionary) -> String:
	var catalog: Dictionary = ContentRepository.load_all().get("catalogs", {}).get("causes", {})
	var kind := String(row.get("kind", ""))
	var line := String(catalog.get("labels", {}).get(String(row.get("label_id", "")), ""))
	var what := String(row.get("what", ""))
	if line == "" or (line.contains("{what}") and what == ""):
		line = String(catalog.get("causes", {}).get(kind, kind))
	return line.format({"what": what})


## What an actor remembers of the player, newest first: [{kind, label, day, ref}].
## The rows of memory kinds, then the items kept after their rows folded away.
static func memory(state: GameState, target: Object) -> Array:
	var actor: Dictionary = state.cause_ledger.get(key_of(target), {})
	# Oldest first: the kept items, then each figure's rows in the order they were written.
	var found: Array = (actor.get("memory", []) as Array).duplicate()
	for field in ["loyalty", "support"]:
		for row in actor.get(field, {}).get("rows", []):
			if String(row["kind"]) in MEMORY_KINDS:
				found.append(row)
	var order: Array = range(found.size())
	order.sort_custom(func(a: int, b: int) -> bool:
		var ta := int(found[a]["turn"])
		var tb := int(found[b]["turn"])
		return ta > tb or (ta == tb and a > b))
	var seen := {}
	var out: Array = []
	for i in order:
		var row: Dictionary = found[i]
		var id := "%d|%s|%s|%s" % [int(row["turn"]), row["kind"], row["label_id"], row["ref"]]
		if seen.has(id):
			continue
		seen[id] = true
		out.append({"kind": String(row["kind"]), "label": label(row), "day": _month(state, int(row["turn"])), "ref": String(row["ref"])})
	return out


## The blocs the player has dealt with most (L11): [{wing_id, dealings}], most
## first, ties by id. A bloc never dealt with is not listed.
static func most_dealt(state: GameState, n: int) -> Array:
	var rows: Array = []
	for f in state.country.factions:
		for w in f.wings:
			var dealings := int(state.cause_ledger.get(key_of(w), {}).get("dealings", 0))
			if dealings > 0:
				rows.append({"wing_id": w.id, "dealings": dealings})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["dealings"]) > int(b["dealings"]) or (int(a["dealings"]) == int(b["dealings"]) and String(a["wing_id"]) < String(b["wing_id"])))
	return rows.slice(0, n)
