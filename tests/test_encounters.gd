extends "res://tests/test_case.gd"
## EncounterData, EncounterRegistry, EncounterPicker và dữ liệu nhóm quái thật.

var _data := GameData.load_default()


func _make(id: StringName, enemy_ids: Array[StringName], pool := EncounterData.Pool.EASY) -> EncounterData:
	var encounter := EncounterData.new()
	encounter.id = id
	encounter.enemy_ids = enemy_ids
	encounter.pool = pool
	return encounter


func _rng(seed_value: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng


func test_validate_reports_each_problem() -> void:
	assert_true(_make(&"ok", [&"slime"] as Array[StringName]).validate().is_empty())
	assert_false(_make(&"", [&"slime"] as Array[StringName]).validate().is_empty())
	assert_false(_make(&"none", [] as Array[StringName]).validate().is_empty())
	assert_false(_make(&"many", [&"slime", &"slime", &"slime", &"slime"] as Array[StringName]).validate().is_empty())
	assert_false(_make(&"blank", [&""] as Array[StringName]).validate().is_empty())


func test_shipped_data_covers_every_pool_and_links_to_real_enemies() -> void:
	assert_eq(_data.encounters.size(), 11)
	assert_true(_data.encounters.link_errors(_data.enemies).is_empty())
	var expected := {EncounterData.Pool.EASY: 4, EncounterData.Pool.NORMAL: 4, EncounterData.Pool.ELITE: 2,
			EncounterData.Pool.BOSS: 1}
	for pool: int in expected:
		assert_eq(_data.encounters.in_pool(pool).size(), expected[pool])


func test_link_errors_reports_unknown_enemy() -> void:
	var registry := EncounterRegistry.new()
	registry.register(_make(&"bad", [&"dragon"] as Array[StringName]))
	assert_eq(registry.link_errors(_data.enemies).size(), 1)


func test_pool_listing_is_sorted_by_id_regardless_of_load_order() -> void:
	var registry := EncounterRegistry.new()
	for id: StringName in [&"c", &"a", &"b"]:
		registry.register(_make(id, [&"slime"] as Array[StringName]))
	var ids := registry.in_pool(EncounterData.Pool.EASY).map(func(e: EncounterData) -> StringName: return e.id)
	assert_eq(ids, [&"a", &"b", &"c"])


func test_pool_for_room_and_floor() -> void:
	var config := RunConfig.new()
	assert_eq(EncounterPicker.pool_for(RoomType.Kind.MONSTER, 0, config), EncounterData.Pool.EASY)
	assert_eq(EncounterPicker.pool_for(RoomType.Kind.MONSTER, 2, config), EncounterData.Pool.EASY)
	assert_eq(EncounterPicker.pool_for(RoomType.Kind.MONSTER, 3, config), EncounterData.Pool.NORMAL)
	assert_eq(EncounterPicker.pool_for(RoomType.Kind.ELITE, 0, config), EncounterData.Pool.ELITE)
	assert_eq(EncounterPicker.pool_for(RoomType.Kind.BOSS, 15, config), EncounterData.Pool.BOSS)


func test_pick_never_repeats_the_previous_encounter_when_there_is_a_choice() -> void:
	for seed_value in 200:
		var picked := EncounterPicker.pick(_data.encounters, EncounterData.Pool.ELITE, &"elite_placeholder_cult",
				_rng(seed_value))
		assert_eq(picked.id, &"elite_placeholder_raiders")


func test_pick_repeats_only_when_it_is_the_single_option() -> void:
	var picked := EncounterPicker.pick(_data.encounters, EncounterData.Pool.BOSS, &"boss_placeholder_trio", _rng(1))
	assert_eq(picked.id, &"boss_placeholder_trio")


func test_pick_reaches_every_option_and_is_reproducible() -> void:
	var seen := {}
	for seed_value in 200:
		var first := EncounterPicker.pick(_data.encounters, EncounterData.Pool.EASY, &"", _rng(seed_value))
		var again := EncounterPicker.pick(_data.encounters, EncounterData.Pool.EASY, &"", _rng(seed_value))
		assert_eq(first.id, again.id)
		seen[first.id] = true
	assert_eq(seen.size(), 4)


func test_pick_from_an_empty_pool_is_null() -> void:
	assert_true(EncounterPicker.pick(EncounterRegistry.new(), EncounterData.Pool.EASY, &"", _rng(1)) == null)
