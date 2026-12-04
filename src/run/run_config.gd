class_name RunConfig
extends RefCounted
## Tham số cân bằng của lượt chạy (số liệu TẠM, sẽ chỉnh bằng bot ở Giai đoạn 8). Vector2i = (nhỏ nhất, lớn nhất).

var final_act: int = 1  ## thắng boss của act này là thắng run
var easy_floors: int = 3  ## số tầng đầu mỗi act chỉ gặp nhóm quái EASY
var monster_gold := Vector2i(10, 20)
var elite_gold := Vector2i(25, 35)
var boss_gold := Vector2i(95, 105)
var treasure_fallback_gold := Vector2i(40, 60)  ## khi đã sở hữu hết relic
var card_choices: int = 3
var potion_chance: float = 0.4
var rest_heal_ratio: float = 0.3
## Cửa hàng: số món mỗi loại và giá theo độ hiếm.
var shop_cards: int = 5
var shop_relics: int = 3
var shop_potions: int = 3
var shop_card_price_variance: float = 0.1  ## giá thẻ dao động quanh giá gốc (0.1 = ±10%)
var shop_card_weights: Dictionary = {
	CardData.Rarity.COMMON: 55.0, CardData.Rarity.UNCOMMON: 35.0, CardData.Rarity.RARE: 10.0,
}
var card_prices: Dictionary = {
	CardData.Rarity.COMMON: 50, CardData.Rarity.UNCOMMON: 75, CardData.Rarity.RARE: 150,
}
var relic_prices: Dictionary = {
	RelicData.Rarity.COMMON: 150, RelicData.Rarity.UNCOMMON: 250, RelicData.Rarity.RARE: 300,
}
var potion_prices: Dictionary = {
	PotionData.Rarity.COMMON: 50, PotionData.Rarity.UNCOMMON: 75, PotionData.Rarity.RARE: 100,
}
var removal_base_price: int = 75
var removal_price_step: int = 25  ## cộng thêm sau mỗi lần đã xóa thẻ trong run
## Trọng số độ hiếm thẻ thưởng theo loại phòng.
var card_weights: Dictionary = {
	RoomType.Kind.MONSTER: {CardData.Rarity.COMMON: 60.0, CardData.Rarity.UNCOMMON: 37.0, CardData.Rarity.RARE: 3.0},
	RoomType.Kind.ELITE: {CardData.Rarity.COMMON: 50.0, CardData.Rarity.UNCOMMON: 40.0, CardData.Rarity.RARE: 10.0},
	RoomType.Kind.BOSS: {CardData.Rarity.RARE: 1.0},
}
var relic_weights: Dictionary = {
	RelicData.Rarity.COMMON: 50.0, RelicData.Rarity.UNCOMMON: 33.0, RelicData.Rarity.RARE: 17.0,
}
var potion_weights: Dictionary = {
	PotionData.Rarity.COMMON: 65.0, PotionData.Rarity.UNCOMMON: 25.0, PotionData.Rarity.RARE: 10.0,
}


## Vàng thưởng của phòng chiến đấu loại `kind`.
func gold_range(kind: RoomType.Kind) -> Vector2i:
	match kind:
		RoomType.Kind.ELITE:
			return elite_gold
		RoomType.Kind.BOSS:
			return boss_gold
		_:
			return monster_gold


## Danh sách lỗi của cấu hình (rỗng = hợp lệ).
func validate() -> Array[String]:
	var problems: Array[String] = []
	if final_act < 1:
		problems.append("final_act phải >= 1")
	if easy_floors < 0:
		problems.append("easy_floors không được âm")
	if card_choices < 1:
		problems.append("card_choices phải >= 1")
	if potion_chance < 0.0 or potion_chance > 1.0:
		problems.append("potion_chance phải trong [0, 1]")
	if rest_heal_ratio <= 0.0 or rest_heal_ratio > 1.0:
		problems.append("rest_heal_ratio phải trong (0, 1]")
	for range_value: Vector2i in [monster_gold, elite_gold, boss_gold, treasure_fallback_gold]:
		if range_value.x < 0 or range_value.y < range_value.x:
			problems.append("khoảng vàng không hợp lệ: %s" % [range_value])
	for kind: RoomType.Kind in [RoomType.Kind.MONSTER, RoomType.Kind.ELITE, RoomType.Kind.BOSS]:
		if not _has_positive_weights(card_weights.get(kind, {})):
			problems.append("card_weights thiếu hoặc sai cho %s" % RoomType.name_of(kind))
	if not _has_positive_weights(relic_weights):
		problems.append("relic_weights không hợp lệ")
	if not _has_positive_weights(potion_weights):
		problems.append("potion_weights không hợp lệ")
	problems.append_array(_shop_problems())
	return problems


func _shop_problems() -> Array[String]:
	var problems: Array[String] = []
	if shop_cards < 0 or shop_relics < 0 or shop_potions < 0:
		problems.append("số món trong cửa hàng không được âm")
	if shop_card_price_variance < 0.0 or shop_card_price_variance >= 1.0:
		problems.append("shop_card_price_variance phải trong [0, 1)")
	if removal_base_price < 0 or removal_price_step < 0:
		problems.append("giá xóa thẻ không được âm")
	if not _has_positive_weights(shop_card_weights):
		problems.append("shop_card_weights không hợp lệ")
	for entry: Array in [["card_prices", card_prices, [shop_card_weights]],
			["relic_prices", relic_prices, [relic_weights]], ["potion_prices", potion_prices, [potion_weights]]]:
		var prices: Dictionary = entry[1]
		for weights: Dictionary in entry[2]:
			if not prices.has_all(weights.keys()):
				problems.append("%s thiếu giá cho một độ hiếm có thể ra" % entry[0])
		if prices.values().any(func(price: int) -> bool: return price <= 0):
			problems.append("%s có giá <= 0" % entry[0])
	return problems


static func _has_positive_weights(weights: Dictionary) -> bool:
	var total := 0.0
	for key in weights:
		if float(weights[key]) < 0.0:
			return false
		total += float(weights[key])
	return total > 0.0
