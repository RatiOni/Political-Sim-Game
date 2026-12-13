class_name BreakdownText
extends RefCounted

## "Why is this number": a vital's tooltip gains where the reading is heading
## and the terms pulling it there, heaviest first, in signed points. The sim
## moves the reading a step toward `base + sum(terms)` each month.

const MIN_TARGET := 0.05
const MAX_TARGET := 0.95


static func tooltip(explanation: String, current: float, breakdown: Dictionary) -> String:
	var terms: Dictionary = breakdown.get("terms", {})
	if terms.is_empty():
		return explanation
	var target := float(breakdown.get("base", 0.0))
	for value in terms.values():
		target += float(value)
	target = clampf(target, MIN_TARGET, MAX_TARGET)
	var direction := "holding"
	if target > current + 0.005:
		direction = "rising"
	elif target < current - 0.005:
		direction = "falling"
	var names := terms.keys().filter(func(k) -> bool: return absf(float(terms[k])) >= 0.0005)
	names.sort_custom(func(a, b) -> bool: return absf(float(terms[a])) > absf(float(terms[b])))
	var out := "%s\n\nHeading for %.0f%%, %s. What pulls it:" % [explanation, target * 100.0, direction]
	for name in names:
		out += "\n%+.1f  %s" % [float(terms[name]) * 100.0, name]
	return out
