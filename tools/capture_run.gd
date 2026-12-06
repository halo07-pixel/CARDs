extends SceneTree
## Chụp các màn lượt chạy (mốc 4.5): bản đồ, trận, thưởng, lửa trại (+ chọn thẻ), cửa hàng, sự kiện, bộ bài, tooltip, kết thúc.
##   xvfb-run -a godot --audio-driver Dummy --path . -s res://tools/capture_run.gd --resolution 1920x1080 -- --out=/tmp/run
## Ra các ảnh <out>_<tên>.png. Dựng phòng bằng tests/run_factory.gd; thao tác qua tín hiệu như người chơi.

const Factory := preload("res://tests/run_factory.gd")

var _data := GameData.load_default()
var _warrior := Factory.warrior()
var _out := "/tmp/run"
var _scene: RunScene = null


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
	await _map_and_battle()
	await _reward()
	await _campfire()
	await _shop()
	await _event()
	await _end_screen()
	quit()


func _open(kind: RoomType.Kind, run: RunData = null) -> RunController:
	if _scene != null:
		_scene.teardown()
		_scene.free()
	var controller := Factory.controller_in(_data, kind, run)
	_scene = RunScene.new()
	root.add_child(_scene)
	_scene.setup(controller, _warrior, _data)
	return controller


func _map_and_battle() -> void:
	var controller := RunController.create(Factory.run(11), _data)
	_scene = RunScene.new()
	root.add_child(_scene)
	_scene.setup(controller, _warrior, _data)
	await _snap("map_start")
	controller.enter_node(controller.available_nodes()[0].id)
	await _snap("battle")
	controller.finish_combat(true, 70, controller.run.potions.duplicate())
	controller.finish_reward()
	for i in 3:  # đi vài phòng cho đường đi hiện ra
		controller.enter_node(controller.available_nodes()[0].id)
		if controller.phase == RunController.Phase.COMBAT:
			controller.finish_combat(true, controller.run.hp, controller.run.potions.duplicate())
		while controller.phase != RunController.Phase.MAP:
			_leave(controller)
	await _snap("map_progress")


func _reward() -> void:
	var run := Factory.run(5)
	run.hp = 52
	var controller := _open(RoomType.Kind.MONSTER, run)
	controller.finish_combat(true, 52, [] as Array[StringName])
	controller.reward.gold = 27
	controller.reward.card_choices = [&"strike", &"defend", &"bash"] as Array[StringName]
	controller.reward.relic_id = _data.relics.all_ids()[1]
	controller.reward.potion_id = _data.potions.all_ids()[0]
	controller.changed.emit()
	await _snap("reward")
	_scene.hud.deck_button.pressed.emit()
	await _snap("deck")


func _campfire() -> void:
	var run := Factory.run(5)
	run.hp = 31
	_open(RoomType.Kind.CAMPFIRE, run)
	await _snap("campfire")
	(_scene.view as CampfireView).picker.show_cards("Choose a card to upgrade",
			RunViewFactory.cards(_data.cards, run.deck.slice(0, 8)))
	await _snap("campfire_pick")


func _shop() -> void:
	var run := Factory.run(5)
	run.gold = 180
	var controller := _open(RoomType.Kind.SHOP, run)
	controller.buy_card(0)
	await _snap("shop")


func _event() -> void:
	var run := Factory.run(5)
	run.gold = 20
	var controller := _open(RoomType.Kind.EVENT, run)
	await _snap("event")
	for index in controller.event.choices.size():
		if controller.is_event_option_available(index):
			controller.choose_event_option(index)
			break
	await _snap("event_result")


func _end_screen() -> void:
	var run := Factory.run(5)
	var controller := _open(RoomType.Kind.BOSS, run)
	controller.finish_combat(true, 40, [] as Array[StringName])
	controller.finish_reward()
	await _snap("victory")


func _leave(controller: RunController) -> void:
	match controller.phase:
		RunController.Phase.REWARD:
			controller.finish_reward()
		RunController.Phase.CAMPFIRE:
			controller.rest()
		RunController.Phase.EVENT:
			for index in controller.event.choices.size():
				if controller.event.choices[index].outcomes.is_empty():
					controller.choose_event_option(index)
			controller.leave_room()
		_:
			controller.leave_room()


func _snap(shot: String) -> void:
	await process_frame
	await process_frame
	root.get_viewport().get_texture().get_image().save_png("%s_%s.png" % [_out, shot])
