extends "res://tests/test_case.gd"
## RunScene: đổi màn theo pha của lượt chạy, HUD, trận trong run, từ chối nước đi sai, dọn kết nối.

const Factory := preload("res://tests/run_factory.gd")

var _data := GameData.load_default()
var _warrior := Factory.warrior()
var _scene: RunScene = null
var _controller: RunController = null


func after_each() -> void:
	if _scene != null:
		_scene.teardown()
		_scene.free()
		_scene = null
	await Engine.get_main_loop().process_frame  # các màn con đã queue_free được giải phóng
	AudioManager.stop_all_sfx()


func _frame() -> void:
	await Engine.get_main_loop().process_frame


func _start(run: RunData = null) -> RunScene:
	_controller = RunController.create(run if run != null else Factory.run(), _data)
	_scene = RunScene.new()
	assert_true(_scene.setup(_controller, _warrior, _data))
	return _scene


## Vào nút đầu tiên đi được rồi chờ khung hình cho màn đổi xong.
func _enter_first() -> void:
	_controller.enter_node(_controller.available_nodes()[0].id)
	await _frame()


func _win(battle: BattleController) -> void:
	for unit in battle.enemies:
		unit.combatant.take_damage(9999)
	battle.end_player_turn()


func test_setup_rejects_missing_or_mismatched_inputs() -> void:
	var scene := RunScene.new()
	var controller := RunController.create(Factory.run(), _data)
	assert_false(scene.setup(null, _warrior, _data))
	assert_false(scene.setup(controller, null, _data))
	assert_false(scene.setup(controller, _warrior, null))
	var other := _warrior.duplicate() as CharacterData
	other.id = &"someone_else"
	assert_false(scene.setup(controller, other, _data), "nhân vật không khớp lượt chạy")
	assert_true(controller.phase_changed.get_connections().is_empty())
	scene.free()


func test_a_new_run_shows_the_map_with_only_reachable_nodes_enabled() -> void:
	var scene := _start()
	assert_true(scene.view is MapView)
	var map_view := scene.view as MapView
	var map := _controller.map
	assert_eq(map_view.buttons.size(), map.node_count())
	var reachable := {}
	for node in _controller.available_nodes():
		reachable[node.id] = true
	for id: int in map_view.buttons:
		assert_eq(not (map_view.buttons[id] as Button).disabled, reachable.has(id), "nút %d" % id)
	assert_true(scene.hud.visible)


func test_the_hud_mirrors_the_run() -> void:
	var run := Factory.run()
	run.hp = 33
	run.gold = 123
	var scene := _start(run)
	assert_eq(scene.hud.hp_label.text, "HP 33/%d" % run.max_hp)
	assert_eq(scene.hud.gold_label.text, "Gold 123")
	assert_eq(scene.hud.name_label.text, _warrior.display_name)
	assert_eq(scene.hud.deck_button.text, "Deck %d" % run.deck.size())
	assert_eq(scene.hud.potion_label.text, "Potions 0/%d" % run.potion_slots)
	assert_eq(scene.hud.floor_label.text, "Act 1  Floor 0/%d" % (_controller.map.floors + 1))
	assert_eq(scene.hud.relic_row.get_child_count(), run.relics.size())


func test_the_hud_follows_changes_to_the_run() -> void:
	var scene := _start()
	_controller.run.change_gold(40)
	_controller.changed.emit()
	assert_eq(scene.hud.gold_label.text, "Gold %d" % _controller.run.gold)


func test_choosing_a_node_opens_a_battle_and_hides_the_hud() -> void:
	var scene := _start()
	(scene.view as MapView).node_chosen.emit(_controller.available_nodes()[0].id)
	await _frame()
	assert_eq(_controller.phase, RunController.Phase.COMBAT)
	assert_true(scene.battle_scene != null and scene.view == null)
	assert_false(scene.hud.visible)
	assert_eq(scene.battle_scene.enemy_uis.size(), _controller.encounter.enemy_ids.size())
	assert_eq(scene.battle_scene.result_overlay.play_again_button.text, RunScene.CONTINUE_TEXT)
	assert_eq(scene.battle.player.hp, _controller.run.hp, "trận dựng từ máu của run")


func test_an_unreachable_node_is_rejected_and_nothing_changes() -> void:
	var scene := _start()
	var rejected: Array[StringName] = []
	_controller.action_rejected.connect(func(reason: StringName) -> void: rejected.append(reason))
	var before := _controller.run.to_dict()
	(scene.view as MapView).node_chosen.emit(_controller.map.boss_id())
	assert_eq(rejected, [RunController.REJECT_UNREACHABLE] as Array[StringName])
	assert_eq(_controller.phase, RunController.Phase.MAP)
	assert_eq(_controller.run.to_dict(), before)


