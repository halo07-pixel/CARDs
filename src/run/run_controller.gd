class_name RunController
extends RefCounted
## Cửa duy nhất để điều khiển một lượt chạy: đi trên bản đồ, vào phòng, kết thúc phòng. Thuần (không node/autoload):
## nhận một RunData được truyền vào và sửa trực tiếp trên đó. Hành động sai bị từ chối: trả false, phát action_rejected,
## KHÔNG đổi gì. Trận đấu chạy bên ngoài (mốc 4.3): ở pha COMBAT đọc `encounter` rồi báo kết quả bằng finish_combat().
## Thời điểm lưu an toàn (mốc 4.6): ở pha MAP, hoặc ngay khi vừa vào phòng (chưa hành động gì). Nạp lại giữa phòng thì
## quay về đầu phòng đó với đúng nội dung cũ.

signal phase_changed(phase: Phase)
signal changed  ## dữ liệu run hoặc phần thưởng vừa đổi
signal run_ended(victory: bool)
signal action_rejected(reason: StringName)

enum Phase { MAP, COMBAT, REWARD, CAMPFIRE, SHOP, EVENT, WON, LOST }

const ACT_STRIDE := 1000  ## chỉ số luồng RNG = act * ACT_STRIDE + id nút (id nút luôn < ACT_STRIDE)
const STREAM_ENCOUNTER := &"encounter"
const STREAM_REWARD := &"reward"
const STREAM_SHOP := &"shop"
const STREAM_EVENT := &"event"  ## chọn sự kiện
const STREAM_EVENT_ROLL := &"event_roll"  ## phần ngẫu nhiên khi áp hệ quả (tách riêng để không lệ thuộc việc chọn)

const REJECT_WRONG_PHASE := &"wrong_phase"
const REJECT_UNREACHABLE := &"unreachable_node"
const REJECT_INVALID_RESULT := &"invalid_result"
const REJECT_NOTHING_TO_TAKE := &"nothing_to_take"
const REJECT_INVALID_CHOICE := &"invalid_choice"
const REJECT_BELT_FULL := &"potion_belt_full"

var run: RunData
var map: RunMap
var phase: Phase = Phase.MAP
var encounter: EncounterData = null  ## chỉ khác null ở pha COMBAT
var reward: RunReward = null  ## chỉ khác null ở pha REWARD
var shop: ShopInventory = null  ## chỉ khác null ở pha SHOP
var event: EventData = null  ## chỉ khác null ở pha EVENT
var event_result: String = ""  ## văn bản kết quả sau khi chọn; rỗng = chưa chọn (được rời đi khi đã chọn)

var _data: GameData
var _config: RunConfig
var _map_config: MapConfig
var _rewards: RewardGenerator
var _shops: ShopGenerator
var _events: EventResolver


## Null (kèm log) nếu dữ liệu game/cấu hình thiếu hoặc `p_run` không khớp (id lạ, đường đi sai bản đồ).
## Run đang dở một phòng (room_cleared = false) được đưa lại vào đầu phòng đó.
static func create(p_run: RunData, data: GameData, config: RunConfig = null,
		map_config: MapConfig = null) -> RunController:
	var controller := RunController.new()
	controller._config = config if config != null else RunConfig.new()
	controller._map_config = map_config if map_config != null else MapConfig.new()
	var problems := _setup_problems(p_run, data, controller._config, controller._map_config)
	if not problems.is_empty():
		push_error("RunController.create: %s" % [problems])
		return null
	controller.run = p_run
	controller._data = data
	controller._rewards = RewardGenerator.new(data, controller._config)
	controller._shops = ShopGenerator.new(data, controller._config)
	controller._events = EventResolver.new(data, controller._config)
	controller.map = MapGenerator.generate(p_run.seed_value, p_run.act, controller._map_config)
	if not controller._is_path_valid():
		push_error("RunController.create: đường đi không khớp bản đồ")
		return null
	controller._resume()
	return controller


## Các nút có thể đi tới lúc này (rỗng nếu không ở pha MAP).
func available_nodes() -> Array[MapNode]:
	var nodes: Array[MapNode] = []
	if phase != Phase.MAP:
		return nodes
	return map.start_nodes() if run.path.is_empty() else map.next_nodes(run.current_node_id())


