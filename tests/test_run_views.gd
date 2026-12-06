extends "res://tests/test_case.gd"
## Các màn phòng (thưởng, lửa trại, cửa hàng, sự kiện) và phần thuần đi kèm: bấm nút -> controller đổi đúng.

const Factory := preload("res://tests/run_factory.gd")

var _data := GameData.load_default()
var _warrior := Factory.warrior()
var _scene: RunScene = null
var _controller: RunController = null


func after_each() -> void:
	if _scene != null:
		_scene.teardown()
		_scene.free()
		_scene = null
	await Engine.get_main_loop().process_frame
	AudioManager.stop_all_sfx()


## Dựng RunScene trên một phòng loại `kind` (phòng chiến đấu: dựng xong thắng luôn -> màn thưởng).
func _open(kind: RoomType.Kind, run: RunData = null) -> RunScene:
	_controller = Factory.controller_in(_data, kind, run)
	_scene = RunScene.new()
	assert_true(_scene.setup(_controller, _warrior, _data))
	return _scene


func _open_reward() -> RewardView:
	_controller = Factory.controller_in(_data, RoomType.Kind.MONSTER)
	_scene = RunScene.new()
	assert_true(_scene.setup(_controller, _warrior, _data))
	assert_true(_controller.finish_combat(true, _controller.run.hp, _controller.run.potions.duplicate()))
	return _scene.view as RewardView


## Mọi node loại `type` còn hiện trong cây con (không tính nút bị tắt khi `enabled_only`).
func _find(root: Node, type: Variant, enabled_only: bool = false) -> Array[Node]:
	var found: Array[Node] = []
	_collect(root, type, enabled_only, found)
	return found


func _collect(node: Node, type: Variant, enabled_only: bool, found: Array[Node]) -> void:
	var item := node as CanvasItem
	if item != null and not item.visible:
		return
	if is_instance_of(node, type) and not (enabled_only and node is Button and (node as Button).disabled):
		found.append(node)
	for child in node.get_children():
		_collect(child, type, enabled_only, found)


func _button_with(root: Node, prefix: String) -> Button:
	for node in _find(root, Button):
		if (node as Button).text.begins_with(prefix):
			return node as Button
	return null


# ---------- RunViewFactory / RunRejectionText ----------

func test_factory_builds_card_potion_and_relic_views() -> void:
	var card := RunViewFactory.card(_data.cards, &"strike")
	assert_eq(card.title, _data.cards.get_card(&"strike").display_name)
	var potion_id: StringName = _data.potions.all_ids()[0]
	var potion := RunViewFactory.potion(_data.potions, potion_id, 2)
	assert_eq(potion.slot, 2)
	assert_false(potion.is_empty)
	assert_eq(potion.title, _data.potions.get_potion(potion_id).display_name)
	var relic_id: StringName = _data.relics.all_ids()[0]
	assert_eq(RunViewFactory.relic(_data.relics, relic_id).relic_id, relic_id)


func test_factory_skips_unknown_ids() -> void:
	var views := RunViewFactory.cards(_data.cards, [&"strike", &"no_such_card", &"defend"])
	assert_eq(views.size(), 2)
	assert_true(RunViewFactory.card(_data.cards, &"no_such_card") == null)
	assert_true(RunViewFactory.potion(_data.potions, &"no_such_potion") == null)


func test_sorted_deck_orders_by_type_then_title_and_keeps_every_card() -> void:
	var ids: Array = Factory.run().deck.duplicate()
	var views := RunViewFactory.sorted_deck(_data.cards, ids)
	assert_eq(views.size(), ids.size())
	for i in range(1, views.size()):
		var a := views[i - 1]
		var b := views[i]
		assert_true(a.card_type < b.card_type or (a.card_type == b.card_type and a.title <= b.title))


