class_name EncounterPicker
extends RefCounted
## Chọn nhóm quái cho một phòng chiến đấu.


## Độ khó theo loại phòng và tầng: elite/boss riêng; quái thường ở `easy_floors` tầng đầu là EASY, sau đó NORMAL.
static func pool_for(kind: RoomType.Kind, floor_index: int, config: RunConfig) -> EncounterData.Pool:
	match kind:
		RoomType.Kind.ELITE:
			return EncounterData.Pool.ELITE
		RoomType.Kind.BOSS:
			return EncounterData.Pool.BOSS
		_:
			return EncounterData.Pool.EASY if floor_index < config.easy_floors else EncounterData.Pool.NORMAL


## Bốc trong pool, tránh lặp `previous_id` nếu còn lựa chọn khác. Null nếu pool rỗng.
static func pick(registry: EncounterRegistry, pool: EncounterData.Pool, previous_id: StringName,
		rng: RandomNumberGenerator) -> EncounterData:
	var options := registry.in_pool(pool)
	if options.size() > 1:
		options = options.filter(func(e: EncounterData) -> bool: return e.id != previous_id)
	if options.is_empty():
		return null
	return options[rng.randi_range(0, options.size() - 1)]
