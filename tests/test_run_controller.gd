extends "res://tests/test_case.gd"
## RunController: luồng phòng, từ chối không đổi gì, tất định và nạp lại giữa phòng.

const Factory := preload("res://tests/run_factory.gd")
const NO_POTIONS: Array[StringName] = []

var _data := GameData.load_default()
var _reasons: Array[StringName] = []
var _ended: Array[bool] = []


func before_each() -> void:
	_reasons = []
	_ended = []


func _watch(controller: RunController) -> RunController:
	var reasons := _reasons
	var ended := _ended
	controller.action_rejected.connect(func(reason: StringName) -> void: reasons.append(reason))
	controller.run_ended.connect(func(victory: bool) -> void: ended.append(victory))
	return controller


func _in(kind: RoomType.Kind, run: RunData = null, config: RunConfig = null) -> RunController:
	return _watch(Factory.controller_in(_data, kind, run, config))


## Gọi `action` và khẳng định nó bị từ chối với đúng lý do, không đổi dữ liệu/pha.
func _assert_rejected(controller: RunController, action: Callable, reason: StringName) -> void:
	var before := controller.run.to_dict()
	var phase := controller.phase
	_reasons.clear()
	assert_false(action.call(), "phải bị từ chối: %s" % action.get_method())
	assert_eq(_reasons, [reason] as Array[StringName], action.get_method())
	assert_eq(controller.run.to_dict(), before)
	assert_eq(controller.phase, phase)


func _win(controller: RunController) -> bool:
	return controller.finish_combat(true, controller.run.hp, controller.run.potions.duplicate())


func test_new_run_starts_on_the_map_at_floor_zero() -> void:
	var controller := RunController.create(Factory.run(), _data)
	assert_eq(controller.phase, RunController.Phase.MAP)
	var nodes := controller.available_nodes()
	assert_false(nodes.is_empty())
	for node in nodes:
		assert_eq(node.floor_index, 0)
	assert_true(controller.current_node() == null)


func test_create_rejects_bad_input() -> void:
	assert_true(RunController.create(null, _data) == null)
	assert_true(RunController.create(Factory.run(), null) == null)
	assert_true(RunController.create(Factory.run(), GameData.new()) == null)
	var config := RunConfig.new()
	config.card_choices = 0
	assert_true(RunController.create(Factory.run(), _data, config) == null)
	var map_config := MapConfig.new()
	map_config.columns = 1
	assert_true(RunController.create(Factory.run(), _data, null, map_config) == null)
	for field: String in ["deck", "relics", "potions"]:
		var run := Factory.run()
		var ids: Array[StringName] = [&"khong_ton_tai"]
		run.set(field, ids)
		assert_true(RunController.create(run, _data) == null, field)
	var lost_path := Factory.run()
	lost_path.path = [999] as Array[int]
	assert_true(RunController.create(lost_path, _data) == null)


func test_create_rejects_data_without_a_needed_pool() -> void:
	var data := GameData.load_default()
	var only_easy := EncounterRegistry.new()
	only_easy.register(_data.encounters.get_encounter(&"easy_slime"))
	data.encounters = only_easy
	assert_true(RunController.create(Factory.run(), data) == null)


func test_entering_a_monster_room_opens_an_easy_fight() -> void:
	var controller := _watch(RunController.create(Factory.run(), _data))
	var node := controller.available_nodes()[0]
	assert_true(controller.enter_node(node.id))
	assert_eq(controller.phase, RunController.Phase.COMBAT)
	assert_eq(controller.encounter.pool, EncounterData.Pool.EASY)
	assert_eq(controller.run.current_node_id(), node.id)
	assert_false(controller.run.room_cleared)
	assert_true(controller.available_nodes().is_empty())


func test_unreachable_node_and_wrong_phase_are_rejected() -> void:
	var controller := _watch(RunController.create(Factory.run(), _data))
	var boss := controller.map.boss_id()
	_assert_rejected(controller, controller.enter_node.bind(boss), RunController.REJECT_UNREACHABLE)
	var wrong := RunController.REJECT_WRONG_PHASE
	for action: Callable in [controller.take_gold, controller.take_card.bind(0), controller.take_potion,
			controller.take_relic, controller.finish_reward, controller.rest, controller.upgrade_card.bind(0),
			controller.leave_room, controller.finish_combat.bind(true, 1, NO_POTIONS)]:
		_assert_rejected(controller, action, wrong)
	controller.enter_node(controller.available_nodes()[0].id)
	_assert_rejected(controller, controller.enter_node.bind(boss), wrong)
	_assert_rejected(controller, controller.discard_potion.bind(0), wrong)


