extends "res://tests/test_case.gd"
## RunAutosave: lưu đúng ở các điểm an toàn (bản đồ, vừa vào phòng), không lưu chỗ khác, và bản lưu nạp lại luôn dùng được.

const Factory := preload("res://tests/run_factory.gd")
const Fuzz := preload("res://tests/test_run_fuzz.gd")
const STEP_LIMIT := 400

var _data := GameData.load_default()
var _snapshots: Array[String] = []
var _phases: Array[int] = []
var _controller: RunController = null
var _keep: RunAutosave = null  ## RunAutosave phải được giữ sống (RefCounted) trong lúc chơi


func after_each() -> void:
	if _keep != null:
		_keep.detach()
	_keep = null  # cắt vòng: test -> autosave -> lambda lưu -> test
	_controller = null


func _saver() -> Callable:
	return func() -> bool:
		_snapshots.append(JSON.stringify(_controller.run.to_dict()))
		_phases.append(_controller.phase)
		return true


func _start(save_now: bool = true, seed_value: int = 1) -> RunAutosave:
	_snapshots.clear()
	_phases.clear()
	_controller = RunController.create(Factory.run(seed_value), _data)
	_keep = RunAutosave.attach(_controller, _saver(), save_now)
	return _keep


func _resume(snapshot: String) -> RunController:
	var run := RunData.from_dict(JSON.parse_string(snapshot))
	return RunController.create(run, _data) if run != null else null


func test_a_new_run_is_saved_at_once_but_a_resumed_one_is_not() -> void:
	var fresh := _start(true)
	assert_eq(fresh.saves, 1)
	assert_eq(_snapshots.size(), 1)
	var resumed := _start(false)
	assert_eq(resumed.saves, 0)
	assert_true(_snapshots.is_empty())


func test_entering_a_room_saves_the_entrance_and_leaving_it_saves_the_map() -> void:
	var autosave := _start()
	_controller.enter_node(_controller.available_nodes()[0].id)
	assert_eq(autosave.saves, 2)
	var entrance := RunData.from_dict(JSON.parse_string(_snapshots[1]))
	assert_false(entrance.room_cleared, "đầu phòng: chưa xong phòng")
	assert_eq(entrance.path.size(), 1)
	_controller.finish_combat(true, _controller.run.hp, _controller.run.potions.duplicate())
	assert_eq(autosave.saves, 2, "hết trận sang màn thưởng thì chưa lưu")
	_controller.take_gold()
	assert_eq(autosave.saves, 2, "nhận thưởng giữa phòng không lưu")
	_controller.finish_reward()
	assert_eq(autosave.saves, 3)
	assert_eq(_phases.back(), RunController.Phase.MAP)
	assert_true(RunData.from_dict(JSON.parse_string(_snapshots.back())).room_cleared)


func test_actions_inside_a_shop_do_not_save() -> void:
	var run := Factory.run()
	run.gold = 999
	_snapshots.clear()
	_controller = Factory.controller_in(_data, RoomType.Kind.SHOP, run)
	var autosave := RunAutosave.attach(_controller, _saver(), true)
	assert_eq(autosave.saves, 0, "đang ở phòng chứ không ở bản đồ")
	_controller.buy_card(0)
	_controller.remove_card(0)
	assert_eq(autosave.saves, 0)
	_controller.leave_room()
	assert_eq(autosave.saves, 1)


func test_finishing_the_run_does_not_save() -> void:
	var autosave := _start()
	_controller.enter_node(_controller.available_nodes()[0].id)
	var saves := autosave.saves
	_controller.finish_combat(false, 0, _controller.run.potions.duplicate())
	assert_eq(_controller.phase, RunController.Phase.LOST)
	assert_eq(autosave.saves, saves)


func test_detach_stops_saving_and_is_idempotent() -> void:
	var autosave := _start()
	autosave.detach()
	autosave.detach()
	_controller.enter_node(_controller.available_nodes()[0].id)
	assert_eq(autosave.saves, 1)
	assert_true(_controller.phase_changed.get_connections().is_empty())


