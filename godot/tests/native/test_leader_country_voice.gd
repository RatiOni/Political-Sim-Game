extends SceneTree

## Review W10: a leader speaks from their country's own pool when one exists,
## and from their stance pool otherwise.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")


func _initialize() -> void:
	var t = TestSupportScript.new()
	var pools := {"pressure_krasova": ["K line"], "pressure_hawk": ["hawk line"], "summit_hawk": ["hawk summit"]}
	var krasova := {"country_id": "krasova", "stance": "hawk"}
	var aldermark := {"country_id": "aldermark", "stance": "hawk"}
	t.equal(LeaderSim.pool_for(pools, "pressure", krasova), ["K line"], "a Krasova leader uses Krasova's own pool")
	t.equal(LeaderSim.pool_for(pools, "pressure", aldermark), ["hawk line"], "an Aldermark leader falls back to the stance pool")
	t.equal(LeaderSim.pool_for(pools, "summit", krasova), ["hawk summit"], "a key with no country pool falls back too")
	t.equal(LeaderSim.pool_for({"pressure_krasova": []}, "pressure", krasova), [], "an empty country pool is not used")
	quit(t.finish())
