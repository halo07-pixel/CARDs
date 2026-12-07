extends Control
## Cảnh chính của game (tạm tới Giai đoạn 5 có menu): tiếp tục run đang lưu, hoặc bắt đầu run mới với chiến binh.
## Đây là chỗ DUY NHẤT nối RunScene với autoload (RunState, EventBus, SaveSystem).

const CHARACTER_PATH := "res://data/characters/warrior.tres"
const DAMAGED_SAVE_NOTICE := "Your saved run was damaged and was set aside. Starting a new run."

var run_scene: RunScene = null
var autosave: RunAutosave = null
var _data: GameData = null
var _character: CharacterData = null


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_data = GameData.load_default()
	_character = load(CHARACTER_PATH) as CharacterData
	var resumed := _try_resume()
	if resumed != null:
		_launch(resumed, false, "")
		return
	var notice := "" if not SaveSystem.has_run() else DAMAGED_SAVE_NOTICE
	if not notice.is_empty():
		SaveSystem.quarantine_run()
	_start_run(notice)


## Controller dựng lại từ bản lưu, hoặc null nếu không có/hỏng/không khớp dữ liệu game (khi đó RunState.current = null).
func _try_resume() -> RunController:
	if not SaveSystem.has_run():
		return null
	if not RunState.load_from_disk():
		return null
	var run := RunState.current
	var controller: RunController = null
	if run.character_id == _character.id:
		controller = RunController.create(run, _data)
	return controller


func _start_run(notice: String = "") -> void:
	if not RunState.start_new_run(_character):
		push_error("RunMain: không bắt đầu được lượt chạy")
		return
	var controller := RunController.create(RunState.current, _data)
	if controller == null:
		push_error("RunMain: không dựng được RunController")
		return
	_launch(controller, true, notice)


func _launch(controller: RunController, save_now: bool, notice: String) -> void:
	_dispose_scene()
	controller.run_ended.connect(RunState.end_run)
	autosave = RunAutosave.attach(controller, RunState.save_to_disk, save_now)
	run_scene = RunScene.new()
	add_child(run_scene)
	run_scene.sfx_requested.connect(EventBus.sfx_requested.emit)
	run_scene.new_run_requested.connect(_start_run.bind(""), CONNECT_DEFERRED)
	run_scene.abandon_requested.connect(_abandon, CONNECT_DEFERRED)
	run_scene.setup(controller, _character, _data)
	run_scene.show_notice(notice)


## Bỏ run đang chơi (xóa bản lưu) rồi bắt đầu run mới.
func _abandon() -> void:
	RunState.end_run(false)
	_start_run()


func _dispose_scene() -> void:
	if autosave != null:
		autosave.detach()
		autosave = null
	if run_scene != null:
		run_scene.teardown()
		remove_child(run_scene)
		run_scene.queue_free()
		run_scene = null