func test_invalid_combat_results_are_rejected() -> void:
	var run := Factory.run()
	run.add_potion(&"fire_potion")
	var controller := _in(RoomType.Kind.MONSTER, run)
	var invalid := RunController.REJECT_INVALID_RESULT
	var one: Array[StringName] = [&"fire_potion"]
	var two: Array[StringName] = [&"fire_potion", &"fire_potion"]
	var other: Array[StringName] = [&"block_potion"]
	for args: Array in [[true, -1, one], [true, 81, one], [true, 0, one], [true, 10, two], [true, 10, other]]:
		_assert_rejected(controller, controller.finish_combat.bind(args[0], args[1], args[2]), invalid)


func test_victory_writes_back_hp_and_potions_then_offers_a_reward() -> void:
	var run := Factory.run()
	run.add_potion(&"fire_potion")
	var controller := _in(RoomType.Kind.MONSTER, run)
	var fought := controller.encounter.id
	assert_true(controller.finish_combat(true, 33, NO_POTIONS))
	assert_eq(controller.phase, RunController.Phase.REWARD)
	assert_eq(run.hp, 33)
	assert_true(run.potions.is_empty())
	assert_eq(run.last_encounter, fought)
	assert_true(controller.encounter == null)
	assert_eq(controller.reward.card_choices.size(), 3)
	assert_false(run.room_cleared)


func test_defeat_ends_the_run_once() -> void:
	var controller := _in(RoomType.Kind.MONSTER)
	assert_true(controller.finish_combat(false, 0, NO_POTIONS))
	assert_eq(controller.phase, RunController.Phase.LOST)
	assert_true(controller.is_over())
	assert_eq(controller.run.hp, 0)
	assert_eq(_ended, [false] as Array[bool])
	_assert_rejected(controller, controller.finish_combat.bind(false, 0, NO_POTIONS),
			RunController.REJECT_WRONG_PHASE)
	_assert_rejected(controller, controller.discard_potion.bind(0), RunController.REJECT_WRONG_PHASE)


func test_defeat_with_hp_left_still_zeroes_hp() -> void:
	var controller := _in(RoomType.Kind.MONSTER)
	assert_true(controller.finish_combat(false, 12, NO_POTIONS))
	assert_eq(controller.run.hp, 0)


func test_each_reward_item_can_be_taken_once() -> void:
	var always := RunConfig.new()
	always.potion_chance = 1.0
	var controller := _in(RoomType.Kind.ELITE, null, always)
	_win(controller)
	var run := controller.run
	var reward := controller.reward
	var gold := reward.gold
	var card: StringName = reward.card_choices[1]
	var potion := reward.potion_id
	var relic := reward.relic_id
	_assert_rejected(controller, controller.take_card.bind(3), RunController.REJECT_INVALID_CHOICE)
	_assert_rejected(controller, controller.take_card.bind(-1), RunController.REJECT_INVALID_CHOICE)
	assert_true(controller.take_gold() and controller.take_card(1) and controller.take_potion()
			and controller.take_relic())
	assert_eq(run.gold, 99 + gold)
	assert_eq(run.deck.back(), card)
	assert_eq(run.deck.size(), 11)
	assert_eq(run.potions, [potion] as Array[StringName])
	assert_true(run.relics.has(relic))
	assert_true(reward.is_empty())
	_assert_rejected(controller, controller.take_gold, RunController.REJECT_NOTHING_TO_TAKE)
	_assert_rejected(controller, controller.take_card.bind(0), RunController.REJECT_INVALID_CHOICE)
	_assert_rejected(controller, controller.take_potion, RunController.REJECT_NOTHING_TO_TAKE)
	_assert_rejected(controller, controller.take_relic, RunController.REJECT_NOTHING_TO_TAKE)


