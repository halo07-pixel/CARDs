extends "res://tests/test_case.gd"
## Fuzz giao diện run: bấm ngẫu nhiên các nút đang bật trên màn hiện tại (trận thì thắng ngay) cho tới hết run.
## Không được kẹt, không được SCRIPT ERROR, các màn luôn khớp pha.

const Factory := preload("res://tests/run_factory.gd")
const MAX_STEPS := 4000

var _data := GameData.load_default()
var _warrior := Factory.warrior()


func after_each() -> void:
	await Engine.get_main_loop().process_frame
	AudioManager.stop_all_sfx()


## Mọi thứ bấm được còn hiện: nút bật, thẻ, ô potion/relic. Lớp phủ đang mở thì chỉ xét lớp phủ.
func _clickables(root: Node, found: Array[Node]) -> void:
	var item := root as CanvasItem
	if item != null and not item.visible:
		return
	if root is Button and not (root as Button).disabled:
		found.append(root)
	elif root is CardUI or root is BadgeUI:
		found.append(root)
	for child in root.get_children():
		_clickables(child, found)


func _click(node: Node) -> void:
	if node is Button:
		(node as Button).pressed.emit()
	elif node is CardUI:
		(node as CardUI).clicked.emit((node as CardUI).view)
	else:
		(node as BadgeUI).pressed.emit()


func _overlay_open(scene: RunScene) -> Node:
	for picker in scene.view.find_children("*", "CardPickerUI", true, false):
		if (picker as CardPickerUI).is_open():
			return picker
	return null


func _play_run(seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var controller := RunController.create(Factory.run(seed_value), _data)
	var scene := RunScene.new()
	assert_true(scene.setup(controller, _warrior, _data))
	var steps := 0
	while not controller.is_over() and steps < MAX_STEPS:
		steps += 1
		var rooms_before := controller.run.path.size()
		match controller.phase:
			RunController.Phase.COMBAT:
				for unit in scene.battle.enemies:
					unit.combatant.take_damage(9999)
				scene.battle.end_player_turn()
				scene.battle_scene.result_overlay.play_again_pressed.emit()
			RunController.Phase.WON, RunController.Phase.LOST:
				break
			_:
				var found: Array[Node] = []
				_clickables(_overlay_open(scene) if scene.view != null and _overlay_open(scene) != null else scene.view, found)
				assert_false(found.is_empty(), "màn %s không có gì để bấm" % RunController.Phase.keys()[controller.phase])
				_click(found[rng.randi_range(0, found.size() - 1)])
		assert_true(scene.view != null or scene.battle_scene != null, "luôn có một màn")
		await Engine.get_main_loop().process_frame
		assert_true(controller.run.path.size() >= rooms_before)
	assert_true(controller.is_over(), "seed %d kẹt sau %d bước" % [seed_value, steps])
	scene.teardown()
	scene.free()


func test_random_clicking_finishes_runs() -> void:
	for seed_value in range(1, 9):
		await _play_run(seed_value)
