class_name BackgroundSim
extends RefCounted
## The player's background ability: one card per background (backgrounds.json:
## action_label / action_cost / action_cooldown), port of player_ops.op_background_action.

const META_KEY := "background_action_turn"
const MAX_LOBBY := 0.5


static func definition(state: GameState) -> Dictionary:
	var id := String(state.campaign_meta.get("background", "none"))
	return CampaignSetup.entry(ContentRepository.load_all().get("catalogs", {}).get("backgrounds", []), id)


static func _reason(state: GameState, bg: Dictionary) -> String:
	if bg.is_empty() or String(bg.get("action_label", "")) == "":
		return "Nothing in your past gives you an edge here."
	var last := int(state.campaign_meta.get(META_KEY, -9999))
	var cooldown := int(bg.get("action_cooldown", 10))
	if state.turn - last < cooldown:
		return "It is too soon to play that card again. Wait %d month(s)." % (cooldown - (state.turn - last))
	if state.player.political_capital < float(bg.get("action_cost", 0.0)):
		return "Not enough political capital (need %.0f)." % float(bg.get("action_cost", 0.0))
	if String(bg["id"]) == "lawyer" and state.pending_law == null:
		return "No pending bill to redraft."
	return ""


## Every number a background card moves, read by act() and by the hover
## preview, so the tooltip cannot drift from what the card does.
## modifier: [target, magnitude, onset, ramp, hold, decay].
## loyalty: [axis, threshold, delta]; a positive threshold means "above it".
const EFFECTS := {
	"economist": {"modifier": ["inflation", -0.008, 0, 1, 5, 3]},
	"former_general": {"stability": 0.05, "stability_cap": 0.95,
		"loyalty": [["social", -0.3, 0.05], ["social", 0.5, -0.03]]},
	"union_leader": {"loyalty": [["economic", -0.3, 0.06]]},
	"business_executive": {"modifier": ["gdp_growth", 0.004, 0, 2, 6, 3],
		"loyalty": [["economic", 0.3, 0.05]]},
	"lawyer": {"lobby": 0.10},
	"academic": {"modifier": ["approval_bias", 0.015, 1, 2, 6, 3]},
	"career_politician": {"political_capital": 10.0},
}
const MODIFIER_LABELS := {"inflation": ["Inflation", -1], "gdp_growth": ["Growth", 1], "approval_bias": ["Approval", 1]}


static func act(state: GameState) -> Dictionary:
	var bg := definition(state)
	var reason := _reason(state, bg)
	if reason != "":
		return {"ok": false, "error": reason}
	state.player.political_capital -= float(bg.get("action_cost", 0.0))
	var fx: Dictionary = EFFECTS.get(String(bg["id"]), {})
	if fx.has("modifier"):
		var m: Array = fx["modifier"]
		_modifier(state, String(bg["action_label"]), m[0], m[1], m[2], m[3], m[4], m[5])
	if fx.has("stability"):
		state.stability_value = minf(float(fx["stability_cap"]), state.stability_value + float(fx["stability"]))
	for rule in fx.get("loyalty", []):
		for f in _loyalty_targets(state, rule):
			CauseLedger.shift(state, f, "loyalty", float(rule[2]),
				CauseLedger.cause("event", "background_act", String(bg["id"]), String(bg["action_label"])))
	if fx.has("lobby"):
		for f in state.country.factions:
			if f.seats > 0:
				state.pending_law.lobbying_bonus[f.id] = minf(MAX_LOBBY, float(state.pending_law.lobbying_bonus.get(f.id, 0.0)) + float(fx["lobby"]))
	if fx.has("political_capital"):
		state.player.political_capital = minf(PoliticalCapital.ABSOLUTE_LIMIT, state.player.political_capital + float(fx["political_capital"]))
	state.campaign_meta[META_KEY] = state.turn
	return {"ok": true, "message": "%s — %s %s." % [bg["action_label"], state.player.name, bg.get("action_deed", "")]}


static func _loyalty_targets(state: GameState, rule: Array) -> Array:
	var threshold := float(rule[1])
	return state.country.factions.filter(func(f: Faction) -> bool:
		var v: float = f.ideology.social if String(rule[0]) == "social" else f.ideology.economic
		return v > threshold if threshold > 0.0 else v < threshold)


## Hover rows: [{text, tone}], tone 1 good for the player, -1 bad, 0 neutral.
static func preview(state: GameState, bg: Dictionary) -> Array:
	var out: Array = []
	if String(bg.get("action_label", "")) == "":
		return out
	var fx: Dictionary = EFFECTS.get(String(bg.get("id", "")), {})
	if fx.has("modifier"):
		var m: Array = fx["modifier"]
		var label: Array = MODIFIER_LABELS[m[0]]
		var months := int(m[3]) + int(m[4]) + int(m[5])
		var when := "" if int(m[2]) == 0 else ", from next month"
		out.append({"text": "%s %+.1f pts for %s%s" % [label[0], float(m[1]) * 100.0, OptionPreview.months(months), when],
			"tone": int(label[1]) * int(signf(float(m[1])))})
	if fx.has("stability"):
		out.append({"text": "Stability %+.0f" % (float(fx["stability"]) * 100.0), "tone": 1})
	for rule in fx.get("loyalty", []):
		for f in _loyalty_targets(state, rule):
			out.append({"text": "%s loyalty %+.0f" % [f.name, float(rule[2]) * 100.0], "tone": int(signf(float(rule[2])))})
	if fx.has("lobby"):
		out.append({"text": "Every party in parliament %+.0f%% toward your pending bill" % (float(fx["lobby"]) * 100.0), "tone": 1})
	if fx.has("political_capital"):
		out.append({"text": "Political capital %+.0f" % float(fx["political_capital"]), "tone": 1})
	return out


static func _modifier(state: GameState, source: String, target: String, magnitude: float,
		onset: int, ramp: int, hold: int, decay: int) -> void:
	var m := Modifier.new()
	m.id = "bg_%s_%d" % [target, state.turn]
	m.source = source
	m.target = target
	m.magnitude = magnitude
	m.onset_delay = onset
	m.ramp_duration = ramp
	m.hold_duration = hold
	m.decay_duration = decay
	m.source_id = "background"
	state.modifiers.append(m)


## Snapshot contract: {label, blurb, cost, cooldown, eligible, reason, effects_preview}.
static func read_model(state: GameState) -> Dictionary:
	var bg := definition(state)
	var reason := _reason(state, bg)
	return {"label": bg.get("action_label", ""), "blurb": bg.get("action_blurb", ""),
		"cost": float(bg.get("action_cost", 0.0)), "currency": "pc", "cooldown": int(bg.get("action_cooldown", 0)),
		"eligible": reason == "", "reason": reason, "effects_preview": preview(state, bg)}