func test_full_belt_needs_a_discard_first() -> void:
	var always := RunConfig.new()
	always.potion_chance = 1.0
	var run := Factory.run()
	for i in 3:
		run.add_potion(&"block_potion")
	var controller := _in(RoomType.Kind.MONSTER, run, always)
	_win(controller)
	_assert_rejected(controller, controller.take_potion, RunController.REJECT_BELT_FULL)
	_assert_rejected(controller, controller.discard_potion.bind(5), RunController.REJECT_INVALID_CHOICE)
	assert_true(controller.discard_potion(0))
	assert_true(controller.take_potion())
	assert_eq(run.potions.size(), 3)


func test_finishing_the_reward_returns_to_the_map_and_drops_leftovers() -> void:
	var controller := _in(RoomType.Kind.MONSTER)
	_win(controller)
	assert_true(controller.finish_reward())
	assert_eq(controller.phase, RunController.Phase.MAP)
	assert_true(controller.run.room_cleared)
	assert_true(controller.reward == null)
	assert_eq(controller.run.gold, 99)
	assert_eq(controller.run.deck.size(), 10)
	for node in controller.available_nodes():
		assert_eq(node.floor_index, controller.current_node().floor_index + 1)


func test_treasure_room_goes_straight_to_a_reward() -> void:
	var controller := _in(RoomType.Kind.TREASURE)
	assert_eq(controller.phase, RunController.Phase.REWARD)
	assert_false(controller.reward.relic_id.is_empty())
	assert_true(controller.take_relic() and controller.finish_reward())
	assert_eq(controller.phase, RunController.Phase.MAP)


func test_campfire_rest_or_upgrade_completes_the_room() -> void:
	var run := Factory.run()
	run.hp = 20
	var resting := _in(RoomType.Kind.CAMPFIRE, run)
	assert_eq(resting.phase, RunController.Phase.CAMPFIRE)
	assert_true(resting.rest())
	assert_eq(run.hp, 44)
	assert_eq(resting.phase, RunController.Phase.MAP)
	_assert_rejected(resting, resting.rest, RunController.REJECT_WRONG_PHASE)
	var smith := _in(RoomType.Kind.CAMPFIRE)
	assert_eq(smith.upgradable_cards().size(), 10)
	_assert_rejected(smith, smith.upgrade_card.bind(10), RunController.REJECT_INVALID_CHOICE)
	assert_true(smith.upgrade_card(9))
	assert_eq(smith.run.deck[9], &"bash+")
	assert_eq(smith.phase, RunController.Phase.MAP)


func test_shop_and_event_can_be_left() -> void:
	for kind: RoomType.Kind in [RoomType.Kind.SHOP, RoomType.Kind.EVENT]:
		var controller := _in(kind)
		var expected := RunController.Phase.SHOP if kind == RoomType.Kind.SHOP else RunController.Phase.EVENT
		assert_eq(controller.phase, expected)
		assert_true(controller.leave_room())
		assert_eq(controller.phase, RunController.Phase.MAP)


func test_beating_the_final_boss_wins_without_reward() -> void:
	var controller := _in(RoomType.Kind.BOSS)
	assert_eq(controller.encounter.pool, EncounterData.Pool.BOSS)
	assert_true(_win(controller))
	assert_eq(controller.phase, RunController.Phase.WON)
	assert_true(controller.reward == null)
	assert_true(controller.run.room_cleared)
	assert_eq(_ended, [true] as Array[bool])
	var reloaded := RunController.create(controller.run, _data)
	assert_eq(reloaded.phase, RunController.Phase.WON)


func test_beating_an_earlier_boss_moves_to_the_next_act() -> void:
	var config := RunConfig.new()
	config.final_act = 2
	var controller := _in(RoomType.Kind.BOSS, null, config)
	_win(controller)
	assert_eq(controller.phase, RunController.Phase.REWARD)
	assert_true(controller.finish_reward())
	assert_eq(controller.run.act, 2)
	assert_true(controller.run.path.is_empty())
	assert_eq(controller.phase, RunController.Phase.MAP)
	assert_eq(MapAscii.render(controller.map), MapAscii.render(MapGenerator.generate(1, 2)))
	assert_eq(controller.available_nodes()[0].floor_index, 0)


func test_dead_run_reloads_as_lost() -> void:
	var run := Factory.run()
	run.hp = 0
	assert_eq(RunController.create(run, _data).phase, RunController.Phase.LOST)


func _snapshot(controller: RunController) -> Array:
	var reward := controller.reward
	return [controller.phase, &"" if controller.encounter == null else controller.encounter.id,
			[] if reward == null else [reward.gold, reward.card_choices, reward.potion_id, reward.relic_id]]


