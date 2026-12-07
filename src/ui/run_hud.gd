class_name RunHud
extends PanelContainer
## Thanh trên cùng của lượt chạy: tên nhân vật, máu, vàng, tầng, potion, bộ bài và relic. Chỉ hiển thị.

signal deck_pressed
signal abandon_requested
signal tooltip_requested(tooltip: TooltipView, anchor: Rect2)
signal tooltip_cleared

const HEIGHT := 110.0
const ABANDON_TEXT := "Abandon"
const CONFIRM_TEXT := "Sure? Click again"
const FONT_SIZE := 30
const HP_COLOR := Color("ff7b7b")
const GOLD_COLOR := Color("ffd27a")
const SEPARATION := 40
const RELIC_SEPARATION := 6

var name_label: Label
var hp_label: Label
var gold_label: Label
var floor_label: Label
var potion_label: Label
var deck_button: Button
var relic_row: HBoxContainer
var abandon_button: Button


func _init() -> void:
	custom_minimum_size = Vector2(0, HEIGHT)
	set_anchors_preset(Control.PRESET_TOP_WIDE)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 16)
	add_child(margin)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", SEPARATION)
	margin.add_child(row)
	name_label = _label(row, Color.WHITE)
	hp_label = _label(row, HP_COLOR)
	gold_label = _label(row, GOLD_COLOR)
	floor_label = _label(row, Color.WHITE)
	potion_label = _label(row, Color.WHITE)
	deck_button = Button.new()
	deck_button.add_theme_font_size_override("font_size", FONT_SIZE)
	deck_button.focus_mode = Control.FOCUS_NONE
	deck_button.pressed.connect(deck_pressed.emit)
	row.add_child(deck_button)
	relic_row = HBoxContainer.new()
	relic_row.add_theme_constant_override("separation", RELIC_SEPARATION)
	relic_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(relic_row)
	abandon_button = Button.new()
	abandon_button.text = ABANDON_TEXT
	abandon_button.focus_mode = Control.FOCUS_NONE
	abandon_button.add_theme_font_size_override("font_size", FONT_SIZE)
	abandon_button.pressed.connect(_on_abandon_pressed)
	row.add_child(abandon_button)


## `floors` = số tầng của bản đồ kể cả boss (để hiện "Floor 3/16").
func show_run(run: RunData, character_name: String, relics: Array[RelicData], floors: int) -> void:
	name_label.text = character_name
	hp_label.text = "HP %d/%d" % [run.hp, run.max_hp]
	gold_label.text = "Gold %d" % run.gold
	floor_label.text = "Act %d  Floor %d/%d" % [run.act, maxi(run.floor_index() + 1, 0), floors]
	potion_label.text = "Potions %d/%d" % [run.potions.size(), run.potion_slots]
	deck_button.text = "Deck %d" % run.deck.size()
	abandon_button.text = ABANDON_TEXT  # đổi pha/trạng thái thì hủy xác nhận dở
	_show_relics(relics)


## Bấm lần đầu chỉ đổi chữ để xác nhận; bấm lần hai mới báo `abandon_requested`.
func _on_abandon_pressed() -> void:
	if abandon_button.text == ABANDON_TEXT:
		abandon_button.text = CONFIRM_TEXT
		return
	abandon_button.text = ABANDON_TEXT
	abandon_requested.emit()


func _show_relics(relics: Array[RelicData]) -> void:
	for child in relic_row.get_children():
		relic_row.remove_child(child)
		child.free()
	for view in RelicView.build_all(relics):
		var icon := RelicIconUI.new()
		icon.show_view(view)
		icon.tooltip_requested.connect(tooltip_requested.emit)
		icon.tooltip_cleared.connect(tooltip_cleared.emit)
		relic_row.add_child(icon)


func _label(parent: Control, color: Color) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", FONT_SIZE)
	label.add_theme_color_override("font_color", color)
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	parent.add_child(label)
	return label
