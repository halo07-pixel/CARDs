class_name EventResolver
extends RefCounted
## Luật áp một lựa chọn sự kiện lên RunData. `unavailable_reason` kiểm TOÀN BỘ trước (chọn xong thì chắc chắn áp được),
## `apply` chỉ chạy khi đã hợp lệ. Phần ngẫu nhiên (relic/potion/thẻ) bốc từ rng được truyền vào -> tái lập được.

const REASON_GOLD := &"not_enough_gold"
const REASON_HP := &"not_enough_hp"
const REASON_POTION_SLOT := &"no_potion_slot"
const REASON_NO_UPGRADE := &"nothing_to_upgrade"

var _data: GameData
var _config: RunConfig


func _init(data: GameData, config: RunConfig) -> void:
	_data = data
	_config = config


## &"" = chọn được; ngược lại là lý do không chọn được.
func unavailable_reason(run: RunData, choice: EventChoice) -> StringName:
	for outcome in choice.outcomes:
		var reason := _outcome_problem(run, outcome)
		if not reason.is_empty():
			return reason
	return &""


## Áp mọi hệ quả theo thứ tự. Gọi sau khi unavailable_reason rỗng. Trả relic nhận được (để controller áp bonus nhặt).
func apply(run: RunData, choice: EventChoice, rng: RandomNumberGenerator) -> StringName:
	var relic_gained: StringName = &""
	for outcome in choice.outcomes:
		match outcome.kind:
			EventOutcome.Kind.GAIN_GOLD:
				run.change_gold(outcome.amount)
			EventOutcome.Kind.LOSE_GOLD:
				run.change_gold(-outcome.amount)
			EventOutcome.Kind.HEAL_PERCENT:
				run.change_hp(floori(run.max_hp * outcome.amount / 100.0))
			EventOutcome.Kind.LOSE_HP:
				run.change_hp(-outcome.amount)
			EventOutcome.Kind.GAIN_MAX_HP:
				run.gain_max_hp(outcome.amount)
			EventOutcome.Kind.GAIN_RELIC:
				relic_gained = _roll_relic(run, rng)
			EventOutcome.Kind.GAIN_POTION:
				run.add_potion(RarityRoll.take(LootPool.potions(_data), _config.potion_weights, rng))
			EventOutcome.Kind.UPGRADE_RANDOM_CARD:
				_upgrade_random(run, rng)
	return relic_gained


func _outcome_problem(run: RunData, outcome: EventOutcome) -> StringName:
	match outcome.kind:
		EventOutcome.Kind.LOSE_GOLD:
			return REASON_GOLD if run.gold < outcome.amount else &""
		EventOutcome.Kind.LOSE_HP:
			return REASON_HP if run.hp <= outcome.amount else &""
		EventOutcome.Kind.GAIN_POTION:
			return &"" if run.has_free_potion_slot() else REASON_POTION_SLOT
		EventOutcome.Kind.UPGRADE_RANDOM_CARD:
			return &"" if not Campfire.upgradable_indices(run, _data.cards).is_empty() else REASON_NO_UPGRADE
	return &""


## Hết relic để bốc thì không nhận gì (&"").
func _roll_relic(run: RunData, rng: RandomNumberGenerator) -> StringName:
	var relic_id := RarityRoll.take(LootPool.relics(_data, run, _config.relic_weights), _config.relic_weights, rng)
	if not relic_id.is_empty():
		run.add_relic(relic_id)
	return relic_id


func _upgrade_random(run: RunData, rng: RandomNumberGenerator) -> void:
	var indices := Campfire.upgradable_indices(run, _data.cards)
	var index := indices[rng.randi_range(0, indices.size() - 1)]
	Campfire.upgrade(run, _data.cards, index)
