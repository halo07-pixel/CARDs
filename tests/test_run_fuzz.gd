extends "res://tests/test_case.gd"
## Chạy trọn nhiều lượt chạy bằng lựa chọn ngẫu nhiên (trận giả): bất biến sau mỗi bước, và lưu/nạp ở mọi thời điểm
## an toàn không làm đổi diễn biến.

const Factory := preload("res://tests/run_factory.gd")
const SEEDS := 150
const STEP_LIMIT := 400

var _data := GameData.load_default()


func _pick(rng: RandomNumberGenerator, size: int) -> int:
	return rng.randi_range(0, size - 1)


func _step(c: RunController, rng: RandomNumberGenerator) -> bool:
	match c.phase:
		RunController.Phase.MAP:
			var nodes := c.available_nodes()
			return c.enter_node(nodes[_pick(rng, nodes.size())].id)
		RunController.Phase.COMBAT:
			var victory := rng.randf() < 0.95
			var left := c.run.potions.duplicate()
			if not left.is_empty() and rng.randf() < 0.5:
				left.remove_at(_pick(rng, left.size()))
			return c.finish_combat(victory, rng.randi_range(1, c.run.max_hp), left)
		RunController.Phase.REWARD:
			var actions: Array[Callable] = []
			if c.reward.gold > 0:
				actions.append(c.take_gold)
			if not c.reward.card_choices.is_empty():
				actions.append(c.take_card.bind(_pick(rng, c.reward.card_choices.size())))
			if not c.reward.potion_id.is_empty():
				actions.append(c.take_potion if c.run.has_free_potion_slot() else c.discard_potion.bind(0))
			if not c.reward.relic_id.is_empty():
				actions.append(c.take_relic)
			actions.append(c.finish_reward)
			return actions[_pick(rng, actions.size())].call()
		RunController.Phase.CAMPFIRE:
			var cards := c.upgradable_cards()
			if cards.is_empty() or rng.randf() < 0.5:
				return c.rest()
			return c.upgrade_card(cards[_pick(rng, cards.size())])
		RunController.Phase.SHOP:
			return _shop_step(c, rng)
		RunController.Phase.EVENT:
			return _event_step(c, rng)
		_:
			return c.leave_room()


## Sự kiện: chọn một lựa chọn chọn được ngẫu nhiên; đã chọn rồi thì rời đi.
func _event_step(c: RunController, rng: RandomNumberGenerator) -> bool:
	if not c.event_result.is_empty():
		return c.leave_room()
	var open: Array[int] = []
	for index in c.event.choices.size():
		if c.is_event_option_available(index):
			open.append(index)
	return c.choose_event_option(open[_pick(rng, open.size())])


## Một hành động hợp lệ ngẫu nhiên trong cửa hàng (kể cả rời đi).
func _shop_step(c: RunController, rng: RandomNumberGenerator) -> bool:
	var actions: Array[Callable] = []
	var shelves := [[c.shop.cards, c.buy_card], [c.shop.relics, c.buy_relic], [c.shop.potions, c.buy_potion]]
	for shelf: Array in shelves:
		for index in shelf[0].size():
			var item: ShopItem = shelf[0][index]
			if not item.sold and item.price <= c.run.gold \
					and (shelf[0] != c.shop.potions or c.run.has_free_potion_slot()):
				actions.append(shelf[1].bind(index))
	if not c.shop.removal_used and c.removal_price() <= c.run.gold and c.run.deck.size() > 1:
		actions.append(c.remove_card.bind(_pick(rng, c.run.deck.size())))
	actions.append(c.leave_room)
	return actions[_pick(rng, actions.size())].call()


func _problems(c: RunController) -> Array[String]:
	var run := c.run
	var found: Array[String] = []
	if run.gold < 0 or run.hp < 0 or run.hp > run.max_hp:
		found.append("máu/vàng sai")
	if run.deck.is_empty() or not _data.cards.missing_ids(run.deck).is_empty():
		found.append("bộ bài sai")
	if run.potions.size() > run.potion_slots:
		found.append("quá số potion")
	for relic in run.relics:
		if run.relics.count(relic) > 1:
			found.append("relic trùng")
	if (c.encounter != null) != (c.phase == RunController.Phase.COMBAT):
		found.append("encounter lệch pha")
	if (c.reward != null) != (c.phase == RunController.Phase.REWARD):
		found.append("reward lệch pha")
	if (c.shop != null) != (c.phase == RunController.Phase.SHOP):
		found.append("shop lệch pha")
	if (c.event != null) != (c.phase == RunController.Phase.EVENT):
		found.append("event lệch pha")
	if c.phase == RunController.Phase.MAP and c.available_nodes().is_empty():
		found.append("kẹt trên bản đồ")
	if RunData.from_dict(run.to_dict()) == null:
		found.append("dữ liệu không lưu được")
	return found


## Chạy một lượt; reload = true thì lưu rồi nạp lại ở mọi thời điểm an toàn. Trả về nhật ký trạng thái.
func _play(seed_value: int, reload: bool) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value * 31 + 5
	var controller := RunController.create(Factory.run(seed_value), _data)
	var log: Array[String] = []
	var problems: Array[String] = []
	var steps := 0
	while not controller.is_over() and steps < STEP_LIMIT and problems.is_empty():
		steps += 1
		var before := controller.phase
		if not _step(controller, rng):
			problems.append("bước %d bị từ chối ở pha %d" % [steps, before])
		problems.append_array(_problems(controller))
		log.append(JSON.stringify(controller.run.to_dict()))
		var just_entered := before == RunController.Phase.MAP
		if reload and (just_entered or controller.phase == RunController.Phase.MAP):
			var saved := JSON.stringify(controller.run.to_dict())
			controller = RunController.create(RunData.from_dict(JSON.parse_string(saved)), _data)
	return {"log": log, "problems": problems, "phase": controller.phase}


func test_random_runs_keep_invariants_and_finish() -> void:
	var outcomes := {}
	for seed_value in range(1, SEEDS + 1):
		var result := _play(seed_value, false)
		assert_eq(result["problems"], [] as Array[String], "seed %d" % seed_value)
		assert_true(result["phase"] in [RunController.Phase.WON, RunController.Phase.LOST], "seed %d" % seed_value)
		outcomes[result["phase"]] = true
	assert_eq(outcomes.size(), 2, "fuzz phải gặp cả thắng lẫn thua")


func test_saving_and_reloading_never_changes_the_run() -> void:
	for seed_value in range(1, 41):
		var plain := _play(seed_value, false)
		var reloaded := _play(seed_value, true)
		assert_eq(reloaded["problems"], [] as Array[String], "seed %d" % seed_value)
		assert_eq(reloaded["log"], plain["log"], "seed %d" % seed_value)