func test_every_rejection_reason_has_its_own_text() -> void:
	var reasons: Array[StringName] = [
		RunController.REJECT_WRONG_PHASE, RunController.REJECT_UNREACHABLE, RunController.REJECT_NOTHING_TO_TAKE,
		RunController.REJECT_INVALID_CHOICE, RunController.REJECT_BELT_FULL, Shop.REJECT_SOLD_OUT,
		Shop.REJECT_NOT_ENOUGH_GOLD, Shop.REJECT_REMOVAL_USED, EventResolver.REASON_GOLD, EventResolver.REASON_HP,
		EventResolver.REASON_POTION_SLOT, EventResolver.REASON_NO_UPGRADE]
	var seen := {}
	for reason in reasons:
		var text := RunRejectionText.text(reason)
		assert_ne(text, RunRejectionText.FALLBACK, String(reason))
		seen[text] = true
	assert_eq(RunRejectionText.text(&"never_heard_of_it"), RunRejectionText.FALLBACK)
	assert_true(seen.size() >= reasons.size() - 1, "câu chữ không bị trùng lặp bừa bãi")


# ---------- RewardView ----------

func test_reward_view_takes_gold_once() -> void:
	var view := _open_reward()
	_controller.reward.gold = 25
	_controller.changed.emit()
	var gold := _controller.run.gold
	var button := _button_with(view, "Take 25 gold")
	assert_true(button != null)
	button.pressed.emit()
	assert_eq(_controller.run.gold, gold + 25)
	assert_true(_button_with(view, "Take 25 gold") == null, "nút biến mất sau khi nhận")


func test_reward_view_card_click_adds_that_card_and_removes_the_choices() -> void:
	var view := _open_reward()
	_controller.reward.card_choices = [&"strike", &"defend"] as Array[StringName]
	_controller.changed.emit()
	var cards := _find(view, CardUI)
	assert_eq(cards.size(), 2)
	var before := _controller.run.deck.size()
	(cards[1] as CardUI).clicked.emit((cards[1] as CardUI).view)
	assert_eq(_controller.run.deck.size(), before + 1)
	assert_eq(_controller.run.deck.back(), &"defend")
	assert_eq(_find(view, CardUI).size(), 0, "chỉ chọn được một thẻ")


func test_reward_view_relic_and_potion_buttons() -> void:
	var view := _open_reward()
	_controller.reward.relic_id = &"heart_locket"
	_controller.reward.potion_id = _data.potions.all_ids()[0]
	_controller.changed.emit()
	var relics := _controller.run.relics.size()
	_button_with(view, "Take relic").pressed.emit()
	assert_eq(_controller.run.relics.size(), relics + 1)
	_button_with(view, "Take potion").pressed.emit()
	assert_eq(_controller.run.potions.size(), 1)
	assert_true(_button_with(view, "Take relic") == null and _button_with(view, "Take potion") == null)


func test_reward_view_full_belt_shows_why_and_lets_you_discard() -> void:
	var run := Factory.run()
	for i in run.potion_slots:
		run.add_potion(&"block_potion")
	_controller = Factory.controller_in(_data, RoomType.Kind.MONSTER, run)
	_scene = RunScene.new()
	assert_true(_scene.setup(_controller, _warrior, _data))
	_controller.finish_combat(true, run.hp, run.potions.duplicate())
	var view := _scene.view as RewardView
	_controller.reward.potion_id = &"block_potion"
	_controller.changed.emit()
	_button_with(view, "Take potion").pressed.emit()
	assert_eq(view.message_label.text, RunRejectionText.text(RunController.REJECT_BELT_FULL))
	assert_eq(run.potions.size(), run.potion_slots)
	var slots := _find(view, PotionSlotUI)
	assert_eq(slots.size(), run.potion_slots + 1, "ô potion thưởng + các ô đang có để vứt")
	(slots[1] as PotionSlotUI).pressed.emit()
	assert_eq(run.potions.size(), run.potion_slots - 1)
	_button_with(view, "Take potion").pressed.emit()
	assert_eq(run.potions.size(), run.potion_slots)


func test_reward_view_proceed_returns_to_the_map() -> void:
	_open_reward()
	_button_with(_scene.view, "Proceed").pressed.emit()
	assert_eq(_controller.phase, RunController.Phase.MAP)


# ---------- CampfireView ----------

func test_campfire_rest_heals_and_leaves() -> void:
	var run := Factory.run()
	run.hp = 10
	var scene := _open(RoomType.Kind.CAMPFIRE, run)
	var button := _button_with(scene.view, "Rest")
	assert_eq(button.text, "Rest (heal %d HP)" % _controller.rest_amount())
	button.pressed.emit()
	assert_true(run.hp > 10)
	assert_eq(_controller.phase, RunController.Phase.MAP)


