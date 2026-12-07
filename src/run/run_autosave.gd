class_name RunAutosave
extends RefCounted
## Tự lưu lượt chạy ở các điểm AN TOÀN: khi bản đồ hiện ra (đầu run và sau mỗi phòng) và ngay khi vừa bước vào một phòng,
## trước mọi hành động trong phòng. Không lưu giữa phòng (nạp lại sẽ áp hệ quả hai lần) và không lưu khi run kết thúc
## (nơi gọi xóa bản lưu). Thuần: việc ghi đĩa do `save` (Callable trả bool) lo, nên test được không cần autoload.
## Người gọi phải GIỮ đối tượng này; hết dùng thì gọi detach().

var saves: int = 0  ## số lần đã lưu thành công
var failures: int = 0  ## số lần hàm lưu báo thất bại

var _controller: RunController = null
var _save: Callable
var _last_phase: RunController.Phase = RunController.Phase.MAP


## Gắn vào controller. save_now = true thì lưu ngay nếu đang ở bản đồ (run mới); false cho run vừa nạp lại.
static func attach(controller: RunController, save: Callable, save_now: bool = true) -> RunAutosave:
	var autosave := RunAutosave.new()
	autosave._controller = controller
	autosave._save = save
	autosave._last_phase = controller.phase
	controller.phase_changed.connect(autosave._on_phase_changed)
	if save_now and controller.phase == RunController.Phase.MAP:
		autosave._write()
	return autosave


func detach() -> void:
	if _controller != null:
		_controller.phase_changed.disconnect(_on_phase_changed)
		_controller = null


func _on_phase_changed(phase: RunController.Phase) -> void:
	var previous := _last_phase
	_last_phase = phase
	if phase == RunController.Phase.WON or phase == RunController.Phase.LOST:
		return
	var back_on_map := phase == RunController.Phase.MAP
	var entered_room := previous == RunController.Phase.MAP and phase != RunController.Phase.MAP
	if back_on_map or entered_room:
		_write()


func _write() -> void:
	if _save.call():
		saves += 1
	else:
		failures += 1
		push_warning("RunAutosave: lưu thất bại")
