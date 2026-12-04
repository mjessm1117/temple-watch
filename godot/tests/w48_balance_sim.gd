extends SceneTree
## Deterministic first-campaign autoplay. Same seeds and squad on every run.
const Campaign = preload("res://scripts/campaign/state.gd")
const Battle = preload("res://scripts/campaign/battle_bridge.gd")
const Bot = preload("res://tests/campaign_bot.gd")
const MISSIONS := ["rescue", "archive", "dock", "relay", "sabotage"]

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var wins := 0
	var deaths := 0
	var downed := 0
	var timeouts := 0
	var by_mission := {}
	var loss_reasons := {}
	var seeds := 1 if "--quick" in OS.get_cmdline_user_args() else 25
	var families: Array = MISSIONS.duplicate()
	if "--family" in OS.get_cmdline_user_args(): families = [OS.get_cmdline_user_args()[-1]]
	for mission_id in families:
		var mission_wins := 0
		for seed_value in range(1, seeds + 1):
			var campaign = Campaign.new("normal")
			campaign.state.options = [{"mission":mission_id,"map_variant":0,"adv":false}]
			campaign.select_mission(0)
			var battle = Battle.create(campaign,seed_value)
			var cap := maxi(18, int(battle.spec.get("turn_limit", 0)) + 8)
			if str(battle.spec.family) == "defend" and int(battle.spec.objective.get("hold_turns", 0)) == 0:
				cap = maxi(24, int(battle.spec.objective.get("waves", 0)) * 5 + 8)
			for step in cap:
				if battle.result != "": break
				Bot.turn(battle)
				if seed_value == 1 and mission_id == "rescue" and "--trace" in OS.get_cmdline_user_args(): print("W48 STEP %d turn %d phase %s result %s" % [step,battle.turn,battle.phase,battle.result])
			if seed_value == 1 and "--trace" in OS.get_cmdline_user_args():
				print("W48 TRACE %s: turn %d phase %s result %s objective %s players %s enemies %s" % [mission_id, battle.turn, battle.phase, battle.result, JSON.stringify(battle.objective_status()), JSON.stringify(battle.living("player").map(func(u): return [u.name,u.hp,u.x,u.y])), JSON.stringify(battle.living("enemy").map(func(u): return [u.name,u.hp,u.x,u.y,u.awake]))])
			if battle.result == "": timeouts += 1
			if battle.result == "win": wins += 1; mission_wins += 1
			elif battle.result != "":
				var why := str(battle.log_lines.back())
				loss_reasons[why] = int(loss_reasons.get(why, 0)) + 1
			for unit in Battle.result(campaign,battle).units:
				if bool(unit.downed): downed += 1
				if str(unit.status) == "dead": deaths += 1
		by_mission[mission_id] = mission_wins
		print("W48 PROGRESS %s: %d/%d wins" % [mission_id, mission_wins, seeds])
	var total := families.size() * seeds
	print("W48 BALANCE: %d/%d wins (%.1f%%), %d permanent deaths (%.3f/mission), %d downed, %d timeouts; wins %s; losses %s" % [wins, total, 100.0*float(wins)/float(total), deaths, float(deaths)/float(total), downed, timeouts, JSON.stringify(by_mission), JSON.stringify(loss_reasons)])
	var passed := timeouts == 0
	if seeds >= 20:
		passed = passed and wins * 5 >= total * 4 and deaths * 5 <= total and downed > deaths
		if families.size() > 1: passed = passed and wins < total
		for mission_id in by_mission: passed = passed and int(by_mission[mission_id]) * 5 >= seeds * 4
	quit(0 if passed else 1)
