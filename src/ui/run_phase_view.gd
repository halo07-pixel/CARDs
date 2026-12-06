class_name RunPhaseView
extends Control
## Nền chung của các màn phòng (thưởng, lửa trại, cửa hàng, sự kiện). Giữ controller để GỌI hành động và ĐỌC
## trạng thái; dựng lại nội dung mỗi khi `changed`. Lý do từ chối hiện ở `message_label`. Không chứa luật.

signal tooltip_requested(tooltip: TooltipView, anchor: Rect2)
signal tooltip_cleared

const TITLE_FONT_SIZE := 64
const BODY_FONT_SIZE := 32
const BUTTON_FONT_SIZE := 34
const SMALL_FONT_SIZE := 26
const SEPARATION := 28
const BUTTON_SIZE := Vector2(420, 80)
const MESSAGE_COLOR := Color("ff8a8a")
const PRICE_COLOR := Color("ffd27a")

var controller: RunController = null
var data: GameData = null
var content: VBoxContainer  ## dựng lại mỗi lần refresh
var message_label: Label


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", SEPARATION)
	center.add_child(column)
	content = VBoxContainer.new()
	content.add_theme_constant_override("separation", SEPARATION)
	column.add_child(content)
	message_label = Label.new()
	message_label.add_theme_font_size_override("font_size", BODY_FONT_SIZE)
	message_label.add_theme_color_override("font_color", MESSAGE_COLOR)
	message_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(message_label)


## Gắn controller + dữ liệu và dựng lần đầu. Gọi MỘT lần, sau khi view vào cây.
func bind(p_controller: RunController, p_data: GameData) -> void:
	controller = p_controller
	data = p_data
	controller.changed.connect(_on_changed)
	controller.action_rejected.connect(_on_rejected)
	_on_changed()


func _exit_tree() -> void:
	if controller != null:
		controller.changed.disconnect(_on_changed)
		controller.action_rejected.disconnect(_on_rejected)


## Lớp con dựng nội dung vào `content` (đã được dọn sẵn).
func _build() -> void:
	pass


func _on_changed() -> void:
	message_label.text = ""
	for child in content.get_children():
		content.remove_child(child)
		child.queue_free()  # có thể đang trong tín hiệu bấm của chính nút này
	_build()


func _on_rejected(reason: StringName) -> void:
	message_label.text = RunRejectionText.text(reason)


func _label(text: String, size: int = BODY_FONT_SIZE, color: Color = Color.WHITE) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return label


func _button(text: String, on_pressed: Callable, enabled: bool = true) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = BUTTON_SIZE
	button.add_theme_font_size_override("font_size", BUTTON_FONT_SIZE)
	button.disabled = not enabled
	button.pressed.connect(on_pressed)
	return button


func _centered(control: Control) -> CenterContainer:
	var holder := CenterContainer.new()
	holder.add_child(control)
	return holder


func _row(separation: int = SEPARATION) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", separation)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	return row


## Gắn tooltip hover của một ô (BadgeUI con) lên tín hiệu của màn.
func _forward_tooltips(badge: Node) -> void:
	badge.tooltip_requested.connect(tooltip_requested.emit)
	badge.tooltip_cleared.connect(tooltip_cleared.emit)


func _card_ui(view: CardView, on_click: Callable) -> CardUI:
	var card_ui := CardUI.new()
	card_ui.show_view(view)
	card_ui.clicked.connect(on_click)
	return card_ui
