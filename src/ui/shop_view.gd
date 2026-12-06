class_name ShopView
extends RunPhaseView
## Màn cửa hàng: thẻ, relic, potion (bấm món hoặc nút giá để mua), xóa một thẻ (một lần mỗi lần ghé), rời đi.
## Món đã bán hiện "SOLD"; món không đủ vàng bị mờ (controller vẫn là nơi quyết định).

const SOLD_TEXT := "SOLD"
const LEAVE_TEXT := "Leave"
const REMOVE_TEXT := "Remove a card (%d gold)"
const REMOVE_USED_TEXT := "Card removed"
const REMOVE_TITLE := "Choose a card to remove"
const ITEM_GAP := 40
const PRICE_BUTTON_SIZE := Vector2(180, 56)

var picker: CardPickerUI


func _init() -> void:
	super()
	picker = CardPickerUI.new()
	add_child(picker)
	picker.picked.connect(func(index: int) -> void: controller.remove_card(index))


func _build() -> void:
	var shop := controller.shop
	if shop == null:
		return
	content.add_child(_label("Shop  -  %d gold" % controller.run.gold, TITLE_FONT_SIZE, PRICE_COLOR))
	content.add_child(_cards_row(shop.cards))
	content.add_child(_badges_row(shop))
	content.add_child(_centered(_removal_button(shop)))
	content.add_child(_centered(_button(LEAVE_TEXT, controller.leave_room)))


func _cards_row(items: Array[ShopItem]) -> HBoxContainer:
	var row := _row(ITEM_GAP)
	for index in items.size():
		var column := VBoxContainer.new()
		var view := RunViewFactory.card(data.cards, items[index].id)
		if view != null:
			var card_ui := _card_ui(view, func(_v: CardView) -> void: controller.buy_card(index))
			card_ui.modulate.a = _alpha(items[index])
			column.add_child(card_ui)
		column.add_child(_price_button(items[index], func() -> void: controller.buy_card(index)))
		row.add_child(column)
	return row


func _badges_row(shop: ShopInventory) -> HBoxContainer:
	var row := _row(ITEM_GAP)
	for index in shop.relics.size():
		var badge := RelicIconUI.new()
		badge.show_view(RunViewFactory.relic(data.relics, shop.relics[index].id))
		badge.pressed.connect(func() -> void: controller.buy_relic(index))
		row.add_child(_badge_column(badge, shop.relics[index], func() -> void: controller.buy_relic(index)))
	for index in shop.potions.size():
		var badge := PotionSlotUI.new()
		badge.show_view(RunViewFactory.potion(data.potions, shop.potions[index].id))
		badge.clicked.connect(func(_slot: int) -> void: controller.buy_potion(index))
		row.add_child(_badge_column(badge, shop.potions[index], func() -> void: controller.buy_potion(index)))
	return row


func _badge_column(badge: BadgeUI, item: ShopItem, on_buy: Callable) -> VBoxContainer:
	_forward_tooltips(badge)
	badge.modulate.a = _alpha(item)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	var holder := _centered(badge)
	column.add_child(holder)
	column.add_child(_price_button(item, on_buy))
	return column


func _price_button(item: ShopItem, on_buy: Callable) -> Button:
	var button := _button(SOLD_TEXT if item.sold else "%d gold" % item.price, on_buy,
			not item.sold and controller.run.gold >= item.price)
	button.custom_minimum_size = PRICE_BUTTON_SIZE
	button.add_theme_font_size_override("font_size", SMALL_FONT_SIZE)
	return button


func _removal_button(shop: ShopInventory) -> Button:
	if shop.removal_used:
		return _button(REMOVE_USED_TEXT, _open_picker, false)
	var price := controller.removal_price()
	return _button(REMOVE_TEXT % price, _open_picker, controller.run.gold >= price)


func _open_picker() -> void:
	picker.show_cards(REMOVE_TITLE, RunViewFactory.cards(data.cards, controller.run.deck))


func _alpha(item: ShopItem) -> float:
	return 0.35 if item.sold or controller.run.gold < item.price else 1.0
