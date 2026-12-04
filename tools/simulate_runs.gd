extends SceneTree
## Cho bot chơi trọn nhiều lượt chạy Act 1 và báo cân bằng + vi phạm bất biến.
## Chạy: godot --headless --path . -s res://tools/simulate_runs.gd -- --runs=100 --seed=1
## Thoát mã 1 nếu có vi phạm. Chỉ ĐO: không chỉnh số liệu cân bằng (việc của Giai đoạn 8).


func _initialize() -> void:
	var runs := 100
	var base_seed := 1
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--runs="):
			runs = int(arg.trim_prefix("--runs="))
		elif arg.begins_with("--seed="):
			base_seed = int(arg.trim_prefix("--seed="))
	var data := GameData.load_default()
	var warrior := load("res://data/characters/warrior.tres") as CharacterData
	var bot := RunBot.new(data, warrior)
	var wins := 0
	var violations := 0
	var deaths := {}
	var battles := 0
	var final_hp := 0
	var deck_sizes := 0
	var gold_left := 0
	var floor_hp := {}  ## tầng -> [tổng máu, số lượt chạy]
	for i in runs:
		if not bot.play(base_seed + i):
			violations += bot.violations.size()
			for message in bot.violations:
				printerr("VI PHẠM: ", message)
		wins += 1 if bot.won else 0
		battles += bot.battles_fought
		if bot.died_on_floor >= 0:
			deaths[bot.died_on_floor] = int(deaths.get(bot.died_on_floor, 0)) + 1
		if bot.final_run != null:
			deck_sizes += bot.final_run.deck.size()
			gold_left += bot.final_run.gold
			final_hp += bot.final_run.hp
		for floor_number in bot.hp_after_floor.size():
			var entry: Array = floor_hp.get(floor_number, [0, 0])
			floor_hp[floor_number] = [entry[0] + bot.hp_after_floor[floor_number], entry[1] + 1]
	print("%d lượt chạy | thắng %.1f%% | trung bình %.1f trận | bộ bài cuối %.1f thẻ | vàng dư %.0f | máu cuối %.1f" % [
			runs, 100.0 * wins / runs, float(battles) / runs, float(deck_sizes) / runs, float(gold_left) / runs,
			float(final_hp) / runs])
	print("Tầng chết: %s" % [deaths])
	var line := "Máu TB sau mỗi tầng (số lượt còn sống):"
	for floor_number: int in floor_hp:
		line += " T%d=%.0f(%d)" % [floor_number, float(floor_hp[floor_number][0]) / floor_hp[floor_number][1],
				floor_hp[floor_number][1]]
	print(line)
	print("Tổng vi phạm bất biến: %d" % violations)
	quit(1 if violations > 0 else 0)
