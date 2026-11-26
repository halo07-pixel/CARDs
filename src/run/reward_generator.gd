class_name RewardGenerator
extends RefCounted
## Sinh phần thưởng từ dữ liệu game theo luật trong RunConfig. Không sửa RunData: chỉ đọc (nhân vật, relic đã có).
## Mọi danh sách ứng viên được sắp theo id trước khi bốc -> cùng RNG cho cùng kết quả.

var _data: GameData
var _config: RunConfig


func _init(data: GameData, config: RunConfig) -> void:
	_data = data
	_config = config


## Thưởng sau trận thắng ở phòng loại `kind` (MONSTER, ELITE hoặc BOSS). Chỉ ELITE có relic.
func for_combat(run: RunData, kind: RoomType.Kind, rng: RandomNumberGenerator) -> RunReward:
	var reward := RunReward.new()
	reward.gold = _roll_gold(_config.gold_range(kind), rng)
	reward.card_choices = _roll_cards(run, _config.card_weights[kind], rng)
	if rng.randf() < _config.potion_chance:
		reward.potion_id = RarityRoll.take(_potion_buckets(), _config.potion_weights, rng)
	if kind == RoomType.Kind.ELITE:
		reward.relic_id = _roll_relic(run, rng)
	return reward


## Rương kho báu: một relic chưa có, hết relic thì đổi thành vàng.
func for_treasure(run: RunData, rng: RandomNumberGenerator) -> RunReward:
	var reward := RunReward.new()
	reward.relic_id = _roll_relic(run, rng)
	if reward.relic_id.is_empty():
		reward.gold = _roll_gold(_config.treasure_fallback_gold, rng)
	return reward


func _roll_gold(range_value: Vector2i, rng: RandomNumberGenerator) -> int:
	return rng.randi_range(range_value.x, range_value.y)


## Các thẻ khác nhau; không có thẻ khởi đầu, bản nâng cấp hay thẻ của nhân vật khác.
func _roll_cards(run: RunData, weights: Dictionary, rng: RandomNumberGenerator) -> Array[StringName]:
	var buckets := {}
	for id in _sorted(_data.cards.all_ids()):
		var card := _data.cards.get_card(id)
		if card.is_upgrade() or card.rarity == CardData.Rarity.STARTER or not _usable_by(run, card.character_id):
			continue
		_put(buckets, card.rarity, id)
	var picked: Array[StringName] = []
	while picked.size() < _config.card_choices:
		var id := RarityRoll.take(buckets, weights, rng)
		if id.is_empty():
			break
		picked.append(id)
	return picked


## &"" nếu không còn relic nào bốc được (relic khởi đầu, boss, shop không rơi ở đây).
func _roll_relic(run: RunData, rng: RandomNumberGenerator) -> StringName:
	var buckets := {}
	for id in _sorted(_data.relics.all_ids()):
		var relic := _data.relics.get_relic(id)
		if _config.relic_weights.has(relic.rarity) and not run.relics.has(id) and _usable_by(run, relic.character_id):
			_put(buckets, relic.rarity, id)
	return RarityRoll.take(buckets, _config.relic_weights, rng)


func _potion_buckets() -> Dictionary:
	var buckets := {}
	for id in _sorted(_data.potions.all_ids()):
		_put(buckets, _data.potions.get_potion(id).rarity, id)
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
