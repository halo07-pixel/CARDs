extends "res://tests/test_case.gd"
## Cảnh chính (run_main.tscn) phải dựng được một lượt chạy chơi được từ tệp .tscn thật và nối đúng autoload.


const TEST_DIR := "user://test_run_main_saves"
const Factory := preload("res://tests/run_factory.gd")

var _original_dir: String


func before_each() -> void:
	_original_dir = SaveSystem.save_dir
	DirAccess.make_dir_recursive_absolute(TEST_DIR)
	SaveSystem.save_dir = TEST_DIR
	_clean()


func after_each() -> void:
	AudioManager.stop_all_sfx()
	RunState.current = null
	_clean()
	SaveSystem.save_dir = _original_dir
	await Engine.get_main_loop().process_frame


func _clean() -> void:
	SaveSystem.delete_run()
	DirAccess.remove_absolute(TEST_DIR.path_join(SaveSystem.CORRUPT_RUN_FILE))


func _main() -> Node:
	var main := (load("res://scenes/run/run_main.tscn") as PackedScene).instantiate()
	Engine.get_main_loop().root.add_child(main)
	return main


func test_main_scene_starts_a_run_on_the_map() -> void:
	var main := _main()
	assert_true(RunState.is_active())
	assert_true(main.run_scene != null)
	assert_true(main.run_scene.view is MapView)
	assert_eq(main.run_scene.controller.run, RunState.current)
	main.free()


func test_main_scene_forwards_battle_sounds_to_the_event_bus() -> void:
	var main := _main()
	var heard: Array = []
	var listener := func(sfx_name: StringName) -> void: heard.append(String(sfx_name))
	EventBus.sfx_requested.connect(listener)
	var controller: RunController = main.run_scene.controller
	controller.enter_node(controller.available_nodes()[0].id)
	await Engine.get_main_loop().process_frame
	main.run_scene.battle_scene.end_turn_button.pressed.emit()
	assert_true(heard.has("end_turn"), "đã nghe %s" % [heard])
	EventBus.sfx_requested.disconnect(listener)
	main.free()


func test_new_run_replaces_the_scene_and_the_run() -> void:
	var main := _main()
	var first_scene: RunScene = main.run_scene
	var first_run := RunState.current
	first_scene.new_run_requested.emit()
	await Engine.get_main_loop().process_frame
	assert_ne(main.run_scene, first_scene)
	assert_ne(RunState.current, first_run)
	assert_true(main.run_scene.view is MapView)
	await Engine.get_main_loop().process_frame
	assert_false(is_instance_valid(first_scene), "cảnh cũ đã được giải phóng")
	main.free()


func test_dying_clears_the_active_run() -> void:
	var main := _main()
	var controller: RunController = main.run_scene.controller
	controller.enter_node(controller.available_nodes()[0].id)
	controller.finish_combat(false, 0, controller.run.potions.duplicate())
	assert_false(RunState.is_active(), "RunState.end_run được gọi khi run kết thúc")
	main.free()


func test_a_new_run_is_saved_immediately() -> void:
	var main := _main()
	assert_true(SaveSystem.has_run())
	assert_eq(SaveSystem.load_run()["seed_value"], str(RunState.current.seed_value))
	assert_eq(main.autosave.saves, 1)
	main.free()


func test_a_saved_run_is_resumed_exactly() -> void:
	var run := Factory.run(77)
	run.gold = 321
	run.hp = 44
	assert_true(SaveSystem.save_run(run.to_dict()))
	var main := _main()
	assert_eq(RunState.current.to_dict(), run.to_dict())
	assert_eq(main.run_scene.hud.gold_label.text, "Gold 321")
	assert_true(main.run_scene.view is MapView)
	assert_eq(main.run_scene.notice_label.text, "")
	assert_eq(main.autosave.saves, 0, "run vừa nạp không cần lưu lại ngay")
	main.free()


