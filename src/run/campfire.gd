class_name Campfire
extends RefCounted
## Luật lửa trại: nghỉ (hồi một phần máu tối đa) hoặc nâng cấp một thẻ.


## Số máu thực sự hồi được nếu nghỉ (làm tròn xuống, không vượt máu tối đa).
static func rest_amount(run: RunData, config: RunConfig) -> int:
	return mini(floori(run.max_hp * config.rest_heal_ratio), run.max_hp - run.hp)


## Vị trí trong bộ bài của các thẻ còn nâng cấp được.
static func upgradable_indices(run: RunData, cards: CardRegistry) -> Array[int]:
	var found: Array[int] = []
	for index in run.deck.size():
		if cards.upgraded(run.deck[index]) != null:
			found.append(index)
	return found


static func upgrade(run: RunData, cards: CardRegistry, index: int) -> bool:
	if not upgradable_indices(run, cards).has(index):
		return false
	return run.replace_card_at(index, cards.upgraded(run.deck[index]).id)