func current_node() -> MapNode:
	return map.get_node_by_id(run.current_node_id())


func is_over() -> bool:
	return phase == Phase.WON or phase == Phase.LOST


func enter_node(node_id: int) -> bool:
	if phase != Phase.MAP:
		return _reject(REJECT_WRONG_PHASE)
	if not available_nodes().any(func(node: MapNode) -> bool: return node.id == node_id):
		return _reject(REJECT_UNREACHABLE)
	run.path.append(node_id)
	run.room_cleared = false
	_open_room()
	changed.emit()
	return true


## Kết quả trận: máu còn lại và các potion còn lại (trận chỉ có thể tiêu potion, không thêm).
func finish_combat(victory: bool, hp_left: int, potions_left: Array[StringName]) -> bool:
	if phase != Phase.COMBAT:
		return _reject(REJECT_WRONG_PHASE)
	if hp_left < 0 or hp_left > run.max_hp or (victory and hp_left == 0) or not _is_subset(potions_left, run.potions):
		return _reject(REJECT_INVALID_RESULT)
	run.potions = potions_left.duplicate()
	run.hp = hp_left if victory else 0
	var fought := encounter.id
	encounter = null
	if not victory:
		_end(false)
		return true
	run.last_encounter = fought
	var kind := current_node().kind
	if kind == RoomType.Kind.BOSS and run.act >= _config.final_act:
		run.room_cleared = true
		_end(true)
		return true
	reward = _rewards.for_combat(run, kind, _room_rng(STREAM_REWARD))
	_set_phase(Phase.REWARD)
	changed.emit()
	return true


func take_gold() -> bool:
	if phase != Phase.REWARD:
		return _reject(REJECT_WRONG_PHASE)
	if reward.gold <= 0:
		return _reject(REJECT_NOTHING_TO_TAKE)
	run.change_gold(reward.gold)
	reward.gold = 0
	changed.emit()
	return true


func take_card(choice: int) -> bool:
	if phase != Phase.REWARD:
		return _reject(REJECT_WRONG_PHASE)
	if choice < 0 or choice >= reward.card_choices.size():
		return _reject(REJECT_INVALID_CHOICE)
	run.add_card(reward.card_choices[choice])
	reward.card_choices.clear()
	changed.emit()
	return true


func take_potion() -> bool:
	if phase != Phase.REWARD:
		return _reject(REJECT_WRONG_PHASE)
	if reward.potion_id.is_empty():
		return _reject(REJECT_NOTHING_TO_TAKE)
	if not run.add_potion(reward.potion_id):
		return _reject(REJECT_BELT_FULL)
	reward.potion_id = &""
	changed.emit()
	return true


func take_relic() -> bool:
	if phase != Phase.REWARD:
		return _reject(REJECT_WRONG_PHASE)
	if reward.relic_id.is_empty():
		return _reject(REJECT_NOTHING_TO_TAKE)
	_gain_relic(reward.relic_id)
	reward.relic_id = &""
	changed.emit()
	return true


## Vứt một potion để lấy chỗ (ngoài trận).
func discard_potion(index: int) -> bool:
	if phase == Phase.COMBAT or is_over():
		return _reject(REJECT_WRONG_PHASE)
	if not run.remove_potion_at(index):
		return _reject(REJECT_INVALID_CHOICE)
	changed.emit()
	return true


## Rời màn thưởng; món chưa nhận bị bỏ. Thắng boss của act chưa phải cuối thì sang act mới.
func finish_reward() -> bool:
	if phase != Phase.REWARD:
		return _reject(REJECT_WRONG_PHASE)
	reward = null
	if current_node().kind == RoomType.Kind.BOSS:
		_advance_act()
	_complete_room()
	return true


## Lửa trại: nghỉ.
func rest() -> bool:
	if phase != Phase.CAMPFIRE:
		return _reject(REJECT_WRONG_PHASE)
	run.change_hp(Campfire.rest_amount(run, _config))
	_complete_room()
	return true


