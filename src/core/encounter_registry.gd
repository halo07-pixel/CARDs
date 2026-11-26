class_name EncounterRegistry
extends ResourceRegistry
## Tra cứu EncounterData theo id hoặc theo nhóm độ khó.


static func load_from_dir(dir_path: String) -> EncounterRegistry:
	var registry := EncounterRegistry.new()
	registry._load_dir(dir_path)
	return registry


func get_encounter(encounter_id: StringName) -> EncounterData:
	return _find(encounter_id) as EncounterData


## Mọi nhóm quái thuộc `pool`, sắp theo id (thứ tự ổn định để bốc ngẫu nhiên tái lập được).
func in_pool(pool: EncounterData.Pool) -> Array[EncounterData]:
	var ids := all_ids()
	ids.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	var found: Array[EncounterData] = []
	for id in ids:
		if get_encounter(id).pool == pool:
			found.append(get_encounter(id))
	return found


## Lỗi liên kết: nhóm quái trỏ tới quái không tồn tại.
func link_errors(enemies: EnemyRegistry) -> Array[String]:
	var errors: Array[String] = []
	for encounter: EncounterData in _by_id.values():
		for enemy_id in encounter.enemy_ids:
			if not enemies.has_enemy(enemy_id):
				errors.append("%s -> quái '%s' không tồn tại" % [encounter.id, enemy_id])
	return errors


func _id_of(resource: Resource) -> StringName:
	return (resource as EncounterData).id


func _validate(resource: Resource) -> Array[String]:
	var data := resource as EncounterData
	if data == null:
		var wrong_type: Array[String] = ["không phải EncounterData"]
		return wrong_type
	return data.validate()