func test_reloading_inside_a_room_recreates_the_same_content() -> void:
	for kind: RoomType.Kind in [RoomType.Kind.MONSTER, RoomType.Kind.ELITE, RoomType.Kind.TREASURE]:
		var first := Factory.controller_in(_data, kind)
		var saved := JSON.stringify(first.run.to_dict())
		var reloaded := RunController.create(RunData.from_dict(JSON.parse_string(saved)), _data)
		assert_eq(_snapshot(reloaded), _snapshot(first))


func test_encounter_avoids_the_previous_one_even_after_reload() -> void:
	for seed_value in range(1, 40):
		var run := Factory.run(seed_value)
		run.last_encounter = &"elite_placeholder_cult"
		var controller := Factory.controller_in(_data, RoomType.Kind.ELITE, run)
		if controller == null:
			continue
		assert_eq(controller.encounter.id, &"elite_placeholder_raiders")
		assert_eq(run.last_encounter, &"elite_placeholder_cult", "chỉ đổi sau khi đánh xong")


func test_different_nodes_and_seeds_vary_rewards() -> void:
	var seen := {}
	for seed_value in range(1, 30):
		var controller := Factory.controller_in(_data, RoomType.Kind.MONSTER, Factory.run(seed_value))
		_win(controller)
		seen[str(_snapshot(controller))] = true
	assert_true(seen.size() > 20)


func test_signals_report_each_phase_change() -> void:
	var controller := RunController.create(Factory.run(), _data)
	var phases: Array[int] = []
	controller.phase_changed.connect(func(phase: int) -> void: phases.append(phase))
	controller.enter_node(controller.available_nodes()[0].id)
	controller.finish_combat(true, 80, NO_POTIONS)
	controller.finish_reward()
	assert_eq(phases, [RunController.Phase.COMBAT, RunController.Phase.REWARD, RunController.Phase.MAP] as Array[int])


## Phần thưởng sau khi thắng ở từng nút xuất phát của cùng một run.
func test_each_node_of_the_same_run_rolls_its_own_reward() -> void:
	var seen := {}
	var starts := MapGenerator.generate(1, 1).start_nodes()
	for node in starts:
		var controller := RunController.create(Factory.run(1), _data)
		controller.enter_node(node.id)
		_win(controller)
		seen[str(_snapshot(controller))] = true
	assert_true(starts.size() >= 2)
	assert_eq(seen.size(), starts.size())


func test_create_rejects_an_encounter_with_an_unknown_enemy() -> void:
	var data := GameData.load_default()
	var broken := EncounterData.new()
	broken.id = &"broken"
	broken.enemy_ids = [&"dragon"] as Array[StringName]
	data.encounters.register(broken)
	assert_true(RunController.create(Factory.run(), data) == null)


func _locket_run() -> RunData:
	var run := Factory.run()
	run.hp = 50
	return run


func test_relic_reward_applies_its_max_hp_bonus_once() -> void:
	var c := _in(RoomType.Kind.TREASURE, _locket_run())
	c.reward.relic_id = &"heart_locket"
	assert_true(c.take_relic())
	assert_eq([c.run.hp, c.run.max_hp], [57, 87])
	assert_true(c.run.relics.has(&"heart_locket"))
	_assert_rejected(c, c.take_relic, RunController.REJECT_NOTHING_TO_TAKE)
	assert_eq(c.run.max_hp, 87)


func test_relic_without_bonus_leaves_hp_alone() -> void:
	var c := _in(RoomType.Kind.TREASURE, _locket_run())
	c.reward.relic_id = &"anchor"
	c.take_relic()
	assert_eq([c.run.hp, c.run.max_hp], [50, 80])


func test_bought_relic_applies_its_max_hp_bonus() -> void:
	var run := _locket_run()
	run.gold = 5000
	var c := _in(RoomType.Kind.SHOP, run)
	c.shop.relics[0].id = &"heart_locket"
	assert_true(c.buy_relic(0))
	assert_eq([run.hp, run.max_hp], [57, 87])
	assert_eq(run.relics.back(), &"heart_locket")
	c.run.gold = 0
	_assert_rejected(c, c.buy_relic.bind(1), Shop.REJECT_NOT_ENOUGH_GOLD)
	assert_eq(run.max_hp, 87, "mua thất bại không được cộng máu")
