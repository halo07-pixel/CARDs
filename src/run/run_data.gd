class_name RunData
extends RefCounted
## Dữ liệu của một lượt chạy (thuần: chỉ giữ id, không giữ Resource/node). Mọi thay đổi đi qua hàm có kiểm tra và trả
## false nếu bị từ chối (không đổi gì). Không lưu trạng thái RNG: mọi thứ ngẫu nhiên suy ra từ seed + act + nút (RunRng).

const SAVE_KEYS := [
	"character_id", "seed_value", "act", "max_hp", "hp", "gold", "deck", "relics", "potions", "potion_slots",
	"path", "room_cleared", "card_removals", "last_encounter", "seen_events",
]
const INT_KEYS := ["act", "max_hp", "hp", "gold", "potion_slots", "card_removals"]
const ID_ARRAY_KEYS := ["deck", "relics", "potions", "seen_events"]

var character_id: StringName = &""
var seed_value: int = 0
var act: int = 1
var max_hp: int = 0
var hp: int = 0
var gold: int = 0
var deck: Array[StringName] = []
var relics: Array[StringName] = []
var potions: Array[StringName] = []  ## chỉ các ô có potion, theo thứ tự ô
var potion_slots: int = PotionBelt.DEFAULT_SLOTS
var path: Array[int] = []  ## id các nút đã vào trong act hiện tại; nút cuối là phòng hiện tại
var room_cleared: bool = true  ## false = đang ở trong phòng path.back() (nạp lại thì quay về đầu phòng đó)
var card_removals: int = 0  ## số lần đã trả tiền xóa thẻ (cửa hàng tăng giá theo số này)
var last_encounter: StringName = &""  ## nhóm quái vừa đánh xong, để không lặp ngay
var seen_events: Array[StringName] = []  ## sự kiện đã gặp trong run (không lặp lại cho tới khi gặp hết)


## Lượt chạy mới theo nhân vật. Null (kèm log) nếu nhân vật null/không hợp lệ.
static func create(character: CharacterData, p_seed: int) -> RunData:
	if character == null or not character.validate().is_empty():
		push_error("RunData.create: nhân vật null hoặc không hợp lệ")
		return null
	var run := RunData.new()
	run.character_id = character.id
	run.seed_value = p_seed
	run.max_hp = character.max_hp
	run.hp = character.max_hp
	run.gold = character.starting_gold
	run.deck = character.starting_deck.duplicate()
	run.relics = character.starting_relics.duplicate()
	return run


func change_hp(delta: int) -> void:
	hp = clampi(hp + delta, 0, max_hp)


## Tăng máu tối đa vĩnh viễn; máu hiện tại tăng bằng đúng lượng đó. Từ chối số không dương.
func gain_max_hp(amount: int) -> bool:
	if amount <= 0:
		return false
	max_hp += amount
	hp += amount
	return true


func change_gold(delta: int) -> bool:
	if gold + delta < 0:
		return false
	gold += delta
	return true


func add_card(card_id: StringName) -> bool:
	if card_id.is_empty():
		return false
	deck.append(card_id)
	return true


## Bỏ thẻ ở vị trí `index`. Bộ bài không bao giờ được rỗng.
func remove_card_at(index: int) -> bool:
	if index < 0 or index >= deck.size() or deck.size() <= 1:
		return false
	deck.remove_at(index)
	return true


func replace_card_at(index: int, card_id: StringName) -> bool:
	if index < 0 or index >= deck.size() or card_id.is_empty():
		return false
	deck[index] = card_id
	return true


## Ghi nhận đã gặp sự kiện `event_id` (mỗi id một lần). Từ chối id rỗng.
func mark_event_seen(event_id: StringName) -> bool:
	if event_id.is_empty():
		return false
	if not seen_events.has(event_id):
		seen_events.append(event_id)
	return true


func add_relic(relic_id: StringName) -> bool:
	if relic_id.is_empty() or relics.has(relic_id):
		return false
	relics.append(relic_id)
	return true


func has_free_potion_slot() -> bool:
	return potions.size() < potion_slots


func add_potion(potion_id: StringName) -> bool:
	if potion_id.is_empty() or not has_free_potion_slot():
		return false
	potions.append(potion_id)
	return true


