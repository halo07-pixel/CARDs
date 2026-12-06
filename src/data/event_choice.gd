class_name EventChoice
extends Resource
## Một lựa chọn của sự kiện: nhãn nút, văn bản kết quả hiện sau khi chọn, và các hệ quả (rỗng = rời đi an toàn).

@export var label: String = ""
@export var result_text: String = ""
@export var outcomes: Array[EventOutcome] = []


static func create(p_label: String, p_result: String, p_outcomes: Array[EventOutcome] = []) -> EventChoice:
	var choice := EventChoice.new()
	choice.label = p_label
	choice.result_text = p_result
	choice.outcomes = p_outcomes
	return choice


func validate() -> Array[String]:
	var errors: Array[String] = []
	if label.strip_edges().is_empty():
		errors.append("lựa chọn thiếu label")
	if result_text.strip_edges().is_empty():
		errors.append("lựa chọn '%s' thiếu result_text" % label)
	for outcome in outcomes:
		if outcome == null:
			errors.append("lựa chọn '%s' có outcome null" % label)
		else:
			errors.append_array(outcome.validate())
	return errors
