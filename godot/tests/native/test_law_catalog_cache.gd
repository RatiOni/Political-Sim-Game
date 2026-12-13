extends SceneTree

## The bill catalogue is cached and shared; what callers get back must be their own copy.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const LawActionsScript = preload("res://scripts/native/actions/law_actions.gd")


func _initialize() -> void:
	var t = TestSupportScript.new()
	var first: Law = LawActionsScript.catalog_laws()[0]
	var bill_id := first.id
	var clean: Dictionary = first.effects.duplicate(true)
	first.effects["gdp_growth_delta"] = 99.0
	first.name = "Mutated"
	t.equal(LawActionsScript.catalog_laws()[0].effects, clean, "mutating a catalog_laws row leaves the next read intact")
	t.equal(LawActionsScript.catalog_law(bill_id).effects, clean, "catalog_law reads the authored effects after a caller mutates its copy")
	var single: Law = LawActionsScript.catalog_law(bill_id)
	single.effects.clear()
	t.truth(not LawActionsScript.catalog_law(bill_id).effects.is_empty(), "clearing a catalog_law copy does not empty the catalogue")
	t.truth(LawActionsScript.catalog_laws()[0].name != "Mutated", "the authored name survives a caller renaming its copy")
	t.truth(LawActionsScript.catalog_law("no_such_bill") == null, "an unknown bill id reads as null")
	quit(t.finish())
