extends SceneTree
## Chụp màn lượt chạy (mốc 4.5): bản đồ đầu run, bản đồ sau vài phòng, trận trong run, màn kết thúc.
##   xvfb-run -a godot --path . -s res://tools/capture_run.gd --resolution 1920x1080 -- --out=/tmp/run
## Ra các ảnh <out>_1_map.png ... Đi qua tín hiệu như người chơi (sandbox không có chuột thật).

const SEED := 11


func _initialize() -> void:
	var data := GameData.load_default()
	var warrior := load("res://data/characters/warrior.tres") as CharacterData
	var run := RunData.create(warrior, SEED)
	var controller := RunController.create(run, data)
	var scene := RunScene.new()
	root.add_child(scene)
	scene.setup(controller, warrior, data)
	await _snap("1_map")
	var step := 0
	while step < 4:  # đi 4 phòng: trận thì báo thắng, phòng khác thì bỏ qua bằng nút giữ chỗ
		controller.enter_node(controller.available_nodes()[0].id)
		if controller.phase == RunController.Phase.COMBAT:
			await _snap("2_battle" if step == 0 else "")
			controller.finish_combat(true, controller.run.hp, controller.run.potions.duplicate())
			await process_frame
		if controller.phase != RunController.Phase.MAP:
			await _snap("3_placeholder" if step == 0 else "")
		while controller.phase != RunController.Phase.MAP:
			scene._skip_room()
			await process_frame
		step += 1
	await _snap("4_map_progress")
	while controller.phase != RunController.Phase.LOST:  # tới trận kế tiếp rồi thua
		controller.enter_node(controller.available_nodes()[0].id)
		if controller.phase == RunController.Phase.COMBAT:
			controller.finish_combat(false, 0, controller.run.potions.duplicate())
		else:
			while controller.phase != RunController.Phase.MAP:
				scene._skip_room()
				await process_frame
	await _snap("5_end")
	scene.teardown()
	scene.free()
	quit()


func _snap(name: String) -> void:
	await process_frame
	await process_frame
	if name.is_empty():
		return
	var out := "/tmp/run"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
	root.get_viewport().get_texture().get_image().save_png("%s_%s.png" % [out, name])
