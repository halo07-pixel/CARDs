class_name CampfireView
extends RunPhaseView
## Màn lửa trại: Rest (hồi máu) hoặc Smith (nâng cấp một thẻ qua bộ chọn thẻ).

const REST_TEXT := "Rest (heal %d HP)"
const SMITH_TEXT := "Smith (upgrade a card)"
const PICK_TITLE := "Choose a card to upgrade"

var picker: CardPickerUI
var _upgradable: Array[int] = []  ## vị trí trong bộ bài ứng với từng thẻ trong picker


func _init() -> void:
	super()
	picker = CardPickerUI.new()
	add_child(picker)
	picker.picked.connect(_on_picked)


func _build() -> void:
	content.add_child(_label("Campfire", TITLE_FONT_SIZE))
	content.add_child(_centered(_button(REST_TEXT % controller.rest_amount(), controller.rest)))
	var can_smith := not controller.upgradable_cards().is_empty()
	content.add_child(_centered(_button(SMITH_TEXT, _open_picker, can_smith)))


func _open_picker() -> void:
	_upgradable = controller.upgradable_cards()
	var ids: Array[StringName] = []
	for index in _upgradable:
		ids.append(controller.run.deck[index])
	picker.show_cards(PICK_TITLE, RunViewFactory.cards(data.cards, ids))


func _on_picked(index: int) -> void:
	controller.upgrade_card(_upgradable[index])
