extends RefCounted
## Helper cho test lượt chạy: dữ liệu thật, run mẫu và đi tới phòng theo loại.

const WARRIOR_PATH := "res://data/characters/warrior.tres"


static func warrior() -> CharacterData:
	return load(WARRIOR_PATH) as CharacterData


static func run(seed_value: int = 1) -> RunData:
	return RunData.create(warrior(), seed_value)


## Đường đi (danh sách id) từ tầng đầu tới một nút loại `kind`; rỗng nếu bản đồ không có.
static func path_to(map: RunMap, kind: RoomType.Kind) -> Array[int]:
	var queue: Array = []
	for node in map.start_nodes():
		queue.append([node.id] as Array[int])
	var visited := {}
	while not queue.is_empty():
		var path: Array[int] = queue.pop_front()
		if map.get_node_by_id(path.back()).kind == kind:
			return path
		for next in map.next_nodes(path.back()):
			if not visited.has(next.id):
				visited[next.id] = true
				var longer: Array[int] = path.duplicate()
				longer.append(next.id)
				queue.append(longer)
	return [] as Array[int]


## Controller đang ở TRONG phòng đầu tiên thuộc loại `kind` (dựng bằng cách đặt đường đi rồi nạp lại giữa phòng).
static func controller_in(data: GameData, kind: RoomType.Kind, p_run: RunData = null,
		config: RunConfig = null) -> RunController:
	var target := p_run if p_run != null else run()
	var path := path_to(MapGenerator.generate(target.seed_value, target.act), kind)
	if path.is_empty():
		return null
	target.path = path
	target.room_cleared = false
	return RunController.create(target, data, config)
