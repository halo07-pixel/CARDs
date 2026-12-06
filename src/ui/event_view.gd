class_name EventView
extends RunPhaseView
## Màn sự kiện: tiêu đề, mô tả, các lựa chọn (mờ nếu không chọn được); chọn xong hiện kết quả và nút Continue.

const CONTINUE_TEXT := "Continue"
const CHOICE_WIDTH := 1000.0
const DESCRIPTION_WIDTH := 1000.0


func _build() -> void:
	var event := controller.event
	if event == null:
		return
	content.add_child(_label(event.title, TITLE_FONT_SIZE, PRICE_COLOR))
	var description := _label(event.description, BODY_FONT_SIZE)
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description.custom_minimum_size.x = DESCRIPTION_WIDTH
	content.add_child(description)
	if controller.event_result.is_empty():
		for index in event.choices.size():
			content.add_child(_centered(_choice_button(index, event.choices[index])))
	else:
		var result := _label(controller.event_result, BODY_FONT_SIZE, Color("9ad1ff"))
		result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		result.custom_minimum_size.x = DESCRIPTION_WIDTH
		content.add_child(result)
		content.add_child(_centered(_button(CONTINUE_TEXT, controller.leave_room)))


func _choice_button(index: int, choice: EventChoice) -> Button:
	var button := _button(choice.label, func() -> void: controller.choose_event_option(index),
			controller.is_event_option_available(index))
	button.custom_minimum_size = Vector2(CHOICE_WIDTH, BUTTON_SIZE.y)
	return button
