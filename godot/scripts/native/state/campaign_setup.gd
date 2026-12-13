class_name CampaignSetup
extends RefCounted
## Applies the chosen difficulty and background to a freshly built campaign, once.
## Both catalogs carry plain deltas; unknown or missing entries apply nothing.


## Economic deltas also live on as modifiers that fade over this many months, so the
## first month close (which recomputes growth, inflation and unemployment) does
## not wipe them (review S3). A zero delta adds nothing: Normal is unchanged.
const FADE_MONTHS := 24


static func entry(catalog: Variant, id: String) -> Dictionary:
	if catalog is Array:
		for row in catalog:
			if row is Dictionary and String(row.get("id", "")) == id:
				return row
	return {}


static func apply(state: GameState, difficulty: Dictionary, background: Dictionary) -> void:
	_apply_common(state, difficulty, "difficulty")
	_apply_common(state, background, "background")
	var economy := state.country.economy
	economy.public_debt_pct = economy.public_debt_pct + float(difficulty.get("debt_delta", 0.0))
	economy.unemployment = clampf(economy.unemployment + float(difficulty.get("unemployment_delta", 0.0)), 0.0, 1.0)
	_fade(state, "difficulty", "unemployment", float(difficulty.get("unemployment_delta", 0.0)))
	var coalition := float(difficulty.get("coalition_loyalty_delta", 0.0))
	var opposition := float(difficulty.get("opposition_power_delta", 0.0))
	for f in state.country.factions:
		if f.in_coalition:
			f.loyalty = clampf(f.loyalty + coalition, -1.0, 1.0)
		else:
			f.power = clampf(f.power + opposition, 0.0, 1.0)
	state.country.bureaucratic_capacity = clampf(state.country.bureaucratic_capacity
		+ float(background.get("bureaucratic_capacity_delta", 0.0)), 0.0, 1.0)
	var capacity := float(background.get("bureaucratic_capacity_delta", 0.0))
	if not is_zero_approx(capacity):
		# The leader's own trait: it holds for the whole campaign (review S4).
		var m := Modifier.new()
		m.id = "setup_background_bureaucratic_capacity"
		m.source = "Starting background"
		m.source_id = "campaign_setup"
		m.target = "bureaucratic_capacity"
		m.magnitude = capacity
		m.institutional = false
		state.modifiers.append(m)
	for role in ["labour", "business"]:
		var f := EffectBundle.resolve_faction(state, "@" + role)
		if f != null:
			f.loyalty = clampf(f.loyalty + float(background.get(role + "_loyalty_delta", 0.0)), -1.0, 1.0)


static func _apply_common(state: GameState, d: Dictionary, source: String) -> void:
	state.player.approval = clampf(state.player.approval + float(d.get("approval_delta", 0.0)), 0.0, 1.0)
	state.player.political_capital = maxf(0.0, state.player.political_capital + float(d.get("political_capital_delta", 0.0)))
	state.stability_value = clampf(state.stability_value + float(d.get("stability_delta", 0.0)), 0.0, 1.0)
	var economy := state.country.economy
	economy.growth_rate += float(d.get("growth_delta", 0.0))
	economy.inflation += float(d.get("inflation_delta", 0.0))
	_fade(state, source, "gdp_growth", float(d.get("growth_delta", 0.0)))
	_fade(state, source, "inflation", float(d.get("inflation_delta", 0.0)))


static func _fade(state: GameState, source: String, target: String, delta: float) -> void:
	if is_zero_approx(delta):
		return
	var m := Modifier.new()
	m.id = "setup_%s_%s" % [source, target]
	m.source = "Starting %s" % source
	m.source_id = "campaign_setup"
	m.target = target
	m.magnitude = delta
	m.hold_duration = 0
	m.decay_duration = FADE_MONTHS
	m.institutional = false
	state.modifiers.append(m)
