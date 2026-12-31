class_name DomesticPolitics
extends RefCounted

const CAMPAIGN_COST := 8.0
const MEETING_COST := 6.0
const LOCAL_GAIN := 0.018
const LOCAL_CEILING := 0.75
const PROMISE_MONTHS := 6
const REQUIRED_FUNDING_MONTHS := 3
const MAX_OPEN_PROMISES := 6
const LEDGER_LIMIT := 32
const KEPT_LOYALTY := 0.08
const BROKEN_LOYALTY := -0.10
const KEPT_APPROVAL := 0.008
const BROKEN_APPROVAL := -0.012
const CAMPAIGNS_PROMISED := 2
## Promise kinds only a government can keep; they lapse when the player leaves office.
const GOVERNMENT_ONLY_PROMISES := ["law", "budget", "representation"]

static func ensure(state: GameState) -> void:
	if state.domestic == null:
		state.domestic = DomesticPoliticsState.new()
	if state.domestic.counterparts.is_empty():
		state.domestic.counterparts = counterpart_rows(state)

# The fallback is pure: opening a desk never consumes RNG or changes a save.
static func counterpart_rows(state: GameState) -> Array[Dictionary]:
	if state.domestic != null and not state.domestic.counterparts.is_empty():
		return _named(state.domestic.counterparts.duplicate(true))
	var rows: Array[Dictionary] = []
	var first := ["Mira", "Anton", "Elena", "Pavel", "Nadia", "Ivo", "Toma", "Vera"]
	var last := ["Radek", "Veles", "Marin", "Kolar", "Dobrev", "Laska", "Orlic", "Petran"]
	var index := 0
	for f in state.country.factions:
		rows.append({"id": "party:" + f.id, "name": f.leader if f.leader != "" else "%s %s" % [first[index % 8], last[index % 8]],
			"faction_id": f.id, "wing_id": "", "title": f.name + " negotiator"})
		for w in f.wings:
			index += 1
			rows.append({"id": "wing:" + w.id, "name": "%s %s" % [first[index % 8], last[(index / 8 + index) % 8]],
				"faction_id": f.id, "wing_id": w.id, "title": f.name + " / " + w.name})
		index += 1
	return _named(rows)

## The party or bloc a counterpart row speaks for, or null.
## A bloc with a leader in the catalogue is that leader (L2): looked up, never
## stored, so an old save shows the new names. Other rows keep their own.
static func _named(rows: Array[Dictionary]) -> Array[Dictionary]:
	var leaders := BlocLeaders.rows()
	for row in rows:
		var wing_id := String(row.get("wing_id", ""))
		if leaders.has(wing_id):
			row["name"] = String(leaders[wing_id]["name"])
	return rows


static func counterpart_target(state: GameState, cp: Dictionary) -> Object:
	var f := Elections._faction(state, String(cp.get("faction_id", "")))
	if f == null or String(cp.get("wing_id", "")) == "":
		return f
	for w in f.wings:
		if w.id == String(cp.wing_id):
			return w
	return null

static func counterpart(state: GameState, id: String) -> Dictionary:
	for row in counterpart_rows(state):
		if String(row.id) == id:
			return row
	return {}