func test_a_run_saved_inside_a_room_resumes_at_its_entrance() -> void:
	var controller := Factory.controller_in(GameData.load_default(), RoomType.Kind.SHOP, Factory.run(5))
	assert_true(SaveSystem.save_run(controller.run.to_dict()))
	var main := _main()
	assert_eq(main.run_scene.controller.phase, RunController.Phase.SHOP)
	assert_true(main.run_scene.view is ShopView)
	main.free()


func test_a_damaged_save_is_set_aside_and_a_new_run_starts_with_a_notice() -> void:
	var file := FileAccess.open(TEST_DIR.path_join(SaveSystem.RUN_FILE), FileAccess.WRITE)
	file.store_string("{ this is not json")
	file.close()
	var main := _main()
	assert_true(FileAccess.file_exists(TEST_DIR.path_join(SaveSystem.CORRUPT_RUN_FILE)))
	assert_true(RunState.is_active())
	assert_true(main.run_scene.view is MapView)
	assert_eq(main.run_scene.notice_label.text, main.DAMAGED_SAVE_NOTICE)
	assert_true(SaveSystem.has_run(), "run mới đã được lưu")
	main.free()


func test_a_save_that_does_not_match_the_game_data_is_set_aside() -> void:
	var run := Factory.run(3)
	run.deck.append(&"card_that_does_not_exist")
	assert_true(SaveSystem.save_run(run.to_dict()))
	var main := _main()
	assert_true(FileAccess.file_exists(TEST_DIR.path_join(SaveSystem.CORRUPT_RUN_FILE)))
	assert_false(RunState.current.deck.has(&"card_that_does_not_exist"))
	assert_eq(main.run_scene.notice_label.text, main.DAMAGED_SAVE_NOTICE)
	main.free()


func test_a_save_from_another_character_is_set_aside() -> void:
	var run := Factory.run(3)
	run.character_id = &"someone_else"
	assert_true(SaveSystem.save_run(run.to_dict()))
	var main := _main()
	assert_eq(RunState.current.character_id, Factory.warrior().id)
	assert_true(FileAccess.file_exists(TEST_DIR.path_join(SaveSystem.CORRUPT_RUN_FILE)))
	main.free()


func test_entering_a_room_and_returning_to_the_map_keep_the_save_current() -> void:
	var main := _main()
	var controller: RunController = main.run_scene.controller
	controller.enter_node(controller.available_nodes()[0].id)
	var saved := RunData.from_dict(SaveSystem.load_run())
	assert_false(saved.room_cleared)
	assert_eq(saved.path.size(), 1)
	controller.finish_combat(true, controller.run.hp, controller.run.potions.duplicate())
	controller.take_gold()
	assert_eq(RunData.from_dict(SaveSystem.load_run()).gold, saved.gold, "nhận thưởng giữa phòng chưa lưu")
	controller.finish_reward()
	var after := RunData.from_dict(SaveSystem.load_run())
	assert_true(after.room_cleared)
	assert_eq(after.to_dict(), controller.run.to_dict())
	main.free()


func test_abandoning_deletes_the_save_and_starts_a_fresh_run() -> void:
	var main := _main()
	var first_run := RunState.current
	var ended: Array[bool] = []
	var listener := func(victory: bool) -> void: ended.append(victory)
	EventBus.run_ended.connect(listener)
	main.run_scene.hud.abandon_button.pressed.emit()
	assert_eq(RunState.current, first_run, "bấm một lần chỉ hỏi xác nhận")
	assert_eq(ended.size(), 0)
	main.run_scene.hud.abandon_button.pressed.emit()
	await Engine.get_main_loop().process_frame
	EventBus.run_ended.disconnect(listener)
	assert_eq(ended, [false] as Array[bool], "bỏ run được báo là thua")
	assert_ne(RunState.current, first_run)
	assert_true(main.run_scene.view is MapView)
	assert_eq(SaveSystem.load_run()["seed_value"], str(RunState.current.seed_value))
	main.free()


func test_finishing_a_run_removes_its_save() -> void:
	var main := _main()
	var controller: RunController = main.run_scene.controller
	controller.enter_node(controller.available_nodes()[0].id)
	controller.finish_combat(false, 0, controller.run.potions.duplicate())
	assert_false(SaveSystem.has_run())
	main.free()
