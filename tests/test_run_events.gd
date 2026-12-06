extends "res://tests/test_case.gd"
## Luồng sự kiện trong RunController: từng loại hệ quả, từ chối không đổi gì, không lặp sự kiện, nạp lại giữa phòng.

const Factory := preload("res://tests/run_factory.gd")
const K := EventOutcome.Kind

var _reasons: Array[StringName] = []


func before_each() -> void:
	_reasons = []


## GameData chỉ có đúng một sự kiện tự dựng -> biết chắc phòng sự kiện ra gì.
func _data_with(choices: Array[EventChoice]) -> GameData:
	var data := GameData.load_default()
	data.events = EventRegistry.new()
	var event := EventData.new()
	event.id = &"test_event"
	event.title = "Title"
	event.description = "Description"
	event.choices = choices
	assert_true(data.events.register(event))
	return data


func _choice(outcomes: Array) -> EventChoice:
	var typed: Array[EventOutcome] = []
	typed.assign(outcomes)
	return EventChoice.create("Pick", "Result text.", typed)


func _leave() -> EventChoice:
	return EventChoice.create("Leave", "Bye.")


func _enter(data: GameData, run: RunData = null) -> RunController:
	var controller := Factory.controller_in(data, RoomType.Kind.EVENT, run)
	assert_true(controller != null and controller.phase == RunController.Phase.EVENT)
	controller.action_rejected.connect(func(reason: StringName) -> void: _reasons.append(reason))
	return controller


## Một lựa chọn duy nhất `outcomes` (kèm lựa chọn rời đi) -> chọn lựa chọn 0 trên run `run`.
func _apply(outcomes: Array, run: RunData = null) -> RunController:
	var controller := _enter(_data_with([_choice(outcomes), _leave()]), run)
	assert_true(controller.choose_event_option(0))
	return controller


func _rejects(controller: RunController, action: Callable, reason: StringName) -> void:
	var before := controller.run.to_dict()
	_reasons.clear()
	assert_false(action.call())
	assert_eq(_reasons, [reason] as Array[StringName])
	assert_eq(controller.run.to_dict(), before, "bị từ chối thì không đổi gì")


func test_gold_outcomes() -> void:
	var run := Factory.run()
	var start := run.gold
	assert_eq(_apply([EventOutcome.create(K.GAIN_GOLD, 30)], run).run.gold, start + 30)
	var paid := Factory.run()
	paid.gold = 100
	assert_eq(_apply([EventOutcome.create(K.LOSE_GOLD, 40)], paid).run.gold, 60)


func test_hp_outcomes() -> void:
	var hurt := Factory.run()
	hurt.hp = 20
	var max_hp := hurt.max_hp
	assert_eq(_apply([EventOutcome.create(K.LOSE_HP, 8)], hurt).run.hp, 12)
	var healed := Factory.run()
	healed.hp = 10
	assert_eq(_apply([EventOutcome.create(K.HEAL_PERCENT, 25)], healed).run.hp, 10 + floori(max_hp * 0.25))
	var nearly_full := Factory.run()
	nearly_full.hp = max_hp - 1
	assert_eq(_apply([EventOutcome.create(K.HEAL_PERCENT, 50)], nearly_full).run.hp, max_hp, "không vượt máu tối đa")


func test_max_hp_outcome_raises_both_max_and_current() -> void:
	var run := Factory.run()
	var max_hp := run.max_hp
	var hp := run.hp
	var after := _apply([EventOutcome.create(K.GAIN_MAX_HP, 7)], run).run
	assert_eq(after.max_hp, max_hp + 7)
	assert_eq(after.hp, hp + 7)


func test_relic_outcome_grants_a_new_relic_and_its_pickup_bonus() -> void:
	var data := GameData.load_default()
	var run := Factory.run()
	for id in data.relics.all_ids():  # chỉ chừa heart_locket (relic tăng máu tối đa khi nhặt)
		if id != &"heart_locket":
			run.add_relic(id)
	var max_hp := run.max_hp
	var controller := _enter(_data_with([_choice([EventOutcome.create(K.GAIN_RELIC)]), _leave()]), run)
	assert_true(controller.choose_event_option(0))
	assert_true(controller.run.relics.has(&"heart_locket"))
	assert_eq(controller.run.max_hp, max_hp + 7)