func test_a_failing_saver_is_counted_not_hidden() -> void:
	_controller = RunController.create(Factory.run(), _data)
	var autosave := RunAutosave.attach(_controller, func() -> bool: return false, true)
	assert_eq(autosave.saves, 0)
	assert_eq(autosave.failures, 1)
	_controller.enter_node(_controller.available_nodes()[0].id)
	assert_eq(autosave.failures, 2)


## Chơi ngẫu nhiên có RunAutosave: mỗi bản lưu phải nạp lại được, đúng pha, và (trừ bản đồ) là đầu phòng.
func test_every_snapshot_resumes_into_the_phase_it_was_saved_in() -> void:
	var fuzz := Fuzz.new()
	for seed_value in range(1, 31):
		var autosave := _start(true, seed_value)
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_value * 17 + 3
		var steps := 0
		while not _controller.is_over() and steps < STEP_LIMIT:
			steps += 1
			assert_true(fuzz._step(_controller, rng), "seed %d bước %d" % [seed_value, steps])
		assert_true(_controller.is_over(), "seed %d" % seed_value)
		assert_eq(autosave.failures, 0)
		assert_true(autosave.saves > 2)
		for index in _snapshots.size():
			var resumed := _resume(_snapshots[index])
			assert_true(resumed != null, "seed %d bản lưu %d nạp được" % [seed_value, index])
			assert_eq(resumed.phase, _phases[index], "seed %d bản lưu %d đúng pha" % [seed_value, index])
			assert_eq(resumed.run.room_cleared, _phases[index] == RunController.Phase.MAP)
		autosave.detach()


## Thoát giữa phòng rồi nạp bản lưu mới nhất: ra đúng nội dung phòng đã thấy lúc bước vào.
func test_quitting_inside_a_room_returns_to_the_same_room() -> void:
	var fuzz := Fuzz.new()
	var crashes := 0
	for seed_value in range(1, 41):
		_start(true, seed_value)
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_value * 29 + 1
		var seen := ""
		var entry_phase := RunController.Phase.MAP
		var steps := 0
		while not _controller.is_over() and steps < STEP_LIMIT:
			steps += 1
			var before := _controller.phase
			assert_true(fuzz._step(_controller, rng))
			if before == RunController.Phase.MAP and _controller.phase != RunController.Phase.MAP:
				seen = _room_signature(_controller)  # nội dung lúc vừa bước vào
				entry_phase = _controller.phase
			elif _controller.phase not in [RunController.Phase.MAP, RunController.Phase.WON, RunController.Phase.LOST] \
					and rng.randf() < 0.5:
				var resumed := _resume(_snapshots.back())  # "thoát game" rồi mở lại
				assert_true(resumed != null)
				assert_eq(resumed.phase, entry_phase, "seed %d: quay về đầu phòng" % seed_value)
				assert_eq(_room_signature(resumed), seen, "seed %d: phòng đổi nội dung sau khi nạp" % seed_value)
				crashes += 1
	assert_true(crashes > 100, "phải thử nhiều lần thoát giữa phòng (%d)" % crashes)


func _room_signature(c: RunController) -> String:
	match c.phase:
		RunController.Phase.COMBAT:
			return "combat:%s" % c.encounter.id
		RunController.Phase.REWARD:
			return "reward:%s" % JSON.stringify([c.reward.gold, c.reward.card_choices, c.reward.potion_id, c.reward.relic_id])
		RunController.Phase.SHOP:
			var prices: Array = []
			for shelf in [c.shop.cards, c.shop.relics, c.shop.potions]:
				for item: ShopItem in shelf:
					prices.append([item.id, item.price])
			return "shop:%s" % JSON.stringify(prices)
		RunController.Phase.EVENT:
			return "event:%s" % c.event.id
	return "other:%d" % c.phase
