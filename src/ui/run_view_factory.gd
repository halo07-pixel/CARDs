class_name RunViewFactory
extends RefCounted
## Dựng view-model hiển thị cho các màn ngoài trận từ DỮ LIỆU (id), không cần trận đang chạy. Thuần.


## Thẻ ở dạng hiển thị (không chủ/mục tiêu nên mô tả là số gốc). Null (kèm log) nếu id không có.
static func card(cards: CardRegistry, card_id: StringName) -> CardView:
	var data := cards.get_card(card_id)
	if data == null:
		push_error("RunViewFactory.card: không có thẻ '%s'" % card_id)
		return null
	return CardView.build(CardInstance.create(data))


## Mọi thẻ theo `ids` (giữ thứ tự); bỏ qua id không có.
static func cards(registry: CardRegistry, ids: Array) -> Array[CardView]:
	var views: Array[CardView] = []
	for id: StringName in ids:
		var view := card(registry, id)
		if view != null:
			views.append(view)
	return views


## Potion ở dạng hiển thị trong một ô `slot` (không dùng được vì ở ngoài trận).
static func potion(potions: PotionRegistry, potion_id: StringName, slot: int = 0) -> PotionView:
	var data := potions.get_potion(potion_id)
	if data == null:
		push_error("RunViewFactory.potion: không có potion '%s'" % potion_id)
		return null
	var view := PotionView.new()
	view.slot = slot
	view.is_empty = false
	view.potion_id = data.id
	view.title = data.display_name
	view.description = data.description
	view.icon_id = data.icon_id
	view.rarity = data.rarity
	view.needs_target = data.target_mode == CardData.TargetMode.SINGLE_ENEMY
	return view


static func relic(relics: RelicRegistry, relic_id: StringName) -> RelicView:
	return RelicView.build(relics.get_relic(relic_id))


## Sắp xếp bộ bài để xem: theo loại (đòn, kỹ năng, quyền năng) rồi theo tên.
static func sorted_deck(registry: CardRegistry, ids: Array) -> Array[CardView]:
	var views := cards(registry, ids)
	views.sort_custom(func(a: CardView, b: CardView) -> bool:
		if a.card_type != b.card_type:
			return a.card_type < b.card_type
		return a.title < b.title)
	return views
