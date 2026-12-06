class_name RunRejectionText
extends RefCounted
## Đổi mã từ chối của RunController/Shop/EventResolver thành câu tiếng Anh cho người chơi. Thuần.

const FALLBACK := "Can't do that"
const TEXTS := {
	&"wrong_phase": "Not available right now",
	&"unreachable_node": "You can't go there",
	&"nothing_to_take": "Already taken",
	&"invalid_choice": "Invalid choice",
	&"potion_belt_full": "Potion belt full - discard a potion first",
	&"sold_out": "Sold out",
	&"not_enough_gold": "Not enough gold",
	&"removal_used": "Already removed a card here",
	&"not_enough_hp": "Not enough HP",
	&"no_potion_slot": "No free potion slot",
	&"nothing_to_upgrade": "Nothing to upgrade",
}


static func text(reason: StringName) -> String:
	return TEXTS.get(reason, FALLBACK)