## Lửa trại: nâng cấp thẻ ở vị trí `deck_index`.
func upgrade_card(deck_index: int) -> bool:
	if phase != Phase.CAMPFIRE:
		return _reject(REJECT_WRONG_PHASE)
	if not Campfire.upgrade(run, _data.cards, deck_index):
		return _reject(REJECT_INVALID_CHOICE)
	_complete_room()
	return true


## Số máu sẽ hồi nếu nghỉ ở lửa trại (để UI hiện trên nút).
func rest_amount() -> int:
	return Campfire.rest_amount(run, _config)


func upgradable_cards() -> Array[int]:
	return Campfire.upgradable_indices(run, _data.cards)


## Cửa hàng: mua món thứ `index` trong shop.cards / shop.relics / shop.potions.
func buy_card(index: int) -> bool:
	if phase != Phase.SHOP:
		return _reject(REJECT_WRONG_PHASE)
	return _apply_shop(Shop.buy_card(run, shop, index))


func buy_relic(index: int) -> bool:
	if phase != Phase.SHOP:
		return _reject(REJECT_WRONG_PHASE)
	var owned := run.relics.size()
	var accepted := _apply_shop(Shop.buy_relic(run, shop, index))
	if accepted:
		_apply_pickup_bonus(run.relics[owned])
	return accepted


func buy_potion(index: int) -> bool:
	if phase != Phase.SHOP:
		return _reject(REJECT_WRONG_PHASE)
	return _apply_shop(Shop.buy_potion(run, shop, index))


## Cửa hàng: trả tiền xóa thẻ ở vị trí `deck_index` (một lần mỗi lần ghé).
func remove_card(deck_index: int) -> bool:
	if phase != Phase.SHOP:
		return _reject(REJECT_WRONG_PHASE)
	return _apply_shop(Shop.remove_card(run, shop, _config, deck_index))


func removal_price() -> int:
	return Shop.removal_price(run, _config)


## Sự kiện: chọn lựa chọn thứ `index` trong event.choices (một lần). Áp hệ quả ngay; sau đó dùng leave_room().
func choose_event_option(index: int) -> bool:
	if phase != Phase.EVENT or not event_result.is_empty():
		return _reject(REJECT_WRONG_PHASE)
	if index < 0 or index >= event.choices.size():
		return _reject(REJECT_INVALID_CHOICE)
	var choice := event.choices[index]
	var reason := _events.unavailable_reason(run, choice)
	if not reason.is_empty():
		return _reject(reason)
	var relic_id := _events.apply(run, choice, _room_rng(STREAM_EVENT_ROLL))
	if not relic_id.is_empty():
		_apply_pickup_bonus(relic_id)
	run.mark_event_seen(event.id)
	event_result = choice.result_text
	changed.emit()
	return true


## Lựa chọn thứ `index` có chọn được lúc này không (UI dùng để làm mờ nút).
func is_event_option_available(index: int) -> bool:
	return phase == Phase.EVENT and event_result.is_empty() and index >= 0 and index < event.choices.size() \
			and _events.unavailable_reason(run, event.choices[index]).is_empty()


## Rời cửa hàng, hoặc rời sự kiện (chỉ sau khi đã chọn).
func leave_room() -> bool:
	if phase != Phase.SHOP and phase != Phase.EVENT:
		return _reject(REJECT_WRONG_PHASE)
	if phase == Phase.EVENT and event_result.is_empty():
		return _reject(REJECT_WRONG_PHASE)
	_complete_room()
	return true


## Nhận relic từ thưởng: thêm vào run rồi áp bonus "khi nhặt".
func _gain_relic(relic_id: StringName) -> void:
	if run.add_relic(relic_id):
		_apply_pickup_bonus(relic_id)


func _apply_pickup_bonus(relic_id: StringName) -> void:
	run.gain_max_hp(_data.relics.get_relic(relic_id).max_hp_bonus)


