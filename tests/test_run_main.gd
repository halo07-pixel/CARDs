extends "res://tests/test_case.gd"
## Cảnh chính (run_main.tscn) phải dựng được một lượt chạy chơi được từ tệp .tscn thật và nối đúng autoload.


func after_each() -> void:
	AudioManager.stop_all_sfx()
	RunState.current = null
	await Engine.get_main_loop().process_frame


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