func test_campfire_smith_upgrades_the_picked_card() -> void:
	var scene := _open(RoomType.Kind.CAMPFIRE)
	var view := scene.view as CampfireView
	var upgradable := _controller.upgradable_cards()
	_button_with(view, "Smith").pressed.emit()
	assert_true(view.picker.is_open())
	var cards := _find(view.picker, CardUI)
	assert_eq(cards.size(), upgradable.size())
	var target := upgradable[1]
	var before := _controller.run.deck[target]
	(cards[1] as CardUI).clicked.emit((cards[1] as CardUI).view)
	assert_eq(_controller.run.deck[target], _data.cards.upgraded(before).id)
	assert_eq(_controller.phase, RunController.Phase.MAP)


func test_campfire_smith_can_be_cancelled_without_changes() -> void:
	var scene := _open(RoomType.Kind.CAMPFIRE)
	var view := scene.view as CampfireView
	var before := _controller.run.to_dict()
	_button_with(view, "Smith").pressed.emit()
	view.picker.cancel_button.pressed.emit()
	assert_false(view.picker.is_open())
	assert_eq(_controller.run.to_dict(), before)
	assert_eq(_controller.phase, RunController.Phase.CAMPFIRE)


func test_campfire_smith_is_disabled_when_nothing_can_be_upgraded() -> void:
	var run := Factory.run()
	var upgraded: Array[StringName] = []
	for id in run.deck:
		var up := _data.cards.upgraded(id)
		upgraded.append(up.id if up != null else id)
	run.deck = upgraded
	var scene := _open(RoomType.Kind.CAMPFIRE, run)
	assert_true(_button_with(scene.view, "Smith").disabled)


# ---------- ShopView ----------

func test_shop_buying_a_card_spends_gold_and_marks_it_sold() -> void:
	var run := Factory.run()
	run.gold = 999
	var scene := _open(RoomType.Kind.SHOP, run)
	var view := scene.view as ShopView
	var item := _controller.shop.cards[0]
	var cards := _find(view, CardUI)
	assert_eq(cards.size(), _controller.shop.cards.size())
	var deck := run.deck.size()
	(cards[0] as CardUI).clicked.emit((cards[0] as CardUI).view)
	assert_eq(run.gold, 999 - item.price)
	assert_eq(run.deck.size(), deck + 1)
	assert_true(item.sold)
	assert_true(_button_with(view, ShopView.SOLD_TEXT) != null)


func test_shop_unaffordable_items_are_disabled_and_a_click_is_rejected() -> void:
	var run := Factory.run()
	run.gold = 0
	var scene := _open(RoomType.Kind.SHOP, run)
	var view := scene.view as ShopView
	for node in _find(view, Button):
		var button := node as Button
		if button.text.ends_with(" gold") and not button.text.begins_with("Remove"):
			assert_true(button.disabled, button.text)
	var cards := _find(view, CardUI)
	var before := run.to_dict()
	(cards[0] as CardUI).clicked.emit((cards[0] as CardUI).view)
	assert_eq(view.message_label.text, RunRejectionText.text(Shop.REJECT_NOT_ENOUGH_GOLD))
	assert_eq(run.to_dict(), before)


func test_shop_buys_relics_and_potions_through_their_badges() -> void:
	var run := Factory.run()
	run.gold = 9999
	var scene := _open(RoomType.Kind.SHOP, run)
	var view := scene.view as ShopView
	var shop := _controller.shop
	var relics := run.relics.size()
	if not shop.relics.is_empty():
		(_find(view, RelicIconUI)[0] as RelicIconUI).pressed.emit()
		assert_eq(run.relics.size(), relics + 1)
		assert_true(shop.relics[0].sold)
	if not shop.potions.is_empty():
		(_find(view, PotionSlotUI)[0] as PotionSlotUI).pressed.emit()
		assert_eq(run.potions.size(), 1)
		assert_true(shop.potions[0].sold)


func test_shop_card_removal_goes_through_the_picker_once() -> void:
	var run := Factory.run()
	run.gold = 999
	var scene := _open(RoomType.Kind.SHOP, run)
	var view := scene.view as ShopView
	var price := _controller.removal_price()
	assert_eq(_button_with(view, "Remove").text, ShopView.REMOVE_TEXT % price)
	_button_with(view, "Remove").pressed.emit()
	var cards := _find(view.picker, CardUI)
	assert_eq(cards.size(), run.deck.size())
	var deck := run.deck.size()
	(cards[0] as CardUI).clicked.emit((cards[0] as CardUI).view)
	assert_eq(run.deck.size(), deck - 1)
	assert_eq(run.gold, 999 - price)
	assert_true(_button_with(view, ShopView.REMOVE_USED_TEXT).disabled)


