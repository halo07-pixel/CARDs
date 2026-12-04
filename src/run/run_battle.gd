class_name RunBattle
extends RefCounted
## Cầu nối giữa lượt chạy và trận đấu: dựng trận thật từ RunController (đang ở pha COMBAT) và ghi kết quả về.
## Thuần (không node/autoload). Màn hình trận (BattleScene) chỉ cần nhận BattleController do create() trả về.

const STREAM_BATTLE := &"battle"
const TURN_CAP := 60  ## trận bế tắc kết thúc và tính là thua, để lượt chạy không bị kẹt


## Trận cho nhóm quái hiện tại của `run_controller`. Null (kèm log) nếu không ở pha COMBAT, nhân vật không khớp run,
## hoặc dữ liệu không dựng được. Trận CHƯA bắt đầu: caller gọi start_battle() sau khi nối giao diện.
static func create(run_controller: RunController, character: CharacterData, data: GameData) -> BattleController:
	if run_controller == null or run_controller.phase != RunController.Phase.COMBAT:
		push_error("RunBattle.create: lượt chạy không ở pha COMBAT")
		return null
	var run := run_controller.run
	if character == null or character.id != run.character_id:
		push_error("RunBattle.create: nhân vật không khớp lượt chạy")
		return null
	var battle_seed := RunRng.derive(run.seed_value, STREAM_BATTLE,
			run.act * RunController.ACT_STRIDE + run.current_node_id())
	return BattleFactory.create_from_game_data(character, run.deck, run_controller.encounter.enemy_ids, data,
			battle_seed, run.relics, run.potions, run.hp, TURN_CAP, run.max_hp, run.potion_slots)


## Ghi kết quả trận đã KẾT THÚC về lượt chạy (máu còn lại, potion còn lại). False nếu trận chưa kết thúc hoặc bị từ chối.
static func report(run_controller: RunController, battle: BattleController) -> bool:
	if run_controller == null or battle == null or not battle.state.is_terminal():
		push_error("RunBattle.report: thiếu controller/trận hoặc trận chưa kết thúc")
		return false
	var victory := battle.state.phase == BattleState.Phase.VICTORY
	return run_controller.finish_combat(victory, battle.player.hp, battle.potions.to_ids())
