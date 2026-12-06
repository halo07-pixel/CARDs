class_name PhasePlaceholderView
extends CenterContainer
## TẠM (mốc 4.5a): thay cho màn thưởng/lửa trại/cửa hàng/sự kiện cho tới khi mốc 4.5b làm màn thật.
## Có một nút bỏ qua phòng để lượt chạy vẫn đi tiếp được.

signal skip_pressed

const TEXT_FONT_SIZE := 44
const BUTTON_FONT_SIZE := 40
const BUTTON_SIZE := Vector2(420, 90)
const SEPARATION := 36

var label: Label
var skip_button: Button


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", SEPARATION)
	add_child(column)
	label = Label.new()
	label.add_theme_font_size_override("font_size", TEXT_FONT_SIZE)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(label)
	skip_button = Button.new()
	skip_button.text = "Skip room"
	skip_button.custom_minimum_size = BUTTON_SIZE
	skip_button.add_theme_font_size_override("font_size", BUTTON_FONT_SIZE)
	skip_button.pressed.connect(skip_pressed.emit)
	column.add_child(skip_button)


func show_phase(phase_name: String) -> void:
	label.text = "%s\n(screen not built yet)" % phase_name
