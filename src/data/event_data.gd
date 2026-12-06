class_name EventData
extends Resource
## Một sự kiện ngẫu nhiên trên bản đồ (dữ liệu thuần). Luôn có ít nhất một lựa chọn không hệ quả (rời đi an toàn)
## để người chơi không bao giờ bị kẹt.

const MAX_CHOICES := 4

@export var id: StringName = &""
@export var title: String = ""
@export_multiline var description: String = ""
@export var choices: Array[EventChoice] = []


func validate() -> Array[String]:
	var errors: Array[String] = []
	if id.is_empty():
		errors.append("id trống")
	if title.strip_edges().is_empty() or description.strip_edges().is_empty():
		errors.append("thiếu title/description")
	if choices.is_empty() or choices.size() > MAX_CHOICES:
		errors.append("số lựa chọn phải trong [1, %d] (hiện %d)" % [MAX_CHOICES, choices.size()])
	var has_safe_choice := false
	for choice in choices:
		if choice == null:
			errors.append("có lựa chọn null")
			continue
		errors.append_array(choice.validate())
		has_safe_choice = has_safe_choice or choice.outcomes.is_empty()
	if not has_safe_choice:
		errors.append("thiếu lựa chọn rời đi an toàn (không hệ quả)")
	return errors