func remove_potion_at(index: int) -> bool:
	if index < 0 or index >= potions.size():
		return false
	potions.remove_at(index)
	return true


## Chỉ số tầng của phòng hiện tại (-1 = chưa vào phòng nào trong act này).
func floor_index() -> int:
	return path.size() - 1


func current_node_id() -> int:
	return -1 if path.is_empty() else path.back()


func to_dict() -> Dictionary:
	return {
		"character_id": String(character_id),
		"seed_value": str(seed_value),  # chuỗi: JSON float làm mất độ chính xác int64
		"act": act,
		"max_hp": max_hp,
		"hp": hp,
		"gold": gold,
		"deck": _to_strings(deck),
		"relics": _to_strings(relics),
		"potions": _to_strings(potions),
		"potion_slots": potion_slots,
		"path": path.duplicate(),
		"room_cleared": room_cleared,
		"card_removals": card_removals,
		"last_encounter": String(last_encounter),
		"seen_events": _to_strings(seen_events),
	}


## Kiểm tra TOÀN BỘ dữ liệu trước rồi mới dựng. Null (kèm cảnh báo) nếu không hợp lệ.
## Việc id có tồn tại trong registry và đường đi khớp bản đồ do RunController kiểm (cần dữ liệu game).
static func from_dict(data: Dictionary) -> RunData:
	if not _is_valid_save(data):
		push_warning("RunData: dữ liệu save không hợp lệ")
		return null
	var run := RunData.new()
	run.character_id = StringName(data["character_id"])
	run.seed_value = String(data["seed_value"]).to_int()
	run.act = int(data["act"])
	run.max_hp = int(data["max_hp"])
	run.hp = int(data["hp"])
	run.gold = int(data["gold"])
	run.deck = _to_ids(data["deck"])
	run.relics = _to_ids(data["relics"])
	run.potions = _to_ids(data["potions"])
	run.potion_slots = int(data["potion_slots"])
	for node_id: Variant in data["path"]:
		run.path.append(int(node_id))
	run.room_cleared = data["room_cleared"]
	run.card_removals = int(data["card_removals"])
	run.last_encounter = StringName(data["last_encounter"])
	run.seen_events = _to_ids(data["seen_events"])
	return run


static func _is_valid_save(data: Dictionary) -> bool:
	for key: String in SAVE_KEYS:
		if not data.has(key):
			return false
	for key: String in INT_KEYS:
		if not _is_number(data[key]):
			return false
	for key: String in ID_ARRAY_KEYS:
		if typeof(data[key]) != TYPE_ARRAY:
			return false
		for item: Variant in data[key]:
			if typeof(item) not in [TYPE_STRING, TYPE_STRING_NAME] or String(item).is_empty():
				return false
	if typeof(data["path"]) != TYPE_ARRAY or not (data["path"] as Array).all(_is_number):
		return false
	for key: String in ["character_id", "last_encounter", "seed_value"]:
		if typeof(data[key]) not in [TYPE_STRING, TYPE_STRING_NAME]:
			return false
	if String(data["character_id"]).is_empty() or not String(data["seed_value"]).is_valid_int():
		return false
	if typeof(data["room_cleared"]) != TYPE_BOOL:
		return false
	return _are_ranges_valid(data)


static func _are_ranges_valid(data: Dictionary) -> bool:
	var saved_max_hp := int(data["max_hp"])
	var saved_hp := int(data["hp"])
	var slots := int(data["potion_slots"])
	return int(data["act"]) >= 1 and saved_max_hp > 0 and saved_hp >= 0 and saved_hp <= saved_max_hp \
			and int(data["gold"]) >= 0 and int(data["card_removals"]) >= 0 and slots >= 1 \
			and (data["potions"] as Array).size() <= slots and not (data["deck"] as Array).is_empty() \
			and (data["room_cleared"] or not (data["path"] as Array).is_empty())


static func _is_number(value: Variant) -> bool:
	return typeof(value) in [TYPE_INT, TYPE_FLOAT]


static func _to_strings(ids: Array[StringName]) -> Array:
	return ids.map(func(id: StringName) -> String: return String(id))


static func _to_ids(source: Array) -> Array[StringName]:
	var result: Array[StringName] = []
	for item: Variant in source:
		result.append(StringName(item))
	return result
