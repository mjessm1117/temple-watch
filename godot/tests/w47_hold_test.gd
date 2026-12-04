extends SceneTree
## Runs the opening campaign mission through actual enemy turns, not objective calls.
const Campaign = preload("res://scripts/campaign/state.gd")
const Battle = preload("res://scripts/campaign/battle_bridge.gd")
const Maps = preload("res://scripts/map_catalog.gd")
const Shot = preload("res://scripts/shot.gd")

var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL: ", label)

func opening() -> RefCounted:
	var campaign = Campaign.new("normal")
	campaign.select_mission(0)
	return Battle.create(campaign, 1)

func put_squad_on_gate(m: RefCounted) -> void:
	var gate: Vector2i = Maps.point(m.spec.objective.points[0])
	var slots := [gate, gate + Vector2i(-1, 0), gate + Vector2i(1, 0), gate + Vector2i(0, 1), gate + Vector2i(0, 2)]
	for i in m.living("player").size():
		var unit: Dictionary = m.living("player")[i]
		check(m.passable(slots[i]), "gate defense slot %d is passable" % i)
		unit.x = slots[i].x
		unit.y = slots[i].y
		# Isolate objective targeting from squad casualties in this six-turn fixture.
		unit.hp = 200
		unit.max_hp = 200

func run() -> void:
	var m = opening()
	check(m != null and str(m.spec.id) == "relay", "first campaign mission is Temple outer gate")
	if m == null:
		quit(1)
		return
	put_squad_on_gate(m)
	var gate: Vector2i = Maps.point(m.spec.objective.points[0])
	for turn_number in range(1, 7):
		check(m.result == "", "gate still playable before turn %d" % turn_number)
		if m.result != "": break
		m.end_turn()
		var allies: int = m.living("player").filter(func(u): return Shot.distance(Shot.pos(u), gate) <= 3.0).size()
		var hostiles: int = m.living("enemy").filter(func(u): return Shot.distance(Shot.pos(u), gate) <= 3.0).size()
		print("HOLD turn %d: %d/6, gate %d HP, allies %d, hostiles %d, result %s" % [turn_number, int(m.objective_state.held), int(m.objective_state.relay_hp), allies, hostiles, m.result])
		check(int(m.objective_state.held) == turn_number, "secure enemy-phase ending %d advances HOLD" % turn_number)
		check(int(m.objective_state.relay_hp) == 30, "defenders shield the gate on turn %d" % turn_number)
	check(m.result == "win" and m.objective_status().label.begins_with("HOLD 6/6"), "six secure turns win first mission")

	var contested = opening()
	var target: Vector2i = Maps.point(contested.spec.objective.points[0])
	for enemy in contested.living("enemy").slice(0, 2):
		enemy.x = target.x
		enemy.y = target.y
		enemy.stunned = true
	contested.end_turn()
	print("CONTESTED turn 1: %d/6, result %s" % [int(contested.objective_state.held), contested.result])
	check(int(contested.objective_state.held) == 0 and contested.result == "", "contested enemy-phase ending stalls HOLD")
	print("W47 HOLD RESULTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)
