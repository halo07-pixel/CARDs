extends "res://tests/test_case.gd"
## Dữ liệu sự kiện: hợp lệ, registry, và 4 sự kiện Act 1 đi kèm game.

const K := EventOutcome.Kind

var _data := GameData.load_default()


func _event(choices: Array[EventChoice]) -> EventData:
	var data := EventData.new()
	data.id = &"test_event"
	data.title = "Title"
	data.description = "Description"
	data.choices = choices
	return data


func _safe() -> EventChoice:
	return EventChoice.create("Leave", "You leave.")


func _typed(outcomes: Array) -> Array[EventOutcome]:
	var typed: Array[EventOutcome] = []
	typed.assign(outcomes)
	return typed


func test_a_well_formed_event_is_valid() -> void:
	var gold := EventChoice.create("Take", "Done.", _typed([EventOutcome.create(K.GAIN_GOLD, 5)]))
	assert_eq(_event([gold, _safe()]).validate(), [] as Array[String])


func test_an_event_without_a_safe_choice_is_invalid() -> void:
	var gold := EventChoice.create("Take", "Done.", _typed([EventOutcome.create(K.GAIN_GOLD, 5)]))
	assert_false(_event([gold]).validate().is_empty(), "người chơi không được bị kẹt")


func test_event_shape_errors_are_reported() -> void:
	var no_choices: Array[EventChoice] = []
	assert_false(_event(no_choices).validate().is_empty())
	var too_many: Array[EventChoice] = []
	for i in EventData.MAX_CHOICES + 1:
		too_many.append(_safe())
	assert_false(_event(too_many).validate().is_empty())
	var untitled := _event([_safe()])
	untitled.title = " "
	assert_false(untitled.validate().is_empty())
	untitled.title = "T"
	untitled.id = &""
	assert_false(untitled.validate().is_empty())
	assert_false(_event([EventChoice.create("", "x")]).validate().is_empty(), "label trống")
	assert_false(_event([EventChoice.create("x", "")]).validate().is_empty(), "result_text trống")


func test_outcome_amounts_are_validated() -> void:
	assert_false(EventOutcome.create(K.GAIN_GOLD, 0).validate().is_empty())
	assert_false(EventOutcome.create(K.LOSE_HP, -3).validate().is_empty())
	assert_false(EventOutcome.create(K.HEAL_PERCENT, 101).validate().is_empty())
	assert_true(EventOutcome.create(K.HEAL_PERCENT, 100).validate().is_empty())
	for kind: int in EventOutcome.NO_AMOUNT_KINDS:
		assert_true(EventOutcome.create(kind).validate().is_empty())


func test_registry_rejects_duplicates_invalid_and_wrong_type() -> void:
	var registry := EventRegistry.new()
	assert_true(registry.register(_event([_safe()])))
	assert_false(registry.register(_event([_safe()])), "trùng id")
	assert_false(registry.register(_event([])), "không hợp lệ")
	assert_false(registry.register(EncounterData.new()), "sai kiểu")
	assert_false(registry.register(null))
	assert_eq(registry.size(), 1)


func test_shipped_events_are_valid_and_each_has_a_safe_leave() -> void:
	assert_eq(_data.events.size(), 4)
	for id in [&"old_shrine", &"hermits_whetstone", &"murky_spring", &"lost_caravan"]:
		assert_true(_data.events.has_id(id), String(id))
		var event := _data.events.get_event(id)
		assert_eq(event.validate(), [] as Array[String], String(id))
		assert_true(event.choices.any(func(choice: EventChoice) -> bool: return choice.outcomes.is_empty()))


func test_sorted_ids_are_stable_and_ordered() -> void:
	var ids := _data.events.sorted_ids()
	assert_eq(ids.size(), 4)
	for i in range(1, ids.size()):
		assert_true(String(ids[i - 1]) < String(ids[i]))
