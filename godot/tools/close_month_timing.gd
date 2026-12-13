extends SceneTree
## Review S11: where the time goes. Plays 144 months from seed 424242 through
## NativeGame (the days, their beats, the month closes and the snapshots) and
## prints the mean cost of each month-close phase, of an ordinary day, and of a
## full snapshot, in microseconds. Changes nothing; run before and after a change.
## godot --headless --path godot --script res://tools/close_month_timing.gd [-- months seed]

const NativeGameScript = preload("res://scripts/native/native_game.gd")


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var months := int(args[0]) if args.size() > 0 else 144
	var seed := int(args[1]) if args.size() > 1 else 424242
	var game = NativeGameScript.new()
	game.new_campaign({"country_id": "ardenia", "background_id": "none", "difficulty_id": "normal",
		"opening_role": "government", "seed": seed})
	NativeGameScript.timing_on = true
	NativeGameScript.timing = {}
	var closes := 0
	var close_usec := 0
	var day_usec := 0
	var days := 0
	var worst_day := 0
	var snap_usec := 0
	var snaps := 0
	while closes < months:
		var t0 := Time.get_ticks_usec()
		var r: Dictionary = game.advance_day()
		var spent := Time.get_ticks_usec() - t0
		if not r.get("ok", false):
			push_error("advance_day refused: %s" % r)
			break
		if bool(r.get("month_rolled", false)):
			closes += 1
			close_usec += spent
		elif not bool(r.get("ran", false)):
			days += 1
			day_usec += spent
			worst_day = maxi(worst_day, spent)
		if closes % 12 == 0 and bool(r.get("month_rolled", false)):
			var s0 := Time.get_ticks_usec()
			game.invalidate_snapshot()
			game.snapshot()
			snap_usec += Time.get_ticks_usec() - s0
			snaps += 1
	NativeGameScript.timing_on = false
	print("TIMING months=%d seed=%d" % [closes, seed])
	print("TIMING month_day_with_close_mean_us=%d" % (close_usec / maxi(1, closes)))
	print("TIMING ordinary_day_mean_us=%d worst_us=%d days=%d" % [day_usec / maxi(1, days), worst_day, days])
	print("TIMING full_snapshot_mean_us=%d samples=%d" % [snap_usec / maxi(1, snaps), snaps])
	var phases: Array = NativeGameScript.timing.keys()
	phases.sort_custom(func(a, b): return int(NativeGameScript.timing[a]) > int(NativeGameScript.timing[b]))
	for p in phases:
		print("TIMING phase %-28s mean_us=%d" % [p, int(NativeGameScript.timing[p]) / maxi(1, closes)])
	game.free()
	quit(0)
