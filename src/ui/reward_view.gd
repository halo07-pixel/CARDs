class_name RewardView
extends RunPhaseView
## Màn thưởng sau trận/kho báu: nhận vàng, chọn MỘT thẻ, nhận potion/relic, vứt potion khi dây đầy, rồi Proceed.
## Món chưa nhận bị bỏ khi Proceed (luật của controller).

const GOLD_TEXT := "Take %d gold"
const PROCEED_TEXT := "Proceed"
const CARD_HEADING := "Choose a card (or skip)"
const DISCARD_HEADING := "Your potions - click one to discard"


func _build() -> void:
	var reward := controller.reward
	if reward == null:
		return
	content.add_child(_label("Reward", TITLE_FONT_SIZE))
	if reward.gold > 0:
		content.add_child(_centered(_button(GOLD_TEXT % reward.gold, controller.take_gold)))
	if not reward.card_choices.is_empty():
		content.add_child(_label(CARD_HEADING, SMALL_FONT_SIZE))
		content.add_child(_card_row(reward.card_choices))
	if not reward.relic_id.is_empty():
		content.add_child(_item_row(_relic_badge(reward.relic_id), "Take relic", controller.take_relic))
	if not reward.potion_id.is_empty():
		content.add_child(_item_row(_potion_badge(reward.potion_id, 0), "Take potion", controller.take_potion))
		if not controller.run.potions.is_empty():
			content.add_child(_discard_row())
	content.add_child(_centered(_button(PROCEED_TEXT, controller.finish_reward)))


func _card_row(ids: Array[StringName]) -> HBoxContainer:
	var row := _row()
	for index in ids.size():
		var view := RunViewFactory.card(data.cards, ids[index])
		if view != null:
			row.add_child(_card_ui(view, func(_v: CardView) -> void: controller.take_card(index)))
	return row


func _item_row(badge: BadgeUI, verb: String, on_pressed: Callable) -> HBoxContainer:
	var row := _row()
	row.add_child(badge)
	var title := _badge_title(badge)
	row.add_child(_button("%s: %s" % [verb, title], on_pressed))
	return row


func _badge_title(badge: BadgeUI) -> String:
	if badge is RelicIconUI:
		return (badge as RelicIconUI).view.title
	return (badge as PotionSlotUI).view.title


func _relic_badge(relic_id: StringName) -> RelicIconUI:
	var badge := RelicIconUI.new()
	badge.show_view(RunViewFactory.relic(data.relics, relic_id))
	_forward_tooltips(badge)
	return badge


func _potion_badge(potion_id: StringName, slot: int) -> PotionSlotUI:
	var badge := PotionSlotUI.new()
	badge.show_view(RunViewFactory.potion(data.potions, potion_id, slot))
	_forward_tooltips(badge)
	return badge


func _discard_row() -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_child(_label(DISCARD_HEADING, SMALL_FONT_SIZE))
	var row := _row(12)
	for slot in controller.run.potions.size():
		var badge := _potion_badge(controller.run.potions[slot], slot)
		badge.clicked.connect(controller.discard_potion)
		row.add_child(badge)
	box.add_child(row)
	return box
