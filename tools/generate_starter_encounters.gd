extends SceneTree
## Sinh các nhóm quái Act 1. Chạy: godot --headless --path . -s res://tools/generate_starter_encounters.gd
## KHÔNG ghi đè file đã có. Nhóm ELITE/BOSS là TẠM (ghép quái thường) cho tới mốc 4.4.

const OUT_DIR := "res://data/encounters"

const ENCOUNTERS := [
	["easy_slime", EncounterData.Pool.EASY, [&"slime"]],
	["easy_goblin", EncounterData.Pool.EASY, [&"goblin"]],
	["easy_toxic_slug", EncounterData.Pool.EASY, [&"toxic_slug"]],
	["easy_spiker", EncounterData.Pool.EASY, [&"spiker"]],
	["normal_acolyte", EncounterData.Pool.NORMAL, [&"acolyte"]],
	["normal_slime_pair", EncounterData.Pool.NORMAL, [&"slime", &"slime"]],
	["normal_goblin_slime", EncounterData.Pool.NORMAL, [&"goblin", &"slime"]],
	["normal_spiker_slug", EncounterData.Pool.NORMAL, [&"spiker", &"toxic_slug"]],
	["elite_placeholder_cult", EncounterData.Pool.ELITE, [&"acolyte", &"spiker"]],
	["elite_placeholder_raiders", EncounterData.Pool.ELITE, [&"goblin", &"goblin", &"toxic_slug"]],
	["boss_placeholder_trio", EncounterData.Pool.BOSS, [&"slime", &"goblin", &"acolyte"]],
]


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	var failed := false
	for entry: Array in ENCOUNTERS:
		failed = not _save(entry[0], entry[1], entry[2]) or failed
	quit(1 if failed else 0)


func _save(id: String, pool: EncounterData.Pool, enemy_ids: Array) -> bool:
	var path := "%s/%s.tres" % [OUT_DIR, id]
	if FileAccess.file_exists(path):
		print("đã có, bỏ qua %s" % id)
		return true
	var data := EncounterData.new()
	data.id = StringName(id)
	data.pool = pool
	var typed: Array[StringName] = []
	typed.assign(enemy_ids)
	data.enemy_ids = typed
	var errors := data.validate()
	if not errors.is_empty():
		printerr("%s không hợp lệ: %s" % [id, errors])
		return false
	var err := ResourceSaver.save(data, path)
	print("đã tạo %s" % id if err == OK else "LỖI lưu %s (%d)" % [id, err])
	return err == OK
