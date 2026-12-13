extends SceneTree
const Polls = preload("res://tests/native/test_polls.gd")
const NativeGameScript = preload("res://scripts/native/native_game.gd")
const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
func _score(o: Dictionary) -> float:
	var s := 0.0
	var e: Dictionary = o.get("effects", {})
	for m in e.get("modifiers", []):
		if String(m.get("target", "")) in ["approval_bias", "stability"]:
			s += float(m.get("magnitude", 0.0)) * 100.0
	return s
func _pick(state: GameState, id: String, sign: float) -> void:
	var ev := EventsSim.event_by_id(id)
	var opts: Array = ev.get("options", []).duplicate()
	opts.sort_custom(func(a, b): return _score(a) * sign > _score(b) * sign)
	for o in opts:
		if EventActions.resolve(state, id, String(o["id"])).get("ok", false):
			return
# Four fixed batches of eight: one batch of eight failed the bar by chance alone.
const BATCHES := [[1001, 1008], [2001, 2008], [3001, 3008], [4001, 4008]]


func _approval_at_48(seed: int, sign: float) -> float:
	var state := Polls._state("government", seed)
	for _m in range(48):
		for p in state.pending_situations.duplicate():
			_pick(state, p.event_id, sign)
		Polls.budget_policy(state, 0.0)
		Polls.ordinary_programme(state)
		NativeGameScript.next_month(state)
		NativeGameScript.run_beats(state)
	return state.player.approval


func _initialize() -> void:
	var t = TestSupportScript.new()
	var gaps: Array[float] = []
	var best := 0.0
	var worst := 0.0
	for b in BATCHES:
		for seed in range(b[0], b[1] + 1):
			var hi := _approval_at_48(seed, 1.0)
			var lo := _approval_at_48(seed, -1.0)
			best += hi
			worst += lo
			gaps.append(hi - lo)
	var n := float(gaps.size())
	best /= n
	worst /= n
	var mean := best - worst
	var ss := 0.0
	for g in gaps:
		ss += (g - mean) * (g - mean)
	var se := sqrt(ss / (n - 1.0)) / sqrt(n)
	print("approval at 48 over %d seeds: best %.1f worst %.1f gap %.2f se %.2f" % [gaps.size(), best * 100.0, worst * 100.0, mean * 100.0, se * 100.0])
	t.truth(mean >= 0.065, "good choices show in approval by month 48 (mean gap %.2f points over %d seeds, se %.2f, bar 6.5)" % [mean * 100.0, gaps.size(), se * 100.0])
	t.truth(best > worst, "the best answers beat the worst")
	quit(t.finish())
