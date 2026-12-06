class_name RunEndView
extends CenterContainer
## Màn kết thúc lượt chạy (thắng/thua) với nút "New run". Chỉ hiển thị, báo `new_run_pressed`.

signal new_run_pressed

const WON_TEXT := "Run complete!"
const LOST_TEXT := "You died"
const WON_COLOR := Color("ffd27a")
const LOST_COLOR := Color("ff6a6a")
const TITLE_FONT_SIZE := 110
const BODY_FONT_SIZE := 36
const BUTTON_FONT_SIZE := 44
const BUTTON_SIZE := Vector2(360, 90)
const SEPARATION := 36

var title_label: Label
var summary_label: Label
var new_run_button: Button


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", SEPARATION)
	add_child(column)
	title_label = Label.new()
	title_label.add_theme_font_size_override("font_size", TITLE_FONT_SIZE)
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title_label)
	summary_label = Label.new()
	summary_label.add_theme_font_size_override("font_size", BODY_FONT_SIZE)
	summary_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(summary_label)
	new_run_button = Button.new()
	new_run_button.text = "New run"
	new_run_button.custom_minimum_size = BUTTON_SIZE
	new_run_button.add_theme_font_size_override("font_size", BUTTON_FONT_SIZE)
	new_run_button.pressed.connect(new_run_pressed.emit)
	column.add_child(new_run_button)


func show_result(victory: bool, run: RunData) -> void:
	title_label.text = WON_TEXT if victory else LOST_TEXT
	title_label.add_theme_color_override("font_color", WON_COLOR if victory else LOST_COLOR)
	summary_label.text = "Floors cleared: %d   Gold: %d   Deck: %d cards   Relics: %d" % [
		maxi(run.floor_index() + (1 if run.room_cleared else 0), 0), run.gold, run.deck.size(), run.relics.size()]
