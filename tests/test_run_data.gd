extends "res://tests/test_case.gd"

const Factory := preload("res://tests/run_factory.gd")


func test_create_copies_the_character_starting_values() -> void:
	var warrior := Factory.warrior()
	var run := RunData.create(warrior, 42)
	assert_eq(run.character_id, &"warrior")
	assert_eq(run.seed_value, 42)
	assert_eq(run.hp, 80)
	assert_eq(run.max_hp, 80)
	assert_eq(run.gold, 99)
	assert_eq(run.deck.size(), 10)
	assert_eq(run.relics, [&"burning_blood"] as Array[StringName])
	assert_true(run.potions.is_empty())
	assert_eq(run.act, 1)
	assert_true(run.room_cleared)
	assert_eq(run.floor_index(), -1)
	assert_eq(run.current_node_id(), -1)


func test_create_never_aliases_character_data() -> void:
	var warrior := Factory.warrior()
	var run := RunData.create(warrior, 1)
	run.deck.append(&"cleave")
	run.relics.append(&"anchor")
	assert_eq(warrior.starting_deck.size(), 10)
	assert_eq(warrior.starting_relics.size(), 1)


func test_create_rejects_missing_or_invalid_character() -> void:
	assert_true(RunData.create(null, 1) == null)
	assert_true(RunData.create(CharacterData.new(), 1) == null)


func test_hp_is_clamped_and_gold_cannot_go_negative() -> void:
	var run := Factory.run()
	run.change_hp(-1000)
	assert_eq(run.hp, 0)
	run.change_hp(1000)
	assert_eq(run.hp, 80)
	assert_false(run.change_gold(-100))
	assert_eq(run.gold, 99)
	assert_true(run.change_gold(-99))
	assert_eq(run.gold, 0)


func test_card_changes_validate_index_and_never_empty_the_deck() -> void:
	var run := Factory.run()
	assert_false(run.add_card(&""))
	assert_false(run.remove_card_at(-1))
	assert_false(run.remove_card_at(10))
	assert_false(run.replace_card_at(10, &"cleave"))
	assert_false(run.replace_card_at(-1, &"cleave"))
	assert_false(run.replace_card_at(0, &""))
	assert_eq(run.deck.size(), 10)
	assert_true(run.remove_card_at(9))
	assert_false(run.deck.has(&"bash"))
	run.deck = [&"strike"] as Array[StringName]
	assert_false(run.remove_card_at(0), "không được làm rỗng bộ bài")
	assert_eq(run.deck.size(), 1)


func test_relics_are_unique_and_potions_respect_the_slots() -> void:
	var run := Factory.run()
	assert_false(run.add_relic(&"burning_blood"))
	assert_false(run.add_relic(&""))
	assert_true(run.add_relic(&"anchor"))
	assert_false(run.add_potion(&""))
	for i in run.potion_slots:
		assert_true(run.add_potion(&"fire_potion"))
	assert_false(run.has_free_potion_slot())
	assert_false(run.add_potion(&"fire_potion"))
	assert_false(run.remove_potion_at(3))
	assert_false(run.remove_potion_at(-1))
	assert_true(run.remove_potion_at(0))
	assert_eq(run.potions.size(), 2)


func _busy_run() -> RunData:
	var run := Factory.run(9007199254740993)
	run.act = 2
	run.change_hp(-7)
	run.add_relic(&"anchor")
	run.add_potion(&"fire_potion")
	run.path = [1, 8] as Array[int]
	run.room_cleared = false
	run.card_removals = 2
	run.last_encounter = &"easy_slime"
	return run


func test_json_roundtrip_preserves_everything() -> void:
	var run := _busy_run()
	var restored := RunData.from_dict(JSON.parse_string(JSON.stringify(run.to_dict())))
	assert_eq(restored.to_dict(), run.to_dict())
	assert_eq(restored.seed_value, 9007199254740993)
	assert_eq(restored.path, [1, 8] as Array[int])
	assert_eq(restored.deck, run.deck)
	assert_eq(restored.card_removals, 2)
	assert_eq(restored.act, 2)
	assert_false(restored.room_cleared)
	assert_eq(restored.potions, [&"fire_potion"] as Array[StringName])
	assert_eq(restored.relics, run.relics)


func test_to_dict_returns_copies() -> void:
	var run := _busy_run()
	var data := run.to_dict()
	(data["deck"] as Array).append("hacked")
	(data["path"] as Array).append(99)
	assert_eq(run.deck.size(), 10)
	assert_eq(run.path.size(), 2)


func test_from_dict_rejects_every_missing_key() -> void:
	for key: String in RunData.SAVE_KEYS:
		var data := _busy_run().to_dict()
		data.erase(key)
		assert_true(RunData.from_dict(data) == null, "thiếu %s" % key)


func test_from_dict_rejects_wrong_values() -> void:
	var cases := [
		["act", 0], ["act", "1"], ["max_hp", 0], ["hp", -1], ["hp", 999], ["gold", -1], ["card_removals", -1],
		["potion_slots", 0], ["potions", ["a", "b", "c", "d"]], ["deck", []], ["deck", "x"], ["deck", [1]],
		["relics", [""]], ["path", "x"], ["path", ["1"]], ["room_cleared", 1], ["character_id", ""],
		["character_id", 3], ["last_encounter", 3], ["seed_value", "abc"], ["seed_value", 5],
	]
	for entry: Array in cases:
		var data := _busy_run().to_dict()
		data[entry[0]] = entry[1]
		assert_true(RunData.from_dict(data) == null, "%s = %s" % entry)


func test_from_dict_rejects_being_inside_a_room_with_no_path() -> void:
	var data := _busy_run().to_dict()
	data["path"] = []
	assert_true(RunData.from_dict(data) == null)


func test_gain_max_hp_raises_both_values_and_rejects_non_positive() -> void:
	var run := Factory.run()
	run.change_hp(-30)
	assert_true(run.gain_max_hp(7))
	assert_eq([run.hp, run.max_hp], [57, 87])
	assert_false(run.gain_max_hp(0))
	assert_false(run.gain_max_hp(-3))
	assert_eq([run.hp, run.max_hp], [57, 87])