func test_relic_outcome_with_nothing_left_grants_nothing() -> void:
	var data := GameData.load_default()
	var run := Factory.run()
	for id in data.relics.all_ids():
		run.add_relic(id)
	var count := run.relics.size()
	assert_eq(_apply([EventOutcome.create(K.GAIN_RELIC)], run).run.relics.size(), count)


func test_potion_outcome_fills_a_slot() -> void:
	var run := Factory.run()
	var after := _apply([EventOutcome.create(K.GAIN_POTION)], run).run
	assert_eq(after.potions.size(), 1)


func test_upgrade_outcome_upgrades_exactly_one_card() -> void:
	var data := GameData.load_default()
	var run := Factory.run()
	var before := run.deck.duplicate()
	var after := _apply([EventOutcome.create(K.UPGRADE_RANDOM_CARD)], run).run
	var changed := 0
	for i in before.size():
		if before[i] != after.deck[i]:
			changed += 1
			assert_eq(after.deck[i], data.cards.upgraded(before[i]).id)
	assert_eq(changed, 1)


func test_outcomes_apply_in_order() -> void:
	var run := Factory.run()
	run.gold = 10
	run.hp = 30
	var after := _apply([EventOutcome.create(K.GAIN_GOLD, 90), EventOutcome.create(K.LOSE_HP, 10)], run).run
	assert_eq(after.gold, 100)
	assert_eq(after.hp, 20)


func test_choosing_sets_the_result_text_and_allows_leaving() -> void:
	var controller := _enter(_data_with([_choice([EventOutcome.create(K.GAIN_GOLD, 5)]), _leave()]))
	assert_eq(controller.event_result, "")
	assert_true(controller.choose_event_option(1))
	assert_eq(controller.event_result, "Bye.")
	assert_eq(controller.phase, RunController.Phase.EVENT, "ở lại để UI hiện kết quả")
	assert_true(controller.leave_room())
	assert_eq(controller.phase, RunController.Phase.MAP)
	assert_true(controller.event == null)
	assert_eq(controller.event_result, "")
	assert_true(controller.run.room_cleared)


func test_leaving_before_choosing_is_rejected() -> void:
	var controller := _enter(_data_with([_leave()]))
	_rejects(controller, controller.leave_room, RunController.REJECT_WRONG_PHASE)
	assert_eq(controller.phase, RunController.Phase.EVENT)


func test_a_second_choice_is_rejected() -> void:
	var controller := _enter(_data_with([_choice([EventOutcome.create(K.GAIN_GOLD, 5)]), _leave()]))
	assert_true(controller.choose_event_option(0))
	_rejects(controller, controller.choose_event_option.bind(0), RunController.REJECT_WRONG_PHASE)
	assert_false(controller.is_event_option_available(0), "đã chọn rồi thì không còn chọn được")


func test_bad_indices_and_wrong_phase_are_rejected() -> void:
	var controller := _enter(_data_with([_leave()]))
	_rejects(controller, controller.choose_event_option.bind(-1), RunController.REJECT_INVALID_CHOICE)
	_rejects(controller, controller.choose_event_option.bind(1), RunController.REJECT_INVALID_CHOICE)
	assert_false(controller.is_event_option_available(5))
	var on_map := RunController.create(Factory.run(), GameData.load_default())
	on_map.action_rejected.connect(func(reason: StringName) -> void: _reasons.append(reason))
	_rejects(on_map, on_map.choose_event_option.bind(0), RunController.REJECT_WRONG_PHASE)
	assert_false(on_map.is_event_option_available(0))


func test_unaffordable_choices_are_rejected_without_changes() -> void:
	var poor := Factory.run()
	poor.gold = 39
	var pay := _enter(_data_with([_choice([EventOutcome.create(K.LOSE_GOLD, 40)]), _leave()]), poor)
	assert_false(pay.is_event_option_available(0))
	_rejects(pay, pay.choose_event_option.bind(0), EventResolver.REASON_GOLD)
	assert_true(pay.is_event_option_available(1))
	var weak := Factory.run()
	weak.hp = 8
	var bleed := _enter(_data_with([_choice([EventOutcome.create(K.LOSE_HP, 8)]), _leave()]), weak)
	_rejects(bleed, bleed.choose_event_option.bind(0), EventResolver.REASON_HP)
	assert_eq(weak.hp, 8, "không chết vì sự kiện")


