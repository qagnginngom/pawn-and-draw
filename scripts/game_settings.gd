class_name GameSettings
extends RefCounted

## Centralized settings & localization (VI / EN) for Pawn & Draw (P3R Edition).
## Strictly typed GDScript (zero := operator).

static var lang: String = "vi" # "vi" or "en"
static var compact_mode: bool = true
static var bgm_volume: float = 0.55
static var sfx_volume: float = 0.85
static var cutin_mode: String = "auto" # "auto", "random", "fixed", "off"
static var cutin_fixed_piece: String = "queen" # "pawn", "knight", "bishop", "rook", "queen", "king"

const SETTINGS_PATH: String = "user://settings.cfg"


static func get_cutin_modes() -> Array[String]:
	var modes: Array[String] = []
	modes.assign(["auto", "random", "fixed", "off"])
	return modes


static func get_cutin_pieces() -> Array[String]:
	var p: Array[String] = []
	p.assign(["pawn", "knight", "bishop", "rook", "queen", "king"])
	return p


static func resolve_cutin_piece(attacker_type: String) -> String:
	if cutin_mode == "off":
		return ""
	var valid_pieces: Array[String] = get_cutin_pieces()
	if cutin_mode == "random":
		return valid_pieces[randi() % valid_pieces.size()]
	if cutin_mode == "fixed":
		if valid_pieces.has(cutin_fixed_piece):
			return cutin_fixed_piece
		return "queen"
	if valid_pieces.has(attacker_type):
		return attacker_type
	return "queen"


static func get_cutin_mode_label(mode_id: String) -> String:
	match mode_id:
		"random": return text("cutin_random")
		"fixed": return text("cutin_fixed")
		"off": return text("cutin_off")
	return text("cutin_auto")


static func get_piece_display_name(piece_id: String) -> String:
	match piece_id:
		"pawn": return text("piece_pawn")
		"knight": return text("piece_knight")
		"bishop": return text("piece_bishop")
		"rook": return text("piece_rook")
		"king": return text("piece_king")
	return text("piece_queen")


static func save_settings() -> void:
	var cfg: ConfigFile = ConfigFile.new()
	cfg.set_value("general", "lang", lang)
	cfg.set_value("general", "compact_mode", compact_mode)
	cfg.set_value("audio", "bgm_volume", bgm_volume)
	cfg.set_value("audio", "sfx_volume", sfx_volume)
	cfg.set_value("cutin", "mode", cutin_mode)
	cfg.set_value("cutin", "fixed_piece", cutin_fixed_piece)
	cfg.save(SETTINGS_PATH)


static func load_settings() -> void:
	var cfg: ConfigFile = ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return
	var l: String = str(cfg.get_value("general", "lang", lang))
	if l == "vi" or l == "en":
		lang = l
	compact_mode = bool(cfg.get_value("general", "compact_mode", compact_mode))
	bgm_volume = clampf(float(cfg.get_value("audio", "bgm_volume", bgm_volume)), 0.0, 1.0)
	sfx_volume = clampf(float(cfg.get_value("audio", "sfx_volume", sfx_volume)), 0.0, 1.0)
	var cm: String = str(cfg.get_value("cutin", "mode", cutin_mode))
	if get_cutin_modes().has(cm):
		cutin_mode = cm
	var fp: String = str(cfg.get_value("cutin", "fixed_piece", cutin_fixed_piece))
	if get_cutin_pieces().has(fp):
		cutin_fixed_piece = fp


static func is_en() -> bool:
	return lang == "en"


static func toggle_language() -> String:
	lang = "en" if lang == "vi" else "vi"
	return lang


static func text(key: String) -> String:
	if lang == "en":
		return _en_text(key)
	return _vi_text(key)


