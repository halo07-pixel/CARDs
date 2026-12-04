class_name ShopGenerator
extends RefCounted
## Sinh hàng cho cửa hàng theo RunConfig. Chỉ đọc RunData. Món trong cùng một loại không trùng nhau.
## Thẻ tính độ hiếm theo shop_card_weights; relic và potion theo trọng số rơi thưởng.

var _data: GameData
var _config: RunConfig


func _init(data: GameData, config: RunConfig) -> void:
	_data = data
	_config = config


func generate(run: RunData, rng: RandomNumberGenerator) -> ShopInventory:
	var shop := ShopInventory.new()
	for id in _draw(LootPool.cards(_data, run), _config.shop_card_weights, _config.shop_cards, rng):
		shop.cards.append(ShopItem.create(id, _card_price(id, rng)))
	var relic_pool := LootPool.relics(_data, run, _config.relic_weights)
	for id in _draw(relic_pool, _config.relic_weights, _config.shop_relics, rng):
		shop.relics.append(ShopItem.create(id, _config.relic_prices[_data.relics.get_relic(id).rarity]))
	for id in _draw(LootPool.potions(_data), _config.potion_weights, _config.shop_potions, rng):
		shop.potions.append(ShopItem.create(id, _config.potion_prices[_data.potions.get_potion(id).rarity]))
	return shop


## Tối đa `count` id khác nhau (ít hơn nếu kho hết).
static func _draw(buckets: Dictionary, weights: Dictionary, count: int,
		rng: RandomNumberGenerator) -> Array[StringName]:
	var picked: Array[StringName] = []
	while picked.size() < count:
		var id := RarityRoll.take(buckets, weights, rng)
		if id.is_empty():
			break
		picked.append(id)
	return picked


func _card_price(id: StringName, rng: RandomNumberGenerator) -> int:
	var base: int = _config.card_prices[_data.cards.get_card(id).rarity]
	var variance := _config.shop_card_price_variance
	return roundi(base * rng.randf_range(1.0 - variance, 1.0 + variance))
