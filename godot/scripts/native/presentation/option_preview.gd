class_name OptionPreview
extends RefCounted

## What a situation option, bill or clause will do, in the player's words,
## before it is chosen: money in millions, rates in points, parties and
## countries by name. Each row carries a tone for the hover colouring:
## 1 good for the player, -1 bad, 0 neutral or story. Arc handlers
## (`on_apply`) and chained consequences are story, so a follow-up is
## admitted without saying what it is.

const TARGET_KEYS := ["__coolest__", "__most_hostile__", "__rival__", "__western__",
	"__union_anchor__", "__in_civil_war__", "__fragile__", "__concert_foe__", "__warmest__", "__leader__"]
## target: [label, tone of a rise, unit]; "M" money, "pts" a rate.
const MODIFIER_LABELS := {"approval_bias": ["Approval", 1, "pts"], "inflation": ["Inflation", -1, "pts"],
	"budget_expenditure": ["Spending", -1, "M"], "budget_revenue": ["Revenue", 1, "M"],
	"gdp_growth": ["Growth", 1, "pts"], "workforce_quality": ["Workforce skill", 1, "pts"]}


static func lines(state: GameState, option: Dictionary, target_country_id: String, event: Dictionary = {}, subject: Dictionary = {}) -> Array[String]:
	var out: Array[String] = []
	for row in rows(state, option, target_country_id, event, subject):
		out.append(String(row["text"]))
	return out


## `option` is anything with an `effects` bundle (situation option, bill,
## clause) and optionally `relation_deltas` and `follow_up`.
static func rows(state: GameState, option: Dictionary, target_country_id: String, event: Dictionary = {}, subject: Dictionary = {}) -> Array:
	var out: Array = []
	if option.get("on_apply") is String:
		out.append_array(EventSubject.preview_rows(state, String(option["on_apply"]), subject))
	var effects: Dictionary = option.get("effects", {}) if option.get("effects") is Dictionary else {}
	_money(out, "Spending", float(effects.get("budget_expenditure_delta", 0.0)), -1)
	_money(out, "Revenue", float(effects.get("budget_revenue_delta", 0.0)), 1)
	_points(out, "Growth", float(effects.get("gdp_growth_delta", 0.0)), 1)
	_points(out, "Unemployment", float(effects.get("unemployment_delta", 0.0)), -1)
	_points(out, "Inflation", float(effects.get("inflation_delta", 0.0)), -1)
	out.append_array(PolicyConsequences.preview_rows(state, String(option.get("id", ""))))
	var debt := float(effects.get("one_time_debt_pct_delta", 0.0))
	if not is_zero_approx(debt):
		out.append(_row("Debt %+.1f%% of GDP" % (debt * 100.0), -1, debt))
	for modifier in effects.get("modifiers", []):
		var spec: Array = MODIFIER_LABELS.get(String(modifier.get("target", "")), [])
		var magnitude := float(modifier.get("magnitude", 0.0))
		if spec.is_empty() or is_zero_approx(magnitude):
			continue
		var size := "%+.0f M" % magnitude if spec[2] == "M" else "%+.1f pts" % (magnitude * 100.0)
		var onset := int(modifier.get("onset_delay", 0))
		var when := "" if onset == 0 else ", from %s on" % months(onset)
		# A null or negative hold is Modifier.HOLDS_FOREVER: the effect is permanent.
		var hold: Variant = modifier.get("hold_duration")
		var text: String
		if hold == null or int(hold) < 0:
			text = "%s %s, permanently%s" % [spec[0], size, when]
		else:
			var span := int(modifier.get("ramp_duration", 0)) + int(hold) + int(modifier.get("decay_duration", 0))
			text = "%s %s for %s%s" % [spec[0], size, months(span), when]
		out.append(_row(text, int(spec[1]), magnitude))
	_parties(out, state, effects.get("faction_loyalty_deltas", {}), "loyalty", true)
	_parties(out, state, effects.get("faction_power_deltas", {}), "influence", false)
	var relations: Dictionary = option.get("relation_deltas", {}) if option.get("relation_deltas") is Dictionary else {}
	for key in relations:
		var country_id := target_country_id if String(key) in TARGET_KEYS else String(key)
		var name := _country_name(state, country_id)
		if name != "" and not is_zero_approx(float(relations[key])):
			out.append(_row("%s relations %+.0f" % [name, float(relations[key]) * 100.0], 1, float(relations[key])))
	out.append_array(ApproachSim.preview_rows(state, event, option, target_country_id))
	if option.get("follow_up") is Dictionary:
		out.append({"text": _follow_up_line(state, option["follow_up"], target_country_id, subject), "tone": 0})
	return out


## tone_of_rise: what a rise means for the player; the row's tone follows
## the value's direction.
static func _row(text: String, tone_of_rise: int, value: float) -> Dictionary:
	return {"text": text, "tone": tone_of_rise * int(signf(value))}


static func _money(out: Array, label: String, value: float, tone_of_rise: int) -> void:
	if not is_zero_approx(value):
		out.append(_row("%s %+.0f M" % [label, value], tone_of_rise, value))


static func _points(out: Array, label: String, value: float, tone_of_rise: int) -> void:
	if not is_zero_approx(value):
		out.append(_row("%s %+.1f pts" % [label, value * 100.0], tone_of_rise, value))


## A party's loyalty to you is good news when it rises; its influence is
## neither, since it depends on whose side the party is on.
static func _parties(out: Array, state: GameState, deltas: Variant, what: String, toned: bool) -> void:
	if not deltas is Dictionary:
		return
	for key in deltas:
		var faction := EffectBundle.resolve_faction(state, String(key))
		if faction != null and not is_zero_approx(float(deltas[key])):
			out.append(_row("%s %s %+.0f" % [faction.name, what, float(deltas[key]) * 100.0], 1 if toned else 0, float(deltas[key])))


static func _country_name(state: GameState, country_id: String) -> String:
	for c in state.world:
		if c.id == country_id:
			return c.name
	return ""


## Name the consequence rather than hint at it.
## Except the schemer's chain: it hints and never names the next scene.
static func _follow_up_line(state: GameState, follow: Dictionary, target: String, subject: Dictionary) -> String:
	var months := int(follow.get("delay", 1))
	if String(follow.get("event_id", "")).begins_with("a_schemer"):
		# The softer line when the follow-up may not come.
		var plural := "" if months == 1 else "s"
		if float(follow.get("chance", 1.0)) < 1.0:
			return "The minister may not be finished. You could hear from them again in %d month%s." % [months, plural]
		return "The minister is not finished. Expect to hear from them again in %d month%s." % [months, plural]
	var title := EventsSim.worded(state, EventsSim.event_by_id(String(follow.get("event_id", ""))), "title", target, subject)
	if title == "":
		title = "a further crisis"
	var chance := float(follow.get("chance", 1.0))
	var when := "in %s" % OptionPreview.months(months)
	if chance >= 1.0:
		return "Leads to \"%s\" %s" % [title, when]
	return "%d%% chance of \"%s\" %s" % [roundi(chance * 100.0), title, when]


## "1 month" or "N months", for any effect line that counts months.
static func months(n: int) -> String:
	return "1 month" if n == 1 else "%d months" % n