static func _vi_text(key: String) -> String:
	match key:
		"white_team": return "TRẮNG"
		"black_team": return "ĐEN"
		"white_title": return "PHE TRẮNG  //  WHITE"
		"black_title": return "PHE ĐEN  //  BLACK"
		"your_turn": return "▶ ĐANG ĐI"
		"waiting": return "CHỜ LƯỢT..."
		"energy_label": return "ENERGY // ĐIỂM"
		"plays_label": return "LƯỢT BÀI: %d"
		"deck_label": return "BỘ BÀI: %d   |   BỎ: %d"
		"hidden_hand": return "TRÊN TAY: %d LÁ (ẨN)"
		"captured_black": return "ĐÃ HẠ (ĐEN):"
		"captured_white": return "ĐÃ HẠ (TRẮNG):"
		"check_alert": return "⚠ CHIẾU TƯỚNG!"
		"end_turn": return "END TURN  ▶"
		"pass_turn": return "BỎ LƯỢT  ▶"
		"move_first_btn": return "ĐI 1 QUÂN TRƯỚC"
		"cancel": return "HỦY CHỌN"
		"flip_board": return "XOAY BÀN"
		"menu_btn": return "MENU  [ESC]"
		"auto_end_on": return "AUTO END: BẬT"
		"auto_end_off": return "AUTO END: TẮT"
		"need_move_msg": return "PHẢI ĐI 1 NƯỚC CỜ!"
		"already_moved": return "ĐÃ ĐI QUÂN RỒI!"
		"pause_title": return "TẠM DỪNG"
		"resume": return "TIẾP TỤC"
		"my_deck": return "BỘ BÀI"
		"settings": return "CÀI ĐẶT"
		"restart": return "CHƠI LẠI"
		"return_lobby": return "VỀ SẢNH"
		"deck_remaining": return "TRONG BỘ BÀI (DECK): %d LÁ"
		"discard_pile": return "ĐÃ ĐÁNH (DISCARD): %d LÁ"
		"deck_empty": return "Trống"
		"bgm_vol": return "ÂM LƯỢNG NHẠC NỀN (BGM)"
		"sfx_vol": return "ÂM LƯỢNG HIỆU ỨNG (SFX)"
		"language": return "NGÔN NGỮ"
		"lang_value": return "TIẾNG VIỆT [VI]"
		"compact_label": return "ẨN BẢNG PHỤ (COMPACT MODE)"
		"toggle_on": return "ĐANG BẬT"
		"toggle_off": return "ĐANG TẮT"
		"cutin_mode_label": return "CUT-IN CHIẾU BÍ"
		"cutin_auto": return "TỰ ĐỘNG"
		"cutin_random": return "NGẪU NHIÊN"
		"cutin_fixed": return "CỐ ĐỊNH"
		"cutin_off": return "TẮT (NHANH)"
		"cutin_piece_label": return "QUÂN CUT-IN CỐ ĐỊNH"
		"piece_pawn": return "TỐT (PAWN)"
		"piece_knight": return "MÃ (KNIGHT)"
		"piece_bishop": return "TƯỢNG (BISHOP)"
		"piece_rook": return "XE (ROOK)"
		"piece_queen": return "HẬU (QUEEN)"
		"piece_king": return "VUA (KING)"
		"log_title": return "NHẬT KÝ"
		"hidden_trap_toast": return "ĐỐI THỦ VỪA CÀI BẪY ẨN!"
		"hidden_trap_log": return "Đối thủ vừa cài bẫy ẩn!"
		"own_trap_log": return "Bạn đã cài %s!"
		"public_card_log": return "%s dùng: %s"
		"trap_hit_log": return "%s dẫm trúng %s!"
		"mine_blocked_log": return "Vua %s bị LANDMINE chặn!"
		"guide_online_note": return "ĐẤU ONLINE: ĐỒNG HỒ VẪN ĐẾM"
		"copy_code": return "COPY MÃ"
		"copied_code": return "ĐÃ COPY!"
		"rematch_btn": return "TÁI ĐẤU"
		"rematch_accept": return "ĐỒNG Ý TÁI ĐẤU"
		"rematch_ready": return "ĐÃ SẴN SÀNG..."
		"rematch_wait": return "Đang chờ đối thủ đồng ý..."
		"rematch_peer_want": return "Đối thủ muốn tái đấu!"
		"wake_server_msg": return "Đang kết nối / đánh thức máy chủ (lần đầu có thể mất 30–50 giây)..."
		"wake_elapsed": return "Đã chờ: %ds"
		"wake_timeout": return "Hết thời gian chờ máy chủ (%ds). Vui lòng thử lại!"
		"bgm_no_file": return "Chưa có file .ogg/.mp3 trong res://audio/bgm/"
		"finisher_title": return "KẾT LIỄU!"
		"finisher_sub": return "CHECKMATE // CHIẾN THẮNG"
		"win_suffix": return "%s THẮNG!"
		"draw_title": return "HÒA CỜ!"
		"timeout_title": return "HẾT GIỜ!"
		"timeout_sub": return "%s THUA VÌ HẾT GIỜ"
		"hand_pick_hint": return "1–4: CHỌN  |  ESC: MENU"
		"select_target": return "CHỌN Ô TRÊN BÀN CỜ!"
		"wait_opponent": return "ĐANG CHỜ ĐỐI THỦ..."
		"need_move_and_play": return "CẦN ĐI 1 QUÂN • BÀI: %d"
		"moved_and_play": return "ĐÃ ĐI QUÂN • BÀI: %d"
		"ai_thinking": return "AI ĐANG SUY NGHĨ..."
		"you_tag": return "BẠN: %s"
		"vs_ai_tag": return "VS AI • BẠN: TRẮNG"
		"local_tag": return "LOCAL 2P"
		"lobby_hint": return "Sẵn sàng! Bấm HOST để tạo mã phòng Online, hoặc JOIN để nhập mã phòng bạn bè."
		"lobby_ai": return "VS AI  (ĐẤU VỚI MÁY - TRẮNG)"
		"lobby_host": return "HOST  (TẠO PHÒNG - TRẮNG)"
		"lobby_join": return "JOIN  (PHE ĐEN)"
		"lobby_local": return "LOCAL 2P  (CHƠI CHUNG MÁY)"
		"lobby_cancel": return "HỦY KẾT NỐI"
		"sub_ai": return "Đấu với Máy"
		"sub_host": return "Tạo phòng (Trắng)"
		"sub_join": return "Vào phòng (Đen)"
		"sub_local": return "Chơi chung máy"
		"sub_settings": return "Cài đặt hệ thống"
		"guide_label": return "HƯỚNG DẪN"
		"sub_guide": return "Luật chơi & Lá bài"
		"quit_label": return "THOÁT"
		"sub_quit": return "Thoát trò chơi"
		"quit_confirm_msg": return "Thoát khỏi Pawn & Draw?"
		"quit_yes": return "THOÁT"
		"quit_no": return "HỦY"
		"lobby_tip": return "Mẹo: Thử bấm vào các quân cờ đang trôi!"
		"settings_note": return "Mẹo: Nhấn ESC bất cứ lúc nào để mở Menu, xem Bộ bài hoặc đổi ngôn ngữ."
	return key


