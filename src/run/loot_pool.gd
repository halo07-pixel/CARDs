class_name LootPool
extends RefCounted
## Các "kho hàng" mà phần thưởng và cửa hàng bốc từ đó: dictionary độ hiếm (int) -> Array id (dùng với RarityRoll).
## Mọi danh sách được sắp theo id trước khi chia kho -> cùng RNG cho cùng kết quả. Mỗi lần gọi trả kho mới.


## Thẻ của nhân vật hoặc trung tính; không có thẻ khởi đầu hay bản nâng cấp.
static func cards(data: GameData, run: RunData) -> Dictionary:
	var buckets := {}
	for id in _sorted(data.cards.all_ids()):
		var card := data.cards.get_card(id)
		if card.is_upgrade() or card.rarity == CardData.Rarity.STARTER or not _usable_by(run, card.character_id):
			continue
		_put(buckets, card.rarity, id)
	return buckets


## Relic chưa có, thuộc các độ hiếm trong `weights` (relic khởi đầu, boss, shop không nằm trong trọng số thì không ra).
static func relics(data: GameData, run: RunData, weights: Dictionary) -> Dictionary:
	var buckets := {}
	for id in _sorted(data.relics.all_ids()):
		var relic := data.relics.get_relic(id)
		if weights.has(relic.rarity) and not run.relics.has(id) and _usable_by(run, relic.character_id):
			_put(buckets, relic.rarity, id)
	return buckets


static func potions(data: GameData) -> Dictionary:
	var buckets := {}
	for id in _sorted(data.potions.all_ids()):
		_put(buckets, data.potions.get_potion(id).rarity, id)
	return buckets


static func _usable_by(run: RunData, owner_id: StringName) -> bool:
	return owner_id.is_empty() or owner_id == run.character_id


static func _put(buckets: Dictionary, rarity: int, id: StringName) -> void:
	if not buckets.has(rarity):
		buckets[rarity] = []
	buckets[rarity].append(id)


static func _sorted(ids: Array[StringName]) -> Array[StringName]:
	ids.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	return ids