func test_shop_leave_returns_to_the_map() -> void:
	var scene := _open(RoomType.Kind.SHOP)
	_button_with(scene.view, ShopView.LEAVE_TEXT).pressed.emit()
	assert_eq(_controller.phase, RunController.Phase.MAP)


# ---------- EventView ----------

func test_event_view_lists_choices_then_shows_the_result_and_continue() -> void:
	var scene := _open(RoomType.Kind.EVENT)
	var view := scene.view as EventView
	var event := _controller.event
	var buttons := _find(view, Button)
	assert_eq(buttons.size(), event.choices.size())
	for index in event.choices.size():
		assert_eq((buttons[index] as Button).text, event.choices[index].label)
		assert_eq(not (buttons[index] as Button).disabled, _controller.is_event_option_available(index))
	var safe := 0
	for index in event.choices.size():
		if event.choices[index].outcomes.is_empty():
			safe = index
	(buttons[safe] as Button).pressed.emit()
	assert_eq(_controller.event_result, event.choices[safe].result_text)
	var after := _find(view, Button)
	assert_eq(after.size(), 1)
	assert_eq((after[0] as Button).text, EventView.CONTINUE_TEXT)
	(after[0] as Button).pressed.emit()
	assert_eq(_controller.phase, RunController.Phase.MAP)


func test_campfire_smith_maps_the_picked_card_back_to_its_deck_position() -> void:
	var run := Factory.run()
	var first := _data.cards.upgraded(run.deck[0])
	assert_true(first != null)
	run.deck[0] = first.id  # thẻ đầu đã nâng cấp -> vị trí trong picker lệch 1 so với vị trí trong bộ bài
	var scene := _open(RoomType.Kind.CAMPFIRE, run)
	var view := scene.view as CampfireView
	var upgradable := _controller.upgradable_cards()
	assert_false(upgradable.has(0))
	_button_with(view, "Smith").pressed.emit()
	var cards := _find(view.picker, CardUI)
	var picked := upgradable[0]
	var before := run.deck[picked]
	(cards[0] as CardUI).clicked.emit((cards[0] as CardUI).view)
	assert_eq(run.deck[picked], _data.cards.upgraded(before).id)
	assert_eq(run.deck[0], first.id, "thẻ ở vị trí 0 không bị đụng tới")


func test_shop_item_is_enabled_when_gold_equals_the_price() -> void:
	var run := Factory.run()
	var scene := _open(RoomType.Kind.SHOP, run)
	var item := _controller.shop.cards[0]
	run.gold = item.price
	_controller.changed.emit()
	var view := scene.view as ShopView
	var buttons := _find(view, Button)
	assert_false((buttons[0] as Button).disabled, "đủ đúng giá thì mua được")
	run.gold = item.price - 1
	_controller.changed.emit()
	assert_true((_find(view, Button)[0] as Button).disabled)


func test_event_view_disables_a_choice_the_run_cannot_afford() -> void:
	var data := GameData.load_default()
	data.events = EventRegistry.new()
	var costly := EventChoice.create("Pay", "Paid.", [EventOutcome.create(EventOutcome.Kind.LOSE_GOLD, 40)] as Array[EventOutcome])
	var event := EventData.new()
	event.id = &"pricey"
	event.title = "Pricey"
	event.description = "Costs money."
	event.choices = [costly, EventChoice.create("Leave", "Bye.")] as Array[EventChoice]
	assert_true(data.events.register(event))
	var run := Factory.run()
	run.gold = 39
	_controller = Factory.controller_in(data, RoomType.Kind.EVENT, run)
	_scene = RunScene.new()
	assert_true(_scene.setup(_controller, _warrior, data))
	var buttons := _find(_scene.view, Button)
	assert_true((buttons[0] as Button).disabled)
	assert_false((buttons[1] as Button).disabled)
	run.gold = 40
	_controller.changed.emit()
	assert_false((_find(_scene.view, Button)[0] as Button).disabled)
