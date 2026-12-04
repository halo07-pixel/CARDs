extends "res://tests/test_case.gd"
## RunBot: lượt chạy trọn vẹn (trận thật) không vi phạm bất biến, tái lập được, ghi nhận kết quả.

var _data := GameData.load_default()
var _warrior: CharacterData = load("res://data/characters/warrior.tres")


func _signature(bot: RunBot) -> Array:
	return [bot.won, bot.died_on_floor, bot.battles_fought, bot.hp_after_floor, bot.final_run.to_dict()]


func test_full_runs_finish_without_violations() -> void:
	var bot := RunBot.new(_data, _warrior)
	var outcomes := {}
	for seed_value in range(1, 13):
		assert_true(bot.play(seed_value), "seed %d: %s" % [seed_value, bot.violations])
		assert_true(bot.final_run != null and bot.battles_fought > 0)
		outcomes[bot.won] = true
	assert_true(outcomes.has(true))


func test_the_same_seed_gives_the_same_run() -> void:
	var first := RunBot.new(_data, _warrior)
	var again := RunBot.new(_data, _warrior)
	first.play(7)
	again.play(7)
	assert_eq(_signature(first), _signature(again))


func test_a_victorious_run_walks_every_floor() -> void:
	var bot := RunBot.new(_data, _warrior)
	for seed_value in range(1, 30):
		bot.play(seed_value)
		if bot.won:
			assert_eq(bot.hp_after_floor.size(), 15, "mỗi tầng một lần quay về bản đồ")
			assert_eq(bot.died_on_floor, -1)
			return
	assert_true(false, "không có lượt thắng nào trong 29 seed")


func test_a_death_records_the_floor_and_ends_with_zero_hp() -> void:
	var weak := _warrior.duplicate() as CharacterData
	weak.max_hp = 6
	var bot := RunBot.new(_data, weak)
	assert_true(bot.play(1), str(bot.violations))
	assert_false(bot.won)
	assert_true(bot.died_on_floor >= 0)
	assert_eq(bot.final_run.hp, 0)


func test_a_broken_setup_is_reported_not_crashed() -> void:
	var config := RunConfig.new()
	config.card_choices = 0
	var bot := RunBot.new(_data, _warrior)
	bot.config = config
	assert_false(bot.play(1))
	assert_false(bot.violations.is_empty())
