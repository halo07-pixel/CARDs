class_name Shop
extends RefCounted
## Luật mua bán. Mỗi hàm kiểm tra trước, trả &"" nếu thành công, hoặc mã lý do từ chối (không đổi gì).

const REJECT_INVALID_CHOICE := &"invalid_choice"
const REJECT_SOLD_OUT := &"sold_out"
const REJECT_NOT_ENOUGH_GOLD := &"not_enough_gold"
const REJECT_BELT_FULL := &"potion_belt_full"
const REJECT_REMOVAL_USED := &"removal_used"


static func buy_card(run: RunData, shop: ShopInventory, index: int) -> StringName:
	var reason := _purchase_problem(run, shop.cards, index)
	if reason.is_empty():
		run.add_card(_pay(run, shop.cards[index]))
	return reason


static func buy_relic(run: RunData, shop: ShopInventory, index: int) -> StringName:
	var reason := _purchase_problem(run, shop.relics, index)
	if reason.is_empty():
		run.add_relic(_pay(run, shop.relics[index]))
	return reason


static func buy_potion(run: RunData, shop: ShopInventory, index: int) -> StringName:
	var reason := _purchase_problem(run, shop.potions, index)
	if reason.is_empty() and not run.has_free_potion_slot():
		reason = REJECT_BELT_FULL
	if reason.is_empty():
		run.add_potion(_pay(run, shop.potions[index]))
	return reason


static func removal_price(run: RunData, config: RunConfig) -> int:
	return config.removal_base_price + config.removal_price_step * run.card_removals


## Trả tiền để bỏ thẻ ở vị trí `deck_index`. Không được bỏ thẻ cuối cùng.
static func remove_card(run: RunData, shop: ShopInventory, config: RunConfig, deck_index: int) -> StringName:
	if shop.removal_used:
		return REJECT_REMOVAL_USED
	if deck_index < 0 or deck_index >= run.deck.size() or run.deck.size() <= 1:
		return REJECT_INVALID_CHOICE
	var price := removal_price(run, config)
	if run.gold < price:
		return REJECT_NOT_ENOUGH_GOLD
	run.change_gold(-price)
	run.remove_card_at(deck_index)
	run.card_removals += 1
	shop.removal_used = true
	return &""


static func _purchase_problem(run: RunData, items: Array[ShopItem], index: int) -> StringName:
	if index < 0 or index >= items.size():
		return REJECT_INVALID_CHOICE
	if items[index].sold:
		return REJECT_SOLD_OUT
	if run.gold < items[index].price:
		return REJECT_NOT_ENOUGH_GOLD
	return &""


## Trừ tiền, đánh dấu đã bán và trả id món hàng. Chỉ gọi sau khi đã kiểm tra.
static func _pay(run: RunData, item: ShopItem) -> StringName:
	run.change_gold(-item.price)
	item.sold = true
	return item.id