func test_continue_before_the_battle_is_over_does_nothing() -> void:
	var scene := _start()
	await _enter_first()
	scene.battle_scene.restart_requested.emit()
	await _frame()
	assert_eq(_controller.phase, RunController.Phase.COMBAT)
	assert_true(scene.battle_scene != null)


func test_winning_a_battle_reports_it_and_moves_to_the_next_screen() -> void:
	var scene := _start()
	await _enter_first()
	_win(scene.battle)
	assert_true(scene.battle.state.is_terminal())
	assert_true(scene.battle_scene.result_overlay.visible)
	scene.battle_scene.result_overlay.play_again_pressed.emit()
	await _frame()
	assert_eq(_controller.phase, RunController.Phase.REWARD)
	assert_true(scene.battle_scene == null)
	assert_true(scene.view is RewardView)
	assert_true(scene.hud.visible)


func test_the_reward_screen_leads_back_to_the_map() -> void:
	var scene := _start()
	await _enter_first()
	_win(scene.battle)
	scene.battle_scene.result_overlay.play_again_pressed.emit()
	await _frame()
	_controller.finish_reward()
	await _frame()
	assert_eq(_controller.phase, RunController.Phase.MAP)
	assert_true(scene.view is MapView)
	var visited: Array[int] = _controller.run.path
	assert_eq(visited.size(), 1)
	assert_true((scene.view as MapView).buttons[visited[0]].disabled, "phòng đã đi không bấm lại được")


func test_every_non_combat_room_gets_its_own_screen() -> void:
	var expected := {
		RoomType.Kind.CAMPFIRE: CampfireView, RoomType.Kind.SHOP: ShopView,
		RoomType.Kind.EVENT: EventView, RoomType.Kind.TREASURE: RewardView,
	}
	for kind: RoomType.Kind in expected:
		_scene = RunScene.new()
		_controller = Factory.controller_in(_data, kind)
		assert_true(_scene.setup(_controller, _warrior, _data))
		assert_true(is_instance_of(_scene.view, expected[kind]), RoomType.name_of(kind))
		assert_true(_scene.hud.visible)
		_scene.teardown()
		_scene.free()
		_scene = null


func test_the_deck_button_opens_a_sorted_deck_viewer_that_closes_on_phase_change() -> void:
	var scene := _start()
	assert_eq(scene.hud.deck_button.text, "Deck %d" % _controller.run.deck.size())
	scene.hud.deck_button.pressed.emit()
	assert_true(scene.deck_viewer.is_open())
	assert_eq(scene.deck_viewer.grid.get_child_count(), _controller.run.deck.size())
	assert_true(scene.deck_viewer.title_label.text.contains(str(_controller.run.deck.size())))
	await _enter_first()
	assert_false(scene.deck_viewer.is_open(), "vào trận thì đóng")


func test_hud_relic_tooltips_reach_the_tooltip_layer() -> void:
	var scene := _start()
	var icon := scene.hud.relic_row.get_child(0) as RelicIconUI
	icon.tooltip_requested.emit(TooltipBuilder.for_relic(icon.view), Rect2(10, 10, 72, 72))
	assert_true(scene.tooltip_ui.visible)
	icon.tooltip_cleared.emit()
	assert_false(scene.tooltip_ui.visible)


func test_room_tooltips_reach_the_tooltip_layer() -> void:
	var run := Factory.run()
	run.gold = 999
	var scene := _start(run)
	_controller = Factory.controller_in(_data, RoomType.Kind.SHOP, run)
	assert_true(scene.setup(_controller, _warrior, _data))
	var badges := scene.view.find_children("*", "RelicIconUI", true, false)
	assert_false(badges.is_empty())
	var badge := badges[0] as RelicIconUI
	badge.tooltip_requested.emit(TooltipBuilder.for_relic(badge.view), Rect2(10, 10, 72, 72))
	assert_true(scene.tooltip_ui.visible)


func test_losing_shows_the_end_screen_and_new_run_is_requested_upwards() -> void:
	var scene := _start()
	var requested: Array[bool] = []
	scene.new_run_requested.connect(func() -> void: requested.append(true))
	await _enter_first()
	scene.battle.player.take_damage(9999)
	scene.battle.end_player_turn()
	scene.battle_scene.result_overlay.play_again_pressed.emit()
	await _frame()
	assert_eq(_controller.phase, RunController.Phase.LOST)
	var end_view := scene.view as RunEndView
	assert_true(end_view != null)
	assert_eq(end_view.title_label.text, RunEndView.LOST_TEXT)
	end_view.new_run_button.pressed.emit()
	assert_eq(requested.size(), 1)


func test_winning_the_final_boss_shows_the_victory_screen() -> void:
	var run := Factory.run()
	_controller = Factory.controller_in(_data, RoomType.Kind.BOSS, run)
	_scene = RunScene.new()
	assert_true(_scene.setup(_controller, _warrior, _data))
	assert_true(_scene.battle_scene != null)
	_win(_scene.battle)
	_scene.battle_scene.result_overlay.play_again_pressed.emit()
	await _frame()
	assert_eq(_controller.phase, RunController.Phase.WON)
	assert_eq((_scene.view as RunEndView).title_label.text, RunEndView.WON_TEXT)