static func _en_text(key: String) -> String:
	match key:
		"white_team": return "WHITE"
		"black_team": return "BLACK"
		"white_title": return "WHITE SIDE  //  P1"
		"black_title": return "BLACK SIDE  //  P2"
		"your_turn": return "▶ ACTIVE TURN"
		"waiting": return "WAITING..."
		"energy_label": return "ENERGY"
		"plays_label": return "CARD PLAYS: %d"
		"deck_label": return "DECK: %d   |   DISCARD: %d"
		"hidden_hand": return "IN HAND: %d (HIDDEN)"
		"captured_black": return "CAPTURED (BLACK):"
		"captured_white": return "CAPTURED (WHITE):"
		"check_alert": return "⚠ CHECK!"
		"end_turn": return "END TURN  ▶"
		"pass_turn": return "PASS TURN  ▶"
		"move_first_btn": return "MOVE 1 PIECE"
		"cancel": return "CANCEL"
		"flip_board": return "FLIP BOARD"
		"menu_btn": return "MENU  [ESC]"
		"auto_end_on": return "AUTO END: ON"
		"auto_end_off": return "AUTO END: OFF"
		"need_move_msg": return "MOVE 1 PIECE FIRST!"
		"already_moved": return "ALREADY MOVED!"
		"pause_title": return "PAUSED"
		"resume": return "RESUME"
		"my_deck": return "MY DECK"
		"settings": return "SETTINGS"
		"restart": return "RESTART"
		"return_lobby": return "RETURN TO LOBBY"
		"deck_remaining": return "IN DECK: %d CARDS"
		"discard_pile": return "DISCARD PILE: %d CARDS"
		"deck_empty": return "Empty"
		"bgm_vol": return "BGM VOLUME"
		"sfx_vol": return "SFX VOLUME"
		"language": return "LANGUAGE"
		"lang_value": return "ENGLISH [EN]"
		"compact_label": return "HIDE SIDE PANELS (COMPACT)"
		"toggle_on": return "ON"
		"toggle_off": return "OFF"
		"cutin_mode_label": return "CHECKMATE CUT-IN"
		"cutin_auto": return "AUTO (BY PIECE)"
		"cutin_random": return "RANDOM"
		"cutin_fixed": return "FIXED PIECE"
		"cutin_off": return "OFF (FAST)"
		"cutin_piece_label": return "FIXED CUT-IN PIECE"
		"piece_pawn": return "PAWN"
		"piece_knight": return "KNIGHT"
		"piece_bishop": return "BISHOP"
		"piece_rook": return "ROOK"
		"piece_queen": return "QUEEN"
		"piece_king": return "KING"
		"log_title": return "ACTION LOG"
		"hidden_trap_toast": return "ENEMY SET A HIDDEN TRAP!"
		"hidden_trap_log": return "Enemy set a hidden trap!"
		"own_trap_log": return "You placed %s!"
		"public_card_log": return "%s used: %s"
		"trap_hit_log": return "%s triggered %s!"
		"mine_blocked_log": return "%s King blocked by LANDMINE!"
		"guide_online_note": return "ONLINE MATCH: CLOCK KEEPS RUNNING"
		"copy_code": return "COPY CODE"
		"copied_code": return "COPIED!"
		"rematch_btn": return "REMATCH"
		"rematch_accept": return "ACCEPT REMATCH"
		"rematch_ready": return "READY..."
		"rematch_wait": return "Waiting for opponent..."
		"rematch_peer_want": return "Opponent wants a rematch!"
		"wake_server_msg": return "Connecting / waking up server (first time may take 30–50s)..."
		"wake_elapsed": return "Elapsed: %ds"
		"wake_timeout": return "Server wake-up timed out (%ds). Please try again!"
		"bgm_no_file": return "No .ogg/.mp3 found in res://audio/bgm/"
		"finisher_title": return "FINISH!"
		"finisher_sub": return "CHECKMATE // VICTORY"
		"win_suffix": return "%s WINS!"
		"draw_title": return "DRAW!"
		"timeout_title": return "TIME OUT!"
		"timeout_sub": return "%s LOST ON TIME"
		"hand_pick_hint": return "1–4: CARD  |  ESC: MENU"
		"select_target": return "PICK TARGET ON BOARD!"
		"wait_opponent": return "WAITING FOR OPPONENT..."
		"need_move_and_play": return "MOVE 1 • PLAYS: %d"
		"moved_and_play": return "MOVED • PLAYS: %d"
		"ai_thinking": return "AI THINKING..."
		"you_tag": return "YOU: %s"
		"vs_ai_tag": return "VS AI • YOU: WHITE"
		"local_tag": return "LOCAL 2P"
		"lobby_hint": return "Ready! Click HOST to create an Online room code, or JOIN with a friend's code."
		"lobby_ai": return "VS AI  (PLAY AS WHITE)"
		"lobby_host": return "HOST  (CREATE ROOM - WHITE)"
		"lobby_join": return "JOIN  (BLACK)"
		"lobby_local": return "LOCAL 2P  (HOTSEAT)"
		"lobby_cancel": return "CANCEL"
		"sub_ai": return "Play vs Computer"
		"sub_host": return "Create Room (White)"
		"sub_join": return "Join Room (Black)"
		"sub_local": return "Offline Hotseat"
		"sub_settings": return "System Options"
		"guide_label": return "GUIDE"
		"sub_guide": return "Rules & Cards"
		"quit_label": return "QUIT"
		"sub_quit": return "Exit Game"
		"quit_confirm_msg": return "Quit Pawn & Draw?"
		"quit_yes": return "YES"
		"quit_no": return "NO"
		"lobby_tip": return "Tip: Click the floating chess pieces!"
		"settings_note": return "Tip: Press ESC anytime to open Menu, inspect Deck, or switch language."
	return key


