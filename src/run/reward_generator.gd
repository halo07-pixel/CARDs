class_name RewardGenerator
extends RefCounted
## Sinh phần thưởng từ dữ liệu game theo luật trong RunConfig. Không sửa RunData: chỉ đọc (nhân vật, relic đã có).
## Ứng viên lấy từ LootPool (thứ tự ổn định) -> cùng RNG cho cùng kết quả.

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
		reward.potion_id = RarityRoll.take(LootPool.potions(_data), _config.potion_weights, rng)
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


## Các thẻ khác nhau (ít hơn card_choices nếu hết hàng).
func _roll_cards(run: RunData, weights: Dictionary, rng: RandomNumberGenerator) -> Array[StringName]:
	var buckets := LootPool.cards(_data, run)
	var picked: Array[StringName] = []
	while picked.size() < _config.card_choices:
		var id := RarityRoll.take(buckets, weights, rng)
		if id.is_empty():
			break
		picked.append(id)
	return picked


## &"" nếu không còn relic nào bốc được.
func _roll_relic(run: RunData, rng: RandomNumberGenerator) -> StringName:
	return RarityRoll.take(LootPool.relics(_data, run, _config.relic_weights), _config.relic_weights, rng)
