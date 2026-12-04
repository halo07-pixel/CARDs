class_name ShopItem
extends RefCounted
## Một món trong cửa hàng.

var id: StringName = &""
var price: int = 0
var sold: bool = false


static func create(p_id: StringName, p_price: int) -> ShopItem:
	var item := ShopItem.new()
	item.id = p_id
	item.price = p_price
	return item
