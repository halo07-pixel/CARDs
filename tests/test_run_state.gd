extends "res://tests/test_case.gd"
## Autoload RunState: bọc một RunData, lo tín hiệu và lưu/tải đĩa.

const TEST_DIR := "user://test_saves"
var _original_dir: String
var _warrior: CharacterData = load("res://data/characters/warrior.tres")


func before_each() -> void:
	_original_dir = SaveSystem.save_dir
	DirAccess.make_dir_recursive_absolute(TEST_DIR)
	SaveSystem.save_dir = TEST_DIR
	SaveSystem.delete_run()
	RunState.current = null


func after_each() -> void:
	RunState.current = null
	SaveSystem.delete_run()
	SaveSystem.save_dir = _original_dir


func test_start_new_run_creates_data_and_announces_it() -> void:
	var seen: Array[String] = []
	var listener := func(id: String) -> void: seen.append(id)
	EventBus.run_started.connect(listener)
	assert_true(RunState.start_new_run(_warrior, 77))
	EventBus.run_started.disconnect(listener)
	assert_true(RunState.is_active())
	assert_eq(RunState.current.seed_value, 77)
	assert_eq(RunState.current.hp, _warrior.max_hp)
	assert_eq(seen, ["warrior"] as Array[String])


func test_zero_seed_picks_a_random_one() -> void:
	assert_true(RunState.start_new_run(_warrior))
	var first := RunState.current.seed_value
	assert_true(RunState.start_new_run(_warrior))
	assert_ne(RunState.current.seed_value, first)


func test_invalid_character_is_rejected_and_keeps_the_current_run() -> void:
	RunState.start_new_run(_warrior, 5)
	var before := RunState.current
	assert_false(RunState.start_new_run(null, 6))
	assert_false(RunState.start_new_run(CharacterData.new(), 6))
	assert_true(RunState.current == before)


func test_save_and_load_roundtrip() -> void:
	RunState.start_new_run(_warrior, 9007199254740993)  # lớn hơn 2^53: float sẽ làm mất độ chính xác
	RunState.current.change_hp(-10)
	assert_true(RunState.save_to_disk())
	var expected := RunState.current.to_dict()
	RunState.start_new_run(_warrior, 3)
	assert_true(RunState.load_from_disk())
	assert_eq(RunState.current.to_dict(), expected)


func test_load_of_invalid_save_keeps_the_current_run() -> void:
	RunState.start_new_run(_warrior, 5)
	SaveSystem.save_run({"hp": 1})
	var before := RunState.current
	assert_false(RunState.load_from_disk())
	assert_true(RunState.current == before)


func test_load_without_a_save_is_rejected() -> void:
	assert_false(RunState.load_from_disk())
	assert_false(RunState.is_active())


func test_save_without_a_run_is_rejected() -> void:
	assert_false(RunState.save_to_disk())
	assert_false(SaveSystem.has_run())


func test_end_run_clears_data_deletes_save_and_announces() -> void:
	RunState.start_new_run(_warrior, 5)
	RunState.save_to_disk()
	var seen: Array[bool] = []
	var listener := func(victory: bool) -> void: seen.append(victory)
	EventBus.run_ended.connect(listener)
	assert_true(RunState.end_run(true))
	assert_false(RunState.end_run(true), "end_run lần 2 phải bị từ chối")
	EventBus.run_ended.disconnect(listener)
	assert_false(RunState.is_active())
	assert_false(SaveSystem.has_run())
	assert_eq(seen, [true] as Array[bool])
