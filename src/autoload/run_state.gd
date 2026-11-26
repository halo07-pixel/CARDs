extends Node
## Giữ lượt chạy hiện tại của game (một RunData) và lo phần phụ thuộc autoload: phát tín hiệu, lưu/tải đĩa.
## Dữ liệu và luật thay đổi nằm ở RunData/RunController (thuần, test được mà không cần autoload này).

var current: RunData = null  ## null = không có run đang chạy


func is_active() -> bool:
	return current != null


## seed_value = 0: tự chọn seed ngẫu nhiên.
func start_new_run(character: CharacterData, seed_value: int = 0) -> bool:
	var chosen := seed_value if seed_value != 0 else int(Time.get_ticks_usec()) ^ randi()
	var run := RunData.create(character, chosen)
	if run == null:
		return false
	current = run
	EventBus.run_started.emit(String(run.character_id))
	return true


func end_run(victory: bool) -> bool:
	if not is_active():
		push_warning("RunState: end_run khi không có run đang chạy")
		return false
	current = null
	SaveSystem.delete_run()
	EventBus.run_ended.emit(victory)
	return true


func save_to_disk() -> bool:
	if not is_active():
		return false
	return SaveSystem.save_run(current.to_dict())


## Bản lưu hỏng/không hợp lệ: trả false, run hiện tại giữ nguyên.
func load_from_disk() -> bool:
	var data := SaveSystem.load_run()
	if data.is_empty():
		return false
	var run := RunData.from_dict(data)
	if run == null:
		return false
	current = run
	return true
