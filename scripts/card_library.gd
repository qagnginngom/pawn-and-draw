class_name CardLibrary
extends RefCounted

## Factory for the 8 tactical cards in Pawn & Draw (2P Hotseat Chess).


static func make_twin_swap() -> CardData:
	var c: CardData = CardData.new()
	c.id = "twin_swap"
	c.title = "TWIN SWAP"
	c.tag = "POSITION"
	c.target_mode = "two_allies"
	c.cost = 2
	c.description = "Đổi chỗ 2 quân\ncùng phe trên\nbàn cờ"
	c.accent_color = Color("#34e8ff")
	c.bg_color = Color("#101b24")
	return c


static func make_bear_trap() -> CardData:
	var c: CardData = CardData.new()
	c.id = "bear_trap"
	c.title = "BEAR TRAP"
	c.tag = "HIDDEN • 2T"
	c.target_mode = "empty_tile"
	c.cost = 2
	c.description = "Đặt bẫy ẩn 2 lượt\nĐịch dẫm bị khóa\n1 lượt"
	c.accent_color = Color("#ff9838")
	c.bg_color = Color("#211610")
	return c


static func make_double_step() -> CardData:
	var c: CardData = CardData.new()
	c.id = "double_step"
	c.title = "DOUBLE STEP"
	c.tag = "PAWN BOOST"
	c.target_mode = "own_pawn_double"
	c.cost = 1
	c.description = "Chọn 1 quân Tốt\ntiến 2 ô thẳng\n(nếu trống)"
	c.accent_color = Color("#4dff9e")
	c.bg_color = Color("#101f19")
	return c


static func make_landmine() -> CardData:
	var c: CardData = CardData.new()
	c.id = "landmine"
	c.title = "LANDMINE"
	c.tag = "HIDDEN • 1T"
	c.target_mode = "empty_tile"
	c.cost = 3
	c.description = "Mìn ẩn 1 lượt\nHạ địch (chặn Vua\n& báo bẫy)"
	c.accent_color = Color("#ff425c")
	c.bg_color = Color("#231116")
	return c


static func make_overdrive() -> CardData:
	var c: CardData = CardData.new()
	c.id = "overdrive"
	c.title = "OVERDRIVE"
	c.tag = "INSTANT"
	c.target_mode = "instant"
	c.cost = 3
	c.description = "Cộng thêm +2\nlượt dùng bài\ntrong lượt này"
	c.accent_color = Color("#ffd94a")
	c.bg_color = Color("#221c0e")
	return c


static func make_decoy_wall() -> CardData:
	var c: CardData = CardData.new()
	c.id = "decoy_wall"
	c.title = "DECOY WALL"
	c.tag = "BLOCK • 2T"
	c.target_mode = "empty_tile"
	c.cost = 3
	c.description = "Dựng tường 2 lượt\nChặn quân thường\n(Mã nhảy qua)"
	c.accent_color = Color("#a8b2d1")
	c.bg_color = Color("#181b24")
	return c


static func make_bribe() -> CardData:
	var c: CardData = CardData.new()
	c.id = "bribe"
	c.title = "BRIBE"
	c.tag = "LOCK • 2T"
	c.target_mode = "enemy_non_royal"
	c.cost = 5
	c.description = "Khóa 1 quân địch\n(trừ Vua/Hậu)\ntrong 2 lượt"
	c.accent_color = Color("#c86bff")
	c.bg_color = Color("#1c1226")
	return c


static func make_promotion_scroll() -> CardData:
	var c: CardData = CardData.new()
	c.id = "promotion_scroll"
	c.title = "PROMO SCROLL"
	c.tag = "UPGRADE"
	c.target_mode = "own_pawn_enemy_half"
	c.cost = 6
	c.description = "Tốt ở sân địch\nphong Xe / Tượng\nhoặc Mã"
	c.accent_color = Color("#ffe680")
	c.bg_color = Color("#241f12")
	return c


static func build_deck() -> Array[CardData]:
	## Balanced 16-card deck containing 2 copies of all 8 cards.
	var deck: Array[CardData] = [
		make_twin_swap(),
		make_twin_swap(),
		make_bear_trap(),
		make_bear_trap(),
		make_double_step(),
		make_double_step(),
		make_landmine(),
		make_landmine(),
		make_overdrive(),
		make_overdrive(),
		make_decoy_wall(),
		make_decoy_wall(),
		make_bribe(),
		make_bribe(),
		make_promotion_scroll(),
		make_promotion_scroll(),
	]
	deck.shuffle()
	return deck


static func build_opening_hand_from_deck(deck: Array[CardData], hand_size: int = 4) -> Array[CardData]:
	## Draws unique starter cards (prioritizing low-cost tactical cards so turn 1 is fun).
	var hand: Array[CardData] = []
	var seen: Dictionary = {}
	var preferred_ids: Array[String] = ["double_step", "twin_swap", "bear_trap", "landmine", "overdrive", "decoy_wall"]
	for pid: String in preferred_ids:
		if hand.size() >= hand_size:
			break
		for i: int in range(deck.size()):
			var cd: CardData = deck[i]
			if cd.id == pid and not seen.has(cd.id):
				seen[cd.id] = true
				hand.append(cd)
				deck.remove_at(i)
				break
	while hand.size() < hand_size and not deck.is_empty():
		var popped: CardData = deck.pop_back()
		hand.append(popped)
	return hand
