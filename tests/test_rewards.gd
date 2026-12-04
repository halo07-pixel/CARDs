extends "res://tests/test_case.gd"
## RunConfig, RarityRoll, RewardGenerator và Campfire.

const Factory := preload("res://tests/run_factory.gd")
const SAMPLES := 400

var _data := GameData.load_default()
var _config := RunConfig.new()


func _rng(seed_value: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng


func _combat(kind: RoomType.Kind, seed_value: int, run: RunData = null) -> RunReward:
	return RewardGenerator.new(_data, _config).for_combat(
			run if run != null else Factory.run(), kind, _rng(seed_value))


func test_default_config_is_valid() -> void:
	assert_eq(_config.validate(), [] as Array[String])


func test_config_reports_each_bad_field() -> void:
	var cases := {"final_act": 0, "easy_floors": -1, "card_choices": 0, "potion_chance": 1.5,
			"rest_heal_ratio": 0.0, "monster_gold": Vector2i(5, 1), "elite_gold": Vector2i(-1, 1),
			"boss_gold": Vector2i(2, 1), "treasure_fallback_gold": Vector2i(-2, -1), "card_weights": {},
			"relic_weights": {}, "potion_weights": {PotionData.Rarity.COMMON: -1.0}}
	for key: String in cases:
		var config := RunConfig.new()
		config.set(key, cases[key])
		assert_false(config.validate().is_empty(), key)
	var low := RunConfig.new()
	low.potion_chance = -0.1
	assert_false(low.validate().is_empty())
	var high := RunConfig.new()
	high.rest_heal_ratio = 1.1
	assert_false(high.validate().is_empty())


func test_roll_rarity_follows_weights_and_ignores_zero() -> void:
	var counts := {0: 0, 1: 0, 2: 0}
	var rng := _rng(5)
	for i in 3000:
		counts[RarityRoll.roll_rarity({0: 0.0, 1: 3.0, 2: 1.0}, rng)] += 1
	assert_eq(counts[0], 0)
	assert_true(counts[1] > 2100 and counts[1] < 2400, str(counts))


func test_take_falls_back_downwards_first_then_upwards() -> void:
	var down := {1: [&"low"], 2: [&"mid"], 3: [], 4: [&"high"]}
	assert_eq(RarityRoll.take(down, {3: 1.0}, _rng(1)), &"mid")
	var up := {1: [], 3: [], 4: [&"high"]}
	assert_eq(RarityRoll.take(up, {3: 1.0}, _rng(1)), &"high")
	assert_eq((up[4] as Array).size(), 0, "đã lấy ra khỏi bucket")
	assert_eq(RarityRoll.take(up, {3: 1.0}, _rng(1)), &"")


func test_combat_cards_are_distinct_obtainable_cards() -> void:
	for kind: RoomType.Kind in [RoomType.Kind.MONSTER, RoomType.Kind.ELITE, RoomType.Kind.BOSS]:
		for seed_value in SAMPLES:
			var cards := _combat(kind, seed_value).card_choices
			assert_eq(cards.size(), 3)
			for id in cards:
				var card := _data.cards.get_card(id)
				assert_false(card.is_upgrade())
				assert_ne(card.rarity, CardData.Rarity.STARTER)
				assert_eq(cards.count(id), 1)


func test_boss_offers_both_rares_and_fills_with_uncommon() -> void:
	for seed_value in 50:
		var rarities := _combat(RoomType.Kind.BOSS, seed_value).card_choices.map(
				func(id: StringName) -> int: return _data.cards.get_card(id).rarity)
		assert_eq(rarities.count(CardData.Rarity.RARE), 2)
		assert_eq(rarities.count(CardData.Rarity.UNCOMMON), 1)


func test_cards_of_another_character_are_never_offered() -> void:
	var run := Factory.run()
	run.character_id = &"rogue"
	assert_true(_combat(RoomType.Kind.MONSTER, 1, run).card_choices.is_empty(), "mọi thẻ hiện có là của warrior")


func test_gold_stays_in_range_and_covers_both_ends() -> void:
	for kind: RoomType.Kind in [RoomType.Kind.MONSTER, RoomType.Kind.ELITE, RoomType.Kind.BOSS]:
		var range_value := _config.gold_range(kind)
		var seen := {}
		for seed_value in SAMPLES:
			var gold := _combat(kind, seed_value).gold
			assert_true(gold >= range_value.x and gold <= range_value.y)
			seen[gold] = true
		assert_true(seen.has(range_value.x) and seen.has(range_value.y))


func test_only_elites_drop_relics_from_combat() -> void:
	for seed_value in 100:
		assert_eq(_combat(RoomType.Kind.MONSTER, seed_value).relic_id, &"")
		assert_eq(_combat(RoomType.Kind.BOSS, seed_value).relic_id, &"")
		var relic := _data.relics.get_relic(_combat(RoomType.Kind.ELITE, seed_value).relic_id)
		assert_true(relic != null and _config.relic_weights.has(relic.rarity))


func test_potion_chance_is_respected() -> void:
	var drops := 0
	for seed_value in 2000:
		if not _combat(RoomType.Kind.MONSTER, seed_value).potion_id.is_empty():
			drops += 1
	assert_true(drops > 700 and drops < 900, "kỳ vọng ~40%%, được %d/2000" % drops)
	var never := RunConfig.new()
	never.potion_chance = 0.0
	var generator := RewardGenerator.new(_data, never)
	for seed_value in 100:
		assert_eq(generator.for_combat(Factory.run(), RoomType.Kind.MONSTER, _rng(seed_value)).potion_id, &"")


func test_treasure_gives_an_unowned_relic_without_gold() -> void:
	var run := Factory.run()
	run.add_relic(&"anchor")
	var seen := {}
	for seed_value in SAMPLES:
		var reward := RewardGenerator.new(_data, _config).for_treasure(run, _rng(seed_value))
		assert_false(run.relics.has(reward.relic_id))
		assert_eq(reward.gold, 0)
		assert_true(reward.card_choices.is_empty() and reward.potion_id.is_empty())
		seen[reward.relic_id] = true
	assert_false(seen.has(&"energy_crystal"), "relic boss không rơi từ rương")
	assert_eq(seen.size(), 8, str(seen.keys()))


func test_treasure_turns_into_gold_when_every_relic_is_owned() -> void:
	var run := Factory.run()
	for id in _data.relics.all_ids():
		run.add_relic(id)
	var reward := RewardGenerator.new(_data, _config).for_treasure(run, _rng(3))
	assert_eq(reward.relic_id, &"")
	assert_true(reward.gold >= 40 and reward.gold <= 60)


func test_same_rng_seed_gives_the_same_reward() -> void:
	for seed_value in 50:
		var first := _combat(RoomType.Kind.ELITE, seed_value)
		var again := _combat(RoomType.Kind.ELITE, seed_value)
		assert_eq([first.gold, first.card_choices, first.potion_id, first.relic_id],
				[again.gold, again.card_choices, again.potion_id, again.relic_id])


func test_reward_is_empty_only_when_nothing_is_left() -> void:
	var reward := RunReward.new()
	assert_true(reward.is_empty())
	for field: Array in [["gold", 1], ["potion_id", &"p"], ["relic_id", &"r"],
			["card_choices", [&"c"] as Array[StringName]]]:
		var other := RunReward.new()
		other.set(field[0], field[1])
		assert_false(other.is_empty(), field[0])


func test_rest_heals_thirty_percent_without_overheal() -> void:
	var run := Factory.run()
	run.change_hp(-50)
	assert_eq(Campfire.rest_amount(run, _config), 24)
	run.hp = 70
	assert_eq(Campfire.rest_amount(run, _config), 10)
	run.hp = 80
	assert_eq(Campfire.rest_amount(run, _config), 0)
	run.max_hp = 75
	run.hp = 1
	assert_eq(Campfire.rest_amount(run, _config), 22, "làm tròn xuống")


func test_upgrade_only_works_on_upgradable_cards() -> void:
	var run := Factory.run()
	run.deck = [&"strike", &"strike+", &"bash"] as Array[StringName]
	assert_eq(Campfire.upgradable_indices(run, _data.cards), [0, 2] as Array[int])
	assert_false(Campfire.upgrade(run, _data.cards, 1))
	assert_false(Campfire.upgrade(run, _data.cards, 3))
	assert_false(Campfire.upgrade(run, _data.cards, -1))
	assert_true(Campfire.upgrade(run, _data.cards, 2))
	assert_eq(run.deck, [&"strike", &"strike+", &"bash+"] as Array[StringName])


func test_asking_for_every_card_never_reaches_starters_or_upgrades() -> void:
	var greedy := RunConfig.new()
	greedy.card_choices = 100
	var cards := RewardGenerator.new(_data, greedy).for_combat(
			Factory.run(), RoomType.Kind.MONSTER, _rng(1)).card_choices
	assert_eq(cards.size(), 16, "19 thẻ gốc trừ 3 thẻ khởi đầu")
	for id in cards:
		var card := _data.cards.get_card(id)
		assert_true(not card.is_upgrade() and card.rarity != CardData.Rarity.STARTER, String(id))


## Cùng dữ liệu nhưng nạp theo thứ tự ngược.
func _reversed_data() -> GameData:
	var data := GameData.load_default()
	var cards := CardRegistry.new()
	var relics := RelicRegistry.new()
	var potions := PotionRegistry.new()
	var card_ids := data.cards.all_ids()
	var relic_ids := data.relics.all_ids()
	var potion_ids := data.potions.all_ids()
	card_ids.reverse()
	relic_ids.reverse()
	potion_ids.reverse()
	for id in card_ids:
		cards.register(data.cards.get_card(id))
	for id in relic_ids:
		relics.register(data.relics.get_relic(id))
	for id in potion_ids:
		potions.register(data.potions.get_potion(id))
	data.cards = cards
	data.relics = relics
	data.potions = potions
	return data


func test_rewards_do_not_depend_on_registry_load_order() -> void:
	var always := RunConfig.new()
	always.potion_chance = 1.0
	var forward := RewardGenerator.new(_data, always)
	var backward := RewardGenerator.new(_reversed_data(), always)
	for seed_value in 30:
		var a := forward.for_combat(Factory.run(), RoomType.Kind.ELITE, _rng(seed_value))
		var b := backward.for_combat(Factory.run(), RoomType.Kind.ELITE, _rng(seed_value))
		assert_eq([a.gold, a.card_choices, a.potion_id, a.relic_id], [b.gold, b.card_choices, b.potion_id, b.relic_id])
