class_name EncounterData
extends Resource
## Một nhóm quái gặp trong một phòng (dữ liệu thuần, quái tham chiếu bằng id).
## LƯU Ý: enum lưu dạng số nguyên trong .tres -> giá trị mới luôn thêm vào CUỐI.

enum Pool { EASY, NORMAL, ELITE, BOSS }

const MAX_ENEMIES := 3  ## màn chiến đấu được thiết kế cho tối đa 3 quái

@export var id: StringName = &""
@export var pool: Pool = Pool.EASY
@export var enemy_ids: Array[StringName] = []


## Trả về danh sách lỗi (rỗng = hợp lệ). Id quái có tồn tại hay không do EncounterRegistry kiểm.
func validate() -> Array[String]:
	var errors: Array[String] = []
	if id.is_empty():
		errors.append("id trống")
	if enemy_ids.is_empty() or enemy_ids.size() > MAX_ENEMIES:
		errors.append("số quái phải trong [1, %d] (hiện %d)" % [MAX_ENEMIES, enemy_ids.size()])
	if enemy_ids.has(&""):
		errors.append("enemy_ids chứa id trống")
	return errors