func test_potion_choice_is_rejected_when_the_belt_is_full() -> void:
	var run := Factory.run()
	for i in run.potion_slots:
		run.add_potion(&"block_potion")
	var controller := _enter(_data_with([_choice([EventOutcome.create(K.GAIN_POTION)]), _leave()]), run)
	_rejects(controller, controller.choose_event_option.bind(0), EventResolver.REASON_POTION_SLOT)


func test_upgrade_choice_is_rejected_when_nothing_can_be_upgraded() -> void:
	var data := _data_with([_choice([EventOutcome.create(K.UPGRADE_RANDOM_CARD)]), _leave()])
	var run := Factory.run()
	var upgraded: Array[StringName] = []
	for id in run.deck:
		var up := data.cards.upgraded(id)
		upgraded.append(up.id if up != null else id)
	run.deck = upgraded
	var controller := _enter(data, run)
	if controller.upgradable_cards().is_empty():
		_rejects(controller, controller.choose_event_option.bind(0), EventResolver.REASON_NO_UPGRADE)
	else:
		assert_true(false, "bộ bài đã nâng cấp hết mà vẫn còn thẻ nâng cấp được")


func test_the_chosen_event_is_remembered_and_saved() -> void:
	var controller := _enter(_data_with([_leave()]))
	assert_eq(controller.run.seen_events, [] as Array[StringName], "chưa chọn thì chưa tính là đã gặp")
	assert_true(controller.choose_event_option(0))
	assert_eq(controller.run.seen_events, [&"test_event"] as Array[StringName])
	var loaded := RunData.from_dict(JSON.parse_string(JSON.stringify(controller.run.to_dict())))
	assert_eq(loaded.seen_events, [&"test_event"] as Array[StringName])
	assert_true(controller.run.mark_event_seen(&"test_event"))
	assert_eq(controller.run.seen_events.size(), 1, "không ghi trùng")
	assert_false(controller.run.mark_event_seen(&""))


func test_events_do_not_repeat_until_all_have_been_seen() -> void:
	var data := GameData.load_default()
	var run := Factory.run(7)
	var seen := {}
	for i in data.events.size():
		var controller := Factory.controller_in(data, RoomType.Kind.EVENT, run)
		assert_false(seen.has(controller.event.id), "lặp sự kiện %s" % controller.event.id)
		seen[controller.event.id] = true
		var safe := controller.event.choices.size() - 1
		assert_true(controller.choose_event_option(safe))
	assert_eq(seen.size(), data.events.size())
	var again := Factory.controller_in(data, RoomType.Kind.EVENT, run)
	assert_true(again.event != null, "gặp hết thì bốc lại từ đầu")


func test_reloading_inside_the_room_gives_the_same_event_and_the_same_rolls() -> void:
	var data := GameData.load_default()
	for seed_value in range(1, 25):
		var first := Factory.controller_in(data, RoomType.Kind.EVENT, Factory.run(seed_value))
		var saved := JSON.stringify(first.run.to_dict())
		var reloaded := RunController.create(RunData.from_dict(JSON.parse_string(saved)), data)
		assert_eq(reloaded.event.id, first.event.id)
		var index := 0
		while not first.is_event_option_available(index):
			index += 1
		assert_true(first.choose_event_option(index))
		assert_true(reloaded.choose_event_option(index))
		assert_eq(reloaded.run.to_dict(), first.run.to_dict(), "cùng seed + nút -> cùng kết quả ngẫu nhiên")


func test_different_seeds_reach_every_shipped_event() -> void:
	var data := GameData.load_default()
	var seen := {}
	for seed_value in range(1, 60):
		var controller := Factory.controller_in(data, RoomType.Kind.EVENT, Factory.run(seed_value))
		seen[controller.event.id] = true
	assert_eq(seen.size(), data.events.size())


func test_run_data_rejects_malformed_seen_events() -> void:
	var dict := Factory.run().to_dict()
	dict["seen_events"] = [""]
	assert_true(RunData.from_dict(dict) == null)
	dict["seen_events"] = "old_shrine"
	assert_true(RunData.from_dict(dict) == null)
	dict.erase("seen_events")
	assert_true(RunData.from_dict(dict) == null)


func test_controller_refuses_a_game_with_no_events() -> void:
	var data := GameData.load_default()
	data.events = EventRegistry.new()
	assert_true(RunController.create(Factory.run(), data) == null)
