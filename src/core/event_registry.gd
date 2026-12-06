class_name EventRegistry
extends ResourceRegistry
## Tra cứu EventData theo id.


static func load_from_dir(dir_path: String) -> EventRegistry:
	var registry := EventRegistry.new()
	registry._load_dir(dir_path)
	return registry


func get_event(event_id: StringName) -> EventData:
	return _find(event_id) as EventData


## Mọi id sắp theo thứ tự chữ (ổn định để bốc ngẫu nhiên tái lập được).
func sorted_ids() -> Array[StringName]:
	var ids := all_ids()
	ids.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	return ids


func _id_of(resource: Resource) -> StringName:
	return (resource as EventData).id


func _validate(resource: Resource) -> Array[String]:
	var data := resource as EventData
	if data == null:
		var wrong_type: Array[String] = ["không phải EventData"]
		return wrong_type
	return data.validate()
