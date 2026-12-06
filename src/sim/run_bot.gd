class_name RunBot
extends RefCounted
## Bot chơi TRỌN một lượt chạy (bản đồ, trận thật, thưởng, lửa trại, cửa hàng) để đo cân bằng và kiểm bất biến.
## Chiến lược đơn giản, tất định theo seed: không nhằm chơi giỏi mà nhằm đi qua mọi nhánh luật.

const STEP_LIMIT := 3000
const BATTLE_STEP_LIMIT := 2000
const REST_BELOW_RATIO := 0.7
const SPEND_RESERVE := 0

var data: GameData
var character: CharacterData
var battle_bot_kind: StringName = BattleSimulator.BOT_GREEDY
var config: RunConfig = null

## Kết quả của lần chơi gần nhất.
var won: bool = false
var died_on_floor: int = -1  ## tầng chết (-1 nếu thắng/không chết)
var battles_fought: int = 0
var hp_after_floor: Array[int] = []  ## máu sau mỗi tầng đã qua
var violations: Array[String] = []
var final_run: RunData = null


func _init(p_data: GameData, p_character: CharacterData) -> void:
	data = p_data
	character = p_character


## Chơi một lượt chạy với seed cho trước. Trả true nếu chạy xong (thắng hoặc thua) mà không vi phạm bất biến.
func play(run_seed: int) -> bool:
	_reset()
	var rng := RandomNumberGenerator.new()
	rng.seed = run_seed * 6364136223846793005 + 1442695040888963407
	var run := RunData.create(character, run_seed)
	var controller := RunController.create(run, data, config)
	if controller == null:
		violations.append("seed %d: không dựng được RunController" % run_seed)
		return false
	var steps := 0
	while not controller.is_over() and steps < STEP_LIMIT and violations.is_empty():
		steps += 1
		_step(controller, rng, run_seed)
	if not controller.is_over() and violations.is_empty():
		violations.append("seed %d: không kết thúc sau %d bước" % [run_seed, steps])
	won = controller.phase == RunController.Phase.WON
	final_run = run
	return violations.is_empty()


func _reset() -> void:
	won = false
	died_on_floor = -1
	battles_fought = 0
	hp_after_floor = []
	violations = []
	final_run = null


func _step(c: RunController, rng: RandomNumberGenerator, run_seed: int) -> void:
	var before := c.phase
	var accepted := true
	match c.phase:
		RunController.Phase.MAP:
			var nodes := c.available_nodes()
			accepted = c.enter_node(nodes[rng.randi_range(0, nodes.size() - 1)].id)
		RunController.Phase.COMBAT:
			accepted = _fight(c, run_seed)
		RunController.Phase.REWARD:
			accepted = _collect_reward(c)
		RunController.Phase.CAMPFIRE:
			accepted = _campfire(c)
		RunController.Phase.SHOP:
			accepted = _shop(c)
		RunController.Phase.EVENT:
			accepted = _event(c)
		_:
			accepted = c.leave_room()
	if not accepted:
		violations.append("seed %d: hành động bị từ chối ở pha %d" % [run_seed, before])
	elif before == RunController.Phase.COMBAT and c.phase == RunController.Phase.LOST:
		died_on_floor = c.current_node().floor_index
	elif c.phase == RunController.Phase.MAP and before != RunController.Phase.MAP:
		hp_after_floor.append(c.run.hp)


func _fight(c: RunController, run_seed: int) -> bool:
	var battle := RunBattle.create(c, character, data)
	if battle == null:
		violations.append("seed %d: không dựng được trận" % run_seed)
		return false
	var bot_rng := RandomNumberGenerator.new()
	bot_rng.seed = run_seed * 7919 + battles_fought
	var bot := BattleSimulator.make_bot(battle_bot_kind, bot_rng)
	var invariants := BattleInvariants.new(battle)
	battle.start_battle()
	var steps := 0
	while not battle.state.is_terminal() and steps < BATTLE_STEP_LIMIT:
		steps += 1
		bot.act(battle)
		var problems := invariants.check()
		if not problems.is_empty():
			violations.append("seed %d trận %d bước %d: %s" % [run_seed, battles_fought, steps, problems])
			return true
	if not battle.state.is_terminal():
		violations.append("seed %d trận %d: không kết thúc" % [run_seed, battles_fought])
		return true
	battles_fought += 1
	return RunBattle.report(c, battle)


func _collect_reward(c: RunController) -> bool:
	var reward := c.reward
	if reward.gold > 0 and not c.take_gold():
		return false
	if not reward.relic_id.is_empty() and not c.take_relic():
		return false
	if not reward.potion_id.is_empty() and c.run.has_free_potion_slot() and not c.take_potion():
		return false
	if not reward.card_choices.is_empty() and not c.take_card(_best_card(reward.card_choices)):
		return false
	return c.finish_reward()


## Chọn thẻ hiếm nhất (đồng hạng: thẻ đầu tiên).
func _best_card(choices: Array[StringName]) -> int:
	var best := 0
	for i in choices.size():
		if data.cards.get_card(choices[i]).rarity > data.cards.get_card(choices[best]).rarity:
			best = i
	return best


func _campfire(c: RunController) -> bool:
	var run := c.run
	var upgradable := c.upgradable_cards()
	if run.hp < run.max_hp * REST_BELOW_RATIO or upgradable.is_empty():
		return c.rest()
	return c.upgrade_card(upgradable[0])


## Chọn lựa chọn đầu tiên chọn được (sự kiện luôn có lựa chọn rời đi ở cuối), rồi rời phòng.
func _event(c: RunController) -> bool:
	for index in c.event.choices.size():
		if c.is_event_option_available(index):
			return c.choose_event_option(index) and c.leave_room()
	return false


## Mua relic, rồi thẻ, rồi xóa một thẻ khởi đầu nếu còn tiền; luôn chừa chỗ cho potion (bỏ qua nếu dây đầy).
func _shop(c: RunController) -> bool:
	for index in c.shop.relics.size():
		_buy(c, c.shop.relics[index], c.buy_relic.bind(index))
	for index in c.shop.cards.size():
		_buy(c, c.shop.cards[index], c.buy_card.bind(index))
	for index in c.shop.potions.size():
		if c.run.has_free_potion_slot():
			_buy(c, c.shop.potions[index], c.buy_potion.bind(index))
	var starter := _first_starter_index(c.run)
	if starter >= 0 and not c.shop.removal_used and c.removal_price() <= c.run.gold and c.run.deck.size() > 5:
		c.remove_card(starter)
	return c.leave_room()


func _buy(c: RunController, item: ShopItem, buy: Callable) -> void:
	if not item.sold and item.price <= c.run.gold - SPEND_RESERVE:
		buy.call()


func _first_starter_index(run: RunData) -> int:
	for index in run.deck.size():
		if data.cards.get_card(run.deck[index]).rarity == CardData.Rarity.STARTER:
			return index
	return -1