func _open_room() -> void:
	match current_node().kind:
		RoomType.Kind.MONSTER, RoomType.Kind.ELITE, RoomType.Kind.BOSS:
			var pool := EncounterPicker.pool_for(current_node().kind, current_node().floor_index, _config)
			encounter = EncounterPicker.pick(_data.encounters, pool, run.last_encounter, _room_rng(STREAM_ENCOUNTER))
			_set_phase(Phase.COMBAT)
		RoomType.Kind.TREASURE:
			reward = _rewards.for_treasure(run, _room_rng(STREAM_REWARD))
			_set_phase(Phase.REWARD)
		RoomType.Kind.CAMPFIRE:
			_set_phase(Phase.CAMPFIRE)
		RoomType.Kind.SHOP:
			shop = _shops.generate(run, _room_rng(STREAM_SHOP))
			_set_phase(Phase.SHOP)
		RoomType.Kind.EVENT:
			event = _pick_event()
			event_result = ""
			_set_phase(Phase.EVENT)


## Đưa controller về đúng pha ứng với RunData vừa nhận.
func _resume() -> void:
	if run.hp <= 0:
		phase = Phase.LOST
	elif not run.room_cleared:
		_open_room()
	elif not run.path.is_empty() and current_node().kind == RoomType.Kind.BOSS:
		phase = Phase.WON


func _complete_room() -> void:
	run.room_cleared = true
	shop = null
	event = null
	event_result = ""
	_set_phase(Phase.MAP)
	changed.emit()


## Bốc sự kiện chưa gặp (hết thì bốc lại từ tất cả). Không sửa run: nạp lại giữa phòng ra đúng sự kiện cũ.
func _pick_event() -> EventData:
	var ids := _data.events.sorted_ids()
	var fresh := ids.filter(func(id: StringName) -> bool: return not run.seen_events.has(id))
	var pool: Array = fresh if not fresh.is_empty() else ids
	var rng := _room_rng(STREAM_EVENT)
	return _data.events.get_event(pool[rng.randi_range(0, pool.size() - 1)])


func _advance_act() -> void:
	run.act += 1
	run.path.clear()
	map = MapGenerator.generate(run.seed_value, run.act, _map_config)


func _end(victory: bool) -> void:
	_set_phase(Phase.WON if victory else Phase.LOST)
	changed.emit()
	run_ended.emit(victory)


func _room_rng(stream: StringName) -> RandomNumberGenerator:
	return RunRng.make(run.seed_value, stream, run.act * ACT_STRIDE + run.current_node_id())


func _set_phase(next: Phase) -> void:
	phase = next
	phase_changed.emit(next)


## `reason` rỗng = giao dịch đã thực hiện.
func _apply_shop(reason: StringName) -> bool:
	if not reason.is_empty():
		return _reject(reason)
	changed.emit()
	return true


func _reject(reason: StringName) -> bool:
	action_rejected.emit(reason)
	return false


func _is_path_valid() -> bool:
	var allowed := map.start_nodes()
	for node_id in run.path:
		if not allowed.any(func(node: MapNode) -> bool: return node.id == node_id):
			return false
		allowed = map.next_nodes(node_id)
	return true


## Mọi phần tử của `part` (kể cả số bản trùng) đều có trong `whole`.
static func _is_subset(part: Array[StringName], whole: Array[StringName]) -> bool:
	return part.all(func(id: StringName) -> bool: return part.count(id) <= whole.count(id))


static func _setup_problems(p_run: RunData, data: GameData, config: RunConfig,
		map_config: MapConfig) -> Array[String]:
	var problems: Array[String] = []
	if p_run == null:
		problems.append("thiếu RunData")
	if data == null or not data.is_complete():
		problems.append("thiếu GameData hoặc có registry rỗng")
	problems.append_array(config.validate())
	problems.append_array(map_config.validate())
	if map_config.floors * map_config.columns + map_config.columns > ACT_STRIDE:
		problems.append("bản đồ quá lớn cho chỉ số luồng RNG")
	if not problems.is_empty():
		return problems
	problems.append_array(data.encounters.link_errors(data.enemies))
	for pool: int in EncounterData.Pool.values():
		if data.encounters.in_pool(pool).is_empty():
			problems.append("không có nhóm quái cho pool %s" % EncounterData.Pool.keys()[pool])
	if not data.cards.missing_ids(p_run.deck).is_empty():
		problems.append("bộ bài có thẻ không tồn tại")
	if not data.relics.missing_ids(p_run.relics).is_empty():
		problems.append("có relic không tồn tại")
	if not data.potions.missing_ids(p_run.potions).is_empty():
		problems.append("có potion không tồn tại")
	return problems
