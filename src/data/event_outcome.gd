class_name EventOutcome
extends Resource
## Một hệ quả của lựa chọn trong sự kiện (dữ liệu thuần). `amount` có nghĩa tùy loại (xem từng giá trị).
## LƯU Ý: enum lưu dạng số nguyên trong .tres -> giá trị mới luôn thêm vào CUỐI.

enum Kind {
	GAIN_GOLD,  ## +amount vàng
	LOSE_GOLD,  ## -amount vàng
	HEAL_PERCENT,  ## hồi amount% máu tối đa (làm tròn xuống)
	LOSE_HP,  ## mất amount máu
	GAIN_MAX_HP,  ## +amount máu tối đa (và máu hiện tại)
	GAIN_RELIC,  ## một relic ngẫu nhiên chưa có (amount không dùng)
	GAIN_POTION,  ## một potion ngẫu nhiên (amount không dùng)
	UPGRADE_RANDOM_CARD,  ## nâng cấp một thẻ ngẫu nhiên còn nâng cấp được (amount không dùng)
}

## Loại không dùng `amount`.
const NO_AMOUNT_KINDS := [Kind.GAIN_RELIC, Kind.GAIN_POTION, Kind.UPGRADE_RANDOM_CARD]

@export var kind: Kind = Kind.GAIN_GOLD
@export var amount: int = 0


static func create(p_kind: Kind, p_amount: int = 0) -> EventOutcome:
	var outcome := EventOutcome.new()
	outcome.kind = p_kind
	outcome.amount = p_amount
	return outcome


func validate() -> Array[String]:
	var errors: Array[String] = []
	if not NO_AMOUNT_KINDS.has(kind) and amount <= 0:
		errors.append("outcome %s cần amount > 0" % Kind.keys()[kind])
	if kind == Kind.HEAL_PERCENT and amount > 100:
		errors.append("HEAL_PERCENT tối đa 100")
	return errors
