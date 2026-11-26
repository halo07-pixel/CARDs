class_name RunReward
extends RefCounted
## Phần thưởng đang chờ nhận của một phòng. Mỗi món chỉ nhận một lần: nhận xong thì trường tương ứng được làm rỗng.

var gold: int = 0
var card_choices: Array[StringName] = []  ## chọn tối đa MỘT thẻ
var potion_id: StringName = &""
var relic_id: StringName = &""


func is_empty() -> bool:
	return gold == 0 and card_choices.is_empty() and potion_id.is_empty() and relic_id.is_empty()