static func get_card_title(card_id: String, fallback: String) -> String:
	if lang == "en":
		match card_id:
			"twin_swap": return "TWIN SWAP"
			"bear_trap": return "BEAR TRAP"
			"double_step": return "DOUBLE STEP"
			"landmine": return "LANDMINE"
			"overdrive": return "OVERDRIVE"
			"decoy_wall": return "DECOY WALL"
			"bribe": return "BRIBE"
			"promotion_scroll": return "PROMO SCROLL"
	return fallback


static func get_card_tag(card_id: String, fallback: String) -> String:
	if lang == "en":
		match card_id:
			"twin_swap": return "POSITION"
			"bear_trap": return "HIDDEN • 2T"
			"double_step": return "PAWN BOOST"
			"landmine": return "HIDDEN • 1T"
			"overdrive": return "INSTANT"
			"decoy_wall": return "BLOCK • 2T"
			"bribe": return "LOCK • 2T"
			"promotion_scroll": return "UPGRADE"
	return fallback


static func get_card_desc(card_id: String, fallback: String) -> String:
	if lang == "en":
		match card_id:
			"twin_swap": return "Swap any 2\nallied pieces\non the board"
			"bear_trap": return "Hidden 2-turn\ntrap: stuns\nenemy 1 turn"
			"double_step": return "Push 1 Pawn\n2 tiles ahead\n(if empty)"
			"landmine": return "Hidden 1-turn\nmine: kills or\nblocks King"
			"overdrive": return "Gain +2 extra\ncard plays\nthis turn"
			"decoy_wall": return "Place 2-turn\nwall (Knight\njumps over)"
			"bribe": return "Lock 1 enemy\n(non-K/Q) for\n2 full turns"
			"promotion_scroll": return "Pawn in enemy\nhalf promotes to\nRook/Bishop/Knight"
	return fallback
