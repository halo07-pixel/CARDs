extends SceneTree
## Đo độ khó từng nhóm quái trong data/encounters bằng bot (bộ bài + relic khởi đầu, đầy máu mỗi trận).
## Chạy: godot --headless --path . -s res://tools/simulate_encounters.gd -- --battles=300 --seed=1
## Thoát mã 1 nếu có vi phạm bất biến.


func _initialize() -> void:
	var battles := 300
	var base_seed := 1
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--battles="):
			battles = int(arg.trim_prefix("--battles="))
		elif arg.begins_with("--seed="):
			base_seed = int(arg.trim_prefix("--seed="))
	var data := GameData.load_default()
	var warrior := load("res://data/characters/warrior.tres") as CharacterData
	var sim := BattleSimulator.new(warrior, data.cards, data.enemies, data.statuses)
	sim.relics = data.relics
	sim.relic_ids = warrior.starting_relics
	var violations := 0
	for pool: int in EncounterData.Pool.values():
		print("== %s" % EncounterData.Pool.keys()[pool])
		for encounter in data.encounters.in_pool(pool):
			var stats := sim.run_scenario(String(encounter.id), encounter.enemy_ids, BattleSimulator.BOT_GREEDY,
					battles, base_seed)
			print(stats.summary_line())
			for violation in stats.violations:
				printerr("   VI PHẠM: ", violation)
			violations += stats.violations.size()
	print("Tổng vi phạm bất biến: %d" % violations)
	quit(1 if violations > 0 else 0)
