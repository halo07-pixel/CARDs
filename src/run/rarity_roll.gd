class_name RarityRoll
extends RefCounted
## Bốc một phần tử theo độ hiếm có trọng số. Bậc được bốc mà hết hàng thì lùi xuống bậc thấp hơn gần nhất, rồi mới lên
## bậc cao hơn. Chỉ xét các bậc có mặt trong `buckets` (dictionary: độ hiếm (int) -> Array các id).


## Bốc theo trọng số trong các khóa của `weights` (duyệt theo khóa tăng dần để tái lập được).
static func roll_rarity(weights: Dictionary, rng: RandomNumberGenerator) -> int:
	var keys := weights.keys()
	keys.sort()
	var total := 0.0
	for key in keys:
		total += float(weights[key])
	var remaining := rng.randf() * total
	var chosen: int = keys.back()
	for key in keys:
		if float(weights[key]) <= 0.0:
			continue
		chosen = key
		remaining -= float(weights[key])
		if remaining < 0.0:
			break
	return chosen


## Lấy RA (xóa khỏi bucket) một id; &"" nếu mọi bucket đều rỗng.
static func take(buckets: Dictionary, weights: Dictionary, rng: RandomNumberGenerator) -> StringName:
	var wanted := roll_rarity(weights, rng)
	var keys := buckets.keys()
	keys.sort()
	var order: Array = keys.filter(func(key: int) -> bool: return key <= wanted)
	order.reverse()
	order.append_array(keys.filter(func(key: int) -> bool: return key > wanted))
	for key: int in order:
		var bucket: Array = buckets[key]
		if not bucket.is_empty():
			return bucket.pop_at(rng.randi_range(0, bucket.size() - 1))
	return &""
