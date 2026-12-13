class_name CabinetSim
extends RefCounted


static func monthly(state: GameState) -> void:
	for m in state.ministers:
		var drift := Minister.trait_effect(m.trait_id, "loyalty_drift")
		CauseLedger.shift(state, m, "loyalty", drift, CauseLedger.cause("drift", "minister_drift"), 0.0, 1.0)
		var floor := Minister.trait_effect(m.trait_id, "loyalty_floor")
		if floor > 0.0:
			CauseLedger.set_value(state, m, "loyalty", maxf(m.loyalty, floor), CauseLedger.cause("drift", "minister_drift"))
		var grows: Variant = Minister.TRAIT_EFFECTS.get(m.trait_id, {}).get("grows", null)
		if grows is Array and (grows as Array).size() == 2:
			m.competence = clampf(m.competence + float(grows[0]), 0.0, 1.0)
			m.ambition = clampf(m.ambition + float(grows[1]), 0.0, 1.0)
