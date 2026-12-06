extends Control
## Cảnh chính của game (tạm tới Giai đoạn 5 có menu): bắt đầu một lượt chạy mới với chiến binh và đưa vào RunScene.
## Đây là chỗ DUY NHẤT nối RunScene với autoload (RunState, EventBus).

const CHARACTER_PATH := "res://data/characters/warrior.tres"

var run_scene: RunScene = null
var _data: GameData = null
var _character: CharacterData = null


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_data = GameData.load_default()
	_character = load(CHARACTER_PATH) as CharacterData
	_start_run()


func _start_run() -> void:
	if run_scene != null:
		run_scene.teardown()
		remove_child(run_scene)
		run_scene.queue_free()
		run_scene = null
	if not RunState.start_new_run(_character):
		push_error("RunMain: không bắt đầu được lượt chạy")
		return
	var controller := RunController.create(RunState.current, _data)
	if controller == null:
		push_error("RunMain: không dựng được RunController")
		return
	controller.run_ended.connect(RunState.end_run)
	run_scene = RunScene.new()
	add_child(run_scene)
	run_scene.sfx_requested.connect(EventBus.sfx_requested.emit)
	run_scene.new_run_requested.connect(_start_run, CONNECT_DEFERRED)
	run_scene.setup(controller, _character, _data)