static func offers(state: GameState, cp: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var f := Elections._faction(state, String(cp.get("faction_id", "")))
	if f == null:
		return out
	var ideology := f.effective_ideology()
	for w in f.wings:
		if w.id == String(cp.get("wing_id", "")):
			ideology = w.ideology
	var ranked: Array = []
	for law in LawActions.catalog_laws():
		if law.tier == "executive_order" or state.enacted_laws.any(func(l: Law): return l.id == law.id):
			continue
		var distance := Vector2(ideology.economic - law.ideology_economic, ideology.social - law.ideology_social).length()
		ranked.append({"law": law, "distance": distance})
	ranked.sort_custom(func(a, b): return a.distance < b.distance or (a.distance == b.distance and a.law.id < b.law.id))
	if not ranked.is_empty():
		var law: Law = ranked[0].law
		if state.player.in_government:
			out.append({"id": "law:" + law.id, "kind": "law", "target": law.id, "threshold": 1.0,
				"label": "Enact %s within %d months" % [law.name, PROMISE_MONTHS]})
		else:
			out.append({"id": "campaign:" + law.id, "kind": "campaign", "target": law.id, "threshold": float(CAMPAIGNS_PROMISED),
				"label": "Campaign for %s twice within %d months" % [law.name, PROMISE_MONTHS]})
	if state.player.in_government:
		var line := "industry_and_jobs" if ideology.economic < 0.0 else "state_administration"
		if String(cp.get("wing_id", "")) != "":
			var priorities: Dictionary = BudgetSim.priorities().get(String(cp.wing_id), {})
			for key in priorities:
				if float(priorities[key]) > float(priorities.get(line, 0.0)):
					line = String(key)
		var current := 0.0 if state.active_budget == null else float(state.active_budget.allocations.get(line, 0.0))
		var threshold := maxf(1.0, current * 1.10)
		out.append({"id": "budget:" + line, "kind": "budget", "target": line, "threshold": threshold,
			"label": "Deliver %.1f to %s for %d months within %d months" % [threshold, line.replace("_", " "), REQUIRED_FUNDING_MONTHS, PROMISE_MONTHS]})
		# Only a coalition partner can be promised a seat at the cabinet table.
		if f.in_coalition and f.id != state.player.faction_id \
				and not state.ministers.any(func(m: Minister): return m.faction_id == f.id):
			out.append({"id": "representation:" + f.id, "kind": "representation", "target": f.id, "threshold": 1.0,
				"label": "Appoint a %s minister within %d months" % [f.name, PROMISE_MONTHS]})
	return out

static func campaign_reason(state: GameState, region_id: String) -> String:
	if state.domestic != null and not state.domestic.pending_formation.is_empty():
		return "Settle the election before campaigning."
	if state.domestic == null or state.domestic.priority_bill_id == "":
		return "Choose a campaign priority first."
	if not state.regions.has(region_id):
		return "Choose a known region."
	if Elections.access(state.regions[region_id]) <= 0.0:
		return "There is no electoral access in this region."
	if state.domestic.campaign_turn == state.turn:
		return "You can run one regional campaign a month."
	if state.player.political_capital < CAMPAIGN_COST:
		return "Requires %.0f political capital." % CAMPAIGN_COST
	return ""

## What one regional campaign adds to your support there.
static func campaign_gain(state: GameState, region: RegionState) -> float:
	var old := float(Elections.base_support(state, region).get(state.player.faction_id, 0.0))  # not the bus lift
	return minf(LOCAL_GAIN * Elections.access(region), maxf(0.0, LOCAL_CEILING - old))

## Campaigns already made for a promise: on its pledge and in the regions.
static func campaign_count(state: GameState, p: Dictionary) -> int:
	var count := int(p.get("pledge_campaigns", 0))
	for campaign in state.domestic.campaigns:
		if String(campaign.get("bill_id", "")) == String(p.target) and int(campaign.get("turn", -1)) >= int(p.made_turn):
			count += 1
	return count

## Preview row: the open promise a campaign for this bill would count towards.
static func campaign_promise_rows(state: GameState, bill_id: String) -> Array:
	var rows: Array = []
	if state.domestic != null:
		for p in state.domestic.promises:
			if String(p.status) == "open" and String(p.kind) == "campaign" and String(p.target) == bill_id:
				rows.append({"text": "Counts towards your promise to %s (%d of %d so far)" % [
					counterpart(state, String(p.counterpart_id)).get("name", "your counterpart"), campaign_count(state, p), CAMPAIGNS_PROMISED], "tone": 1})
	return rows

## A campaign on a manifesto pledge counts towards an open promise to campaign for that law.
static func count_pledge_campaign(state: GameState, bill_id: String) -> void:
	if state.domestic == null:
		return
	for p in state.domestic.promises:
		if String(p.status) == "open" and String(p.kind) == "campaign" and String(p.target) == bill_id:
			p.pledge_campaigns = int(p.get("pledge_campaigns", 0)) + 1

static func monthly(state: GameState) -> Array[String]:
	ensure(state)
	var notes: Array[String] = []
	for p in state.domestic.promises:
		if String(p.status) != "open" or int(p.get("evaluated_turn", -1)) == state.turn:
			continue
		p.evaluated_turn = state.turn
		# Leaving office voids government-only promises: they lapse with no
		# verdict, no loyalty shift and no approval cost.
		if not state.player.in_government and String(p.kind) in GOVERNMENT_ONLY_PROMISES:
			p.status = "lapsed"
			p.resolved_turn = state.turn
			var lapsed_cp := counterpart(state, String(p.counterpart_id))
			p.report = "%d/%02d — %s: promise lapsed on leaving office. %s" % [state.year, state.month, lapsed_cp.get("name", "Your counterpart"), p.label]
			notes.append(String(p.report))
			continue
		var delivered := false
		match String(p.kind):
			"law":
				delivered = state.enacted_laws.any(func(l: Law): return l.id == String(p.target))
			"campaign":
				var count := campaign_count(state, p)
				p.progress = mini(CAMPAIGNS_PROMISED, count)
				delivered = count >= CAMPAIGNS_PROMISED
			"budget":
				var actual := 0.0 if state.active_budget == null else float(state.active_budget.allocations.get(String(p.target), 0.0))
				if state.player.in_government and actual + 0.000001 >= float(p.threshold):
					p.progress = int(p.get("progress", 0)) + 1
				delivered = int(p.get("progress", 0)) >= REQUIRED_FUNDING_MONTHS
			"representation":
				delivered = state.player.in_government and state.ministers.any(func(m: Minister): return m.faction_id == String(p.target))
		if not delivered and state.turn < int(p.due_turn):
			continue
		p.status = "kept" if delivered else "broken"
		p.resolved_turn = state.turn
		var cp := counterpart(state, String(p.counterpart_id))
		var f := Elections._faction(state, String(cp.get("faction_id", "")))
		var shift := KEPT_LOYALTY if delivered else BROKEN_LOYALTY
		var why := CauseLedger.cause("kept" if delivered else "broke", "promise_kept" if delivered else "promise_broken", String(p.target))
		if f != null:
			if String(cp.get("wing_id", "")) == "":
				CauseLedger.shift(state, f, "loyalty", shift, why)
			else:
				for w in f.wings:
					if w.id == String(cp.wing_id):
						CauseLedger.shift(state, w, "loyalty", shift, why)
						if delivered:
							Favours.make(state, w, Favours.OWED_TO_YOU, "promise_kept")
		state.player.approval = clampf(state.player.approval + (KEPT_APPROVAL if delivered else BROKEN_APPROVAL), 0.0, 1.0)
		var note := "%d/%02d — %s: promise %s. %s" % [state.year, state.month, cp.get("name", "Your counterpart"), p.status, p.label]
		p.report = note
		notes.append(note)
	return notes

static func read_model(state: GameState) -> Dictionary:
	return DomesticPoliticsModel.build(state)
