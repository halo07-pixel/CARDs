extends "res://tests/test_case.gd"
## Cửa hàng: sinh hàng, mua, xóa thẻ, và các thao tác qua RunController.

const Factory := preload("res://tests/run_factory.gd")

var _data := GameData.load_default()
var _config := RunConfig.new()
var _reasons: Array[StringName] = []


func before_each() -> void:
	_reasons = []


func _rng(seed_value: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng


func _generate(seed_value: int, run: RunData = null, config: RunConfig = null) -> ShopInventory:
	return ShopGenerator.new(_data, config if config != null else _config).generate(
			run if run != null else Factory.run(), _rng(seed_value))


func _in_shop(gold: int = 2000, run: RunData = null) -> RunController:
	var target := run if run != null else Factory.run()
	target.gold = gold
	var controller := Factory.controller_in(_data, RoomType.Kind.SHOP, target)
	var reasons := _reasons
	controller.action_rejected.connect(func(reason: StringName) -> void: reasons.append(reason))
	return controller


func _stock(shop: ShopInventory) -> Array:
	var result: Array = [shop.removal_used]
	for item: ShopItem in shop.cards + shop.relics + shop.potions:
		result.append([item.id, item.price, item.sold])
	return result


func _assert_rejected(c: RunController, action: Callable, reason: StringName) -> void:
	var before := [c.run.to_dict(), _stock(c.shop) if c.shop != null else []]
	_reasons.clear()
	assert_false(action.call(), "phải bị từ chối: %s" % action.get_method())
	assert_eq(_reasons, [reason] as Array[StringName], action.get_method())
	assert_eq([c.run.to_dict(), _stock(c.shop) if c.shop != null else []], before)


func test_stock_has_the_configured_counts_without_duplicates() -> void:
	for seed_value in 200:
		var shop := _generate(seed_value)
		assert_eq([shop.cards.size(), shop.relics.size(), shop.potions.size()], [5, 3, 3])
		assert_false(shop.removal_used)
		for shelf: Array in [shop.cards, shop.relics, shop.potions]:
			var ids := {}
			for item: ShopItem in shelf:
				assert_false(item.sold)
				ids[item.id] = true
			assert_eq(ids.size(), shelf.size())


func test_stock_never_offers_starters_upgrades_owned_or_boss_relics() -> void:
	var run := Factory.run()
	run.add_relic(&"anchor")
	for seed_value in 200:
		var shop := _generate(seed_value, run)
		for item in shop.cards:
			var card := _data.cards.get_card(item.id)
			assert_true(not card.is_upgrade() and card.rarity != CardData.Rarity.STARTER)
		for item in shop.relics:
			assert_false(run.relics.has(item.id))
			assert_true(_config.relic_weights.has(_data.relics.get_relic(item.id).rarity))


func test_prices_follow_rarity_and_card_prices_vary_within_ten_percent() -> void:
	var seen_common := {}
	for seed_value in 400:
		var shop := _generate(seed_value)
		for item in shop.cards:
			var rarity := _data.cards.get_card(item.id).rarity
			var base: int = _config.card_prices[rarity]
			assert_true(item.price >= roundi(base * 0.9) and item.price <= roundi(base * 1.1), str(item.price))
			if rarity == CardData.Rarity.COMMON:
				seen_common[item.price] = true
		for item in shop.relics:
			assert_eq(item.price, _config.relic_prices[_data.relics.get_relic(item.id).rarity])
		for item in shop.potions:
			assert_eq(item.price, _config.potion_prices[_data.potions.get_potion(item.id).rarity])
	assert_true(seen_common.has(45) and seen_common.has(55), str(seen_common.keys()))


func test_shop_card_weights_decide_the_rarity() -> void:
	var only_rare := RunConfig.new()
	only_rare.shop_card_weights = {CardData.Rarity.RARE: 1.0}
	only_rare.shop_cards = 2
	for item in _generate(1, null, only_rare).cards:
		assert_eq(_data.cards.get_card(item.id).rarity, CardData.Rarity.RARE)


func test_stock_shrinks_when_the_pool_runs_out() -> void:
	var run := Factory.run()
	for id in _data.relics.all_ids():
		if id != &"anchor":
			run.add_relic(id)
	run.relics.erase(&"anchor")
	assert_eq(_generate(1, run).relics.size(), 1)


func test_same_rng_seed_gives_the_same_stock() -> void:
	for seed_value in 30:
		assert_eq(_stock(_generate(seed_value)), _stock(_generate(seed_value)))
	assert_ne(_stock(_generate(1)), _stock(_generate(2)))


func test_config_reports_bad_shop_settings() -> void:
	var cases := {"shop_cards": -1, "shop_relics": -1, "shop_potions": -1, "shop_card_price_variance": 1.0,
			"removal_base_price": -1, "removal_price_step": -1, "shop_card_weights": {},
			"card_prices": {CardData.Rarity.COMMON: 50}, "relic_prices": {}, "potion_prices": {}}
	for key: String in cases:
		var config := RunConfig.new()
		config.set(key, cases[key])
		assert_false(config.validate().is_empty(), key)
	var low := RunConfig.new()
	low.shop_card_price_variance = -0.1
	assert_false(low.validate().is_empty())
	var free := RunConfig.new()
	free.potion_prices[PotionData.Rarity.COMMON] = 0
	assert_false(free.validate().is_empty())


func test_entering_a_shop_stocks_it_and_leaving_clears_it() -> void:
	var c := _in_shop()
	assert_eq(c.phase, RunController.Phase.SHOP)
	assert_eq(c.shop.cards.size(), 5)
	assert_true(c.leave_room())
	assert_true(c.shop == null)
	assert_eq(c.phase, RunController.Phase.MAP)


func test_buying_each_kind_pays_once_and_adds_the_item() -> void:
	var c := _in_shop()
	var changes: Array[int] = []
	c.changed.connect(func() -> void: changes.append(1))
	var gold := c.run.gold
	var card := c.shop.cards[2]
	var relic := c.shop.relics[1]
	var potion := c.shop.potions[0]
	assert_true(c.buy_card(2) and c.buy_relic(1) and c.buy_potion(0))
	assert_eq(c.run.gold, gold - card.price - relic.price - potion.price)
	assert_eq(c.run.deck.back(), card.id)
	assert_eq(c.run.deck.size(), 11)
	assert_true(c.run.relics.has(relic.id))
	assert_eq(c.run.potions, [potion.id] as Array[StringName])
	assert_true(card.sold and relic.sold and potion.sold)
	assert_eq(changes.size(), 3)
	for action: Callable in [c.buy_card.bind(2), c.buy_relic.bind(1), c.buy_potion.bind(0)]:
		_assert_rejected(c, action, Shop.REJECT_SOLD_OUT)


func test_buying_rejects_bad_index_and_missing_gold() -> void:
	var c := _in_shop(0)
	for buy: Callable in [c.buy_card, c.buy_relic, c.buy_potion]:
		_assert_rejected(c, buy.bind(-1), Shop.REJECT_INVALID_CHOICE)
		_assert_rejected(c, buy.bind(5), Shop.REJECT_INVALID_CHOICE)
		_assert_rejected(c, buy.bind(0), Shop.REJECT_NOT_ENOUGH_GOLD)
	c.run.gold = c.shop.cards[0].price - 1
	_assert_rejected(c, c.buy_card.bind(0), Shop.REJECT_NOT_ENOUGH_GOLD)
	c.run.gold = c.shop.cards[0].price
	assert_true(c.buy_card(0), "vừa đủ tiền thì mua được")
	assert_eq(c.run.gold, 0)


func test_full_belt_blocks_potion_purchase_until_discarded() -> void:
	var run := Factory.run()
	for i in 3:
		run.add_potion(&"block_potion")
	var c := _in_shop(2000, run)
	_assert_rejected(c, c.buy_potion.bind(0), Shop.REJECT_BELT_FULL)
	assert_true(c.discard_potion(0) and c.buy_potion(0))


func test_removal_costs_more_each_time_and_once_per_visit() -> void:
	var c := _in_shop(75)
	assert_eq(c.removal_price(), 75)
	assert_true(c.remove_card(9))
	assert_false(c.run.deck.has(&"bash"))
	assert_eq(c.run.deck.size(), 9)
	assert_eq(c.run.gold, 0)
	assert_eq(c.run.card_removals, 1)
	assert_true(c.shop.removal_used)
	assert_eq(c.removal_price(), 100)
	c.run.gold = 500
	_assert_rejected(c, c.remove_card.bind(0), Shop.REJECT_REMOVAL_USED)


func test_removal_rejects_bad_choice_poverty_and_the_last_card() -> void:
	var c := _in_shop(74)
	_assert_rejected(c, c.remove_card.bind(0), Shop.REJECT_NOT_ENOUGH_GOLD)
	c.run.gold = 500
	_assert_rejected(c, c.remove_card.bind(-1), Shop.REJECT_INVALID_CHOICE)
	_assert_rejected(c, c.remove_card.bind(10), Shop.REJECT_INVALID_CHOICE)
	c.run.deck = [&"strike"] as Array[StringName]
	_assert_rejected(c, c.remove_card.bind(0), Shop.REJECT_INVALID_CHOICE)


func test_shop_actions_are_rejected_outside_the_shop() -> void:
	var c := RunController.create(Factory.run(), _data)
	var reasons := _reasons
	c.action_rejected.connect(func(reason: StringName) -> void: reasons.append(reason))
	for action: Callable in [c.buy_card.bind(0), c.buy_relic.bind(0), c.buy_potion.bind(0), c.remove_card.bind(0)]:
		_assert_rejected(c, action, RunController.REJECT_WRONG_PHASE)


func test_reloading_at_the_shop_entrance_restores_the_same_stock() -> void:
	var c := _in_shop()
	var saved := JSON.stringify(c.run.to_dict())
	var stock := _stock(c.shop)
	c.buy_card(0)
	var reloaded := RunController.create(RunData.from_dict(JSON.parse_string(saved)), _data)
	assert_eq(_stock(reloaded.shop), stock)


func test_boss_and_starter_relics_never_fill_the_shop_even_when_the_pool_runs_dry() -> void:
	var run := Factory.run()
	for id in _data.relics.all_ids():
		if _config.relic_weights.has(_data.relics.get_relic(id).rarity):
			run.add_relic(id)
	assert_true(_generate(1, run).relics.is_empty())
	var reward := RewardGenerator.new(_data, _config).for_treasure(run, _rng(1))
	assert_eq(reward.relic_id, &"", "rương cũng không đưa relic boss/khởi đầu")
