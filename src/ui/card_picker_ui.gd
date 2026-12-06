class_name CardPickerUI
extends Control
## Lớp phủ chọn MỘT thẻ trong danh sách (nâng cấp, xóa thẻ). Chỉ hiển thị: bấm thẻ báo `picked(index)` với vị trí trong
## danh sách đã đưa vào; "Cancel" báo `cancelled`. Việc áp dụng do nơi gọi (controller) quyết định.

signal picked(index: int)
signal cancelled

const DIM_COLOR := Color(0, 0, 0, 0.8)
const TITLE_FONT_SIZE := 52
const BUTTON_FONT_SIZE := 36
const BUTTON_SIZE := Vector2(300, 76)
const COLUMNS := 6
const GRID_GAP := 20
const SCROLL_HEIGHT := 720
const SEPARATION := 20

var title_label: Label
var scroll: ScrollContainer
var grid: GridContainer
var cancel_button: Button


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var dim := ColorRect.new()
	dim.color = DIM_COLOR
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", SEPARATION)
	center.add_child(column)
	title_label = Label.new()
	title_label.add_theme_font_size_override("font_size", TITLE_FONT_SIZE)
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title_label)
	scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(COLUMNS * (CardUI.CARD_SIZE.x + GRID_GAP), SCROLL_HEIGHT)
	grid = GridContainer.new()
	grid.columns = COLUMNS
	grid.add_theme_constant_override("h_separation", GRID_GAP)
	grid.add_theme_constant_override("v_separation", GRID_GAP)
	var holder := CenterContainer.new()
	holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	holder.add_child(grid)
	scroll.add_child(holder)
	column.add_child(scroll)
	cancel_button = Button.new()
	cancel_button.text = "Cancel"
	cancel_button.custom_minimum_size = BUTTON_SIZE
	cancel_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	cancel_button.add_theme_font_size_override("font_size", BUTTON_FONT_SIZE)
	cancel_button.pressed.connect(cancel)
	column.add_child(cancel_button)


func is_open() -> bool:
	return visible


func show_cards(title: String, views: Array[CardView]) -> void:
	_clear()
	title_label.text = title
	for index in views.size():
		var card_ui := CardUI.new()
		card_ui.show_view(views[index])
		card_ui.clicked.connect(_on_card_clicked.bind(index))
		grid.add_child(card_ui)
	scroll.scroll_vertical = 0
	visible = true


## Đóng không chọn. True nếu đang mở (khi đó phát `cancelled`).
func cancel() -> bool:
	if not visible:
		return false
	_close()
	cancelled.emit()
	return true


func _on_card_clicked(_view: CardView, index: int) -> void:
	_close()
	picked.emit(index)


func _close() -> void:
	visible = false
	_clear()


func _clear() -> void:
	for child in grid.get_children():
		grid.remove_child(child)
		child.queue_free()
