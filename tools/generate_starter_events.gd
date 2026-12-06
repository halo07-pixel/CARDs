extends SceneTree
## Sinh các sự kiện Act 1. Chạy: godot --headless --path . -s res://tools/generate_starter_events.gd
## KHÔNG ghi đè file đã có. Nội dung hiển thị bằng tiếng Anh. Mỗi sự kiện có một lựa chọn rời đi an toàn (ở cuối).

const OUT_DIR := "res://data/events"
const K := EventOutcome.Kind


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	var ok := true
	for event in [_old_shrine(), _whetstone(), _murky_spring(), _lost_caravan()]:
		ok = _save(event) and ok
	quit(0 if ok else 1)


func _old_shrine() -> EventData:
	return _event(&"old_shrine", "Old Shrine",
			"A moss-covered shrine hums softly. A bowl on the altar waits for an offering of blood.", [
		EventChoice.create("Offer blood (lose 8 HP, +7 max HP)", "The shrine drinks deep. You feel hardier.",
				[EventOutcome.create(K.LOSE_HP, 8), EventOutcome.create(K.GAIN_MAX_HP, 7)]),
		EventChoice.create("Leave", "You bow your head and walk on."),
	])


func _whetstone() -> EventData:
	return _event(&"hermits_whetstone", "Hermit's Whetstone",
			"A hermit sharpens a blade by his fire. \"I can hone one of your cards, or buy the spare edge off you.\"", [
		EventChoice.create("Hone a random card", "He works in silence. One of your cards comes back keener.",
				[EventOutcome.create(K.UPGRADE_RANDOM_CARD)]),
		EventChoice.create("Sell him a spare edge (+60 gold)", "He counts out the coins without looking up.",
				[EventOutcome.create(K.GAIN_GOLD, 60)]),
		EventChoice.create("Leave", "The hermit shrugs and returns to his work."),
	])


func _murky_spring() -> EventData:
	return _event(&"murky_spring", "Murky Spring",
			"Cloudy water bubbles from a crack in the stone. Something glints at the bottom.", [
		EventChoice.create("Drink (heal 25% max HP)", "Bitter, but it works. Your wounds close.",
				[EventOutcome.create(K.HEAL_PERCENT, 25)]),
		EventChoice.create("Pay 40 gold to dredge the bottom", "Your coins sink... and you pull up something old.",
				[EventOutcome.create(K.LOSE_GOLD, 40), EventOutcome.create(K.GAIN_RELIC)]),
		EventChoice.create("Leave", "You decide not to risk it."),
	])


func _lost_caravan() -> EventData:
	return _event(&"lost_caravan", "Lost Caravan",
			"An overturned wagon blocks the path. Crates are strewn about, and something rustles inside.", [
		EventChoice.create("Pry the crates (+90 gold, lose 10 HP)", "Splinters and a nasty bite, but the crates were full.",
				[EventOutcome.create(K.GAIN_GOLD, 90), EventOutcome.create(K.LOSE_HP, 10)]),
		EventChoice.create("Trade with the survivor (30 gold for a potion)", "The survivor hands over a dusty flask.",
				[EventOutcome.create(K.LOSE_GOLD, 30), EventOutcome.create(K.GAIN_POTION)]),
		EventChoice.create("Leave", "You step around the wreck."),
	])


func _event(id: StringName, title: String, description: String, choices: Array[EventChoice]) -> EventData:
	var data := EventData.new()
	data.id = id
	data.title = title
	data.description = description
	data.choices = choices
	return data


func _save(data: EventData) -> bool:
	var path := "%s/%s.tres" % [OUT_DIR, data.id]
	if FileAccess.file_exists(path):
		print("đã có, bỏ qua %s" % data.id)
		return true
	var errors := data.validate()
	if not errors.is_empty():
		printerr("%s không hợp lệ: %s" % [data.id, errors])
		return false
	var err := ResourceSaver.save(data, path)
	print("đã tạo %s" % data.id if err == OK else "LỖI lưu %s (%d)" % [data.id, err])
	return err == OK
