class_name RunScene
extends Control
## Màn hình lượt chạy: đổi màn con theo pha của RunController (bản đồ, trận, thưởng, lửa trại, cửa hàng, sự kiện,
## kết thúc), cùng xem bộ bài và tooltip. Chỉ GỌI controller và ĐỌC trạng thái; không chứa luật. Không dùng autoload: caller nối
## sfx_requested vào EventBus và new_run_requested vào RunState.

signal sfx_requested(sfx_name: StringName)
signal new_run_requested
signal abandon_requested

const BACKGROUND_COLOR := Color("1c2030")
const CONTINUE_TEXT := "Continue"
const NOTICE_FONT_SIZE := 30
const NOTICE_COLOR := Color("ffd27a")
const NOTICE_BOTTOM_MARGIN := 60.0

var controller: RunController = null
var character: CharacterData = null
var data: GameData = null
var hud: RunHud
var deck_viewer: PileViewerUI
var tooltip_ui: TooltipUI
var notice_label: Label
var overlays: Control  ## lớp trên cùng: xem bộ bài, tooltip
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
	hud.deck_pressed.connect(_show_deck)
	hud.abandon_requested.connect(abandon_requested.emit)
	hud.tooltip_requested.connect(_show_tooltip)
	hud.tooltip_cleared.connect(_hide_tooltip)
	overlays = Control.new()
	overlays.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlays.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(overlays)
	deck_viewer = PileViewerUI.new()
	overlays.add_child(deck_viewer)
	tooltip_ui = TooltipUI.new()
	overlays.add_child(tooltip_ui)
	notice_label = Label.new()
	notice_label.add_theme_font_size_override("font_size", NOTICE_FONT_SIZE)
	notice_label.add_theme_color_override("font_color", NOTICE_COLOR)
	notice_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	notice_label.offset_top = -NOTICE_BOTTOM_MARGIN
	notice_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	notice_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlays.add_child(notice_label)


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


## Dòng thông báo ở đáy màn; tự xóa khi sang pha khác.
func show_notice(text: String) -> void:
	notice_label.text = text


func _on_phase_changed(_phase: RunController.Phase) -> void:
	notice_label.text = ""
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
		RunController.Phase.REWARD:
			_show_room(RewardView.new())
		RunController.Phase.CAMPFIRE:
			_show_room(CampfireView.new())
		RunController.Phase.SHOP:
			_show_room(ShopView.new())
		RunController.Phase.EVENT:
			_show_room(EventView.new())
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
	move_child(view, overlays.get_index())  # dưới lớp phủ (bộ bài, tooltip)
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


func _show_room(room_view: RunPhaseView) -> void:
	_place_view(room_view)
	room_view.bind(controller, data)
	room_view.tooltip_requested.connect(_show_tooltip)
	room_view.tooltip_cleared.connect(_hide_tooltip)


## Mở lớp phủ xem bộ bài hiện tại.
func _show_deck() -> void:
	if controller == null:
		return
	var title := "Deck (%d)" % controller.run.deck.size()
	deck_viewer.show_pile(title, RunViewFactory.sorted_deck(data.cards, controller.run.deck))


func _show_tooltip(tooltip: TooltipView, anchor: Rect2) -> void:
	tooltip_ui.show_tooltip(tooltip, anchor)


func _hide_tooltip() -> void:
	tooltip_ui.hide_tooltip()


func _show_battle() -> void:
	battle = RunBattle.create(controller, character, data)
	if battle == null:
		push_error("RunScene: không dựng được trận")
		return
	battle_scene = BattleScene.new()
	battle_scene.effects.speed = EffectsConfig.NORMAL_SPEED
	add_child(battle_scene)
	move_child(battle_scene, overlays.get_index())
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
	deck_viewer.close()
	tooltip_ui.hide_tooltip()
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
