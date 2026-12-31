class_name SecurityActions
extends RefCounted

const Sim = preload("res://scripts/native/sim/security_sim.gd")
const State = preload("res://scripts/native/state/security_state.gd")

static func act(state: GameState, kind: String, _args: Dictionary = {}) -> Dictionary:
	# All refusals are atomic. In particular they cannot seed old-save aftermath.
	var reason := Sim.reason_for(state, kind)
	if reason != "":
		return {"ok": false, "error": reason}
	var s := Sim.ensure(state)
	if kind == "cancel":
		var op := s.operation
		Sim.remove_cost(state, op.id)
		if op.kind in ["talks", "isolate"]:
			DiplomacySim.shift(state, op.mediator_id, -0.025, "Vetrenka commitment withdrawn")
		s.operation = null
		var line := "The Vetrenka operation is called off. Its running costs and workload stop, but the civilian damage and the costs of occupation stay with you."
		Sim.report(state, op.kind, "cancelled", line)
		return {"ok": true, "message": line}
	Sim._observe_aftermath(state, s)
	s.sequence += 1
	var op := State.Operation.new()
	op.id = "security:operation:%d" % s.sequence
	op.kind = kind
	op.origin_status = Sim.status(state)
	op.started_turn = state.turn
	op.mediator_id = Sim.mediator(state)
	var spec: Dictionary = Sim.SPECS[kind]
	op.annual_cost = Sim._fiscal_base(state) * float(spec.share)
	s.operation = op
	Sim._set_cost(state, op.id, op.annual_cost, "Vetrenka: %s" % spec.label)
	Sim._occupation_cost(state, s)
	if kind in ["talks", "isolate"]:
		DiplomacySim.shift(state, op.mediator_id, -0.015 if kind == "talks" else -0.030, "Vetrenka diplomatic commitment")
	var line := "%s begins. The first report comes at the next monthly close, and progress depends on real funding and on how well the ministry delivers." % spec.label
	Sim.report(state, kind, "started", line)
	return {"ok": true, "message": line}