func test_a_scene_set_up_on_a_finished_run_shows_the_end_screen() -> void:
	var run := Factory.run()
	run.hp = 0
	_controller = RunController.create(run, _data)
	_scene = RunScene.new()
	assert_true(_scene.setup(_controller, _warrior, _data))
	assert_true(_scene.view is RunEndView)


func test_battle_sounds_are_forwarded() -> void:
	var scene := _start()
	var heard: Array = []
	scene.sfx_requested.connect(func(sfx_name: StringName) -> void: heard.append(String(sfx_name)))
	await _enter_first()
	scene.battle_scene.end_turn_button.pressed.emit()
	assert_true(heard.has("end_turn"), "đã nghe %s" % [heard])


func test_teardown_disconnects_everything_and_is_idempotent() -> void:
	var scene := _start()
	await _enter_first()
	var controller := _controller
	scene.teardown()
	scene.teardown()
	assert_true(controller.phase_changed.get_connections().is_empty())
	assert_true(controller.changed.get_connections().is_empty())
	assert_true(scene.battle_scene == null and scene.view == null)
	controller.finish_combat(true, controller.run.hp, controller.run.potions.duplicate())  # không còn ai nghe
	assert_eq(controller.phase, RunController.Phase.REWARD)


func test_setting_up_again_replaces_the_previous_run() -> void:
	var scene := _start()
	await _enter_first()
	var second := RunController.create(Factory.run(9), _data)
	assert_true(scene.setup(second, _warrior, _data))
	await _frame()
	assert_true(_controller.phase_changed.get_connections().is_empty(), "controller cũ đã được ngắt")
	assert_true(scene.view is MapView and scene.battle_scene == null)


func test_a_full_random_run_through_the_screens_never_gets_stuck() -> void:
	var rng := RandomNumberGenerator.new()
	for seed_value in range(1, 6):
		rng.seed = seed_value
		_controller = RunController.create(Factory.run(seed_value), _data)
		_scene = RunScene.new()
		assert_true(_scene.setup(_controller, _warrior, _data))
		var steps := 0
		while not _controller.is_over() and steps < 300:
			steps += 1
			match _controller.phase:
				RunController.Phase.MAP:
					var nodes := _controller.available_nodes()
					(_scene.view as MapView).node_chosen.emit(nodes[rng.randi_range(0, nodes.size() - 1)].id)
				RunController.Phase.COMBAT:
					_win(_scene.battle)
					_scene.battle_scene.result_overlay.play_again_pressed.emit()
				_:
					_leave_room_quickly()
			await _frame()
			await _frame()
		assert_true(_controller.is_over(), "seed %d kẹt sau %d bước" % [seed_value, steps])
		assert_eq(_controller.phase, RunController.Phase.WON, "bot thắng mọi trận")
		assert_true(_scene.view is RunEndView)
		_scene.teardown()
		_scene.free()
		_scene = null


## Rời phòng không phải trận bằng hành động hợp lệ rẻ nhất (bản đồ/trận đã xử lý ở nơi gọi).
func _leave_room_quickly() -> void:
	match _controller.phase:
		RunController.Phase.REWARD:
			_controller.finish_reward()
		RunController.Phase.CAMPFIRE:
			_controller.rest()
		RunController.Phase.EVENT:
			for index in _controller.event.choices.size():
				if _controller.event.choices[index].outcomes.is_empty():
					_controller.choose_event_option(index)
					break
			_controller.leave_room()
		_:
			_controller.leave_room()


func test_abandon_needs_a_second_click_and_resets_when_the_run_changes() -> void:
	var scene := _start()
	var requested: Array[bool] = []
	scene.abandon_requested.connect(func() -> void: requested.append(true))
	assert_eq(scene.hud.abandon_button.text, RunHud.ABANDON_TEXT)
	scene.hud.abandon_button.pressed.emit()
	assert_eq(scene.hud.abandon_button.text, RunHud.CONFIRM_TEXT)
	assert_true(requested.is_empty())
	_controller.changed.emit()
	assert_eq(scene.hud.abandon_button.text, RunHud.ABANDON_TEXT, "đổi trạng thái thì hủy xác nhận")
	scene.hud.abandon_button.pressed.emit()
	scene.hud.abandon_button.pressed.emit()
	assert_eq(requested.size(), 1)
	assert_eq(scene.hud.abandon_button.text, RunHud.ABANDON_TEXT)


func test_a_notice_is_shown_and_cleared_when_the_phase_changes() -> void:
	var scene := _start()
	scene.show_notice("Hello")
	assert_eq(scene.notice_label.text, "Hello")
	await _enter_first()
	assert_eq(scene.notice_label.text, "")
