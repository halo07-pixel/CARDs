class_name ShopInventory
extends RefCounted
## Hàng của một lần ghé cửa hàng.

var cards: Array[ShopItem] = []
var relics: Array[ShopItem] = []
var potions: Array[ShopItem] = []
var removal_used: bool = false  ## mỗi lần ghé chỉ được xóa một thẻ
