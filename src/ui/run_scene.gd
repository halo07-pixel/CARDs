class_name RunScene
extends Control
## Màn hình lượt chạy: đổi màn con theo pha của RunController (bản đồ, trận, kết thúc; các pha còn lại tạm dùng màn
## giữ chỗ tới mốc 4.5b). Chỉ GỌI controller và ĐỌC trạng thái; không chứa luật. Không dùng autoload: caller nối
## sfx_requested vào EventBus và new_run_requested vào RunState.

signal sfx_requested(sfx_name: StringName)
signal new_run_requested

const BACKGROUND_COLOR := Color("1c2030")
const CONTINUE_TEXT := "Continue"

var controller: RunController = null
var character: CharacterData = null
var data: GameData = null
var hud: RunHud
var view: Control = null  ## màn con hiện tại (bản đồ/kết thúc/giữ chỗ); null khi đang ở trận
var battle_scene: BattleScene = null
var battle: BattleController = null


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var background := ColorRect.new()
	background.color = BACKGROUND_COLOR
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)
	hud = RunHud.new()
	add_child(hud)


## Gắn vào một lượt chạy và hiện màn của pha hiện tại. False (kèm log) nếu thiếu dữ liệu hoặc nhân vật không khớp.
func setup(p_controller: RunController, p_character: CharacterData, p_data: GameData) -> bool:
	if p_controller == null or p_character == null or p_data == null:
		push_error("RunScene.setup: thiếu controller/nhân vật/dữ liệu")
		return false
	if p_character.id != p_controller.run.character_id:
		push_error("RunScene.setup: nhân vật không khớp lượt chạy")
		return false
	teardown()
	controller = p_controller
	character = p_character
	data = p_data
	controller.phase_changed.connect(_on_phase_changed)
	controller.changed.connect(_refresh_hud)
	_show_phase()
	return true


## Ngắt mọi kết nối và dọn màn con. An toàn khi gọi nhiều lần.
func teardown() -> void:
	if controller != null:
		controller.phase_changed.disconnect(_on_phase_changed)
		controller.changed.disconnect(_refresh_hud)
		controller = null
	_clear_screen()


func _on_phase_changed(_phase: RunController.Phase) -> void:
	_show_phase()


func _show_phase() -> void:
	_clear_screen()
	match controller.phase:
		RunController.Phase.MAP:
			_show_map()
		RunController.Phase.COMBAT:
			_show_battle()
		RunController.Phase.WON, RunController.Phase.LOST:
			_show_end()
		_:
			_show_placeholder()
	hud.visible = battle_scene == null
	_refresh_hud()


func _refresh_hud() -> void:
	if controller == null:
		return
	var relics: Array[RelicData] = []
	for id in controller.run.relics:
		relics.append(data.relics.get_relic(id))
	hud.show_run(controller.run, character.display_name, relics, controller.map.floors + 1)


func _place_view(new_view: Control) -> void:
	view = new_view
	add_child(view)
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	view.offset_top = RunHud.HEIGHT


func _show_map() -> void:
	var map_view := MapView.new()
	_place_view(map_view)
	var reachable: Array[int] = []
	for node in controller.available_nodes():
		reachable.append(node.id)
	map_view.show_map(controller.map, reachable, controller.run.path)
	map_view.node_chosen.connect(controller.enter_node)


func _show_end() -> void:
	var end_view := RunEndView.new()
	_place_view(end_view)
	end_view.show_result(controller.phase == RunController.Phase.WON, controller.run)
	end_view.new_run_pressed.connect(new_run_requested.emit)


func _show_placeholder() -> void:
	var placeholder := PhasePlaceholderView.new()
	_place_view(placeholder)
	placeholder.show_phase(RunController.Phase.keys()[controller.phase].capitalize())
	placeholder.skip_pressed.connect(_skip_room)


## Bỏ qua phòng hiện tại bằng hành động rẻ nhất hợp lệ (TẠM tới 4.5b).
func _skip_room() -> void:
	match controller.phase:
		RunController.Phase.REWARD:
			controller.finish_reward()
		RunController.Phase.CAMPFIRE:
			controller.rest()
		RunController.Phase.EVENT:
			if controller.event_result.is_empty():
				controller.choose_event_option(_safe_event_choice())
			controller.leave_room()
		_:
			controller.leave_room()


## Lựa chọn không hệ quả (EventData luôn có ít nhất một).
func _safe_event_choice() -> int:
	for index in controller.event.choices.size():
		if controller.event.choices[index].outcomes.is_empty():
			return index
	return 0


func _show_battle() -> void:
	battle = RunBattle.create(controller, character, data)
	if battle == null:
		push_error("RunScene: không dựng được trận")
		return
	battle_scene = BattleScene.new()
	battle_scene.effects.speed = EffectsConfig.NORMAL_SPEED
	add_child(battle_scene)
	battle_scene.setup(battle)
	battle_scene.sfx_requested.connect(sfx_requested.emit)
	battle_scene.result_overlay.play_again_button.text = CONTINUE_TEXT
	# Deferred: báo kết quả làm đổi pha và giải phóng chính BattleScene đang phát tín hiệu này.
	battle_scene.restart_requested.connect(_on_battle_continue, CONNECT_DEFERRED)
	battle.start_battle()


func _on_battle_continue() -> void:
	if controller == null or battle == null or not battle.state.is_terminal():
		return
	RunBattle.report(controller, battle)


func _clear_screen() -> void:
	if view != null:
		remove_child(view)
		view.queue_free()
		view = null
	if battle_scene != null:
		battle_scene.teardown()
		remove_child(battle_scene)
		battle_scene.queue_free()
		battle_scene = null
	battle = null
