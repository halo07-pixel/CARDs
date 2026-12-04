extends "res://tests/test_case.gd"
## RunBattle: dựng trận thật từ lượt chạy và ghi kết quả về.

const Factory := preload("res://tests/run_factory.gd")

var _data := GameData.load_default()
var _warrior: CharacterData = Factory.warrior()


func _in_combat(run: RunData = null, kind: RoomType.Kind = RoomType.Kind.MONSTER) -> RunController:
	return Factory.controller_in(_data, kind, run)


## Chơi hết trận bằng bot tham lam.
func _play_out(battle: BattleController) -> void:
	var bot := GreedyBot.new()
	battle.start_battle()
	var steps := 0
	while not battle.state.is_terminal() and steps < 2000:
		steps += 1
		bot.act(battle)


func test_battle_uses_the_run_deck_relics_potions_hp_and_slots() -> void:
	var run := Factory.run()
	run.deck = [&"strike", &"strike", &"defend", &"bash", &"cleave"] as Array[StringName]
	run.add_relic(&"anchor")
	run.potion_slots = 4
	run.add_potion(&"fire_potion")
	run.add_potion(&"block_potion")
	run.max_hp = 95
	run.hp = 41
	var c := _in_combat(run)
	var battle := RunBattle.create(c, _warrior, _data)
	assert_eq([battle.player.hp, battle.player.max_hp], [41, 95])
	assert_eq(battle.deck.total_count(), 5)
	assert_eq(battle.relics.map(func(r: RelicData) -> StringName: return r.id), [&"burning_blood", &"anchor"])
	assert_eq(battle.potions.to_ids(), [&"fire_potion", &"block_potion"] as Array[StringName])
	assert_eq(battle.potions.capacity, 4)
	assert_eq(battle.enemies.map(func(u: EnemyUnit) -> StringName: return u.data.id), c.encounter.enemy_ids)
	assert_eq(battle.config.turn_cap, RunBattle.TURN_CAP)


func test_creation_does_not_touch_the_run() -> void:
	var c := _in_combat()
	var before := c.run.to_dict()
	RunBattle.create(c, _warrior, _data)
	assert_eq(c.run.to_dict(), before)
	assert_eq(c.phase, RunController.Phase.COMBAT)


func test_create_is_refused_outside_combat_or_for_the_wrong_character() -> void:
	var on_map := RunController.create(Factory.run(), _data)
	assert_true(RunBattle.create(on_map, _warrior, _data) == null)
	assert_true(RunBattle.create(null, _warrior, _data) == null)
	var c := _in_combat()
	assert_true(RunBattle.create(c, null, _data) == null)
	var other := _warrior.duplicate() as CharacterData
	other.id = &"rogue"
	assert_true(RunBattle.create(c, other, _data) == null)


func test_same_run_state_gives_the_same_battle() -> void:
	var first := RunBattle.create(_in_combat(Factory.run(5)), _warrior, _data)
	var again := RunBattle.create(_in_combat(Factory.run(5)), _warrior, _data)
	first.start_battle()
	again.start_battle()
	assert_eq(first.deck.get_pile(Deck.HAND).map(func(c: CardInstance) -> StringName: return c.data.id),
			again.deck.get_pile(Deck.HAND).map(func(c: CardInstance) -> StringName: return c.data.id))


func test_different_nodes_shuffle_differently() -> void:
	var seen := {}
	for node in MapGenerator.generate(3, 1).start_nodes():
		var c := RunController.create(Factory.run(3), _data)
		c.enter_node(node.id)
		var battle := RunBattle.create(c, _warrior, _data)
		battle.start_battle()
		seen[str(battle.deck.get_pile(Deck.HAND).map(func(card: CardInstance) -> StringName: return card.data.id))] = true
	assert_true(seen.size() >= 2)


func test_report_refuses_a_battle_that_is_not_over() -> void:
	var c := _in_combat()
	var battle := RunBattle.create(c, _warrior, _data)
	battle.start_battle()
	assert_false(RunBattle.report(c, battle))
	assert_false(RunBattle.report(c, null))
	assert_false(RunBattle.report(null, battle))
	assert_eq(c.phase, RunController.Phase.COMBAT)


func test_victory_writes_back_hp_and_unused_potions() -> void:
	var run := Factory.run()
	run.add_potion(&"fire_potion")
	var c := _in_combat(run)
	var battle := RunBattle.create(c, _warrior, _data)
	_play_out(battle)
	assert_eq(battle.state.phase, BattleState.Phase.VICTORY)
	var hp_left := battle.player.hp
	var potions_left := battle.potions.to_ids()
	assert_true(RunBattle.report(c, battle))
	assert_eq(c.phase, RunController.Phase.REWARD)
	assert_eq(run.hp, hp_left)
	assert_eq(run.potions, potions_left)


func test_defeat_ends_the_run() -> void:
	var run := Factory.run()
	run.hp = 1
	var c := Factory.controller_in(_data, RoomType.Kind.ELITE, run)
	var battle := RunBattle.create(c, _warrior, _data)
	battle.start_battle()
	battle.player.take_damage(999)
	battle.end_player_turn()
	assert_true(battle.state.is_terminal())
	assert_true(RunBattle.report(c, battle))
	assert_eq(c.phase, RunController.Phase.LOST)
	assert_eq(run.hp, 0)


func test_turn_cap_counts_as_a_defeat() -> void:
	var c := _in_combat()
	var battle := RunBattle.create(c, _warrior, _data)
	battle.start_battle()
	var guard := 0
	while not battle.state.is_terminal() and guard < RunBattle.TURN_CAP + 5:
		guard += 1
		battle.player.heal(999)  # chỉ để sống tới giới hạn lượt
		battle.end_player_turn()
	assert_eq(battle.end_reason, BattleController.END_TURN_CAP)
	assert_true(RunBattle.report(c, battle))
	assert_eq(c.phase, RunController.Phase.LOST)


func test_max_hp_pickup_carries_into_the_next_battle() -> void:
	var run := Factory.run()
	var c := Factory.controller_in(_data, RoomType.Kind.TREASURE, run)
	c.reward.relic_id = &"heart_locket"
	c.take_relic()
	c.finish_reward()
	var next := Factory.controller_in(_data, RoomType.Kind.MONSTER, run)
	var battle := RunBattle.create(next, _warrior, _data)
	assert_eq([battle.player.hp, battle.player.max_hp], [87, 87])
