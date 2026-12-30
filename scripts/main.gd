extends Node2D

## Pawn & Draw — Chess + 8 Tactical Cards + Persona UI + ENet Online Multiplayer
## Modes: LOCAL 2P Hotseat, ONLINE HOST (White, Server), ONLINE CLIENT (Black).
## Server (Host) owns authoritative hidden traps and validates all online actions.
## Strictly typed GDScript for Godot 4 (zero := operator).

enum GameMode { MODE_LOCAL, MODE_VS_AI, MODE_ONLINE_HOST, MODE_ONLINE_CLIENT }
enum NetTransport { TRANSPORT_NONE, TRANSPORT_RELAY, TRANSPORT_ENET }

const WSRelayScript: GDScript = preload("res://scripts/ws_relay.gd")
const DEFAULT_PORT: int = 8910
const TILE_SIZE: float = 54.0
const BOARD_SIZE: int = ChessRules.BOARD_SIZE
const BOARD_PX: float = TILE_SIZE * float(BOARD_SIZE) # 432.0
const BOARD_ORIGIN: Vector2 = Vector2(424.0, 50.0)

const MAX_ENERGY: int = 10
const START_ENERGY: int = 2
const HAND_SIZE: int = 4
const TURN_TIME_LIMIT: float = 50.0 # Chỉnh số giây suy nghĩ mỗi lượt tại đây
const HAND_CENTER: Vector2 = Vector2(640.0, 528.0)
const HAND_SPACING: float = 154.0

# Persona 3 Reload (P3R) High-Contrast Palette
const COL_BG_DARK: Color = Color("#07101e")
const COL_BG_CRIMSON: Color = Color("#0a1628")
const COL_NAVY_MID: Color = Color("#102542")
const COL_BLUE: Color = Color("#2a9df4")
const COL_RED: Color = Color("#ff2e55")
const COL_WHITE: Color = Color("#ffffff")
const COL_IVORY: Color = Color("#e8f2fc")
const COL_CHARCOAL: Color = Color("#152a45")
const COL_YELLOW: Color = Color("#ffe600")
const COL_CYAN: Color = Color("#00d8ff")
const COL_GREEN: Color = Color("#3dff96")
const COL_ORANGE: Color = Color("#ff8f26")
const COL_PURPLE: Color = Color("#c85eff")
const COL_TEXT_DIM: Color = Color("#9bb3cf")

# Multiplayer state
var game_mode: GameMode = GameMode.MODE_LOCAL
var net_transport: NetTransport = NetTransport.TRANSPORT_NONE
var ws_relay: Node = null
var local_team: int = ChessRules.TEAM_WHITE
var board_flipped: bool = false
var client_peer_id: int = -1
var enet_peer: ENetMultiplayerPeer = null
var in_lobby: bool = true

# Board state
var pieces: Dictionary = {}            # Vector2i -> ChessPiece
var traps: Dictionary = {}             # Authoritative on Host (and Local): Vector2i -> {type, owner, turns_left}
var client_own_traps: Dictionary = {}  # Client-only visual copy of Black's own traps
var walls: Dictionary = {}             # Vector2i -> {owner, turns_left}
var battle_scars: Dictionary = {}      # Vector2i -> {type, angle, turns_left} (persists 2 turns)

var en_passant_cell: Vector2i = Vector2i(-1, -1)
var last_move_from: Vector2i = Vector2i(-1, -1)
var last_move_to: Vector2i = Vector2i(-1, -1)

# Player states indexed by team (0 = White, 1 = Black)
var energy: Array[int] = [START_ENERGY, START_ENERGY]
var turn_counts: Array[int] = [1, 0]
var decks: Array = [[], []]          # Array of Array[CardData]
var discards: Array = [[], []]       # Array of Array[CardData]
var hand_data: Array = [[], []]      # Array of Array[CardData]
var hand_counts: Array[int] = [HAND_SIZE, HAND_SIZE]
var captured_by: Array = [[], []]    # Array of Array[String]

# Turn & selection state
var current_team: int = ChessRules.TEAM_WHITE
var card_plays_left: int = 1
var has_moved_piece: bool = false
var auto_end_turn: bool = true
var turn_timers: Array[float] = [TURN_TIME_LIMIT, TURN_TIME_LIMIT]
var _last_timer_warn_sec: int = -1
var _timer_sync_accum: float = 0.0
var _match_id: int = 0
var selected_piece_cell: Vector2i = Vector2i(-1, -1)
var legal_move_cells: Array[Vector2i] = []

var selected_card_ui: CardUI = null
var swap_first_cell: Vector2i = Vector2i(-1, -1)
var valid_card_cells: Array[Vector2i] = []

var hand_cards: Array[CardUI] = []
var hovered_cell: Vector2i = Vector2i(-1, -1)
var is_busy: bool = false
var game_over: bool = false
var _pending_private_trap_card: CardUI = null
var _radial_menu: RadialActionMenu = null
var _promo_menu: RadialPromotionMenu = null
var _pending_promo_card: CardUI = null
var _pending_promo_cell: Vector2i = Vector2i(-1, -1)
var _pending_promo_team: int = -1
var _pending_promo_from_swap: bool = false
var is_promoting: bool = false
var _slow_mo_active: bool = false
var is_animating: bool = false
var _vbounce_strength: float = 0.0
var finisher_dir: FinisherDirector = null

var _shake_strength: float = 0.0
var _bg_time: float = 0.0
var _bg_redraw_accum: float = 0.0
var _last_log: String = "TRẮNG ĐI TRƯỚC!"
var _pass_turn_available: bool = false
var _banner_x_offset: float = 0.0
var _banner_tween: Tween = null

# Scene layers
var camera: Camera2D = null
var bg_canvas: Node2D = null
var board_drawer: Node2D = null
var pieces_layer: Node2D = null
var fx_layer: Node2D = null
var hud_layer: CanvasLayer = null
var lobby_layer: CanvasLayer = null
var lobby_pieces: LobbyFloatingPieces = null
var lobby_ui: LobbyUI = null
var props_layer: CanvasLayer = null
var arena_props: ArenaProps = null
var card_fly_layer: CanvasLayer = null
var deck_player_ui: DeckStackUI = null
var deck_opp_ui: DeckStackUI = null
var draw_dir: CardDrawDirector = null
var is_drawing_intro: bool = false
var _arena_mood: int = 0 # 0 = P3R Blue, 1 = P5R Phantom, 2 = Midnight Gold
var _prev_has_moved: bool = false
const KingCutInScript: GDScript = preload("res://scripts/king_cutin.gd")
const GameFontsScript: GDScript = preload("res://scripts/game_fonts.gd")

var cutin_layer: CanvasLayer = null
var king_cutin: CanvasLayer = null
var _last_attacker_type: String = "queen"
var _debug_cutin_idx: int = 0
var dealer_layer: CanvasLayer = null
var _screen_flash_rect: ColorRect = null
var pause_layer: CanvasLayer = null
var pause_menu: PauseMenu = null
var hand_layer: Control = null
var sfx: RetroSFX = null
var bgm_player: BGMPlayer = null
var dealer: DealerCompanion = null
var turn_banner_node: Node2D = null
var _hit_stop_active: bool = false
var _finisher_active: bool = false
var _bg_pawn_angle: float = 0.0
var _bg_king_angle: float = 0.0

# HUD elements
var panel_white: PersonaPanel = null
var panel_black: PersonaPanel = null
var lbl_white_role: Label = null
var lbl_white_turn: Label = null
var lbl_white_energy_num: Label = null
var bar_white_energy: PersonaEnergyBar = null
var lbl_white_plays: Label = null
var lbl_white_deck: Label = null
var strip_white_backs: CardBackStrip = null
var lbl_white_cap: Label = null
var lbl_white_check: Label = null

var lbl_black_role: Label = null
var lbl_black_turn: Label = null
var lbl_black_energy_num: Label = null
var bar_black_energy: PersonaEnergyBar = null
var lbl_black_plays: Label = null
var lbl_black_deck: Label = null
var strip_black_backs: CardBackStrip = null
var lbl_black_cap: Label = null
var lbl_black_check: Label = null

var lbl_hand_you: Label = null
var lbl_hand_header: Label = null
var lbl_hand_plays: Label = null
var lbl_log: Label = null
var btn_end_turn: PersonaButton = null
var btn_auto_end: PersonaButton = null
var btn_cancel: PersonaButton = null
var btn_menu: PersonaButton = null
var btn_guide_hud: PersonaButton = null
var btn_flip: PersonaButton = null
var btn_lobby: PersonaButton = null
var btn_mute: PersonaButton = null
var btn_bgm: PersonaButton = null
var sld_bgm: HSlider = null
var btn_restart: PersonaButton = null

# Compact mode mini Energy strips (visible when side panels hidden)
var compact_white_panel: PersonaPanel = null
var compact_black_panel: PersonaPanel = null
var lbl_cmp_white: Label = null
var bar_cmp_white: PersonaEnergyBar = null
var lbl_cmp_black: Label = null
var bar_cmp_black: PersonaEnergyBar = null
var timer_pill_white: PersonaPanel = null
var lbl_timer_white: Label = null
var timer_pill_black: PersonaPanel = null
var lbl_timer_black: Label = null
var lbl_panel_timer_white: Label = null
var lbl_panel_timer_black: Label = null

# Wave-1 Persona polish: compact Action Log + 10s red danger edge vignette
var _action_log_panel: PersonaPanel = null
var _lbl_action_log_title: Label = null
var _action_log_labels: Array[Label] = []
var _action_log_entries: Array[Dictionary] = []
var _timer_danger_overlay: Control = null
var _danger_pulse_alpha: float = 0.0

var overlay_panel: PersonaPanel = null
var lbl_overlay_title: Label = null
var lbl_overlay_sub: Label = null
var lbl_rematch_status: Label = null
var btn_overlay_restart: PersonaButton = null
var btn_overlay_lobby: PersonaButton = null
var _rematch_local_ready: bool = false
var _rematch_peer_ready: bool = false


func _ready() -> void:
	randomize()
	GameSettings.load_settings()
	GameFontsScript.init_fonts(get_tree().root)
	_setup_camera()
	_setup_background()
	_setup_world_layers()
	_setup_sfx()
	_setup_hud()
	_setup_pause_menu()
	_setup_lobby()
	_apply_compact_mode(GameSettings.compact_mode)
	_connect_multiplayer_signals()
	_show_lobby(GameSettings.text("lobby_hint"))


func _process(delta: float) -> void:
	_bg_time += delta
	_bg_pawn_angle += delta * 0.18
	_bg_king_angle -= delta * 0.11
	_update_screen_shake(delta)
	_bg_redraw_accum += delta
	if bg_canvas != null and _bg_redraw_accum >= 0.033:
		_bg_redraw_accum = 0.0
		bg_canvas.queue_redraw()
	if not in_lobby:
		hovered_cell = world_to_cell(get_global_mouse_position())
		_tick_turn_timer(delta)
		_update_turn_timer_visuals()
		if board_drawer != null:
			board_drawer.queue_redraw()
		if turn_banner_node != null and _banner_tween != null and _banner_tween.is_valid():
			turn_banner_node.queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	# Block accidental skip/input during Checkmate Character Cut-In
	if king_cutin != null and king_cutin.is_playing:
		return

	# Editor-only debug preview for all 6 character Cut-Ins (F9 cycles, Shift+1..6 picks exact piece)
	if OS.has_feature("editor") and event is InputEventKey:
		var dbg_ke: InputEventKey = event as InputEventKey
		if dbg_ke.pressed and not dbg_ke.echo:
			var dbg_types: Array[String] = []
			dbg_types.assign(["pawn", "knight", "bishop", "rook", "queen", "king"])
			if dbg_ke.keycode == KEY_F9:
				var p_t: String = dbg_types[_debug_cutin_idx % dbg_types.size()]
				var p_team: int = ChessRules.TEAM_WHITE if (_debug_cutin_idx % 2 == 0) else ChessRules.TEAM_BLACK
				_debug_cutin_idx += 1
				if king_cutin != null:
					king_cutin.play_king_cutin(p_t, p_team, sfx, bgm_player, Callable(self, "_spawn_cut_in"))
				return
			if dbg_ke.shift_pressed and dbg_ke.keycode >= KEY_1 and dbg_ke.keycode <= KEY_6:
				var pick_idx: int = dbg_ke.keycode - KEY_1
				var pick_t: String = dbg_types[pick_idx]
				var pick_team: int = ChessRules.TEAM_WHITE if not in_lobby and current_team == ChessRules.TEAM_WHITE else (ChessRules.TEAM_BLACK if not in_lobby else ChessRules.TEAM_WHITE)
				if king_cutin != null:
					king_cutin.play_king_cutin(pick_t, pick_team, sfx, bgm_player, Callable(self, "_spawn_cut_in"))
				return

	if in_lobby:
		if event is InputEventKey:
			var lke: InputEventKey = event as InputEventKey
			if lke.pressed and not lke.echo and lke.keycode == KEY_ESCAPE:
				if lobby_ui != null and lobby_ui.is_guide_open():
					lobby_ui.close_guide()
				elif lobby_ui != null and lobby_ui.is_quit_confirm_open():
					lobby_ui.close_quit_confirm()
				elif pause_menu != null and pause_menu.visible:
					_close_pause_menu()
				else:
					_open_lobby_settings()
			return
		if event is InputEventMouseButton:
			var lmb: InputEventMouseButton = event as InputEventMouseButton
			if lmb.pressed and lmb.button_index == MOUSE_BUTTON_LEFT:
				var quit_open: bool = (lobby_ui != null and lobby_ui.is_quit_confirm_open())
				var guide_open: bool = (lobby_ui != null and lobby_ui.is_guide_open())
				if (pause_menu == null or not pause_menu.visible) and not quit_open and not guide_open and lobby_pieces != null:
					lobby_pieces.handle_click(lmb.position)
		return

	if event is InputEventKey:
		var ke: InputEventKey = event as InputEventKey
		if ke.pressed and not ke.echo:
			var guide_open_now: bool = (lobby_ui != null and lobby_ui.is_guide_open())
			if ke.keycode == KEY_ESCAPE:
				if guide_open_now:
					lobby_ui.close_guide()
				elif pause_menu != null and pause_menu.visible:
					_close_pause_menu()
				elif selected_card_ui != null or selected_piece_cell != Vector2i(-1, -1):
					_clear_all_selections()
				else:
					_open_pause_menu("settings")
				return
			if guide_open_now or (pause_menu != null and pause_menu.visible):
				return
			if get_viewport() != null and get_viewport().gui_get_focus_owner() is LineEdit:
				return
			if is_drawing_intro:
				if ke.keycode == KEY_SPACE or ke.keycode == KEY_ENTER:
					if draw_dir != null:
						draw_dir.fast_forward()
				return
			if not _can_local_act():
				return
			if ke.keycode == KEY_SPACE or ke.keycode == KEY_ENTER:
				_on_end_turn_pressed()
				return
			if ke.keycode >= KEY_1 and ke.keycode <= KEY_4:
				var idx: int = ke.keycode - KEY_1
				if idx < hand_cards.size():
					_on_card_clicked(hand_cards[idx])
				return

	if (lobby_ui != null and lobby_ui.is_guide_open()) or (pause_menu != null and pause_menu.visible):
		return
	if is_drawing_intro:
		if event is InputEventMouseButton:
			var dmb: InputEventMouseButton = event as InputEventMouseButton
			if dmb.pressed and dmb.button_index == MOUSE_BUTTON_LEFT:
				if draw_dir != null:
					draw_dir.fast_forward()
		return
	if game_over or is_busy or is_animating or is_promoting:
		return

	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_RIGHT:
			_clear_all_selections()
			return
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			# Interactive board-edge props: purely local fun, never affects turns or deselects cards!
			if _radial_menu == null and _promo_menu == null and arena_props != null and arena_props.visible:
				if arena_props.try_handle_click(mb.position):
					return
			if ChessRules.is_valid(hovered_cell):
				_handle_board_click(hovered_cell)


# ==============================================================================
# MULTIPLAYER LOBBY & ENET SETUP
# ==============================================================================

func _connect_multiplayer_signals() -> void:
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)

	ws_relay = WSRelayScript.new()
	add_child(ws_relay)
	ws_relay.room_created.connect(_on_relay_room_created)
	ws_relay.room_joined.connect(_on_relay_room_joined)
	ws_relay.peer_joined.connect(_on_relay_peer_joined)
	ws_relay.peer_left.connect(_on_relay_peer_left)
	ws_relay.room_expired.connect(_on_relay_room_expired)
	ws_relay.relay_message.connect(_on_ws_relay_message)
	ws_relay.relay_error.connect(_on_relay_error)
	ws_relay.connection_failed.connect(_on_relay_error)
	ws_relay.disconnected.connect(_on_relay_disconnected)


func _setup_lobby() -> void:
	lobby_layer = CanvasLayer.new()
	lobby_layer.layer = 15
	add_child(lobby_layer)

	lobby_pieces = LobbyFloatingPieces.new()
	lobby_pieces.sfx = sfx
	lobby_layer.add_child(lobby_pieces)

	lobby_ui = LobbyUI.new()
	lobby_ui.sfx = sfx
	lobby_ui.ai_requested.connect(_on_lobby_ai_requested)
	lobby_ui.host_requested.connect(_on_lobby_host_requested)
	lobby_ui.join_requested.connect(_on_lobby_join_requested)
	lobby_ui.local_requested.connect(_on_lobby_local_requested)
	lobby_ui.settings_requested.connect(_open_lobby_settings)
	lobby_ui.quit_requested.connect(_on_lobby_quit_requested)
	lobby_ui.cancel_requested.connect(_on_lobby_cancel_requested)
	lobby_layer.add_child(lobby_ui)
	lobby_ui.configure_guide_rules(TURN_TIME_LIMIT, START_ENERGY, MAX_ENERGY, HAND_SIZE)


func _on_lobby_quit_requested() -> void:
	Engine.time_scale = 1.0
	if finisher_dir != null:
		finisher_dir.force_reset_all()
	if king_cutin != null:
		king_cutin.force_reset(bgm_player)
	if draw_dir != null:
		draw_dir.clear_flying_cards()
	if enet_peer != null:
		enet_peer.close()
		enet_peer = null
	if ws_relay != null:
		ws_relay.leave_and_close()
	multiplayer.multiplayer_peer = null
	client_peer_id = -1
	get_tree().quit()


func _show_lobby(msg: String) -> void:
	_match_id += 1
	in_lobby = true
	game_over = false
	is_busy = false
	_rematch_local_ready = false
	_rematch_peer_ready = false
	_pending_private_trap_card = null
	_close_radial_menu()
	_close_promo_menu()
	if king_cutin != null:
		king_cutin.force_reset(bgm_player)
	if draw_dir != null:
		draw_dir.clear_flying_cards()
	is_drawing_intro = false
	is_animating = false
	if finisher_dir != null:
		finisher_dir.force_reset_all()
	Engine.time_scale = 1.0
	_slow_mo_active = false
	_clear_all_pieces()
	_clear_hand_ui()
	traps.clear()
	client_own_traps.clear()
	walls.clear()
	battle_scars.clear()
	hud_layer.visible = false
	if dealer_layer != null:
		dealer_layer.visible = false
	if props_layer != null:
		props_layer.visible = false
	if card_fly_layer != null:
		card_fly_layer.visible = false
	if lobby_pieces != null:
		lobby_pieces.active = true
		lobby_pieces.visible = true
	board_drawer.visible = false
	pieces_layer.visible = false
	lobby_layer.visible = true
	lobby_ui.reset_idle(msg)


func _enter_game_view() -> void:
	in_lobby = false
	if lobby_ui != null:
		lobby_ui.close_guide()
	lobby_layer.visible = false
	if lobby_pieces != null:
		lobby_pieces.active = false
		lobby_pieces.visible = false
	hud_layer.visible = true
	if dealer_layer != null:
		dealer_layer.visible = true
	if props_layer != null:
		props_layer.visible = true
	if card_fly_layer != null:
		card_fly_layer.visible = true
	board_drawer.visible = true
	pieces_layer.visible = true
	_apply_compact_mode(GameSettings.compact_mode)


func _close_enet_peer() -> void:
	if enet_peer != null:
		enet_peer.close()
		enet_peer = null
	if ws_relay != null:
		ws_relay.leave_and_close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	net_transport = NetTransport.TRANSPORT_NONE
	client_peer_id = -1


func _on_lobby_host_requested(use_lan: bool = false) -> void:
	_close_enet_peer()
	if not use_lan:
		net_transport = NetTransport.TRANSPORT_RELAY
		game_mode = GameMode.MODE_ONLINE_HOST
		local_team = ChessRules.TEAM_WHITE
		board_flipped = false
		sfx.play("select", 0.03)
		lobby_ui.set_status(GameSettings.text("wake_server_msg"), COL_YELLOW, true)
		lobby_ui.show_wake_overlay()
		ws_relay.create_room()
		return

	enet_peer = ENetMultiplayerPeer.new()
	var err: Error = enet_peer.create_server(DEFAULT_PORT, 1)
	if err != OK:
		lobby_ui.set_status("Lỗi tạo server trên cổng %d (mã lỗi %d). Cổng có thể đang bận!" % [DEFAULT_PORT, int(err)], COL_RED, false)
		_close_enet_peer()
		return
	multiplayer.multiplayer_peer = enet_peer
	net_transport = NetTransport.TRANSPORT_ENET
	game_mode = GameMode.MODE_ONLINE_HOST
	local_team = ChessRules.TEAM_WHITE
	board_flipped = false
	sfx.play("select", 0.03)
	lobby_ui.set_status("Đang chờ đối thủ LAN... (Host phe TRẮNG • Port %d)" % DEFAULT_PORT, COL_YELLOW, true)


func _on_lobby_join_requested(target: String, use_lan: bool = false) -> void:
	_close_enet_peer()
	if not use_lan:
		net_transport = NetTransport.TRANSPORT_RELAY
		game_mode = GameMode.MODE_ONLINE_CLIENT
		local_team = ChessRules.TEAM_BLACK
		board_flipped = true
		sfx.play("select", 0.03)
		lobby_ui.set_status(GameSettings.text("wake_server_msg"), COL_CYAN, true)
		lobby_ui.show_wake_overlay()
		ws_relay.join_room(target)
		return

	enet_peer = ENetMultiplayerPeer.new()
	var err: Error = enet_peer.create_client(target, DEFAULT_PORT)
	if err != OK:
		lobby_ui.set_status("Không thể kết nối tới %s:%d (mã lỗi %d)!" % [target, DEFAULT_PORT, int(err)], COL_RED, false)
		_close_enet_peer()
		return
	multiplayer.multiplayer_peer = enet_peer
	net_transport = NetTransport.TRANSPORT_ENET
	game_mode = GameMode.MODE_ONLINE_CLIENT
	local_team = ChessRules.TEAM_BLACK
	board_flipped = true
	sfx.play("select", 0.03)
	lobby_ui.set_status("Đang kết nối LAN tới %s:%d (Phe ĐEN)..." % [target, DEFAULT_PORT], COL_CYAN, true)


# --- WebSocket Relay Signal Handlers ---

func _on_relay_room_created(code: String) -> void:
	if net_transport != NetTransport.TRANSPORT_RELAY:
		return
	var ttl_sec: int = ws_relay.last_room_ttl_sec if ws_relay != null else 30
	lobby_ui.hide_wake_overlay()
	lobby_ui.set_status("Đã tạo phòng %s! Phòng mở trong %ds cho đối thủ vào (bạn cầm TRẮNG)." % [code, ttl_sec], COL_YELLOW, true)
	lobby_ui.show_room_code(code, ttl_sec)


func _on_relay_room_expired(message: String) -> void:
	if net_transport != NetTransport.TRANSPORT_RELAY:
		return
	_close_enet_peer()
	game_mode = GameMode.MODE_LOCAL
	if lobby_ui != null:
		lobby_ui.hide_wake_overlay()
		lobby_ui.hide_room_code()
	if in_lobby:
		lobby_ui.reset_idle(message + " Bấm HOST để tạo phòng mới.")
	else:
		_show_lobby(message)


func _on_relay_room_joined(code: String) -> void:
	if net_transport != NetTransport.TRANSPORT_RELAY:
		return
	lobby_ui.hide_wake_overlay()
	lobby_ui.set_status("Đã vào phòng %s! Đang đồng bộ bàn cờ..." % code, COL_GREEN, true)


func _on_relay_peer_joined(code: String) -> void:
	if net_transport == NetTransport.TRANSPORT_RELAY and game_mode == GameMode.MODE_ONLINE_HOST:
		client_peer_id = 2 # Logical relay guest id
		lobby_ui.hide_room_code()
		sfx.play("overdrive", 0.02)
		_net_start_match_all()


func _on_relay_peer_left() -> void:
	if net_transport != NetTransport.TRANSPORT_RELAY:
		return
	_close_enet_peer()
	game_mode = GameMode.MODE_LOCAL
	if in_lobby:
		lobby_ui.reset_idle("Đối thủ đã rời phòng!")
	else:
		_show_lobby("Đối thủ đã ngắt kết nối / rời phòng!")


func _on_relay_error(message: String) -> void:
	_close_enet_peer()
	game_mode = GameMode.MODE_LOCAL
	if lobby_ui != null:
		lobby_ui.hide_wake_overlay()
	if in_lobby:
		lobby_ui.set_status(message, COL_RED, false)
	else:
		_show_lobby(message)


func _on_relay_disconnected() -> void:
	if net_transport != NetTransport.TRANSPORT_RELAY:
		return
	_close_enet_peer()
	game_mode = GameMode.MODE_LOCAL
	if lobby_ui != null:
		lobby_ui.hide_wake_overlay()
	if in_lobby:
		lobby_ui.reset_idle("Đã ngắt kết nối khỏi relay server!")
	else:
		_show_lobby("Mất kết nối tới relay server!")


# --- Unified Relay / ENet Helpers ---

func _net_is_server() -> bool:
	if net_transport == NetTransport.TRANSPORT_RELAY:
		return game_mode == GameMode.MODE_ONLINE_HOST
	return multiplayer.is_server()


func _net_has_client() -> bool:
	if net_transport == NetTransport.TRANSPORT_RELAY:
		return game_mode == GameMode.MODE_ONLINE_HOST and client_peer_id != -1
	return client_peer_id != -1


func _net_sender_team() -> int:
	if net_transport == NetTransport.TRANSPORT_RELAY:
		return ChessRules.opponent(local_team) if game_mode == GameMode.MODE_ONLINE_HOST else -1
	return _sender_to_team(multiplayer.get_remote_sender_id())


func _vec_to_arr(v: Vector2i) -> Array:
	return [v.x, v.y]


func _arr_to_vec(a: Variant) -> Vector2i:
	if a is Array:
		var arr: Array = a as Array
		if arr.size() >= 2:
			return Vector2i(int(arr[0]), int(arr[1]))
	return Vector2i(-1, -1)


func _relay_send(action: String, data: Dictionary) -> void:
	if ws_relay != null:
		var pkt: Dictionary = data.duplicate()
		pkt["a"] = action
		ws_relay.send_relay(pkt)


func _on_ws_relay_message(payload: Dictionary) -> void:
	var action: String = str(payload.get("a", ""))
	match action:
		"start_match":
			rpc_start_online_match()
		"req_rematch":
			_on_peer_rematch_requested()
		"start_rematch_swap":
			rpc_start_rematch_swap()
		"sync_hand_count":
			rpc_sync_hand_count(int(payload.get("team", -1)), int(payload.get("count", 0)))
		"req_move":
			rpc_request_move_piece(_arr_to_vec(payload.get("from", null)), _arr_to_vec(payload.get("to", null)), str(payload.get("style", "")))
		"move_piece":
			rpc_move_piece(_arr_to_vec(payload.get("from", null)), _arr_to_vec(payload.get("to", null)), int(payload.get("team", 0)), str(payload.get("style", "")))
		"mine_blocked_king":
			rpc_landmine_blocked_king(_arr_to_vec(payload.get("cell", null)), int(payload.get("owner", 0)))
		"trap_triggered":
			rpc_trap_triggered(_arr_to_vec(payload.get("cell", null)), str(payload.get("type", "")), int(payload.get("owner", 0)))
		"req_card":
			rpc_request_card_action(str(payload.get("id", "")), _arr_to_vec(payload.get("a1", null)), _arr_to_vec(payload.get("a2", null)))
		"trap_occupied":
			rpc_trap_slot_occupied(_arr_to_vec(payload.get("cell", null)))
		"trap_placed_priv":
			rpc_hidden_trap_placed_private(_arr_to_vec(payload.get("cell", null)), str(payload.get("type", "")), int(payload.get("turns", 1)))
		"trap_placed_pub":
			rpc_hidden_trap_placed_public(int(payload.get("team", 0)), str(payload.get("id", "")), int(payload.get("energy", 0)), int(payload.get("plays", 0)))
		"expire_trap":
			rpc_expire_own_trap(_arr_to_vec(payload.get("cell", null)))
		"play_pub_card":
			rpc_play_public_card(int(payload.get("team", 0)), str(payload.get("id", "")), _arr_to_vec(payload.get("a1", null)), _arr_to_vec(payload.get("a2", null)), int(payload.get("energy", 0)), int(payload.get("plays", 0)))
		"req_end_turn":
			rpc_request_end_turn()
		"req_promote":
			rpc_request_promote_piece(_arr_to_vec(payload.get("cell", null)), str(payload.get("type", "queen")))
		"promote_piece":
			rpc_promote_piece(_arr_to_vec(payload.get("cell", null)), str(payload.get("type", "queen")), int(payload.get("team", 0)))
		"end_turn":
			rpc_end_turn(int(payload.get("next_team", 0)), int(payload.get("turn_count", 1)), int(payload.get("energy", 0)))
		"sync_king_cutin":
			rpc_sync_king_cutin(str(payload.get("attacker_type", "queen")), int(payload.get("winner", 0)), str(payload.get("reason", "")))
		"sync_timer":
			rpc_sync_timer(int(payload.get("team", 0)), float(payload.get("left", TURN_TIME_LIMIT)))
		"timeout_loss":
			rpc_timeout_loss(int(payload.get("loser", 0)))


func _net_start_match_all() -> void:
	if net_transport == NetTransport.TRANSPORT_RELAY:
		_relay_send("start_match", {})
		rpc_start_online_match()
	else:
		rpc_start_online_match.rpc()


func _net_expire_client_trap(cell: Vector2i) -> void:
	if net_transport == NetTransport.TRANSPORT_RELAY:
		_relay_send("expire_trap", {"cell": _vec_to_arr(cell)})
	elif client_peer_id != -1:
		rpc_expire_own_trap.rpc_id(client_peer_id, cell)


func _on_lobby_ai_requested() -> void:
	_close_enet_peer()
	game_mode = GameMode.MODE_VS_AI
	local_team = ChessRules.TEAM_WHITE
	board_flipped = false
	sfx.play("select", 0.03)
	_enter_game_view()
	_init_match_state()


func _on_lobby_local_requested() -> void:
	_close_enet_peer()
	game_mode = GameMode.MODE_LOCAL
	local_team = ChessRules.TEAM_WHITE
	board_flipped = false
	sfx.play("select", 0.03)
	_enter_game_view()
	_init_match_state()


func _on_lobby_cancel_requested() -> void:
	_close_enet_peer()
	game_mode = GameMode.MODE_LOCAL
	lobby_ui.reset_idle("Đã hủy kết nối. Chọn chế độ chơi mới!")


func _return_to_lobby_clicked() -> void:
	_close_enet_peer()
	game_mode = GameMode.MODE_LOCAL
	_show_lobby("Đã quay về sảnh chờ!")


func _on_peer_connected(peer_id: int) -> void:
	if game_mode == GameMode.MODE_ONLINE_HOST and client_peer_id == -1:
		client_peer_id = peer_id
		sfx.play("overdrive", 0.02)
		rpc_start_online_match.rpc()


func _on_peer_disconnected(peer_id: int) -> void:
	if game_mode == GameMode.MODE_ONLINE_HOST and peer_id == client_peer_id:
		_close_enet_peer()
		game_mode = GameMode.MODE_LOCAL
		_show_lobby("Đối thủ (Đen) đã rời phòng!")


func _on_connected_to_server() -> void:
	if game_mode == GameMode.MODE_ONLINE_CLIENT:
		lobby_ui.set_status("Đã kết nối! Đang vào bàn cờ...", COL_GREEN, true)


func _on_connection_failed() -> void:
	_close_enet_peer()
	game_mode = GameMode.MODE_LOCAL
	lobby_ui.reset_idle("Kết nối thất bại! Kiểm tra IP và đảm bảo Host đã mở phòng.")


func _on_server_disconnected() -> void:
	_close_enet_peer()
	game_mode = GameMode.MODE_LOCAL
	_show_lobby("Mất kết nối tới Host!")


func _is_online() -> bool:
	return game_mode == GameMode.MODE_ONLINE_HOST or game_mode == GameMode.MODE_ONLINE_CLIENT


func _is_vs_ai() -> bool:
	return game_mode == GameMode.MODE_VS_AI


func _can_local_act() -> bool:
	if game_over or is_busy or is_animating or is_promoting or is_drawing_intro:
		return false
	if game_mode == GameMode.MODE_LOCAL:
		return true
	return current_team == local_team


func _get_active_hand_team() -> int:
	if _is_online() or _is_vs_ai():
		return local_team
	return current_team


func _sender_to_team(sender_id: int) -> int:
	if sender_id == 1:
		return local_team
	if sender_id == client_peer_id:
		return ChessRules.opponent(local_team)
	return -1


# ==============================================================================
# SCENE & PERSONA UI SETUP
# ==============================================================================

func _setup_camera() -> void:
	camera = Camera2D.new()
	camera.position = Vector2(640.0, 360.0)
	camera.ignore_rotation = false
	camera.enabled = true
	add_child(camera)


func _setup_background() -> void:
	var bg_layer: CanvasLayer = CanvasLayer.new()
	bg_layer.layer = -2
	add_child(bg_layer)

	bg_canvas = Node2D.new()
	bg_layer.add_child(bg_canvas)
	bg_canvas.draw.connect(_draw_persona_backdrop)


func _draw_persona_backdrop() -> void:
	# Arena Mood Switch palettes: 0 = P3R Blue, 1 = P5R Phantom, 2 = Midnight Gold
	var top_col: Color = Color("#061021")
	var bot_col: Color = Color("#0e2f5c")
	var shard_accent: Color = Color(0.0, 0.85, 1.0, 0.085)
	var slash_accent: Color = COL_CYAN
	if not in_lobby:
		if _arena_mood == 1:
			top_col = Color("#0b060c")
			bot_col = Color("#3a0b1a")
			shard_accent = Color(1.0, 0.16, 0.37, 0.10)
			slash_accent = Color("#ff2a5f")
		elif _arena_mood == 2:
			top_col = Color("#0d0818")
			bot_col = Color("#2e1c47")
			shard_accent = Color(1.0, 0.83, 0.28, 0.09)
			slash_accent = Color("#ffd447")

	var bands: int = 8
	var band_h: float = 920.0 / float(bands)
	for bi: int in range(bands):
		var t: float = float(bi) / float(bands - 1)
		var bc: Color = top_col.lerp(bot_col, t)
		bg_canvas.draw_rect(Rect2(-80.0, -80.0 + float(bi) * band_h, 1520.0, band_h + 2.0), bc, true)

	# Dramatic diagonal glass shards
	var shard_shift: float = sin(_bg_time * 0.35) * 24.0
	var shard1: PackedVector2Array = PackedVector2Array([
		Vector2(-100.0, 560.0 + shard_shift),
		Vector2(690.0, -80.0),
		Vector2(980.0, -80.0),
		Vector2(180.0, 820.0),
	])
	bg_canvas.draw_colored_polygon(shard1, shard_accent)

	var shard2: PackedVector2Array = PackedVector2Array([
		Vector2(560.0 - shard_shift, 820.0),
		Vector2(1180.0, -80.0),
		Vector2(1460.0, -80.0),
		Vector2(860.0, 820.0),
	])
	bg_canvas.draw_colored_polygon(shard2, Color(slash_accent.r * 0.4, slash_accent.g * 0.5, slash_accent.b * 0.8, 0.14))

	# Razor slash lines
	var razor: PackedVector2Array = PackedVector2Array([
		Vector2(300.0, 820.0),
		Vector2(1020.0, -80.0),
		Vector2(1046.0, -80.0),
		Vector2(326.0, 820.0),
	])
	bg_canvas.draw_colored_polygon(razor, Color(slash_accent.r, slash_accent.g, slash_accent.b, 0.18))
	bg_canvas.draw_line(Vector2(300.0, 820.0), Vector2(1020.0, -80.0), Color(1.0, 1.0, 1.0, 0.16), 1.8)

	# Expanding concentric ripple circles
	var ripple_phase: float = fmod(_bg_time * 36.0, 180.0)
	for ri: int in range(5):
		var rad: float = 90.0 + float(ri) * 180.0 + ripple_phase
		var alpha_r: float = clampf(0.16 * (1.0 - rad / 1000.0), 0.02, 0.16)
		bg_canvas.draw_arc(Vector2(180.0, 620.0), rad, 0.0, TAU, 56, Color(slash_accent.r, slash_accent.g, slash_accent.b, alpha_r), 2.0)
		bg_canvas.draw_arc(Vector2(1080.0, 130.0), rad * 0.72, 0.0, TAU, 48, Color(1.0, 1.0, 1.0, alpha_r * 0.65), 1.6)

	# Rotating oversized chess silhouettes (interactive LobbyFloatingPieces handles Lobby!)
	var sil_alpha: float = 0.10
	var drift_y: float = sin(_bg_time * 0.45) * 20.0
	if in_lobby and lobby_pieces == null:
		_draw_bg_king_silhouette(Vector2(960.0, 390.0 - drift_y), 196.0, _bg_king_angle, Color(0.0, 0.85, 1.0, 0.16))
		_draw_bg_pawn_silhouette(Vector2(760.0, 560.0 + drift_y * 0.8), 118.0, _bg_pawn_angle, Color(1.0, 1.0, 1.0, 0.13))
	elif not in_lobby:
		_draw_bg_pawn_silhouette(Vector2(195.0, 290.0 + drift_y), 148.0, _bg_pawn_angle, Color(slash_accent.r, slash_accent.g, slash_accent.b, sil_alpha))
		_draw_bg_king_silhouette(Vector2(1100.0, 320.0 - drift_y), 142.0, _bg_king_angle, Color(1.0, 1.0, 1.0, sil_alpha * 0.88))
		_draw_bg_pawn_silhouette(Vector2(370.0 + sin(_bg_time * 0.3) * 26.0, 115.0), 66.0, -_bg_pawn_angle * 1.4, Color(slash_accent.r, slash_accent.g, slash_accent.b, sil_alpha * 0.9))

	# Scrolling cyan halftone dots on left & right wings (skip hidden areas under board & card tray)
	var dot_scroll: float = fmod(_bg_time * 18.0, 44.0)
	for gx: int in range(0, 31):
		var px: float = float(gx) * 44.0
		var in_board_x: bool = (not in_lobby) and px > 404.0 and px < 876.0
		var dist_edge: float = 1.0 - clampf(minf(px, 1280.0 - px) / 420.0, 0.0, 1.0)
		var r: float = 1.8 + dist_edge * 3.4
		var dot_col: Color = Color(COL_CYAN.r, COL_CYAN.g, COL_CYAN.b, 0.09 + dist_edge * 0.12)
		for gy: int in range(-1, 18):
			var py: float = float(gy) * 44.0 + dot_scroll
			if not in_lobby:
				if py > 514.0:
					continue
				if in_board_x and py > 44.0 and py < 488.0:
					continue
			bg_canvas.draw_circle(Vector2(px, py), r, dot_col)

	if not in_lobby:
		var tray_shadow: PackedVector2Array = PackedVector2Array([
			Vector2(-40.0, 514.0),
			Vector2(1340.0, 496.0),
			Vector2(1340.0, 780.0),
			Vector2(-40.0, 780.0),
		])
		bg_canvas.draw_colored_polygon(tray_shadow, COL_CYAN)
		var tray: PackedVector2Array = PackedVector2Array([
			Vector2(-40.0, 520.0),
			Vector2(1340.0, 502.0),
			Vector2(1340.0, 780.0),
			Vector2(-40.0, 780.0),
		])
		bg_canvas.draw_colored_polygon(tray, Color("#06101e"))


func _draw_bg_pawn_silhouette(center: Vector2, s: float, rot: float, col: Color) -> void:
	bg_canvas.draw_set_transform(center, rot, Vector2.ONE)
	var body: PackedVector2Array = PackedVector2Array([
		Vector2(-s * 0.56, s * 0.68),
		Vector2(s * 0.56, s * 0.68),
		Vector2(s * 0.42, s * 0.30),
		Vector2(s * 0.22, -s * 0.12),
		Vector2(-s * 0.22, -s * 0.12),
		Vector2(-s * 0.42, s * 0.30),
	])
	bg_canvas.draw_colored_polygon(body, col)
	bg_canvas.draw_circle(Vector2(0.0, -s * 0.42), s * 0.30, col)
	bg_canvas.draw_arc(Vector2(0.0, -s * 0.42), s * 0.30, 0.0, TAU, 28, Color(col.r, col.g, col.b, col.a * 1.4), 2.0)
	bg_canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_bg_king_silhouette(center: Vector2, s: float, rot: float, col: Color) -> void:
	bg_canvas.draw_set_transform(center, rot, Vector2.ONE)
	bg_canvas.draw_rect(Rect2(-s * 0.10, -s * 1.12, s * 0.20, s * 0.44), col, true)
	bg_canvas.draw_rect(Rect2(-s * 0.26, -s * 0.96, s * 0.52, s * 0.16), col, true)
	var body: PackedVector2Array = PackedVector2Array([
		Vector2(-s * 0.66, s * 0.66),
		Vector2(s * 0.66, s * 0.66),
		Vector2(s * 0.54, s * 0.28),
		Vector2(s * 0.66, -s * 0.36),
		Vector2(s * 0.26, -s * 0.18),
		Vector2(0.0, -s * 0.68),
		Vector2(-s * 0.26, -s * 0.18),
		Vector2(-s * 0.66, -s * 0.36),
		Vector2(-s * 0.54, s * 0.28),
	])
	bg_canvas.draw_colored_polygon(body, col)
	bg_canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _setup_world_layers() -> void:
	board_drawer = Node2D.new()
	board_drawer.z_index = 2
	add_child(board_drawer)
	board_drawer.draw.connect(_draw_board)

	pieces_layer = Node2D.new()
	pieces_layer.z_index = 6
	add_child(pieces_layer)

	fx_layer = Node2D.new()
	fx_layer.z_index = 20
	add_child(fx_layer)


func _setup_sfx() -> void:
	sfx = RetroSFX.new()
	add_child(sfx)
	sfx.set_volume_linear(GameSettings.sfx_volume)
	bgm_player = BGMPlayer.new()
	add_child(bgm_player)


func _setup_hud() -> void:
	hud_layer = CanvasLayer.new()
	hud_layer.layer = 5
	add_child(hud_layer)

	# --- TOP DIAGONAL TURN SLASH BANNER ---
	turn_banner_node = Node2D.new()
	turn_banner_node.z_index = 30
	hud_layer.add_child(turn_banner_node)
	turn_banner_node.draw.connect(_draw_top_turn_banner)

	# --- LEFT PANEL: WHITE / TRẮNG ---
	panel_white = PersonaPanel.new()
	panel_white.position = Vector2(22.0, 50.0)
	panel_white.size = Vector2(362.0, 444.0)
	panel_white.configure(Color("#0a1628"), COL_WHITE, COL_CYAN, COL_CYAN, 18.0, Vector2(9.0, 9.0), true)
	panel_white.visible = not GameSettings.compact_mode
	hud_layer.add_child(panel_white)

	var wvb: VBoxContainer = VBoxContainer.new()
	wvb.position = Vector2(28.0, 14.0)
	wvb.size = Vector2(308.0, 416.0)
	wvb.add_theme_constant_override("separation", 4)
	panel_white.add_child(wvb)

	var lbl_w_hdr: Label = _make_label("PHE TRẮNG  //  WHITE", 24, COL_WHITE, HORIZONTAL_ALIGNMENT_LEFT)
	lbl_w_hdr.add_theme_font_override("font", GameFontsScript.get_display_font())
	wvb.add_child(lbl_w_hdr)
	lbl_white_role = _make_label("", 12, COL_CYAN, HORIZONTAL_ALIGNMENT_LEFT)
	wvb.add_child(lbl_white_role)
	lbl_white_turn = _make_label("▶ ĐANG ĐI", 13, COL_YELLOW, HORIZONTAL_ALIGNMENT_LEFT)
	wvb.add_child(lbl_white_turn)
	lbl_panel_timer_white = _make_label("50s", 22, COL_CYAN, HORIZONTAL_ALIGNMENT_LEFT)
	lbl_panel_timer_white.add_theme_font_override("font", GameFontsScript.get_display_font())
	wvb.add_child(lbl_panel_timer_white)
	lbl_white_check = _make_label("", 14, COL_RED, HORIZONTAL_ALIGNMENT_LEFT)
	wvb.add_child(lbl_white_check)

	wvb.add_child(_make_slash_divider(COL_CYAN))

	var w_e_row: HBoxContainer = HBoxContainer.new()
	wvb.add_child(w_e_row)
	var w_ecap: Label = _make_label("ENERGY // ĐIỂM", 11, COL_TEXT_DIM, HORIZONTAL_ALIGNMENT_LEFT)
	w_ecap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl_white_energy_num = _make_label("2 / 10", 20, COL_CYAN, HORIZONTAL_ALIGNMENT_RIGHT)
	lbl_white_energy_num.add_theme_font_override("font", GameFontsScript.get_display_font())
	w_e_row.add_child(w_ecap)
	w_e_row.add_child(lbl_white_energy_num)

	bar_white_energy = PersonaEnergyBar.new()
	bar_white_energy.custom_minimum_size = Vector2(0.0, 26.0)
	bar_white_energy.active_color = COL_CYAN
	bar_white_energy.secondary_color = COL_YELLOW
	wvb.add_child(bar_white_energy)

	lbl_white_plays = _make_label("LƯỢT BÀI: 1", 13, COL_GREEN, HORIZONTAL_ALIGNMENT_LEFT)
	wvb.add_child(lbl_white_plays)
	lbl_white_deck = _make_label("BỘ BÀI: 12   |   BỎ: 0", 12, COL_TEXT_DIM, HORIZONTAL_ALIGNMENT_LEFT)
	wvb.add_child(lbl_white_deck)

	strip_white_backs = CardBackStrip.new()
	strip_white_backs.custom_minimum_size = Vector2(0.0, 52.0)
	strip_white_backs.set_count(4, COL_CYAN)
	wvb.add_child(strip_white_backs)

	wvb.add_child(_make_slash_divider(Color("#3b3945")))
	wvb.add_child(_make_label("ĐÃ HẠ (ĐEN):", 11, COL_TEXT_DIM, HORIZONTAL_ALIGNMENT_LEFT))
	lbl_white_cap = _make_label("—", 14, COL_WHITE, HORIZONTAL_ALIGNMENT_LEFT)
	lbl_white_cap.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	wvb.add_child(lbl_white_cap)

	var w_sp: Control = Control.new()
	w_sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	wvb.add_child(w_sp)

	var w_util_row: HBoxContainer = HBoxContainer.new()
	w_util_row.add_theme_constant_override("separation", 10)
	wvb.add_child(w_util_row)

	btn_flip = PersonaButton.new()
	btn_flip.custom_minimum_size = Vector2(146.0, 38.0)
	btn_flip.size = Vector2(146.0, 38.0)
	btn_flip.configure("XOAY BÀN", Color("#1d1b22"), COL_CYAN, COL_CYAN, COL_CYAN, COL_BG_DARK, COL_WHITE, Color("#050505"), 12, 10.0)
	btn_flip.pressed.connect(_on_flip_board_pressed)
	w_util_row.add_child(btn_flip)

	btn_lobby = PersonaButton.new()
	btn_lobby.custom_minimum_size = Vector2(146.0, 38.0)
	btn_lobby.size = Vector2(146.0, 38.0)
	btn_lobby.configure("SẢNH / LOBBY", Color("#1d1b22"), COL_YELLOW, COL_YELLOW, COL_YELLOW, COL_BG_DARK, COL_WHITE, Color("#050505"), 12, 10.0)
	btn_lobby.pressed.connect(_return_to_lobby_clicked)
	w_util_row.add_child(btn_lobby)

	# --- RIGHT PANEL: BLACK / ĐEN ---
	panel_black = PersonaPanel.new()
	panel_black.position = Vector2(896.0, 50.0)
	panel_black.size = Vector2(362.0, 444.0)
	panel_black.configure(Color("#0a1628"), COL_WHITE, COL_BLUE, COL_BLUE, 18.0, Vector2(9.0, 9.0), true)
	panel_black.visible = not GameSettings.compact_mode
	hud_layer.add_child(panel_black)

	var bvb: VBoxContainer = VBoxContainer.new()
	bvb.position = Vector2(28.0, 14.0)
	bvb.size = Vector2(308.0, 416.0)
	bvb.add_theme_constant_override("separation", 4)
	panel_black.add_child(bvb)

	var lbl_b_hdr: Label = _make_label("PHE ĐEN  //  BLACK", 24, COL_RED, HORIZONTAL_ALIGNMENT_LEFT)
	lbl_b_hdr.add_theme_font_override("font", GameFontsScript.get_display_font())
	bvb.add_child(lbl_b_hdr)
	lbl_black_role = _make_label("", 12, COL_RED, HORIZONTAL_ALIGNMENT_LEFT)
	bvb.add_child(lbl_black_role)
	lbl_panel_timer_black = _make_label("50s", 22, COL_RED, HORIZONTAL_ALIGNMENT_LEFT)
	lbl_panel_timer_black.add_theme_font_override("font", GameFontsScript.get_display_font())
	bvb.add_child(lbl_panel_timer_black)
	lbl_black_turn = _make_label("CHỜ LƯỢT...", 13, COL_TEXT_DIM, HORIZONTAL_ALIGNMENT_LEFT)
	bvb.add_child(lbl_black_turn)
	lbl_black_check = _make_label("", 14, COL_YELLOW, HORIZONTAL_ALIGNMENT_LEFT)
	bvb.add_child(lbl_black_check)

	bvb.add_child(_make_slash_divider(COL_RED))

	var b_e_row: HBoxContainer = HBoxContainer.new()
	bvb.add_child(b_e_row)
	var b_ecap: Label = _make_label("ENERGY // ĐIỂM", 11, COL_TEXT_DIM, HORIZONTAL_ALIGNMENT_LEFT)
	b_ecap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl_black_energy_num = _make_label("2 / 10", 20, COL_RED, HORIZONTAL_ALIGNMENT_RIGHT)
	lbl_black_energy_num.add_theme_font_override("font", GameFontsScript.get_display_font())
	b_e_row.add_child(b_ecap)
	b_e_row.add_child(lbl_black_energy_num)

	bar_black_energy = PersonaEnergyBar.new()
	bar_black_energy.custom_minimum_size = Vector2(0.0, 26.0)
	bar_black_energy.active_color = COL_RED
	bar_black_energy.secondary_color = COL_YELLOW
	bvb.add_child(bar_black_energy)

	lbl_black_plays = _make_label("LƯỢT BÀI: 0", 13, COL_TEXT_DIM, HORIZONTAL_ALIGNMENT_LEFT)
	bvb.add_child(lbl_black_plays)
	lbl_black_deck = _make_label("BỘ BÀI: 12   |   BỎ: 0", 12, COL_TEXT_DIM, HORIZONTAL_ALIGNMENT_LEFT)
	bvb.add_child(lbl_black_deck)

	strip_black_backs = CardBackStrip.new()
	strip_black_backs.custom_minimum_size = Vector2(0.0, 52.0)
	strip_black_backs.set_count(4, COL_RED)
	bvb.add_child(strip_black_backs)

	bvb.add_child(_make_slash_divider(Color("#3b3945")))
	bvb.add_child(_make_label("ĐÃ HẠ (TRẮNG):", 11, COL_TEXT_DIM, HORIZONTAL_ALIGNMENT_LEFT))
	lbl_black_cap = _make_label("—", 14, COL_WHITE, HORIZONTAL_ALIGNMENT_LEFT)
	lbl_black_cap.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bvb.add_child(lbl_black_cap)

	var b_sp: Control = Control.new()
	b_sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bvb.add_child(b_sp)

	lbl_log = _make_label("TRẮNG ĐI TRƯỚC!", 11, COL_YELLOW, HORIZONTAL_ALIGNMENT_LEFT)
	lbl_log.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bvb.add_child(lbl_log)

	var b_btns: HBoxContainer = HBoxContainer.new()
	b_btns.add_theme_constant_override("separation", 10)
	bvb.add_child(b_btns)

	btn_restart = PersonaButton.new()
	btn_restart.custom_minimum_size = Vector2(146.0, 38.0)
	btn_restart.size = Vector2(146.0, 38.0)
	btn_restart.configure("VÁN MỚI", Color("#1d1b22"), COL_WHITE, COL_WHITE, COL_RED, COL_WHITE, COL_WHITE, Color("#050505"), 12, 10.0)
	btn_restart.pressed.connect(_on_restart_pressed)
	b_btns.add_child(btn_restart)

	btn_mute = PersonaButton.new()
	btn_mute.custom_minimum_size = Vector2(146.0, 38.0)
	btn_mute.size = Vector2(146.0, 38.0)
	btn_mute.configure("SFX: ON", Color("#1d1b22"), COL_GREEN, COL_GREEN, COL_GREEN, COL_BG_DARK, COL_WHITE, Color("#050505"), 12, 10.0)
	btn_mute.pressed.connect(_on_toggle_mute)
	b_btns.add_child(btn_mute)

	var bgm_row: HBoxContainer = HBoxContainer.new()
	bgm_row.add_theme_constant_override("separation", 10)
	bvb.add_child(bgm_row)

	btn_bgm = PersonaButton.new()
	btn_bgm.custom_minimum_size = Vector2(118.0, 32.0)
	btn_bgm.size = Vector2(118.0, 32.0)
	var bgm_label_init: String = "BGM: ON" if (bgm_player != null and bgm_player.has_track) else "BGM: NO FILE"
	btn_bgm.configure(bgm_label_init, Color("#1d1b22"), COL_YELLOW, COL_YELLOW, COL_YELLOW, COL_BG_DARK, COL_WHITE, Color("#050505"), 11, 8.0)
	btn_bgm.pressed.connect(_on_toggle_bgm)
	bgm_row.add_child(btn_bgm)

	sld_bgm = HSlider.new()
	sld_bgm.min_value = 0.0
	sld_bgm.max_value = 1.0
	sld_bgm.step = 0.05
	sld_bgm.value = 0.55
	sld_bgm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sld_bgm.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sld_bgm.focus_mode = Control.FOCUS_NONE
	sld_bgm.value_changed.connect(_on_bgm_volume_changed)
	bgm_row.add_child(sld_bgm)

	# --- BOTTOM HAND INFO (LEFT) ---
	var hand_badge: PersonaPanel = PersonaPanel.new()
	hand_badge.position = Vector2(22.0, 538.0)
	hand_badge.size = Vector2(252.0, 148.0)
	hand_badge.configure(Color("#0a1628"), COL_CYAN, COL_BLUE, COL_CYAN, 16.0, Vector2(7.0, 7.0), true)
	hud_layer.add_child(hand_badge)

	var hb_vb: VBoxContainer = VBoxContainer.new()
	hb_vb.position = Vector2(22.0, 18.0)
	hb_vb.size = Vector2(208.0, 118.0)
	hb_vb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb_vb.add_theme_constant_override("separation", 5)
	hand_badge.add_child(hb_vb)
	lbl_hand_you = _make_label("LOCAL 2P", 11, COL_YELLOW, HORIZONTAL_ALIGNMENT_CENTER)
	hb_vb.add_child(lbl_hand_you)
	lbl_hand_header = _make_label("TRẮNG", 28, COL_CYAN, HORIZONTAL_ALIGNMENT_CENTER)
	lbl_hand_header.add_theme_font_override("font", GameFontsScript.get_display_font())
	hb_vb.add_child(lbl_hand_header)
	lbl_hand_plays = _make_label("CÒN 1 LƯỢT BÀI", 12, COL_YELLOW, HORIZONTAL_ALIGNMENT_CENTER)
	hb_vb.add_child(lbl_hand_plays)
	hb_vb.add_child(_make_label("1–4: CHỌN  |  ESC: HỦY", 10, COL_TEXT_DIM, HORIZONTAL_ALIGNMENT_CENTER))

	# --- BOTTOM ACTION BUTTONS (RIGHT) ---
	btn_end_turn = PersonaButton.new()
	btn_end_turn.position = Vector2(996.0, 526.0)
	btn_end_turn.size = Vector2(256.0, 62.0)
	btn_end_turn.rotation = -0.06
	btn_end_turn.configure("END TURN  ▶", COL_RED, COL_WHITE, COL_WHITE, COL_WHITE, COL_BG_DARK, COL_RED, COL_BG_DARK, 18, 16.0)
	btn_end_turn.pressed.connect(_on_end_turn_pressed)
	hud_layer.add_child(btn_end_turn)

	btn_cancel = PersonaButton.new()
	btn_cancel.position = Vector2(1012.0, 600.0)
	btn_cancel.size = Vector2(224.0, 40.0)
	btn_cancel.rotation = -0.04
	btn_cancel.configure("HỦY CHỌN", Color("#1b1a22"), COL_WHITE, COL_WHITE, COL_YELLOW, COL_BG_DARK, COL_BG_DARK, COL_BG_DARK, 13, 12.0)
	btn_cancel.pressed.connect(_clear_all_selections)
	hud_layer.add_child(btn_cancel)

	btn_auto_end = PersonaButton.new()
	btn_auto_end.position = Vector2(1018.0, 650.0)
	btn_auto_end.size = Vector2(212.0, 34.0)
	btn_auto_end.rotation = -0.03
	btn_auto_end.configure("AUTO END: ON", Color("#1b1a22"), COL_GREEN, COL_GREEN, COL_GREEN, COL_BG_DARK, COL_WHITE, COL_BG_DARK, 12, 10.0)
	btn_auto_end.pressed.connect(_on_toggle_auto_end)
	hud_layer.add_child(btn_auto_end)

	# --- HAND CARD LAYER ---
	hand_layer = Control.new()
	hand_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	hand_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_layer.add_child(hand_layer)

	# --- CUT-IN BANNER LAYER ---
	cutin_layer = CanvasLayer.new()
	cutin_layer.layer = 25
	add_child(cutin_layer)

	_screen_flash_rect = ColorRect.new()
	_screen_flash_rect.color = Color(1.0, 1.0, 1.0, 0.0)
	_screen_flash_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_screen_flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cutin_layer.add_child(_screen_flash_rect)

	# --- FINISHER DIRECTOR (4 distinct animations + slow-mo + promotion pillar) ---
	finisher_dir = FinisherDirector.new()
	add_child(finisher_dir)
	finisher_dir.setup(
		fx_layer,
		cutin_layer,
		camera,
		sfx,
		bgm_player,
		Callable(self, "_spawn_cut_in"),
		Callable(self, "_add_screen_shake"),
		Callable(self, "_add_vertical_bounce"),
		Callable(self, "_spawn_floating_text"),
		Callable(self, "_add_battle_scar"),
		Callable(self, "_quake_neighbor_pieces")
	)

	# --- CHECKMATE / KING CAPTURE CHARACTER CUT-IN LAYER ---
	king_cutin = KingCutInScript.new()
	add_child(king_cutin)

	# --- VICTORY / DRAW OVERLAY ---
	overlay_panel = PersonaPanel.new()
	overlay_panel.position = Vector2(405.0, 142.0)
	overlay_panel.size = Vector2(470.0, 268.0)
	overlay_panel.configure(Color("#0d0d0d"), COL_YELLOW, COL_RED, COL_RED, 22.0, Vector2(12.0, 12.0), true)
	overlay_panel.visible = false
	hud_layer.add_child(overlay_panel)

	var ov_vb: VBoxContainer = VBoxContainer.new()
	ov_vb.position = Vector2(36.0, 24.0)
	ov_vb.size = Vector2(398.0, 220.0)
	ov_vb.add_theme_constant_override("separation", 10)
	ov_vb.alignment = BoxContainer.ALIGNMENT_CENTER
	overlay_panel.add_child(ov_vb)

	lbl_overlay_title = _make_label("TRẮNG THẮNG!", 44, COL_YELLOW, HORIZONTAL_ALIGNMENT_CENTER)
	lbl_overlay_title.add_theme_font_override("font", GameFontsScript.get_accent_font())
	ov_vb.add_child(lbl_overlay_title)
	lbl_overlay_sub = _make_label("CHIẾU BÍ!", 16, COL_WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	lbl_overlay_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ov_vb.add_child(lbl_overlay_sub)
	lbl_rematch_status = _make_label("", 13, COL_CYAN, HORIZONTAL_ALIGNMENT_CENTER)
	lbl_rematch_status.visible = false
	ov_vb.add_child(lbl_rematch_status)

	var ov_btns: HBoxContainer = HBoxContainer.new()
	ov_btns.alignment = BoxContainer.ALIGNMENT_CENTER
	ov_btns.add_theme_constant_override("separation", 14)
	ov_vb.add_child(ov_btns)

	btn_overlay_restart = PersonaButton.new()
	btn_overlay_restart.custom_minimum_size = Vector2(186.0, 48.0)
	btn_overlay_restart.size = Vector2(186.0, 48.0)
	btn_overlay_restart.configure("CHƠI LẠI  ▶", COL_RED, COL_WHITE, COL_WHITE, COL_WHITE, COL_BG_DARK, COL_RED, Color("#050505"), 15, 12.0)
	btn_overlay_restart.pressed.connect(_on_restart_pressed)
	ov_btns.add_child(btn_overlay_restart)

	btn_overlay_lobby = PersonaButton.new()
	btn_overlay_lobby.custom_minimum_size = Vector2(150.0, 48.0)
	btn_overlay_lobby.size = Vector2(150.0, 48.0)
	btn_overlay_lobby.configure("SẢNH CHỜ", Color("#102542"), COL_WHITE, COL_WHITE, COL_YELLOW, COL_BG_DARK, COL_BG_DARK, Color("#050a14"), 15, 10.0)
	btn_overlay_lobby.pressed.connect(_return_to_lobby_clicked)
	ov_btns.add_child(btn_overlay_lobby)

	# --- TOP-RIGHT QUICK GUIDE [?] & MENU [ESC] BUTTONS ---
	btn_guide_hud = PersonaButton.new()
	btn_guide_hud.position = Vector2(1062.0, 8.0)
	btn_guide_hud.size = Vector2(40.0, 34.0)
	btn_guide_hud.configure("?", COL_NAVY_MID, COL_CYAN, COL_CYAN, COL_CYAN, COL_BG_DARK, COL_WHITE, COL_BG_DARK, 16, 8.0)
	btn_guide_hud.pressed.connect(func() -> void:
		if lobby_ui != null:
			lobby_ui.open_guide(1, _is_online(), true) # Opens straight to Tab 2: LÁ BÀI / CARDS
	)
	hud_layer.add_child(btn_guide_hud)

	btn_menu = PersonaButton.new()
	btn_menu.position = Vector2(1110.0, 8.0)
	btn_menu.size = Vector2(146.0, 34.0)
	btn_menu.configure(GameSettings.text("menu_btn"), COL_NAVY_MID, COL_WHITE, COL_CYAN, COL_CYAN, COL_BG_DARK, COL_WHITE, COL_BG_DARK, 12, 10.0)
	btn_menu.pressed.connect(func() -> void: _open_pause_menu("settings"))
	hud_layer.add_child(btn_menu)

	# --- COMPACT MODE MINI ENERGY PILLS (shown when side panels are hidden) ---
	compact_white_panel = PersonaPanel.new()
	compact_white_panel.position = Vector2(22.0, 12.0)
	compact_white_panel.size = Vector2(266.0, 68.0)
	compact_white_panel.configure(Color("#0a1628"), COL_CYAN, COL_BLUE, COL_CYAN, 14.0, Vector2(5.0, 5.0), false)
	compact_white_panel.visible = GameSettings.compact_mode
	hud_layer.add_child(compact_white_panel)
	lbl_cmp_white = _make_label("TRẮNG: 2/10", 16, COL_WHITE, HORIZONTAL_ALIGNMENT_LEFT)
	lbl_cmp_white.add_theme_font_override("font", GameFontsScript.get_display_font())
	lbl_cmp_white.position = Vector2(20.0, 8.0)
	lbl_cmp_white.size = Vector2(220.0, 20.0)
	compact_white_panel.add_child(lbl_cmp_white)
	bar_cmp_white = PersonaEnergyBar.new()
	bar_cmp_white.position = Vector2(18.0, 32.0)
	bar_cmp_white.size = Vector2(226.0, 24.0)
	bar_cmp_white.active_color = COL_CYAN
	bar_cmp_white.secondary_color = COL_YELLOW
	compact_white_panel.add_child(bar_cmp_white)

	compact_black_panel = PersonaPanel.new()
	compact_black_panel.position = Vector2(992.0, 48.0)
	compact_black_panel.size = Vector2(266.0, 68.0)
	compact_black_panel.configure(Color("#0a1628"), COL_RED, COL_BG_DARK, COL_RED, 14.0, Vector2(5.0, 5.0), false)
	compact_black_panel.visible = GameSettings.compact_mode
	hud_layer.add_child(compact_black_panel)
	lbl_cmp_black = _make_label("ĐEN: 2/10", 16, COL_WHITE, HORIZONTAL_ALIGNMENT_LEFT)
	lbl_cmp_black.add_theme_font_override("font", GameFontsScript.get_display_font())
	lbl_cmp_black.position = Vector2(20.0, 8.0)
	lbl_cmp_black.size = Vector2(220.0, 20.0)
	compact_black_panel.add_child(lbl_cmp_black)
	bar_cmp_black = PersonaEnergyBar.new()
	bar_cmp_black.position = Vector2(18.0, 32.0)
	bar_cmp_black.size = Vector2(226.0, 24.0)
	bar_cmp_black.active_color = COL_RED
	bar_cmp_black.secondary_color = COL_YELLOW
	compact_black_panel.add_child(bar_cmp_black)

	# --- COMPACT MODE 50s TURN TIMER PILLS (clear of board, cards & Dealer!) ---
	timer_pill_white = PersonaPanel.new()
	timer_pill_white.position = Vector2(22.0, 86.0)
	timer_pill_white.size = Vector2(114.0, 38.0)
	timer_pill_white.configure(Color("#0a1628"), COL_CYAN, COL_BLUE, COL_CYAN, 10.0, Vector2(4.0, 4.0), false)
	timer_pill_white.visible = GameSettings.compact_mode
	hud_layer.add_child(timer_pill_white)
	lbl_timer_white = _make_label("50s", 24, COL_WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	lbl_timer_white.add_theme_font_override("font", GameFontsScript.get_display_font())
	lbl_timer_white.position = Vector2(6.0, 2.0)
	lbl_timer_white.size = Vector2(102.0, 34.0)
	lbl_timer_white.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	timer_pill_white.add_child(lbl_timer_white)

	timer_pill_black = PersonaPanel.new()
	timer_pill_black.position = Vector2(1144.0, 122.0)
	timer_pill_black.size = Vector2(114.0, 38.0)
	timer_pill_black.configure(Color("#0a1628"), COL_RED, COL_BG_DARK, COL_RED, 10.0, Vector2(4.0, 4.0), false)
	timer_pill_black.visible = GameSettings.compact_mode
	hud_layer.add_child(timer_pill_black)
	lbl_timer_black = _make_label("50s", 24, COL_WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	lbl_timer_black.add_theme_font_override("font", GameFontsScript.get_display_font())
	lbl_timer_black.position = Vector2(6.0, 2.0)
	lbl_timer_black.size = Vector2(102.0, 34.0)
	lbl_timer_black.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	timer_pill_black.add_child(lbl_timer_black)

	# Compact 4-line Action Log (left edge — never covers board, hand, or Dealer!)
	_action_log_panel = PersonaPanel.new()
	_action_log_panel.position = Vector2(22.0, 138.0)
	_action_log_panel.size = Vector2(284.0, 114.0)
	_action_log_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_action_log_panel.configure(Color(0.03, 0.07, 0.14, 0.88), COL_CYAN, Color("#1f3a5f"), COL_CYAN, 10.0, Vector2(4.0, 4.0), false)
	hud_layer.add_child(_action_log_panel)
	_lbl_action_log_title = _make_label(GameSettings.text("log_title"), 11, COL_CYAN, HORIZONTAL_ALIGNMENT_LEFT)
	_lbl_action_log_title.position = Vector2(14.0, 6.0)
	_lbl_action_log_title.size = Vector2(256.0, 16.0)
	_lbl_action_log_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_action_log_panel.add_child(_lbl_action_log_title)
	_action_log_labels.clear()
	for li: int in range(4):
		var log_l: Label = _make_label("", 11, COL_WHITE, HORIZONTAL_ALIGNMENT_LEFT)
		log_l.add_theme_font_override("font", GameFontsScript.get_body_font())
		log_l.position = Vector2(14.0, 24.0 + float(li) * 20.0)
		log_l.size = Vector2(256.0, 19.0)
		log_l.clip_text = true
		log_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_action_log_panel.add_child(log_l)
		_action_log_labels.append(log_l)

	# 10-second tension red screen-edge warning border (strictly below modals!)
	_timer_danger_overlay = Control.new()
	_timer_danger_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_timer_danger_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_timer_danger_overlay.visible = false
	_timer_danger_overlay.draw.connect(_draw_timer_danger_overlay)
	hud_layer.add_child(_timer_danger_overlay)

	# --- INDEPENDENT ANIME DEALER LAYER (separate from Left/Right side panels!) ---
	dealer_layer = CanvasLayer.new()
	dealer_layer.layer = 12
	dealer_layer.visible = false
	add_child(dealer_layer)
	dealer = DealerCompanion.new()
	dealer.position = Vector2(36.0, 336.0)
	dealer_layer.add_child(dealer)

	# --- BOARD-EDGE INTERACTIVE PROPS (visible in Compact Mode!) ---
	props_layer = CanvasLayer.new()
	props_layer.layer = 11
	props_layer.visible = false
	add_child(props_layer)
	arena_props = ArenaProps.new()
	arena_props.sfx = sfx
	arena_props.mood_changed.connect(_on_arena_mood_changed)
	props_layer.add_child(arena_props)

	# --- MASTER DUEL CARD FLY LAYER (above board & hand, below Pause Menu!) ---
	card_fly_layer = CanvasLayer.new()
	card_fly_layer.layer = 22
	card_fly_layer.visible = false
	add_child(card_fly_layer)

	deck_player_ui = DeckStackUI.new()
	deck_player_ui.position = Vector2(306.0, 618.0)
	deck_player_ui.configure(COL_CYAN, 0.86)
	card_fly_layer.add_child(deck_player_ui)

	deck_opp_ui = DeckStackUI.new()
	deck_opp_ui.position = Vector2(922.0, 172.0)
	deck_opp_ui.configure(COL_RED, 0.72)
	card_fly_layer.add_child(deck_opp_ui)

	draw_dir = CardDrawDirector.new()
	add_child(draw_dir)
	draw_dir.setup(card_fly_layer, sfx)


func _setup_pause_menu() -> void:
	pause_layer = CanvasLayer.new()
	pause_layer.layer = 30
	add_child(pause_layer)

	pause_menu = PauseMenu.new()
	pause_menu.resume_requested.connect(_close_pause_menu)
	pause_menu.restart_requested.connect(func() -> void:
		_close_pause_menu()
		_on_restart_pressed()
	)
	pause_menu.lobby_requested.connect(func() -> void:
		_close_pause_menu()
		_return_to_lobby_clicked()
	)
	pause_menu.bgm_volume_changed.connect(_on_bgm_volume_changed)
	pause_menu.sfx_volume_changed.connect(_on_sfx_volume_changed)
	pause_menu.language_changed.connect(_on_language_changed)
	pause_menu.compact_mode_changed.connect(_on_compact_mode_changed)
	pause_layer.add_child(pause_menu)


func _open_lobby_settings() -> void:
	if pause_menu == null:
		return
	var has_b: bool = (bgm_player != null and bgm_player.has_track)
	pause_menu.open_menu([], [], has_b, "settings", true)
	sfx.play("select", 0.03)


func _open_pause_menu(start_tab: String = "settings") -> void:
	if in_lobby or pause_menu == null:
		return
	var team_idx: int = _get_active_hand_team()
	var d_list: Array = _safe_array_at(decks, team_idx)
	var dis_list: Array = _safe_array_at(discards, team_idx)
	var has_b: bool = (bgm_player != null and bgm_player.has_track)
	pause_menu.open_menu(d_list, dis_list, has_b, start_tab, false)
	sfx.play("select", 0.03)


func _close_pause_menu() -> void:
	if pause_menu != null:
		pause_menu.close_menu()
	sfx.play("hover", 0.03)


func _on_sfx_volume_changed(val: float) -> void:
	GameSettings.sfx_volume = val
	if sfx != null:
		sfx.set_volume_linear(val)


func _on_language_changed() -> void:
	if lobby_ui != null:
		lobby_ui.refresh_language()
	if btn_menu != null:
		btn_menu.set_text(GameSettings.text("menu_btn"))
	if btn_cancel != null:
		btn_cancel.set_text(GameSettings.text("cancel"))
	if btn_flip != null:
		btn_flip.set_text(GameSettings.text("flip_board"))
	if btn_auto_end != null:
		btn_auto_end.set_text(GameSettings.text("auto_end_on") if auto_end_turn else GameSettings.text("auto_end_off"))
	for c_ui: CardUI in hand_cards:
		if c_ui != null and is_instance_valid(c_ui):
			c_ui.queue_redraw()
	if dealer != null:
		dealer.refresh_language_default()
	if _lbl_action_log_title != null:
		_lbl_action_log_title.text = GameSettings.text("log_title")
	_refresh_rematch_ui()
	if not in_lobby:
		_refresh_hud()


func _apply_compact_mode(enabled: bool) -> void:
	if panel_white != null:
		panel_white.visible = not enabled
	if panel_black != null:
		panel_black.visible = not enabled
	if compact_white_panel != null:
		compact_white_panel.visible = enabled
	if compact_black_panel != null:
		compact_black_panel.visible = enabled
	if timer_pill_white != null:
		timer_pill_white.visible = enabled
	if timer_pill_black != null:
		timer_pill_black.visible = enabled
	if _action_log_panel != null:
		_action_log_panel.position = Vector2(22.0, 138.0) if enabled else Vector2(22.0, 426.0)
		_action_log_panel.size = Vector2(284.0, 114.0) if enabled else Vector2(284.0, 108.0)
	if arena_props != null:
		arena_props.visible = enabled
	# DealerCompanion ALWAYS stays visible — just repositions & enlarges when panels hide!
	_reposition_dealer(enabled)


func _on_arena_mood_changed(mood_idx: int) -> void:
	_arena_mood = mood_idx
	if bg_canvas != null:
		bg_canvas.queue_redraw()
	if board_drawer != null:
		board_drawer.queue_redraw()


func _on_compact_mode_changed(enabled: bool) -> void:
	_apply_compact_mode(enabled)
	if not in_lobby:
		_refresh_hud()


func _reposition_dealer(compact: bool) -> void:
	if dealer == null:
		return
	dealer.visible = true
	if compact:
		dealer.set_expanded(true)
		dealer.set_facing_left(false)
		dealer.position = Vector2(900.0, 152.0)
	else:
		dealer.set_expanded(false)
		if game_mode == GameMode.MODE_ONLINE_CLIENT:
			dealer.set_facing_left(true)
			dealer.position = Vector2(912.0, 304.0)
		else:
			dealer.set_facing_left(false)
			dealer.position = Vector2(36.0, 336.0)


func _draw_top_turn_banner() -> void:
	var accent: Color = _team_color(current_team)
	var bg_bar: Color = COL_RED if current_team == ChessRules.TEAM_BLACK else Color("#0d0d0d")
	var turn_txt: String = ""
	if GameSettings.is_en():
		if current_team == ChessRules.TEAM_WHITE:
			turn_txt = "WHITE TURN  •  TURN %d" % maxi(1, _safe_int_at(turn_counts, 0, 1))
		else:
			turn_txt = "BLACK TURN  •  TURN %d" % maxi(1, _safe_int_at(turn_counts, 1, 0))
	else:
		if current_team == ChessRules.TEAM_WHITE:
			turn_txt = "LƯỢT TRẮNG  •  TURN %d" % maxi(1, _safe_int_at(turn_counts, 0, 1))
		else:
			turn_txt = "LƯỢT ĐEN  •  TURN %d" % maxi(1, _safe_int_at(turn_counts, 1, 0))
	if _is_online():
		var role_tag: String = "  [%s: %s]" % ["YOU" if GameSettings.is_en() else "BẠN", _team_name(local_team).to_upper()]
		turn_txt += role_tag

	var cx: float = 640.0 + _banner_x_offset
	var top_y: float = 6.0
	var bot_y: float = 42.0
	var hw: float = 304.0 if _is_online() else 286.0

	var sh: PackedVector2Array = PackedVector2Array([
		Vector2(cx - hw + 18.0, top_y + 6.0),
		Vector2(cx + hw + 22.0, top_y + 6.0),
		Vector2(cx + hw - 4.0, bot_y + 6.0),
		Vector2(cx - hw - 10.0, bot_y + 6.0),
	])
	turn_banner_node.draw_colored_polygon(sh, accent if current_team == ChessRules.TEAM_WHITE else COL_BG_DARK)

	var bar: PackedVector2Array = PackedVector2Array([
		Vector2(cx - hw + 12.0, top_y),
		Vector2(cx + hw + 16.0, top_y),
		Vector2(cx + hw - 10.0, bot_y),
		Vector2(cx - hw - 16.0, bot_y),
	])
	turn_banner_node.draw_colored_polygon(bar, bg_bar)
	var cl: PackedVector2Array = PackedVector2Array(bar)
	cl.append(bar[0])
	turn_banner_node.draw_polyline(cl, COL_WHITE, 3.0, false)

	var wedge: PackedVector2Array = PackedVector2Array([
		Vector2(cx - hw + 12.0, top_y),
		Vector2(cx - hw + 44.0, top_y),
		Vector2(cx - hw + 16.0, bot_y),
		Vector2(cx - hw - 16.0, bot_y),
	])
	turn_banner_node.draw_colored_polygon(wedge, COL_YELLOW if current_team == ChessRules.TEAM_WHITE else COL_WHITE)

	var font: Font = GameFontsScript.get_accent_font()
	var sz: Vector2 = font.get_string_size(turn_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 19)
	var tp: Vector2 = Vector2(cx - sz.x * 0.5 + 10.0, bot_y - 11.0)
	turn_banner_node.draw_string(font, tp + Vector2(2.0, 2.0), turn_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 19, Color(0.0, 0.0, 0.0, 0.65))
	turn_banner_node.draw_string(font, tp, turn_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 19, COL_WHITE)


func _animate_turn_banner(from_dir: float) -> void:
	if _banner_tween != null and _banner_tween.is_valid():
		_banner_tween.kill()
	_banner_x_offset = from_dir * 540.0
	_banner_tween = create_tween()
	_banner_tween.tween_property(self, "_banner_x_offset", 0.0, 0.20).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _make_slash_divider(col: Color) -> ColorRect:
	var r: ColorRect = ColorRect.new()
	r.color = col
	r.custom_minimum_size = Vector2(0.0, 3.0)
	return r


func _make_label(txt: String, font_sz: int, col: Color, align: HorizontalAlignment) -> Label:
	var l: Label = Label.new()
	l.text = txt
	l.horizontal_alignment = align
	l.add_theme_font_size_override("font_size", font_sz)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_shadow_color", Color("#000000"))
	l.add_theme_constant_override("shadow_offset_x", 2)
	l.add_theme_constant_override("shadow_offset_y", 2)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


# ==============================================================================
# MATCH INITIALIZATION & BOARD FLIP
# ==============================================================================

func _init_match_state() -> void:
	_match_id += 1
	Engine.time_scale = 1.0
	_hit_stop_active = false
	_finisher_active = false
	if camera != null:
		camera.zoom = Vector2.ONE
		camera.position = Vector2(640.0, 360.0)
		camera.rotation = 0.0
		camera.offset = Vector2.ZERO
	game_over = false
	is_busy = false
	_pass_turn_available = false
	has_moved_piece = false
	_prev_has_moved = false
	_pending_private_trap_card = null
	_close_radial_menu()
	_close_promo_menu()
	if king_cutin != null:
		king_cutin.force_reset(bgm_player)
	if draw_dir != null:
		draw_dir.clear_flying_cards()
	is_drawing_intro = false
	is_animating = false
	if finisher_dir != null:
		finisher_dir.force_reset_all()
	overlay_panel.visible = false
	_rematch_local_ready = false
	_rematch_peer_ready = false
	if lbl_rematch_status != null:
		lbl_rematch_status.visible = false
		lbl_rematch_status.text = ""
	if btn_overlay_restart != null:
		btn_overlay_restart.set_disabled(false)
		btn_overlay_restart.set_text(GameSettings.text("rematch_btn") if _is_online() else ("RESTART  ▶" if GameSettings.is_en() else "CHƠI LẠI  ▶"))

	current_team = ChessRules.TEAM_WHITE
	card_plays_left = 1
	energy = [START_ENERGY, START_ENERGY]
	turn_counts = [1, 0]
	turn_timers = [TURN_TIME_LIMIT, TURN_TIME_LIMIT]
	_last_timer_warn_sec = -1
	_timer_sync_accum = 0.0
	_danger_pulse_alpha = 0.0
	if _timer_danger_overlay != null:
		_timer_danger_overlay.visible = false
	_clear_action_log()
	en_passant_cell = Vector2i(-1, -1)
	last_move_from = Vector2i(-1, -1)
	last_move_to = Vector2i(-1, -1)

	traps.clear()
	client_own_traps.clear()
	walls.clear()
	battle_scars.clear()
	_clear_all_pieces()
	_clear_hand_ui()

	var w_deck: Array[CardData] = CardLibrary.build_deck()
	var w_hand: Array[CardData] = CardLibrary.build_opening_hand_from_deck(w_deck, HAND_SIZE)
	var b_deck: Array[CardData] = CardLibrary.build_deck()
	var b_hand: Array[CardData] = CardLibrary.build_opening_hand_from_deck(b_deck, HAND_SIZE)

	decks = [w_deck, b_deck]
	discards = [[], []]
	hand_data = [w_hand, b_hand]
	hand_counts = [w_hand.size(), b_hand.size()]
	captured_by = [[], []]

	_spawn_standard_board()
	_clear_all_selections()
	_rebuild_active_hand_ui(false)
	_update_check_indicators()
	if dealer != null:
		_reposition_dealer(GameSettings.compact_mode)
	if _is_online():
		_last_log = "BẠN: %s! TRẮNG ĐI TRƯỚC." % _team_name(local_team).to_upper()
	elif _is_vs_ai():
		_last_log = "VS AI! BẠN CẦM TRẮNG — ĐI TRƯỚC!"
	else:
		_last_log = "TRẮNG ĐI TRƯỚC! MỖI BÊN 2 ENERGY."

	# Launch Master Duel Opening Hand Cascade!
	var my_match_intro: int = _match_id
	var p_team: int = _get_active_hand_team()
	var o_team: int = ChessRules.opponent(p_team)
	var p_deck_sz: int = _safe_array_at(decks, p_team).size()
	var o_deck_sz: int = _safe_array_at(decks, o_team).size()
	var opp_cnt: int = _safe_int_at(hand_counts, o_team, HAND_SIZE)
	var opp_target: Vector2 = Vector2(1124.0, 82.0)
	if draw_dir != null:
		is_drawing_intro = true
		_refresh_hud()
		draw_dir.play_opening_cascade(
			hand_cards,
			deck_player_ui,
			deck_opp_ui,
			opp_target,
			opp_cnt,
			COL_RED if o_team == ChessRules.TEAM_BLACK else COL_CYAN,
			p_deck_sz,
			o_deck_sz,
			Callable(self, "_reflow_hand_partial"),
			func() -> void:
				if my_match_intro != _match_id or in_lobby:
					return
				is_drawing_intro = false
				_animate_turn_banner(-1.0)
				if dealer != null:
					dealer.set_default_greeting()
				_refresh_hud()
		)
	else:
		_animate_turn_banner(-1.0)
		if dealer != null:
			dealer.set_default_greeting()
		_refresh_hud()


func _on_restart_pressed() -> void:
	if not _is_online():
		_init_match_state()
		return
	if _rematch_local_ready:
		return
	_rematch_local_ready = true
	if net_transport == NetTransport.TRANSPORT_RELAY:
		_relay_send("req_rematch", {})
	elif game_mode == GameMode.MODE_ONLINE_HOST:
		if _net_has_client():
			rpc_notify_rematch_ready.rpc_id(client_peer_id)
	else:
		rpc_notify_rematch_ready.rpc_id(1)
	_refresh_rematch_ui()
	if _rematch_peer_ready and game_mode == GameMode.MODE_ONLINE_HOST:
		_trigger_online_rematch_swap()


func _on_peer_rematch_requested() -> void:
	if not _is_online():
		return
	_rematch_peer_ready = true
	_refresh_rematch_ui()
	if _rematch_local_ready and game_mode == GameMode.MODE_ONLINE_HOST:
		_trigger_online_rematch_swap()


func _trigger_online_rematch_swap() -> void:
	if game_mode != GameMode.MODE_ONLINE_HOST:
		return
	if net_transport == NetTransport.TRANSPORT_RELAY:
		_relay_send("start_rematch_swap", {})
		rpc_start_rematch_swap()
	else:
		rpc_start_rematch_swap.rpc()


func _refresh_rematch_ui() -> void:
	if lbl_rematch_status == null or btn_overlay_restart == null:
		return
	if not _is_online():
		lbl_rematch_status.visible = false
		btn_overlay_restart.set_disabled(false)
		btn_overlay_restart.set_text("RESTART  ▶" if GameSettings.is_en() else "CHƠI LẠI  ▶")
		return
	if _rematch_local_ready and not _rematch_peer_ready:
		lbl_rematch_status.visible = true
		lbl_rematch_status.text = GameSettings.text("rematch_wait")
		lbl_rematch_status.add_theme_color_override("font_color", COL_YELLOW)
		btn_overlay_restart.set_disabled(true)
		btn_overlay_restart.set_text(GameSettings.text("rematch_ready"))
	elif _rematch_peer_ready and not _rematch_local_ready:
		lbl_rematch_status.visible = true
		lbl_rematch_status.text = GameSettings.text("rematch_peer_want")
		lbl_rematch_status.add_theme_color_override("font_color", COL_GREEN)
		btn_overlay_restart.set_disabled(false)
		btn_overlay_restart.set_text(GameSettings.text("rematch_accept"))
	else:
		lbl_rematch_status.visible = false
		btn_overlay_restart.set_disabled(false)
		btn_overlay_restart.set_text(GameSettings.text("rematch_btn"))


func _show_game_over_overlay(title_txt: String, title_col: Color, sub_txt: String) -> void:
	overlay_panel.visible = true
	lbl_overlay_title.text = title_txt
	lbl_overlay_title.add_theme_color_override("font_color", title_col)
	lbl_overlay_sub.text = sub_txt
	_refresh_rematch_ui()


func _on_flip_board_pressed() -> void:
	board_flipped = not board_flipped
	for key: Variant in pieces.keys():
		var c: Vector2i = key as Vector2i
		var pv: ChessPiece = pieces[c] as ChessPiece
		pv.position = cell_to_world(c)
	sfx.play("select", 0.04)


func _clear_all_pieces() -> void:
	for key: Variant in pieces.keys():
		var pv: ChessPiece = pieces[key] as ChessPiece
		if pv != null and is_instance_valid(pv):
			pv.queue_free()
	pieces.clear()


func _spawn_standard_board() -> void:
	var back_row: Array[String] = ["rook", "knight", "bishop", "queen", "king", "bishop", "knight", "rook"]
	for col: int in range(BOARD_SIZE):
		_spawn_piece(back_row[col], ChessRules.TEAM_BLACK, Vector2i(col, 0))
		_spawn_piece("pawn", ChessRules.TEAM_BLACK, Vector2i(col, 1))
		_spawn_piece("pawn", ChessRules.TEAM_WHITE, Vector2i(col, 6))
		_spawn_piece(back_row[col], ChessRules.TEAM_WHITE, Vector2i(col, 7))


func _spawn_piece(p_type: String, team: int, cell: Vector2i) -> ChessPiece:
	var pv: ChessPiece = ChessPiece.new()
	pv.setup(p_type, team, cell, TILE_SIZE)
	pv.position = cell_to_world(cell)
	pieces_layer.add_child(pv)
	pieces[cell] = pv
	return pv


# ==============================================================================
# COORDINATES (WITH BOARD FLIP)
# ==============================================================================

func cell_to_world(cell: Vector2i) -> Vector2:
	var vx: int = (BOARD_SIZE - 1 - cell.x) if board_flipped else cell.x
	var vy: int = (BOARD_SIZE - 1 - cell.y) if board_flipped else cell.y
	return BOARD_ORIGIN + Vector2((float(vx) + 0.5) * TILE_SIZE, (float(vy) + 0.5) * TILE_SIZE)


func world_to_cell(pos: Vector2) -> Vector2i:
	var local: Vector2 = pos - BOARD_ORIGIN
	if local.x < 0.0 or local.y < 0.0 or local.x >= BOARD_PX or local.y >= BOARD_PX:
		return Vector2i(-1, -1)
	var vx: int = int(local.x / TILE_SIZE)
	var vy: int = int(local.y / TILE_SIZE)
	var cx: int = (BOARD_SIZE - 1 - vx) if board_flipped else vx
	var cy: int = (BOARD_SIZE - 1 - vy) if board_flipped else vy
	return Vector2i(cx, cy)


func _cell_name(cell: Vector2i) -> String:
	return "%s%d" % [String.chr(65 + cell.x), BOARD_SIZE - cell.y]


# ==============================================================================
# HAND UI & CARD INTERACTION (OWN CARDS FACE-UP ONLY!)
# ==============================================================================

func _clear_hand_ui() -> void:
	for card_ui: CardUI in hand_cards:
		if card_ui != null and is_instance_valid(card_ui):
			card_ui.queue_free()
	hand_cards.clear()
	selected_card_ui = null


func _rebuild_active_hand_ui(animate: bool = true) -> void:
	_clear_hand_ui()
	var shown_team: int = _get_active_hand_team()
	var list: Array = hand_data[shown_team] as Array
	for i: int in range(list.size()):
		var cd: CardData = list[i] as CardData
		var card_ui: CardUI = CardUI.new()
		card_ui.setup(cd)
		card_ui.card_clicked.connect(_on_card_clicked)
		card_ui.card_hovered.connect(_on_card_hovered)
		hand_layer.add_child(card_ui)
		if animate:
			card_ui.position = Vector2(640.0 - CardUI.CARD_SIZE.x * 0.5, 650.0)
			card_ui.scale = Vector2(0.40, 0.40)
			card_ui.rotation = -0.22
		hand_cards.append(card_ui)
	_layout_hand(animate)


func _reflow_hand_partial(visible_count: int) -> void:
	var n: int = clampi(visible_count, 0, hand_cards.size())
	if n == 0:
		return
	var mid: float = float(n - 1) * 0.5
	for i: int in range(n):
		var offset: float = float(i) - mid
		var x: float = HAND_CENTER.x + offset * HAND_SPACING - CardUI.CARD_SIZE.x * 0.5
		var y: float = HAND_CENTER.y + absf(offset) * absf(offset) * 5.0
		var rot: float = offset * 0.055 - 0.03
		var cu: CardUI = hand_cards[i]
		if cu != null and is_instance_valid(cu):
			cu.home_pos = Vector2(x, y)
			cu.home_rot = rot
			cu.home_z = 10 + i
			var tw: Tween = create_tween()
			tw.tween_property(cu, "position", Vector2(x, y), 0.16).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
			tw.parallel().tween_property(cu, "rotation", rot, 0.16).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)


func _layout_hand(animate: bool = true) -> void:
	var n: int = hand_cards.size()
	if n == 0:
		return
	var mid: float = float(n - 1) * 0.5
	var shown_team: int = _get_active_hand_team()
	var cur_e: int = _safe_int_at(energy, shown_team, 0)
	var my_turn_ok: bool = (not _is_online() and not _is_vs_ai()) or (current_team == local_team)
	for i: int in range(n):
		var offset: float = float(i) - mid
		var x: float = HAND_CENTER.x + offset * HAND_SPACING - CardUI.CARD_SIZE.x * 0.5
		var y: float = HAND_CENTER.y + absf(offset) * absf(offset) * 5.0
		var rot: float = offset * 0.055 - 0.03
		var card_ui: CardUI = hand_cards[i]
		var can_use: bool = my_turn_ok and (card_plays_left > 0) and (card_ui.card_data.cost <= cur_e) and (not game_over) and (not is_drawing_intro)
		card_ui.set_usable(can_use)
		card_ui.locked = game_over or is_busy or is_animating or is_promoting or is_drawing_intro
		card_ui.set_home_transform(Vector2(x, y), rot, Vector2.ONE, 10 + i, animate)


func _draw_card_for_team(team: int) -> bool:
	var t_deck: Array = decks[team] as Array
	var t_discard: Array = discards[team] as Array
	var t_hand: Array = hand_data[team] as Array
	if t_hand.size() >= HAND_SIZE:
		hand_counts[team] = t_hand.size()
		return false
	if t_deck.is_empty():
		if t_discard.is_empty():
			hand_counts[team] = t_hand.size()
			if team == _get_active_hand_team() and deck_player_ui != null:
				deck_player_ui.shake_empty()
			return false
		for item: Variant in t_discard:
			t_deck.append(item)
		t_discard.clear()
		t_deck.shuffle()
		_spawn_floating_text(Vector2(640.0, 488.0), "DECK SHUFFLED!", COL_CYAN, 22)
	var drew: bool = false
	if not t_deck.is_empty():
		var next_card: CardData = t_deck.pop_back() as CardData
		t_hand.append(next_card)
		drew = true
	hand_counts[team] = t_hand.size()
	if _is_online() and team == local_team:
		if net_transport == NetTransport.TRANSPORT_RELAY:
			_relay_send("sync_hand_count", {"team": team, "count": hand_counts[team]})
		else:
			rpc_sync_hand_count.rpc(team, hand_counts[team])
	return drew


func _consume_local_hand_card(card_ui: CardUI, team: int, deduct_resources: bool) -> void:
	var data: CardData = card_ui.card_data
	if deduct_resources:
		energy[team] = maxi(0, energy[team] - data.cost)
		card_plays_left = maxi(0, card_plays_left - 1)

	var t_hand: Array = hand_data[team] as Array
	var t_discard: Array = discards[team] as Array
	var idx: int = t_hand.find(data)
	if idx != -1:
		t_hand.remove_at(idx)
	t_discard.append(data)

	hand_cards.erase(card_ui)
	card_ui.play_discard_animation()

	selected_card_ui = null
	swap_first_cell = Vector2i(-1, -1)
	valid_card_cells.clear()
	_clear_piece_highlights()

	var drew_new: bool = _draw_card_for_team(team)
	var list: Array = hand_data[team] as Array
	var new_ui_ref: CardUI = null
	var new_cd_ref: CardData = null
	if hand_cards.size() < list.size():
		new_cd_ref = list[list.size() - 1] as CardData
		new_ui_ref = CardUI.new()
		new_ui_ref.setup(new_cd_ref)
		new_ui_ref.card_clicked.connect(_on_card_clicked)
		new_ui_ref.card_hovered.connect(_on_card_hovered)
		new_ui_ref.position = Vector2(306.0 - CardUI.CARD_SIZE.x * 0.5, 618.0 - CardUI.CARD_SIZE.y * 0.5)
		new_ui_ref.scale = Vector2(0.45, 0.45)
		hand_layer.add_child(new_ui_ref)
		hand_cards.append(new_ui_ref)

	for remaining_ui: CardUI in hand_cards:
		if remaining_ui != null and is_instance_valid(remaining_ui):
			remaining_ui.set_dimmed(false)
	_layout_hand(true)
	if drew_new and new_ui_ref != null and draw_dir != null:
		var rem_cnt: int = _safe_array_at(decks, team).size()
		draw_dir.play_single_draw(new_cd_ref, new_ui_ref, deck_player_ui, rem_cnt)


func _on_card_hovered(_card_ui: CardUI) -> void:
	if not is_busy and not game_over and not is_promoting and not is_drawing_intro:
		sfx.play("hover", 0.05)


func _on_card_clicked(card_ui: CardUI) -> void:
	if game_over or is_busy or is_animating or is_promoting or is_drawing_intro:
		return
	if not _can_local_act():
		card_ui.shake_denied()
		sfx.play("error", 0.04)
		_spawn_floating_text(Vector2(640.0, 466.0), "CHỜ LƯỢT ĐỐI THỦ!", COL_ORANGE, 22)
		return

	if card_plays_left <= 0:
		card_ui.shake_denied()
		sfx.play("error", 0.04)
		_last_log = "HẾT LƯỢT DÙNG BÀI! (Cần Overdrive)"
		_spawn_floating_text(Vector2(640.0, 466.0), "NO PLAYS LEFT!", COL_ORANGE, 24)
		_refresh_hud()
		return

	if card_ui.card_data.cost > energy[current_team]:
		card_ui.shake_denied()
		sfx.play("error", 0.04)
		_last_log = "THIẾU ENERGY! CẦN %d ĐIỂM." % card_ui.card_data.cost
		_spawn_floating_text(Vector2(640.0, 466.0), "NEED %d ENERGY!" % card_ui.card_data.cost, COL_RED, 24)
		_refresh_hud()
		return

	if selected_card_ui == card_ui:
		_clear_all_selections()
		return

	_clear_all_selections()

	if card_ui.card_data.target_mode == "instant":
		_request_play_card(card_ui, Vector2i(-1, -1), Vector2i(-1, -1))
		return

	var targets: Array[Vector2i] = _compute_valid_card_targets(card_ui.card_data)
	if targets.is_empty():
		card_ui.shake_denied()
		sfx.play("error", 0.04)
		_last_log = "KHÔNG CÓ MỤC TIÊU CHO %s!" % card_ui.card_data.title
		_spawn_floating_text(Vector2(640.0, 466.0), "NO TARGET!", COL_ORANGE, 22)
		_refresh_hud()
		return

	selected_card_ui = card_ui
	valid_card_cells = targets
	swap_first_cell = Vector2i(-1, -1)
	selected_card_ui.set_selected(true)
	for other_ui: CardUI in hand_cards:
		if other_ui != null and is_instance_valid(other_ui):
			other_ui.set_dimmed(other_ui != selected_card_ui)
	_mark_card_target_pieces(valid_card_cells)
	sfx.play("select", 0.04)
	_last_log = "%s // CHỌN MỤC TIÊU TRÊN BÀN CỜ!" % card_ui.card_data.title
	_refresh_hud()


func _compute_valid_card_targets(data: CardData) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var state: Dictionary = ChessRules.build_state_map(pieces)

	match data.target_mode:
		"two_allies":
			var allies: Array[Vector2i] = []
			for key: Variant in pieces.keys():
				var c: Vector2i = key as Vector2i
				var pv: ChessPiece = pieces[c] as ChessPiece
				if pv.team == current_team:
					allies.append(c)
			if allies.size() >= 2:
				cells = allies

		"empty_tile":
			var visible_traps: Dictionary = client_own_traps if game_mode == GameMode.MODE_ONLINE_CLIENT else traps
			for row: int in range(BOARD_SIZE):
				for col: int in range(BOARD_SIZE):
					var c: Vector2i = Vector2i(col, row)
					var blocked_by_trap: bool = visible_traps.has(c)
					if (game_mode == GameMode.MODE_ONLINE_HOST or game_mode == GameMode.MODE_VS_AI) and traps.has(c):
						var t_info: Dictionary = traps[c] as Dictionary
						blocked_by_trap = (int(t_info["owner"]) == local_team)
					if not pieces.has(c) and not walls.has(c) and not blocked_by_trap:
						cells.append(c)

		"own_pawn_double":
			for key: Variant in pieces.keys():
				var c: Vector2i = key as Vector2i
				if ChessRules.can_double_step_pawn(state, walls, c, current_team):
					cells.append(c)

		"enemy_non_royal":
			var opp: int = ChessRules.opponent(current_team)
			for key: Variant in pieces.keys():
				var c: Vector2i = key as Vector2i
				var pv: ChessPiece = pieces[c] as ChessPiece
				if pv.team == opp and pv.piece_type != "king" and pv.piece_type != "queen":
					cells.append(c)

		"own_pawn_enemy_half":
			for key: Variant in pieces.keys():
				var c: Vector2i = key as Vector2i
				var pv: ChessPiece = pieces[c] as ChessPiece
				if pv.team == current_team and pv.piece_type == "pawn" and ChessRules.is_in_enemy_half(current_team, c):
					cells.append(c)

	return cells


func _mark_card_target_pieces(cells: Array[Vector2i]) -> void:
	for key: Variant in pieces.keys():
		var c: Vector2i = key as Vector2i
		var pv: ChessPiece = pieces[c] as ChessPiece
		pv.is_card_target = (c in cells)
		pv.is_swap_first = (c == swap_first_cell)


func _clear_piece_highlights() -> void:
	for key: Variant in pieces.keys():
		var c: Vector2i = key as Vector2i
		var pv: ChessPiece = pieces[c] as ChessPiece
		pv.is_selected = false
		pv.is_card_target = false
		pv.is_swap_first = false


func _clear_all_selections() -> void:
	selected_piece_cell = Vector2i(-1, -1)
	legal_move_cells.clear()
	if selected_card_ui != null and is_instance_valid(selected_card_ui):
		selected_card_ui.set_selected(false)
	for other_ui: CardUI in hand_cards:
		if other_ui != null and is_instance_valid(other_ui):
			other_ui.set_dimmed(false)
	selected_card_ui = null
	swap_first_cell = Vector2i(-1, -1)
	valid_card_cells.clear()
	_clear_piece_highlights()
	_refresh_hud()


# ==============================================================================
# BOARD INPUT & ACTION REQUESTS (LOCAL vs ONLINE)
# ==============================================================================

func _handle_board_click(cell: Vector2i) -> void:
	if not _can_local_act():
		sfx.play("error", 0.04)
		_spawn_floating_text(cell_to_world(cell), "CHỜ LƯỢT ĐỐI THỦ!", COL_ORANGE, 20)
		return

	if selected_card_ui != null:
		_handle_card_board_click(cell)
		return

	if selected_piece_cell != Vector2i(-1, -1) and (cell in legal_move_cells):
		var from: Vector2i = selected_piece_cell
		# If capturing an enemy piece -> open Persona 5 Royal Radial Action Menu!
		if _is_capture_move(from, cell):
			_open_radial_capture_menu(from, cell)
			return
		_clear_all_selections()
		if game_mode == GameMode.MODE_LOCAL or game_mode == GameMode.MODE_VS_AI:
			_apply_chess_move_sync(from, cell, current_team, true, "")
		elif game_mode == GameMode.MODE_ONLINE_HOST:
			_server_process_move(ChessRules.TEAM_WHITE, from, cell, "")
		elif net_transport == NetTransport.TRANSPORT_RELAY:
			_relay_send("req_move", {"from": _vec_to_arr(from), "to": _vec_to_arr(cell), "style": ""})
		else:
			rpc_request_move_piece.rpc_id(1, from, cell, "")
		return

	if pieces.has(cell):
		var pv: ChessPiece = pieces[cell] as ChessPiece
		if pv.team == current_team:
			if has_moved_piece:
				sfx.play("error", 0.04)
				_spawn_floating_text(cell_to_world(cell), "ĐÃ ĐI QUÂN RỒI!", COL_YELLOW, 19)
				_last_log = "ĐÃ ĐI QUÂN! Dùng bài hoặc bấm END TURN."
				_refresh_hud()
				return
			if pv.frozen_turns > 0:
				pv.flash_hit(0.6)
				sfx.play("error", 0.04)
				_spawn_floating_text(cell_to_world(cell), "LOCKED %dT!" % pv.frozen_turns, COL_ORANGE, 20)
				_last_log = "QUÂN NÀY ĐANG BỊ KHÓA (%d LƯỢT)!" % pv.frozen_turns
				_refresh_hud()
				return
			_select_piece(cell)
			return

	_clear_all_selections()


func _is_capture_move(from: Vector2i, to: Vector2i) -> bool:
	if pieces.has(to):
		var tgt: ChessPiece = pieces[to] as ChessPiece
		if tgt.team != current_team:
			return true
	if pieces.has(from) and to == en_passant_cell:
		var m: ChessPiece = pieces[from] as ChessPiece
		if m.piece_type == "pawn":
			return true
	return false


func _open_radial_capture_menu(from: Vector2i, to: Vector2i) -> void:
	_close_radial_menu()
	is_busy = true
	_radial_menu = RadialActionMenu.new()
	fx_layer.add_child(_radial_menu)
	_radial_menu.open(cell_to_world(from), from, to)
	_radial_menu.action_selected.connect(_on_radial_action_chosen)
	_radial_menu.cancelled.connect(_on_radial_cancelled)
	sfx.play("select", 0.03)


func _close_radial_menu() -> void:
	if _radial_menu != null and is_instance_valid(_radial_menu):
		_radial_menu.queue_free()
	_radial_menu = null


func _on_radial_cancelled() -> void:
	_radial_menu = null
	is_busy = false
	_clear_all_selections()
	sfx.play("hover", 0.04)


func _on_radial_action_chosen(action_name: String, from: Vector2i, to: Vector2i) -> void:
	_radial_menu = null
	is_busy = false
	_clear_all_selections()
	if game_mode == GameMode.MODE_LOCAL or game_mode == GameMode.MODE_VS_AI:
		_apply_chess_move_sync(from, to, current_team, true, action_name)
	elif game_mode == GameMode.MODE_ONLINE_HOST:
		_server_process_move(ChessRules.TEAM_WHITE, from, to, action_name)
	elif net_transport == NetTransport.TRANSPORT_RELAY:
		_relay_send("req_move", {"from": _vec_to_arr(from), "to": _vec_to_arr(to), "style": action_name})
	else:
		rpc_request_move_piece.rpc_id(1, from, to, action_name)


func _select_piece(cell: Vector2i) -> void:
	_clear_all_selections()
	var state: Dictionary = ChessRules.build_state_map(pieces)
	selected_piece_cell = cell
	legal_move_cells = ChessRules.get_legal_moves(state, walls, cell, en_passant_cell)
	var pv: ChessPiece = pieces[cell] as ChessPiece
	pv.is_selected = true
	sfx.play_optional("piece_select", "select")
	_refresh_hud()


func _handle_card_board_click(cell: Vector2i) -> void:
	if selected_card_ui == null:
		return
	var card_ui: CardUI = selected_card_ui
	var data: CardData = card_ui.card_data

	if not (cell in valid_card_cells):
		sfx.play("error", 0.04)
		return

	if data.id == "twin_swap":
		if swap_first_cell == Vector2i(-1, -1):
			swap_first_cell = cell
			_mark_card_target_pieces(valid_card_cells)
			sfx.play("select", 0.04)
			_last_log = "TWIN SWAP // CHỌN QUÂN THỨ 2!"
			_refresh_hud()
			return
		if swap_first_cell == cell:
			swap_first_cell = Vector2i(-1, -1)
			_mark_card_target_pieces(valid_card_cells)
			return
		var first_c: Vector2i = swap_first_cell
		_request_play_card(card_ui, first_c, cell)
		return

	# Promotion Scroll: open Radial Promotion Menu (Rook / Bishop / Knight + Cancel)!
	if data.id == "promotion_scroll":
		_open_promo_scroll_menu(card_ui, cell)
		return

	_request_play_card(card_ui, cell, Vector2i(-1, -1))


func _close_promo_menu() -> void:
	if _promo_menu != null and is_instance_valid(_promo_menu):
		_promo_menu.queue_free()
	_promo_menu = null
	_pending_promo_card = null
	_pending_promo_cell = Vector2i(-1, -1)
	_pending_promo_team = -1
	_pending_promo_from_swap = false
	is_promoting = false


func _open_promo_scroll_menu(card_ui: CardUI, cell: Vector2i) -> void:
	_close_promo_menu()
	is_busy = true
	_pending_promo_card = card_ui
	_pending_promo_cell = cell
	_promo_menu = RadialPromotionMenu.new()
	fx_layer.add_child(_promo_menu)
	_promo_menu.open(cell_to_world(cell), false, true)
	_promo_menu.piece_chosen.connect(_on_scroll_promo_chosen)
	_promo_menu.cancelled.connect(_on_scroll_promo_cancelled)
	sfx.play("select", 0.03)


func _on_scroll_promo_cancelled() -> void:
	_close_promo_menu()
	is_busy = false
	_clear_all_selections()
	sfx.play("hover", 0.04)


func _on_scroll_promo_chosen(piece_type: String) -> void:
	var card_ui: CardUI = _pending_promo_card
	var cell: Vector2i = _pending_promo_cell
	_close_promo_menu()
	is_busy = false
	if card_ui == null or not is_instance_valid(card_ui):
		return
	# Encode chosen piece type in cell_b.x (0=rook, 1=bishop, 2=knight, 3=queen)
	var code_vec: Vector2i = Vector2i(_promo_type_to_code(piece_type), -1)
	_request_play_card(card_ui, cell, code_vec)


func _promo_type_to_code(p_type: String) -> int:
	match p_type:
		"rook": return 0
		"bishop": return 1
		"knight": return 2
		"queen": return 3
	return 0


func _promo_code_to_type(code: int) -> String:
	match code:
		0: return "rook"
		1: return "bishop"
		2: return "knight"
		3: return "queen"
	return "rook"


func _open_backrank_promo_menu(cell: Vector2i, mover_team: int, from_swap: bool = false) -> void:
	_close_promo_menu()
	is_busy = true
	is_promoting = true
	_pending_promo_cell = cell
	_pending_promo_team = mover_team
	_pending_promo_from_swap = from_swap
	_promo_menu = RadialPromotionMenu.new()
	fx_layer.add_child(_promo_menu)
	_promo_menu.open(cell_to_world(cell), true, false)
	_promo_menu.piece_chosen.connect(func(chosen_type: String) -> void:
		_promo_menu = null
		if game_mode == GameMode.MODE_LOCAL or game_mode == GameMode.MODE_VS_AI:
			_execute_backrank_promotion(cell, chosen_type, mover_team, from_swap)
		elif game_mode == GameMode.MODE_ONLINE_HOST:
			if net_transport == NetTransport.TRANSPORT_RELAY:
				_relay_send("promote_piece", {"cell": _vec_to_arr(cell), "type": chosen_type, "team": mover_team})
				rpc_promote_piece(cell, chosen_type, mover_team)
			else:
				rpc_promote_piece.rpc(cell, chosen_type, mover_team)
		else:
			_last_log = "WAIT FOR PROMOTION..." if GameSettings.is_en() else "ĐANG ĐỒNG BỘ PHONG CẤP..."
			_refresh_hud()
			if net_transport == NetTransport.TRANSPORT_RELAY:
				_relay_send("req_promote", {"cell": _vec_to_arr(cell), "type": chosen_type})
			else:
				rpc_request_promote_piece.rpc_id(1, cell, chosen_type)
	)
	_refresh_hud()
	sfx.play("select", 0.03)


func _trigger_twin_swap_promotion(promo_cell: Vector2i, team: int) -> void:
	is_promoting = true
	is_busy = true
	_pending_promo_cell = promo_cell
	_pending_promo_team = team
	_pending_promo_from_swap = true
	if _is_online() and team != local_team:
		_last_log = "OPPONENT IS CHOOSING PROMOTION..." if GameSettings.is_en() else "ĐỐI THỦ ĐANG CHỌN QUÂN PHONG CẤP..."
	else:
		_last_log = "SWAP PROMOTION! CHOOSE PIECE!" if GameSettings.is_en() else "TWIN SWAP PHONG CẤP! CHỌN QUÂN!"
	_refresh_hud()

	var my_match: int = _match_id
	await get_tree().create_timer(0.25).timeout
	if my_match != _match_id or game_over:
		return
	if not pieces.has(promo_cell):
		is_promoting = false
		is_busy = false
		_pending_promo_team = -1
		_pending_promo_from_swap = false
		_pending_promo_cell = Vector2i(-1, -1)
		_refresh_hud()
		return
	var target_pv: ChessPiece = pieces[promo_cell] as ChessPiece
	if target_pv.team != team or target_pv.piece_type != "pawn" or not ChessRules.is_promotion_row(team, promo_cell.y):
		is_promoting = false
		is_busy = false
		_pending_promo_team = -1
		_pending_promo_from_swap = false
		_pending_promo_cell = Vector2i(-1, -1)
		_refresh_hud()
		return

	if _is_vs_ai() and team == ChessRules.TEAM_BLACK:
		_execute_backrank_promotion(promo_cell, "queen", team, true)
	elif (not _is_online()) or (team == local_team):
		_open_backrank_promo_menu(promo_cell, team, true)
	else:
		_spawn_floating_text(cell_to_world(promo_cell), "PROMOTING..." if GameSettings.is_en() else "CHỜ PHONG CẤP...", COL_YELLOW, 18)
		_last_log = "OPPONENT IS CHOOSING PROMOTION..." if GameSettings.is_en() else "ĐỐI THỦ ĐANG CHỌN QUÂN PHONG CẤP..."
		_refresh_hud()


func _execute_backrank_promotion(cell: Vector2i, new_type: String, mover_team: int, from_swap: bool = false) -> void:
	var used_swap_combo: bool = from_swap or _pending_promo_from_swap
	if _promo_menu != null and is_instance_valid(_promo_menu):
		_promo_menu.queue_free()
	_promo_menu = null
	if not pieces.has(cell):
		is_promoting = false
		is_busy = false
		_pending_promo_cell = Vector2i(-1, -1)
		_pending_promo_team = -1
		_pending_promo_from_swap = false
		_refresh_hud()
		return
	var my_match: int = _match_id
	var pp: ChessPiece = pieces[cell] as ChessPiece
	is_promoting = true
	is_busy = true
	is_animating = true
	if finisher_dir != null:
		await finisher_dir.play_promotion(cell_to_world(cell), pp, new_type, COL_CYAN if mover_team == ChessRules.TEAM_WHITE else COL_YELLOW)
	else:
		pp.piece_type = new_type
		pp.queue_redraw()
	if my_match != _match_id:
		return
	is_animating = false
	is_promoting = false
	is_busy = false
	_pending_promo_cell = Vector2i(-1, -1)
	_pending_promo_team = -1
	_pending_promo_from_swap = false
	if dealer != null and _should_dealer_comment_move(mover_team):
		if used_swap_combo:
			dealer.show_evaluation({
				"grade": "brilliant",
				"badge": "!! " + ("BRILLIANT" if GameSettings.is_en() else "XUẤT THẦN"),
				"color": Color("#00e5ff"),
				"comment": "Swap-to-promote genius move~!!" if GameSettings.is_en() else "Đổi chỗ phong cấp quá khét~!!",
			})
		else:
			dealer.show_evaluation({
				"grade": "brilliant",
				"badge": "!! " + ("AWAKENED" if GameSettings.is_en() else "THỨC TỈNH"),
				"color": Color("#00e5ff"),
				"comment": "Rise into glory~!" if GameSettings.is_en() else "Thức tỉnh cực cháy luôn~!",
			})
	_last_log = "%s PROMOTED TO %s!" % [_cell_name(cell), new_type.to_upper()]
	_update_check_indicators()
	_refresh_hud()
	_maybe_auto_end_turn()


func _request_play_card(card_ui: CardUI, cell_a: Vector2i, cell_b: Vector2i) -> void:
	var card_id: String = card_ui.card_data.id
	var is_hidden_trap: bool = (card_id == "bear_trap" or card_id == "landmine")

	if game_mode == GameMode.MODE_LOCAL or game_mode == GameMode.MODE_VS_AI:
		if is_hidden_trap:
			if traps.has(cell_a):
				card_ui.shake_denied()
				sfx.play("error", 0.04)
				_spawn_floating_text(cell_to_world(cell_a), "Ô ĐÃ CÓ BẪY!", COL_ORANGE, 20)
				_refresh_hud()
				return
			var turns: int = 2 if card_id == "bear_trap" else 1
			traps[cell_a] = {"type": card_id, "owner": current_team, "turns_left": turns}
			_consume_local_hand_card(card_ui, current_team, true)
			_fx_trap_placed_local(cell_a, card_id, turns)
		else:
			_consume_local_hand_card(card_ui, current_team, true)
			_apply_public_card_effect(current_team, card_id, cell_a, cell_b, true)
		_refresh_hud()
		_maybe_auto_end_turn()
		return

	if game_mode == GameMode.MODE_ONLINE_HOST:
		if is_hidden_trap:
			if _server_try_place_trap(local_team, cell_a, card_id):
				_consume_local_hand_card(card_ui, local_team, false)
				_fx_trap_placed_local(cell_a, card_id, 2 if card_id == "bear_trap" else 1)
				_refresh_hud()
			else:
				card_ui.shake_denied()
				sfx.play("error", 0.04)
				_spawn_floating_text(cell_to_world(cell_a), "Ô ĐÃ BỊ CHIẾM!", COL_ORANGE, 20)
		else:
			_consume_local_hand_card(card_ui, local_team, false)
			_server_process_public_card(local_team, card_id, cell_a, cell_b)
		return

	# Online Client: send request to Host (Server validates!)
	if is_hidden_trap:
		_pending_private_trap_card = card_ui
	else:
		_consume_local_hand_card(card_ui, local_team, false)
	_clear_all_selections()
	if net_transport == NetTransport.TRANSPORT_RELAY:
		_relay_send("req_card", {"id": card_id, "a1": _vec_to_arr(cell_a), "a2": _vec_to_arr(cell_b)})
	else:
		rpc_request_card_action.rpc_id(1, card_id, cell_a, cell_b)


func _on_end_turn_pressed() -> void:
	if not _can_local_act():
		sfx.play("error", 0.04)
		return
	# Mandatory 1 chess move rule before ending turn!
	if not has_moved_piece and not _pass_turn_available:
		sfx.play("error", 0.04)
		_add_screen_shake(4.5)
		_spawn_floating_text(Vector2(640.0, 468.0), "PHẢI ĐI 1 NƯỚC CỜ!", COL_YELLOW, 24)
		_last_log = "BẠN PHẢI ĐI 1 NƯỚC CỜ TRƯỚC KHI KẾT THÚC LƯỢT!"
		_refresh_hud()
		return
	sfx.play("select", 0.04)
	_clear_all_selections()
	if game_mode == GameMode.MODE_LOCAL or game_mode == GameMode.MODE_VS_AI:
		_apply_end_turn_sync()
	elif game_mode == GameMode.MODE_ONLINE_HOST:
		_server_advance_turn()
	elif net_transport == NetTransport.TRANSPORT_RELAY:
		_relay_send("req_end_turn", {})
	else:
		rpc_request_end_turn.rpc_id(1)


func _on_toggle_auto_end() -> void:
	auto_end_turn = not auto_end_turn
	btn_auto_end.set_text("AUTO END: ON" if auto_end_turn else "AUTO END: OFF")
	sfx.play("select", 0.03)


func _on_toggle_bgm() -> void:
	if bgm_player == null:
		return
	if not bgm_player.has_track:
		sfx.play("error", 0.04)
		_spawn_floating_text(Vector2(640.0, 460.0), "THÊM BGM VÀO res://audio/bgm/", COL_YELLOW, 18)
		return
	var on: bool = bgm_player.toggle()
	btn_bgm.set_text("BGM: ON" if on else "BGM: OFF")


func _on_bgm_volume_changed(val: float) -> void:
	if bgm_player != null:
		bgm_player.set_volume_linear(val)


func _has_any_playable_card_for_team(team: int) -> bool:
	if card_plays_left <= 0:
		return false
	var list: Array = hand_data[team] as Array
	var cur_e: int = energy[team]
	for item: Variant in list:
		var cd: CardData = item as CardData
		if cd != null and cd.cost <= cur_e:
			return true
	return false


func _maybe_auto_end_turn() -> void:
	if not auto_end_turn or game_over or is_busy or is_animating or is_promoting or not has_moved_piece:
		return
	if _is_vs_ai() and current_team == ChessRules.TEAM_BLACK:
		return
	if _is_online() and current_team != local_team:
		return
	if _has_any_playable_card_for_team(current_team):
		return
	var my_match: int = _match_id
	var my_team: int = current_team
	var my_turn_num: int = turn_counts[current_team]
	await get_tree().create_timer(0.42).timeout
	if my_match != _match_id or game_over or is_busy or is_animating or is_promoting or not auto_end_turn:
		return
	if current_team == my_team and turn_counts[current_team] == my_turn_num and has_moved_piece:
		if not _has_any_playable_card_for_team(current_team):
			_on_end_turn_pressed()


# ==============================================================================
# AUTHORITATIVE SERVER LOGIC (RUNS ON HOST ONLY)
# ==============================================================================

func _card_cost_by_id(card_id: String) -> int:
	match card_id:
		"double_step":
			return 1
		"twin_swap", "bear_trap":
			return 2
		"landmine", "overdrive", "decoy_wall":
			return 3
		"bribe":
			return 5
		"promotion_scroll":
			return 6
	return 99


func _server_process_move(team: int, from: Vector2i, to: Vector2i, capture_style: String = "") -> void:
	if game_over or team != current_team or has_moved_piece:
		return
	if not pieces.has(from):
		return
	var mover: ChessPiece = pieces[from] as ChessPiece
	if mover.team != team or mover.frozen_turns > 0:
		return

	var state: Dictionary = ChessRules.build_state_map(pieces)
	var legal: Array[Vector2i] = ChessRules.get_legal_moves(state, walls, from, en_passant_cell)
	if not (to in legal):
		return

	# Hidden Landmine vs King check (server authoritative!)
	if mover.piece_type == "king" and traps.has(to):
		var trap_check: Dictionary = traps[to] as Dictionary
		if str(trap_check["type"]) == "landmine" and int(trap_check["owner"]) != team:
			var mine_owner: int = int(trap_check["owner"])
			traps.erase(to)
			if mine_owner == ChessRules.TEAM_BLACK and _net_has_client():
				_net_expire_client_trap(to)
			if net_transport == NetTransport.TRANSPORT_RELAY:
				_relay_send("mine_blocked_king", {"cell": _vec_to_arr(to), "owner": mine_owner})
				rpc_landmine_blocked_king(to, mine_owner)
			else:
				rpc_landmine_blocked_king.rpc(to, mine_owner)
			return

	if net_transport == NetTransport.TRANSPORT_RELAY:
		_relay_send("move_piece", {"from": _vec_to_arr(from), "to": _vec_to_arr(to), "team": team, "style": capture_style})
		rpc_move_piece(from, to, team, capture_style)
	else:
		rpc_move_piece.rpc(from, to, team, capture_style)

	# Check trap on landing cell (if piece survived capture)
	if not game_over and traps.has(to) and pieces.has(to):
		var trap_info: Dictionary = traps[to] as Dictionary
		if int(trap_info["owner"]) != team:
			var t_type: String = str(trap_info["type"])
			var t_owner: int = int(trap_info["owner"])
			traps.erase(to)
			if t_owner == ChessRules.TEAM_BLACK and _net_has_client():
				_net_expire_client_trap(to)
			if net_transport == NetTransport.TRANSPORT_RELAY:
				_relay_send("trap_triggered", {"cell": _vec_to_arr(to), "type": t_type, "owner": t_owner})
				rpc_trap_triggered(to, t_type, t_owner)
			else:
				rpc_trap_triggered.rpc(to, t_type, t_owner)


func _server_try_place_trap(team: int, cell: Vector2i, card_id: String) -> bool:
	var cost: int = _card_cost_by_id(card_id)
	if game_over or team != current_team or card_plays_left <= 0 or energy[team] < cost:
		return false
	if not ChessRules.is_valid(cell) or pieces.has(cell) or walls.has(cell) or traps.has(cell):
		return false

	var turns: int = 2 if card_id == "bear_trap" else 1
	traps[cell] = {"type": card_id, "owner": team, "turns_left": turns}
	energy[team] = maxi(0, energy[team] - cost)
	card_plays_left = maxi(0, card_plays_left - 1)

	if team != local_team and _net_has_client():
		if net_transport == NetTransport.TRANSPORT_RELAY:
			_relay_send("trap_placed_priv", {"cell": _vec_to_arr(cell), "type": card_id, "turns": turns})
		else:
			rpc_hidden_trap_placed_private.rpc_id(client_peer_id, cell, card_id, turns)
	if net_transport == NetTransport.TRANSPORT_RELAY:
		# SECURITY: NEVER send card_id ("bear_trap"/"landmine") or coordinates on the public channel!
		_relay_send("trap_placed_pub", {"team": team, "id": "", "energy": energy[team], "plays": card_plays_left})
		rpc_hidden_trap_placed_public(team, "", energy[team], card_plays_left)
	else:
		rpc_hidden_trap_placed_public.rpc(team, "", energy[team], card_plays_left)
	return true


func _server_process_public_card(team: int, card_id: String, cell_a: Vector2i, cell_b: Vector2i) -> void:
	var cost: int = _card_cost_by_id(card_id)
	if game_over or team != current_team or card_plays_left <= 0 or energy[team] < cost:
		return
	energy[team] = maxi(0, energy[team] - cost)
	card_plays_left = maxi(0, card_plays_left - 1)
	if card_id == "overdrive":
		card_plays_left += 2

	if net_transport == NetTransport.TRANSPORT_RELAY:
		_relay_send("play_pub_card", {"team": team, "id": card_id, "a1": _vec_to_arr(cell_a), "a2": _vec_to_arr(cell_b), "energy": energy[team], "plays": card_plays_left})
		rpc_play_public_card(team, card_id, cell_a, cell_b, energy[team], card_plays_left)
	else:
		rpc_play_public_card.rpc(team, card_id, cell_a, cell_b, energy[team], card_plays_left)

	# Server checks hidden trap after Double Step landing!
	if card_id == "double_step":
		var fwd: int = ChessRules.forward_dir(team)
		var dest: Vector2i = cell_a + Vector2i(0, fwd * 2)
		if traps.has(dest) and pieces.has(dest):
			var trap_info: Dictionary = traps[dest] as Dictionary
			if int(trap_info["owner"]) != team:
				var t_type: String = str(trap_info["type"])
				var t_owner: int = int(trap_info["owner"])
				traps.erase(dest)
				if t_owner == ChessRules.TEAM_BLACK and _net_has_client():
					_net_expire_client_trap(dest)
				if net_transport == NetTransport.TRANSPORT_RELAY:
					_relay_send("trap_triggered", {"cell": _vec_to_arr(dest), "type": t_type, "owner": t_owner})
					rpc_trap_triggered(dest, t_type, t_owner)
				else:
					rpc_trap_triggered.rpc(dest, t_type, t_owner)


func _server_advance_turn() -> void:
	var next_team: int = ChessRules.opponent(current_team)
	var next_turn_count: int = turn_counts[next_team] + 1
	var next_energy: int = energy[next_team]
	if next_turn_count >= 2:
		next_energy = mini(MAX_ENERGY, next_energy + 1)
	if net_transport == NetTransport.TRANSPORT_RELAY:
		_relay_send("end_turn", {"next_team": next_team, "turn_count": next_turn_count, "energy": next_energy})
		rpc_end_turn(next_team, next_turn_count, next_energy)
	else:
		rpc_end_turn.rpc(next_team, next_turn_count, next_energy)


# ==============================================================================
# @rpc METHODS (SYNCHRONIZED BETWEEN HOST & CLIENT)
# ==============================================================================

@rpc("authority", "call_local", "reliable")
func rpc_start_online_match() -> void:
	_enter_game_view()
	_init_match_state()


@rpc("any_peer", "reliable")
func rpc_request_rematch() -> void:
	_on_peer_rematch_requested()


@rpc("any_peer", "reliable")
func rpc_notify_rematch_ready() -> void:
	_on_peer_rematch_requested()


@rpc("authority", "call_local", "reliable")
func rpc_start_rematch_swap() -> void:
	# Swap White <-> Black cleanly while keeping the same room connection!
	local_team = ChessRules.opponent(local_team)
	board_flipped = (local_team == ChessRules.TEAM_BLACK)
	_rematch_local_ready = false
	_rematch_peer_ready = false
	_enter_game_view()
	_init_match_state()


@rpc("any_peer", "call_local", "reliable")
func rpc_sync_hand_count(team: int, count: int) -> void:
	if team == ChessRules.TEAM_WHITE or team == ChessRules.TEAM_BLACK:
		var old_cnt: int = _safe_int_at(hand_counts, team, 0)
		hand_counts[team] = maxi(0, count)
		if team != local_team and draw_dir != null and not is_drawing_intro and count >= old_cnt:
			draw_dir.play_opponent_single_draw(deck_opp_ui, Vector2(1124.0, 82.0), COL_RED if team == ChessRules.TEAM_BLACK else COL_CYAN, _safe_array_at(decks, team).size())
		_refresh_hud()


@rpc("any_peer", "reliable")
func rpc_request_move_piece(from: Vector2i, to: Vector2i, capture_style: String = "") -> void:
	if not _net_is_server():
		return
	var team: int = _net_sender_team()
	if team == -1:
		return
	_server_process_move(team, from, to, capture_style)


@rpc("authority", "call_local", "reliable")
func rpc_move_piece(from: Vector2i, to: Vector2i, mover_team: int, capture_style: String = "") -> void:
	_apply_chess_move_sync(from, to, mover_team, false, capture_style)


@rpc("authority", "call_local", "reliable")
func rpc_landmine_blocked_king(mine_cell: Vector2i, owner_team: int) -> void:
	if owner_team == local_team:
		client_own_traps.erase(mine_cell)
	var mine_w: Vector2 = cell_to_world(mine_cell)
	sfx.play("mine_boom", 0.04)
	_add_screen_shake(16.0)
	_spawn_cut_in("LANDMINE!", "KING BLOCKED!", COL_RED, 0.50)
	_spawn_shockwave(mine_w, COL_RED, 58.0)
	_spawn_burst_particles(mine_w, COL_RED, 28, Vector2.UP, 180.0, 280.0)
	_spawn_floating_text(mine_w, "BLOCKED!", COL_RED, 26)
	_last_log = "MÌN TẠI %s! VUA BỊ CHẶN!" % _cell_name(mine_cell)
	_clear_all_selections()
	_refresh_hud()


@rpc("authority", "call_local", "reliable")
func rpc_trap_triggered(cell: Vector2i, trap_type: String, owner_team: int) -> void:
	if owner_team == local_team:
		client_own_traps.erase(cell)
	if pieces.has(cell):
		var pv: ChessPiece = pieces[cell] as ChessPiece
		_apply_trap_fx_and_effect(cell, pv, trap_type, owner_team)
	_update_check_indicators()
	_refresh_hud()


@rpc("any_peer", "reliable")
func rpc_request_card_action(card_id: String, cell_a: Vector2i, cell_b: Vector2i) -> void:
	if not _net_is_server():
		return
	var team: int = _net_sender_team()
	if team == -1:
		return
	if card_id == "bear_trap" or card_id == "landmine":
		if not _server_try_place_trap(team, cell_a, card_id):
			if team != local_team and _net_has_client():
				if net_transport == NetTransport.TRANSPORT_RELAY:
					_relay_send("trap_occupied", {"cell": _vec_to_arr(cell_a)})
				else:
					rpc_trap_slot_occupied.rpc_id(client_peer_id, cell_a)
	else:
		_server_process_public_card(team, card_id, cell_a, cell_b)


@rpc("authority", "reliable")
func rpc_trap_slot_occupied(cell: Vector2i) -> void:
	_pending_private_trap_card = null
	sfx.play("error", 0.04)
	_spawn_floating_text(cell_to_world(cell), "Ô ĐÃ CÓ BẪY!", COL_ORANGE, 22)
	_last_log = "Không thể đặt bẫy tại %s!" % _cell_name(cell)
	_refresh_hud()


@rpc("authority", "reliable")
func rpc_hidden_trap_placed_private(cell: Vector2i, trap_type: String, turns: int) -> void:
	client_own_traps[cell] = {"type": trap_type, "owner": local_team, "turns_left": turns}
	if _pending_private_trap_card != null and is_instance_valid(_pending_private_trap_card):
		_consume_local_hand_card(_pending_private_trap_card, local_team, false)
	_pending_private_trap_card = null
	_fx_trap_placed_local(cell, trap_type, turns)
	_refresh_hud()


@rpc("authority", "call_local", "reliable")
func rpc_hidden_trap_placed_public(team: int, _card_id: String, new_energy: int, new_plays: int) -> void:
	energy[team] = new_energy
	card_plays_left = new_plays
	if team != local_team:
		sfx.play("trap_place", 0.05)
		var toast_txt: String = GameSettings.text("hidden_trap_toast")
		_spawn_floating_text(Vector2(640.0, 260.0), toast_txt, COL_ORANGE, 22)
		_push_action_log(GameSettings.text("hidden_trap_log"), COL_ORANGE)
		_last_log = toast_txt
	_layout_hand(true)
	_refresh_hud()


@rpc("authority", "reliable")
func rpc_expire_own_trap(cell: Vector2i) -> void:
	client_own_traps.erase(cell)
	if board_drawer != null:
		board_drawer.queue_redraw()


@rpc("authority", "call_local", "reliable")
func rpc_play_public_card(team: int, card_id: String, cell_a: Vector2i, cell_b: Vector2i, new_energy: int, new_plays: int) -> void:
	energy[team] = new_energy
	card_plays_left = new_plays
	_apply_public_card_effect(team, card_id, cell_a, cell_b, false)
	_layout_hand(true)
	_refresh_hud()


@rpc("any_peer", "reliable")
func rpc_request_end_turn() -> void:
	if not _net_is_server():
		return
	var team: int = _net_sender_team()
	if team != current_team:
		return
	if not has_moved_piece and not _pass_turn_available:
		return
	_server_advance_turn()


@rpc("any_peer", "reliable")
func rpc_request_promote_piece(cell: Vector2i, new_type: String) -> void:
	if not _net_is_server():
		return
	var team: int = _net_sender_team()
	if team != current_team:
		return
	var allowed: Array[String] = []
	allowed.assign(["queen", "rook", "bishop", "knight"])
	if not (new_type in allowed):
		return
	if not pieces.has(cell):
		return
	var pp: ChessPiece = pieces[cell] as ChessPiece
	if pp.team != team or pp.piece_type != "pawn" or not ChessRules.is_promotion_row(team, cell.y):
		return
	if net_transport == NetTransport.TRANSPORT_RELAY:
		_relay_send("promote_piece", {"cell": _vec_to_arr(cell), "type": new_type, "team": team})
		rpc_promote_piece(cell, new_type, team)
	else:
		rpc_promote_piece.rpc(cell, new_type, team)


@rpc("authority", "call_local", "reliable")
func rpc_promote_piece(cell: Vector2i, new_type: String, mover_team: int) -> void:
	_execute_backrank_promotion(cell, new_type, mover_team)


@rpc("authority", "call_local", "reliable")
func rpc_end_turn(next_team: int, next_turn_count: int, next_energy: int) -> void:
	_apply_end_turn_values(next_team, next_turn_count, next_energy)


# ==============================================================================
# SHARED STATE APPLICATION (DETERMINISTIC ON LOCAL, HOST & CLIENT)
# ==============================================================================

func _apply_chess_move_sync(from: Vector2i, to: Vector2i, mover_team: int, is_local_mode: bool, capture_style: String = "") -> void:
	if not pieces.has(from):
		return
	var mover: ChessPiece = pieces[from] as ChessPiece
	var state_before: Dictionary = ChessRules.build_state_map(pieces)
	var from_w: Vector2 = cell_to_world(from)
	var to_w: Vector2 = cell_to_world(to)

	# Local mode King vs Landmine check
	if is_local_mode and mover.piece_type == "king" and traps.has(to):
		var trap_check: Dictionary = traps[to] as Dictionary
		if str(trap_check["type"]) == "landmine" and int(trap_check["owner"]) != mover_team:
			traps.erase(to)
			var mine_w: Vector2 = cell_to_world(to)
			sfx.play("mine_boom", 0.04)
			_add_screen_shake(16.0)
			_spawn_cut_in("LANDMINE!", "KING BLOCKED!", COL_RED, 0.45)
			_spawn_shockwave(mine_w, COL_RED, 58.0)
			_spawn_burst_particles(mine_w, COL_RED, 28, Vector2.UP, 180.0, 280.0)
			_spawn_floating_text(mine_w, "BLOCKED!", COL_RED, 26)
			mover.flash_hit(0.9)
			_last_log = "MÌN TẠI %s! VUA BỊ CHẶN!" % _cell_name(to)
			_refresh_hud()
			return

	var captured_king: bool = false
	var was_capture: bool = false
	var captured_type: String = ""
	var new_ep: Vector2i = Vector2i(-1, -1)
	var victim_color: Color = COL_RED
	var victim_prop: ChessPiece = null

	if mover.piece_type == "pawn":
		if to == en_passant_cell and not pieces.has(to):
			var ep_cap: Vector2i = Vector2i(to.x, from.y)
			if pieces.has(ep_cap):
				var ep_victim: ChessPiece = pieces[ep_cap] as ChessPiece
				captured_type = ep_victim.piece_type
				victim_color = COL_YELLOW if ep_victim.team == ChessRules.TEAM_WHITE else COL_RED
				_record_capture(mover_team, ep_victim)
				pieces.erase(ep_cap)
				victim_prop = ep_victim
				was_capture = true
		elif absi(to.y - from.y) == 2:
			new_ep = Vector2i(from.x, (from.y + to.y) / 2)

	if pieces.has(to):
		var victim: ChessPiece = pieces[to] as ChessPiece
		captured_type = victim.piece_type
		if victim.piece_type == "king":
			captured_king = true
		victim_color = COL_YELLOW if victim.team == ChessRules.TEAM_WHITE else COL_RED
		_record_capture(mover_team, victim)
		pieces.erase(to)
		victim_prop = victim
		was_capture = true

	pieces.erase(from)
	pieces[to] = mover
	mover.grid_pos = to
	mover.has_moved = true

	# Castling rook shift
	if mover.piece_type == "king" and absi(to.x - from.x) == 2:
		if to.x > from.x:
			var rf: Vector2i = Vector2i(7, from.y)
			if pieces.has(rf):
				var r_k: ChessPiece = pieces[rf] as ChessPiece
				pieces.erase(rf)
				var rt: Vector2i = Vector2i(5, from.y)
				pieces[rt] = r_k
				r_k.grid_pos = rt
				r_k.has_moved = true
				r_k.move_to_world(cell_to_world(rt), 0.16, 10.0)
		else:
			var rf_q: Vector2i = Vector2i(0, from.y)
			if pieces.has(rf_q):
				var r_q: ChessPiece = pieces[rf_q] as ChessPiece
				pieces.erase(rf_q)
				var rt_q: Vector2i = Vector2i(3, from.y)
				pieces[rt_q] = r_q
				r_q.grid_pos = rt_q
				r_q.has_moved = true
				r_q.move_to_world(cell_to_world(rt_q), 0.16, 10.0)
		_spawn_floating_text(cell_to_world(to), "CASTLE!", COL_YELLOW, 24)

	last_move_from = from
	last_move_to = to
	en_passant_cell = new_ep
	has_moved_piece = true
	_last_attacker_type = mover.piece_type

	if was_capture and not captured_king:
		var chosen_style: String = capture_style
		if chosen_style == "":
			chosen_style = "slash"
		_play_capture_action_fx(chosen_style, from_w, to_w, mover, victim_prop, victim_color)
	else:
		if victim_prop != null and is_instance_valid(victim_prop):
			victim_prop.queue_free()
		if was_capture:
			mover.move_to_world(to_w, 0.16, 13.0)
			sfx.play("capture", 0.05)
			_add_screen_shake(10.0)
			_spawn_burst_particles(to_w, victim_color, 20, Vector2.UP, 180.0, 240.0)
		else:
			mover.move_to_world(to_w, 0.16, 13.0, func() -> void:
				if sfx != null:
					sfx.play_piece_move(false)
			)

	# Dealer Companion evaluation (strictly local player's own moves in Online/VS AI!)
	if dealer != null and _should_dealer_comment_move(mover_team):
		var state_after: Dictionary = ChessRules.build_state_map(pieces)
		var eval_res: Dictionary = MoveEvaluator.evaluate_move(state_before, state_after, walls, mover_team, from, to, was_capture, captured_type, captured_king)
		dealer.show_evaluation(eval_res)

	if captured_king:
		_trigger_game_over(mover_team, "ĂN ĐƯỢC VUA ĐỐI THỦ!", mover.piece_type)
		return

	if is_local_mode and traps.has(to):
		var trap_info: Dictionary = traps[to] as Dictionary
		if int(trap_info["owner"]) != mover_team:
			var t_type: String = str(trap_info["type"])
			var t_owner: int = int(trap_info["owner"])
			traps.erase(to)
			_apply_trap_fx_and_effect(to, mover, t_type, t_owner)

	if pieces.has(to) and mover.piece_type == "pawn" and ChessRules.is_promotion_row(mover_team, to.y):
		# AI picks Queen automatically; human player opens Persona Radial Promotion Menu!
		if _is_vs_ai() and mover_team == ChessRules.TEAM_BLACK:
			_execute_backrank_promotion(to, "queen", mover_team)
		elif (not _is_online()) or (mover_team == local_team):
			_open_backrank_promo_menu(to, mover_team)

	_last_log = "%s: %s → %s" % [_team_name(mover_team).to_upper(), _cell_name(from), _cell_name(to)]
	_update_check_indicators()
	_refresh_hud()
	if not (_is_vs_ai() and mover_team == ChessRules.TEAM_BLACK):
		_maybe_auto_end_turn()


func _apply_public_card_effect(team: int, card_id: String, cell_a: Vector2i, cell_b: Vector2i, check_local_trap: bool) -> void:
	match card_id:
		"twin_swap":
			if not pieces.has(cell_a) or not pieces.has(cell_b):
				return
			var p_a: ChessPiece = pieces[cell_a] as ChessPiece
			var p_b: ChessPiece = pieces[cell_b] as ChessPiece
			pieces[cell_a] = p_b
			pieces[cell_b] = p_a
			p_a.grid_pos = cell_b
			p_b.grid_pos = cell_a
			p_a.has_moved = true
			p_b.has_moved = true
			var pos_a: Vector2 = cell_to_world(cell_a)
			var pos_b: Vector2 = cell_to_world(cell_b)
			_spawn_card_energy_bolt(Vector2(640.0, 560.0), pos_a, COL_CYAN)
			_spawn_card_energy_bolt(Vector2(640.0, 560.0), pos_b, COL_CYAN)
			p_a.move_to_world(pos_b, 0.22, 26.0)
			p_b.move_to_world(pos_a, 0.22, -22.0)
			sfx.play("swap", 0.04)
			_add_screen_shake(8.5)
			_spawn_burst_particles(pos_a, COL_CYAN, 16, Vector2.UP, 180.0, 200.0)
			_spawn_burst_particles(pos_b, COL_CYAN, 16, Vector2.UP, 180.0, 200.0)
			_spawn_floating_text((pos_a + pos_b) * 0.5, "SWAP!", COL_CYAN, 30)
			_last_log = "TWIN SWAP: %s ↔ %s!" % [_cell_name(cell_a), _cell_name(cell_b)]
			_push_action_log(GameSettings.text("public_card_log") % [_team_name(team).to_upper(), "TWIN SWAP"], COL_CYAN)
			var promo_cell: Vector2i = Vector2i(-1, -1)
			if p_a.piece_type == "pawn" and ChessRules.is_promotion_row(p_a.team, cell_b.y):
				promo_cell = cell_b
			elif p_b.piece_type == "pawn" and ChessRules.is_promotion_row(p_b.team, cell_a.y):
				promo_cell = cell_a
			if promo_cell != Vector2i(-1, -1):
				_trigger_twin_swap_promotion(promo_cell, team)
			else:
				_update_check_indicators()

		"double_step":
			if not pieces.has(cell_a):
				return
			var pv: ChessPiece = pieces[cell_a] as ChessPiece
			var fwd: int = ChessRules.forward_dir(team)
			var dest: Vector2i = cell_a + Vector2i(0, fwd * 2)
			en_passant_cell = cell_a + Vector2i(0, fwd)
			pieces.erase(cell_a)
			pieces[dest] = pv
			pv.grid_pos = dest
			pv.has_moved = true
			pv.move_to_world(cell_to_world(dest), 0.18, 18.0, func() -> void:
				if sfx != null:
					sfx.play_piece_move(false)
			)
			_add_screen_shake(6.0)
			_spawn_burst_particles(cell_to_world(dest), COL_GREEN, 16, Vector2.UP, 120.0, 160.0)
			_spawn_floating_text(cell_to_world(dest), "DOUBLE STEP!", COL_GREEN, 24)
			if check_local_trap and traps.has(dest):
				var trap_info: Dictionary = traps[dest] as Dictionary
				if int(trap_info["owner"]) != team:
					var t_type: String = str(trap_info["type"])
					var t_owner: int = int(trap_info["owner"])
					traps.erase(dest)
					_apply_trap_fx_and_effect(dest, pv, t_type, t_owner)
			if pieces.has(dest) and pv.piece_type == "pawn" and ChessRules.is_promotion_row(team, dest.y):
				pv.piece_type = "queen"
				pv.flash_hit(1.0)
				sfx.play("promote", 0.04)
				_spawn_cut_in("PROMOTION!", "QUEEN ASCENDED", COL_YELLOW, 0.48)
			_last_log = "DOUBLE STEP: %s → %s!" % [_cell_name(cell_a), _cell_name(dest)]
			_push_action_log(GameSettings.text("public_card_log") % [_team_name(team).to_upper(), "DOUBLE STEP"], COL_GREEN)

		"overdrive":
			if game_mode == GameMode.MODE_LOCAL or game_mode == GameMode.MODE_VS_AI:
				card_plays_left += 2
			sfx.play("overdrive", 0.04)
			_add_screen_shake(11.0)
			_spawn_cut_in("OVERDRIVE!", "+2 CARD PLAYS", COL_YELLOW, 0.50)
			_spawn_shockwave(Vector2(640.0, 278.0), COL_YELLOW, 110.0)
			_spawn_burst_particles(Vector2(640.0, 278.0), COL_YELLOW, 26, Vector2.UP, 180.0, 260.0)
			_spawn_floating_text(Vector2(640.0, 238.0), "+2 LƯỢT BÀI!", COL_YELLOW, 30)
			_last_log = "%s: OVERDRIVE! (+2 LƯỢT BÀI)" % _team_name(team).to_upper()
			_push_action_log(GameSettings.text("public_card_log") % [_team_name(team).to_upper(), "OVERDRIVE"], COL_YELLOW)
			if dealer != null:
				dealer.react_event("overdrive", COL_YELLOW)

		"decoy_wall":
			walls[cell_a] = {"owner": team, "turns_left": 2}
			var wp: Vector2 = cell_to_world(cell_a)
			_spawn_card_energy_bolt(Vector2(640.0, 560.0), wp, COL_WHITE)
			_spawn_cut_in("DECOY WALL!", "2-TURN BARRIER", Color("#a8b2d1"), 0.30, false)
			sfx.play("wall", 0.05)
			_add_screen_shake(9.5)
			_spawn_burst_particles(wp, COL_WHITE, 18, Vector2.UP, 160.0, 175.0)
			_spawn_floating_text(wp, "WALL!", COL_WHITE, 26)
			_last_log = "DECOY WALL TẠI %s (2 LƯỢT)!" % _cell_name(cell_a)
			_push_action_log(GameSettings.text("public_card_log") % [_team_name(team).to_upper(), "DECOY WALL"], Color("#a8b2d1"))

		"bribe":
			if not pieces.has(cell_a):
				return
			var bp: ChessPiece = pieces[cell_a] as ChessPiece
			bp.frozen_turns = 2
			bp.bribed = true
			bp.frozen_just_applied = false
			bp.flash_hit(1.0)
			var bpos: Vector2 = cell_to_world(cell_a)
			_spawn_card_energy_bolt(Vector2(640.0, 560.0), bpos, COL_PURPLE)
			sfx.play("bribe", 0.04)
			_add_screen_shake(12.0)
			_spawn_cut_in("BRIBE!", "LOCKED 2 TURNS", COL_PURPLE, 0.36, true)
			_spawn_shockwave(bpos, COL_PURPLE, 48.0)
			_spawn_burst_particles(bpos, COL_PURPLE, 22, Vector2.UP, 180.0, 210.0)
			_spawn_floating_text(bpos, "BRIBED! 2T", COL_PURPLE, 26)
			_last_log = "BRIBE: KHÓA QUÂN TẠI %s (2 LƯỢT)!" % _cell_name(cell_a)
			_push_action_log(GameSettings.text("public_card_log") % [_team_name(team).to_upper(), "BRIBE"], COL_PURPLE)
			if dealer != null:
				dealer.react_event("bribe", COL_PURPLE)

		"promotion_scroll":
			if not pieces.has(cell_a):
				return
			var pp: ChessPiece = pieces[cell_a] as ChessPiece
			var chosen_type: String = _promo_code_to_type(cell_b.x if cell_b.x >= 0 else 0)
			if chosen_type == "queen":
				chosen_type = "rook"
			var ppos: Vector2 = cell_to_world(cell_a)
			_spawn_card_energy_bolt(Vector2(640.0, 560.0), ppos, COL_YELLOW)
			_last_log = "PROMOTION SCROLL: %s → %s!" % [_cell_name(cell_a), chosen_type.to_upper()]
			_push_action_log(GameSettings.text("public_card_log") % [_team_name(team).to_upper(), "PROMO SCROLL"], COL_YELLOW)
			if finisher_dir != null:
				is_animating = true
				await finisher_dir.play_promotion(ppos, pp, chosen_type, COL_YELLOW)
				is_animating = false
			else:
				pp.piece_type = chosen_type
				pp.flash_hit(1.0)
			if dealer != null and _should_dealer_comment_move(team):
				dealer.show_evaluation({
					"grade": "brilliant",
					"badge": "!! " + ("PROMOTED" if GameSettings.is_en() else "THỨC TỈNH"),
					"color": Color("#00e5ff"),
					"comment": "Ooh, bold upgrade~!" if GameSettings.is_en() else "Nâng cấp quá khét luôn~!",
				})

	_update_check_indicators()


func _fx_trap_placed_local(cell: Vector2i, trap_type: String, turns: int) -> void:
	var col: Color = COL_ORANGE if trap_type == "bear_trap" else COL_RED
	var popup: String = "BEAR TRAP!" if trap_type == "bear_trap" else "LANDMINE!"
	var wpos: Vector2 = cell_to_world(cell)
	_spawn_card_energy_bolt(Vector2(640.0, 560.0), wpos, col)
	sfx.play("trap_place", 0.05)
	_add_screen_shake(7.5 if trap_type == "landmine" else 6.0)
	if trap_type == "landmine":
		_spawn_cut_in("MINE SET!", "HIDDEN 1 TURN", COL_RED, 0.32, false)
	_spawn_shockwave(wpos, col, 38.0)
	_spawn_burst_particles(wpos, col, 16, Vector2.UP, 180.0, 155.0)
	_spawn_floating_text(wpos, popup, col, 24)
	_last_log = "ĐÃ ĐẶT BẪY ẨN (%d LƯỢT)!" % turns
	var own_name: String = "BEAR TRAP" if trap_type == "bear_trap" else "LANDMINE"
	_push_action_log(GameSettings.text("own_trap_log") % own_name, col)


func _play_capture_action_fx(style: String, from_w: Vector2, to_w: Vector2, mover: ChessPiece, victim_prop: ChessPiece, victim_color: Color) -> void:
	if finisher_dir == null:
		if victim_prop != null and is_instance_valid(victim_prop):
			victim_prop.queue_free()
		mover.position = to_w
		return
	is_animating = true
	match style:
		"shoot":
			await finisher_dir.play_shoot(from_w, to_w, mover, victim_prop, victim_color)
		"slash":
			await finisher_dir.play_slash(from_w, to_w, mover, victim_prop, victim_color)
		"snipe":
			await finisher_dir.play_snipe(from_w, to_w, mover, victim_prop, victim_color)
		_:
			await finisher_dir.play_slam(from_w, to_w, mover, victim_prop, victim_color)
	is_animating = false
	_refresh_hud()


func _cleanup_victim_prop(victim_prop: ChessPiece) -> void:
	if victim_prop != null and is_instance_valid(victim_prop):
		victim_prop.queue_free()


func _shake_node(node: Node2D, amount: float, duration: float) -> void:
	if not is_instance_valid(node):
		return
	var origin: Vector2 = node.position
	var tw: Tween = create_tween()
	tw.set_ignore_time_scale(true)
	tw.tween_property(node, "position", origin + Vector2(-amount, 2.0), duration * 0.25)
	tw.tween_property(node, "position", origin + Vector2(amount, -2.0), duration * 0.25)
	tw.tween_property(node, "position", origin + Vector2(-amount * 0.6, 1.0), duration * 0.25)
	tw.tween_property(node, "position", origin, duration * 0.25)


func _run_slow_mo_pause(time_sc: float, real_duration: float) -> void:
	if _finisher_active:
		await get_tree().create_timer(real_duration, true, false, true).timeout
		return
	_slow_mo_active = true
	Engine.time_scale = time_sc
	await get_tree().create_timer(real_duration, true, false, true).timeout
	if not _finisher_active:
		Engine.time_scale = 1.0
	_slow_mo_active = false


func _flash_screen_white(duration: float) -> void:
	if _screen_flash_rect == null:
		return
	_screen_flash_rect.color = Color(1.0, 1.0, 1.0, 0.88)
	var tw: Tween = create_tween()
	tw.set_ignore_time_scale(true)
	tw.tween_property(_screen_flash_rect, "color:a", 0.0, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _spawn_weapon_gun(pos_w: Vector2, angle_rad: float) -> Node2D:
	var gun: Node2D = Node2D.new()
	gun.position = pos_w
	gun.rotation = angle_rad
	gun.draw.connect(func() -> void:
		# Grip
		gun.draw_colored_polygon(PackedVector2Array([Vector2(-6.0, 2.0), Vector2(4.0, 2.0), Vector2(1.0, 14.0), Vector2(-9.0, 14.0)]), Color("#2b2628"))
		# Slide + barrel
		gun.draw_rect(Rect2(-8.0, -6.0, 32.0, 10.0), Color("#1b2236"), true)
		gun.draw_rect(Rect2(-8.0, -6.0, 32.0, 10.0), Color("#00d8ff"), false, 1.8)
		gun.draw_rect(Rect2(14.0, -4.0, 12.0, 5.0), Color("#ffffff"), true)
	)
	fx_layer.add_child(gun)
	gun.queue_redraw()
	return gun


func _spawn_weapon_sword(pos_w: Vector2, angle_rad: float) -> Node2D:
	var sword: Node2D = Node2D.new()
	sword.position = pos_w
	sword.rotation = angle_rad
	sword.draw.connect(func() -> void:
		# Handle + gold crossguard
		sword.draw_rect(Rect2(-14.0, -2.5, 14.0, 5.0), Color("#1a1f33"), true)
		sword.draw_rect(Rect2(-2.0, -9.0, 5.0, 18.0), Color("#ffe600"), true)
		# Gleaming blade
		var blade: PackedVector2Array = PackedVector2Array([
			Vector2(3.0, -4.0),
			Vector2(36.0, -2.5),
			Vector2(48.0, 0.0),
			Vector2(36.0, 2.5),
			Vector2(3.0, 4.0),
		])
		sword.draw_colored_polygon(blade, Color.WHITE)
		sword.draw_line(Vector2(3.0, 0.0), Vector2(44.0, 0.0), Color("#00d8ff"), 2.0)
	)
	fx_layer.add_child(sword)
	sword.queue_redraw()
	return sword


func _spawn_afterimage(pos_w: Vector2, col: Color, duration: float) -> void:
	var g: Node2D = Node2D.new()
	g.position = pos_w
	g.draw.connect(func() -> void:
		g.draw_circle(Vector2(0.0, -6.0), 16.0, Color(col.r, col.g, col.b, 0.50))
		g.draw_colored_polygon(PackedVector2Array([Vector2(-14.0, 18.0), Vector2(14.0, 18.0), Vector2(8.0, -6.0), Vector2(-8.0, -6.0)]), Color(col.r, col.g, col.b, 0.45))
	)
	fx_layer.add_child(g)
	g.queue_redraw()
	var tw: Tween = create_tween()
	tw.set_ignore_time_scale(true)
	tw.tween_property(g, "modulate:a", 0.0, duration)
	tw.tween_callback(g.queue_free)


func _spawn_snipe_crosshair(pos_w: Vector2, duration: float) -> void:
	var ch: Node2D = Node2D.new()
	ch.position = pos_w
	ch.scale = Vector2(2.6, 2.6)
	ch.draw.connect(func() -> void:
		ch.draw_arc(Vector2.ZERO, 24.0, 0.0, TAU, 28, Color("#ff2e55"), 2.8)
		ch.draw_arc(Vector2.ZERO, 12.0, 0.0, TAU, 20, Color.WHITE, 2.0)
		ch.draw_line(Vector2(-36.0, 0.0), Vector2(-8.0, 0.0), Color("#ff2e55"), 2.6)
		ch.draw_line(Vector2(8.0, 0.0), Vector2(36.0, 0.0), Color("#ff2e55"), 2.6)
		ch.draw_line(Vector2(0.0, -36.0), Vector2(0.0, -8.0), Color("#ff2e55"), 2.6)
		ch.draw_line(Vector2(0.0, 8.0), Vector2(0.0, 36.0), Color("#ff2e55"), 2.6)
		ch.draw_circle(Vector2.ZERO, 3.0, Color("#ffe600"))
	)
	fx_layer.add_child(ch)
	ch.queue_redraw()
	var tw: Tween = create_tween()
	tw.set_ignore_time_scale(true)
	tw.tween_property(ch, "scale", Vector2(0.95, 0.95), 0.22).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(ch, "rotation", PI * 0.5, 0.22)
	tw.tween_interval(maxf(0.05, duration - 0.26))
	tw.tween_property(ch, "modulate:a", 0.0, 0.08)
	tw.tween_callback(ch.queue_free)


func _spawn_tracer_line(from_w: Vector2, to_w: Vector2, col: Color, width: float, duration: float) -> void:
	var line: Line2D = Line2D.new()
	line.points = PackedVector2Array([from_w, to_w])
	line.width = width
	line.default_color = col
	line.begin_cap_mode = Line2D.LINE_CAP_ROUND
	line.end_cap_mode = Line2D.LINE_CAP_ROUND
	fx_layer.add_child(line)
	var tw: Tween = create_tween()
	tw.set_ignore_time_scale(true)
	tw.tween_property(line, "width", 0.0, duration).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(line, "modulate:a", 0.0, duration)
	tw.tween_callback(line.queue_free)


func _spawn_slash_arc(center_w: Vector2, angle_rad: float, col: Color, radius: float) -> void:
	var arc_node: Node2D = Node2D.new()
	arc_node.position = center_w
	arc_node.rotation = angle_rad
	arc_node.draw.connect(func() -> void:
		arc_node.draw_arc(Vector2.ZERO, radius, -PI * 0.58, PI * 0.58, 22, col, 9.0)
		arc_node.draw_arc(Vector2.ZERO, radius - 4.0, -PI * 0.48, PI * 0.48, 20, Color.WHITE, 4.0)
	)
	fx_layer.add_child(arc_node)
	arc_node.queue_redraw()
	var tw: Tween = create_tween()
	tw.set_ignore_time_scale(true)
	tw.tween_property(arc_node, "scale", Vector2(1.42, 1.42), 0.22).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(arc_node, "modulate:a", 0.0, 0.24)
	tw.tween_callback(arc_node.queue_free)


func _spawn_floor_cracks(center_w: Vector2, col: Color, rays: int) -> void:
	for i: int in range(rays):
		var ang: float = float(i) * (TAU / float(rays)) + randf_range(-0.22, 0.22)
		var pts: PackedVector2Array = PackedVector2Array([center_w])
		var cur: Vector2 = center_w
		for seg: int in range(3):
			var step_len: float = randf_range(16.0, 26.0)
			cur += Vector2(cos(ang), sin(ang)) * step_len
			ang += randf_range(-0.45, 0.45)
			pts.append(cur)
		var line: Line2D = Line2D.new()
		line.points = pts
		line.width = 4.5
		line.default_color = col
		fx_layer.add_child(line)
		var tw: Tween = create_tween()
		tw.set_ignore_time_scale(true)
		tw.tween_property(line, "width", 0.0, 0.42).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_property(line, "modulate:a", 0.0, 0.44)
		tw.tween_callback(line.queue_free)


func _spawn_card_energy_bolt(from_w: Vector2, to_w: Vector2, col: Color) -> void:
	_spawn_tracer_line(from_w, to_w, col, 6.5, 0.22)
	var orb: Node2D = Node2D.new()
	orb.position = from_w
	orb.draw.connect(func() -> void:
		orb.draw_circle(Vector2.ZERO, 12.0, col)
		orb.draw_circle(Vector2.ZERO, 6.0, Color.WHITE)
	)
	fx_layer.add_child(orb)
	orb.queue_redraw()
	var tw: Tween = create_tween()
	tw.set_ignore_time_scale(true)
	tw.tween_property(orb, "position", to_w, 0.14).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tw.tween_property(orb, "scale", Vector2(2.0, 2.0), 0.10)
	tw.parallel().tween_property(orb, "modulate:a", 0.0, 0.12)
	tw.tween_callback(orb.queue_free)


func _should_dealer_comment_move(mover_team: int) -> bool:
	if game_mode == GameMode.MODE_ONLINE_HOST:
		return mover_team == ChessRules.TEAM_WHITE
	if game_mode == GameMode.MODE_ONLINE_CLIENT:
		return mover_team == ChessRules.TEAM_BLACK
	if game_mode == GameMode.MODE_VS_AI:
		return mover_team == ChessRules.TEAM_WHITE
	return true


func _apply_trap_fx_and_effect(cell: Vector2i, pv: ChessPiece, trap_type: String, owner_team: int) -> void:
	var wpos: Vector2 = cell_to_world(cell)
	var victim_team: int = pv.team
	if trap_type == "bear_trap":
		pv.frozen_turns = 1
		pv.bribed = false
		pv.frozen_just_applied = true
		pv.flash_hit(1.0)
		sfx.play("trap_snap", 0.05)
		_add_screen_shake(13.0)
		_spawn_cut_in("BEAR TRAP!", "STUNNED 1 TURN", COL_ORANGE, 0.48)
		_spawn_shockwave(wpos, COL_ORANGE, 48.0)
		_spawn_burst_particles(wpos, COL_ORANGE, 22, Vector2.UP, 180.0, 230.0)
		_spawn_floating_text(wpos, "STUNNED!", COL_ORANGE, 28)
		_push_action_log(GameSettings.text("trap_hit_log") % [_team_name(victim_team).to_upper(), "BEAR TRAP"], COL_ORANGE)
		if dealer != null:
			dealer.react_event("bear_trap_hit", COL_ORANGE)
		_last_log = "DẪM BẪY GẤU TẠI %s!" % _cell_name(cell)
	elif trap_type == "landmine":
		if pv.piece_type == "king":
			sfx.play("mine_boom", 0.04)
			_add_screen_shake(16.0)
			_spawn_cut_in("LANDMINE!", "KING BLOCKED!", COL_RED, 0.50)
			_spawn_floating_text(wpos, "BLOCKED!", COL_RED, 26)
			_push_action_log(GameSettings.text("mine_blocked_log") % _team_name(victim_team).to_upper(), COL_RED)
			if dealer != null:
				dealer.react_event("landmine_hit", COL_RED)
			return
		_record_capture(owner_team, pv)
		pieces.erase(cell)
		pv.queue_free()
		sfx.play("mine_boom", 0.04)
		_add_screen_shake(18.0)
		_spawn_cut_in("LANDMINE!", "TARGET DESTROYED", COL_RED, 0.52)
		_spawn_shockwave(wpos, COL_RED, 64.0)
		_spawn_burst_particles(wpos, COL_RED, 32, Vector2.UP, 180.0, 310.0)
		_spawn_burst_particles(wpos, COL_YELLOW, 18, Vector2.UP, 180.0, 220.0)
		_spawn_floating_text(wpos, "BOOM!", COL_RED, 32)
		_push_action_log(GameSettings.text("trap_hit_log") % [_team_name(victim_team).to_upper(), "LANDMINE"], COL_RED)
		if dealer != null:
			dealer.react_event("landmine_hit", COL_RED)
		_last_log = "MÌN NỔ TẠI %s! HẠ QUÂN ĐỊCH!" % _cell_name(cell)


func _apply_end_turn_sync() -> void:
	var next_team: int = ChessRules.opponent(current_team)
	var next_turn_count: int = turn_counts[next_team] + 1
	var next_energy: int = energy[next_team]
	if next_turn_count >= 2:
		next_energy = mini(MAX_ENERGY, next_energy + 1)
	_apply_end_turn_values(next_team, next_turn_count, next_energy)


func _apply_end_turn_values(next_team: int, next_turn_count: int, next_energy: int) -> void:
	# Tick down freeze/bribe on team that just finished
	for key: Variant in pieces.keys():
		var c: Vector2i = key as Vector2i
		var pv: ChessPiece = pieces[c] as ChessPiece
		if pv.team == current_team and pv.frozen_turns > 0:
			if pv.frozen_just_applied:
				pv.frozen_just_applied = false
			else:
				pv.frozen_turns -= 1
				if pv.frozen_turns <= 0:
					pv.bribed = false
					_spawn_floating_text(cell_to_world(c), "FREE!", COL_GREEN, 18)

	var prev_team: int = current_team
	current_team = next_team
	turn_counts[current_team] = next_turn_count
	energy[current_team] = next_energy
	turn_timers = [TURN_TIME_LIMIT, TURN_TIME_LIMIT]
	_last_timer_warn_sec = -1
	_timer_sync_accum = 0.0

	# Tick down traps on Host/Local (and send private expire RPC to Client for its own traps)
	if game_mode == GameMode.MODE_LOCAL or game_mode == GameMode.MODE_ONLINE_HOST:
		var expired_traps: Array[Vector2i] = _tick_map_durations(traps, false)
		if game_mode == GameMode.MODE_ONLINE_HOST and _net_has_client() and current_team == ChessRules.TEAM_BLACK:
			for ec: Vector2i in expired_traps:
				_net_expire_client_trap(ec)
	elif game_mode == GameMode.MODE_ONLINE_CLIENT and current_team == ChessRules.TEAM_BLACK:
		_tick_map_durations(client_own_traps, false)
	# Tick down walls & battle scars everywhere (public!)
	_tick_map_durations(walls, true)
	_tick_battle_scars()

	card_plays_left = 1
	has_moved_piece = false
	if not _is_online() and not _is_vs_ai():
		_rebuild_active_hand_ui(true)
	else:
		_layout_hand(true)
	_animate_turn_banner(1.0 if prev_team == ChessRules.TEAM_WHITE else -1.0)

	_update_check_indicators()
	var state: Dictionary = ChessRules.build_state_map(pieces)
	var king_c: Vector2i = ChessRules.find_king_cell(state, current_team)
	if king_c == Vector2i(-1, -1):
		_trigger_game_over(ChessRules.opponent(current_team), "VUA ĐÃ BỊ HẠ!", _last_attacker_type)
		return

	var in_chk: bool = ChessRules.is_in_check(state, walls, current_team)
	var has_move: bool = ChessRules.has_any_legal_move(state, walls, current_team, en_passant_cell)
	_pass_turn_available = false

	if not has_move:
		if in_chk:
			_trigger_game_over(ChessRules.opponent(current_team), "CHIẾU BÍ (CHECKMATE)!", _last_attacker_type)
			return
		if _team_has_frozen_piece(current_team):
			_pass_turn_available = true
			_last_log = "BỊ KHÓA — BẤM END TURN!"
		else:
			_trigger_draw("HÒA CỜ (STALEMATE)!")
			return
	elif in_chk:
		sfx.play("check", 0.03)
		_add_screen_shake(8.5)
		_spawn_floating_text(cell_to_world(king_c), "CHECK!", COL_RED, 30)

	_refresh_hud()

	# Launch AI turn automatically when playing VS AI and it's Black's turn!
	if _is_vs_ai() and current_team == ChessRules.TEAM_BLACK and not game_over:
		_run_ai_turn()


func _run_ai_turn() -> void:
	var my_match: int = _match_id
	is_busy = true
	_last_log = "AI ĐANG SUY NGHĨ..."
	_refresh_hud()

	await get_tree().create_timer(0.62).timeout
	if my_match != _match_id or game_over or current_team != ChessRules.TEAM_BLACK:
		is_busy = false
		return

	# 1. AI Card Phase (respects Energy and card_plays_left, including Overdrive combos!)
	var max_cards_guard: int = 5
	while card_plays_left > 0 and max_cards_guard > 0 and not game_over:
		max_cards_guard -= 1
		var ai_hand: Array = hand_data[ChessRules.TEAM_BLACK] as Array
		# AI only knows its own traps (never cheats by seeing player's hidden traps!)
		var ai_known_traps: Dictionary = {}
		for tk: Variant in traps.keys():
			var tc: Vector2i = tk as Vector2i
			var td: Dictionary = traps[tc] as Dictionary
			if int(td["owner"]) == ChessRules.TEAM_BLACK:
				ai_known_traps[tc] = td
		var card_plan: Dictionary = AIController.choose_best_card(
			ChessRules.TEAM_BLACK,
			ai_hand,
			energy[ChessRules.TEAM_BLACK],
			card_plays_left,
			pieces,
			walls,
			ai_known_traps,
			en_passant_cell
		)
		if not bool(card_plan["use"]):
			break

		var c_idx: int = int(card_plan["card_index"])
		var cell_a: Vector2i = card_plan["cell_a"] as Vector2i
		var cell_b: Vector2i = card_plan["cell_b"] as Vector2i
		var cd: CardData = ai_hand[c_idx] as CardData

		energy[ChessRules.TEAM_BLACK] = maxi(0, energy[ChessRules.TEAM_BLACK] - cd.cost)
		card_plays_left = maxi(0, card_plays_left - 1)
		var ai_discard: Array = discards[ChessRules.TEAM_BLACK] as Array
		ai_hand.remove_at(c_idx)
		ai_discard.append(cd)
		var ai_drew: bool = _draw_card_for_team(ChessRules.TEAM_BLACK)
		if ai_drew and draw_dir != null:
			draw_dir.play_opponent_single_draw(deck_opp_ui, Vector2(1124.0, 82.0), COL_RED, _safe_array_at(decks, ChessRules.TEAM_BLACK).size())

		if cd.id == "bear_trap" or cd.id == "landmine":
			var turns: int = 2 if cd.id == "bear_trap" else 1
			if not traps.has(cell_a) and not pieces.has(cell_a) and not walls.has(cell_a):
				traps[cell_a] = {"type": cd.id, "owner": ChessRules.TEAM_BLACK, "turns_left": turns}
				sfx.play("trap_place", 0.05)
				var ai_toast: String = GameSettings.text("hidden_trap_toast")
				_spawn_floating_text(Vector2(640.0, 250.0), ai_toast, COL_ORANGE, 22)
				_push_action_log(GameSettings.text("hidden_trap_log"), COL_ORANGE)
				_last_log = ai_toast
		else:
			_apply_public_card_effect(ChessRules.TEAM_BLACK, cd.id, cell_a, cell_b, true)

		_refresh_hud()
		await get_tree().create_timer(0.72).timeout
		if my_match != _match_id or game_over:
			is_busy = false
			return
		while is_promoting or is_animating:
			await get_tree().create_timer(0.08).timeout
			if my_match != _match_id or game_over:
				is_busy = false
				return

	# 2. AI Mandatory Chess Move Phase (picks random dramatic capture style!)
	if not has_moved_piece and not game_over:
		var move_plan: Dictionary = AIController.choose_best_move(ChessRules.TEAM_BLACK, pieces, walls, en_passant_cell)
		if bool(move_plan["found"]):
			var m_from: Vector2i = move_plan["from"] as Vector2i
			var m_to: Vector2i = move_plan["to"] as Vector2i
			var styles: Array[String] = ["shoot", "slash", "slam", "snipe"]
			var ai_style: String = styles[randi() % styles.size()]
			_apply_chess_move_sync(m_from, m_to, ChessRules.TEAM_BLACK, true, ai_style)
			_refresh_hud()
			await get_tree().create_timer(0.65).timeout
			if my_match != _match_id or game_over:
				is_busy = false
				return

	# 3. End AI turn cleanly
	is_busy = false
	if not game_over and current_team == ChessRules.TEAM_BLACK:
		_apply_end_turn_sync()


func _tick_map_durations(map: Dictionary, show_expire: bool) -> Array[Vector2i]:
	var to_remove: Array[Vector2i] = []
	for key: Variant in map.keys():
		var cell: Vector2i = key as Vector2i
		var entry: Dictionary = map[cell] as Dictionary
		if int(entry["owner"]) == current_team:
			var left: int = int(entry["turns_left"]) - 1
			entry["turns_left"] = left
			if left <= 0:
				to_remove.append(cell)
	for rc: Vector2i in to_remove:
		map.erase(rc)
		if show_expire:
			_spawn_floating_text(cell_to_world(rc), "EXPIRED", COL_TEXT_DIM, 16)
	return to_remove


func _team_has_frozen_piece(team: int) -> bool:
	for key: Variant in pieces.keys():
		var c: Vector2i = key as Vector2i
		var pv: ChessPiece = pieces[c] as ChessPiece
		if pv.team == team and pv.frozen_turns > 0:
			return true
	return false


func _record_capture(by_team: int, victim: ChessPiece) -> void:
	var list: Array = captured_by[by_team] as Array
	list.append(victim.get_display_letter())


func _update_check_indicators() -> void:
	var state: Dictionary = ChessRules.build_state_map(pieces)
	var w_check: bool = ChessRules.is_in_check(state, walls, ChessRules.TEAM_WHITE)
	var b_check: bool = ChessRules.is_in_check(state, walls, ChessRules.TEAM_BLACK)
	for key: Variant in pieces.keys():
		var c: Vector2i = key as Vector2i
		var pv: ChessPiece = pieces[c] as ChessPiece
		if pv.piece_type == "king":
			pv.is_in_check_king = w_check if pv.team == ChessRules.TEAM_WHITE else b_check
		else:
			pv.is_in_check_king = false
	if arena_props != null:
		if _is_online() or _is_vs_ai():
			arena_props.is_in_check = w_check if local_team == ChessRules.TEAM_WHITE else b_check
		else:
			arena_props.is_in_check = w_check or b_check


func _tick_turn_timer(delta: float) -> void:
	if in_lobby or game_over or is_drawing_intro or is_animating:
		return
	if king_cutin != null and king_cutin.is_playing:
		return
	# Pause clock during offline ESC/Settings or Guide overlay (never pause in Online matches!)
	var guide_open_now: bool = (lobby_ui != null and lobby_ui.is_guide_open())
	if not _is_online() and ((pause_menu != null and pause_menu.visible) or guide_open_now):
		return

	var t_cur: float = maxf(0.0, turn_timers[current_team] - delta)
	turn_timers[current_team] = t_cur
	var sec_left: int = int(ceil(t_cur))

	# Escalating warning tick SFX each integer second when <= 10s
	if sec_left <= 10 and sec_left > 0 and sec_left != _last_timer_warn_sec:
		_last_timer_warn_sec = sec_left
		if sfx != null:
			var urgency: float = clampf(1.0 - float(sec_left - 1) / 9.0, 0.0, 1.0)
			sfx.play_with_pitch("hover", lerpf(0.95, 1.58, urgency), "select")

	# Online Host periodically syncs clock so both peers never drift
	if game_mode == GameMode.MODE_ONLINE_HOST:
		_timer_sync_accum += delta
		if _timer_sync_accum >= 2.0:
			_timer_sync_accum = 0.0
			if net_transport == NetTransport.TRANSPORT_RELAY:
				_relay_send("sync_timer", {"team": current_team, "left": t_cur})
			elif _net_has_client():
				rpc_sync_timer.rpc(current_team, t_cur)

	# Time expired!
	if t_cur <= 0.0:
		if not _is_online():
			_apply_timeout_loss(current_team)
		elif game_mode == GameMode.MODE_ONLINE_HOST:
			if net_transport == NetTransport.TRANSPORT_RELAY:
				_relay_send("timeout_loss", {"loser": current_team})
				rpc_timeout_loss(current_team)
			else:
				rpc_timeout_loss.rpc(current_team)


func _update_turn_timer_visuals() -> void:
	var w_sec: int = int(ceil(maxf(0.0, turn_timers[0])))
	var b_sec: int = int(ceil(maxf(0.0, turn_timers[1])))
	var w_active: bool = (current_team == ChessRules.TEAM_WHITE) and (not game_over)
	var b_active: bool = (current_team == ChessRules.TEAM_BLACK) and (not game_over)
	var blink: bool = fmod(_bg_time * 7.0, 2.0) < 1.0

	var w_col: Color = COL_TEXT_DIM
	var w_border: Color = Color("#36455c")
	if w_active:
		if w_sec <= 10:
			w_col = COL_RED if blink else COL_YELLOW
			w_border = COL_RED if blink else COL_YELLOW
		else:
			w_col = COL_CYAN
			w_border = COL_CYAN

	var b_col: Color = COL_TEXT_DIM
	var b_border: Color = Color("#36455c")
	if b_active:
		if b_sec <= 10:
			b_col = COL_RED if blink else COL_YELLOW
			b_border = COL_RED if blink else COL_YELLOW
		else:
			b_col = COL_RED
			b_border = COL_RED

	var w_txt: String = "%ds" % (w_sec if w_active else int(ceil(TURN_TIME_LIMIT)))
	var b_txt: String = "%ds" % (b_sec if b_active else int(ceil(TURN_TIME_LIMIT)))
	if game_over:
		w_txt = "%ds" % w_sec
		b_txt = "%ds" % b_sec

	if lbl_timer_white != null:
		lbl_timer_white.text = w_txt
		lbl_timer_white.add_theme_color_override("font_color", w_col)
	if lbl_timer_black != null:
		lbl_timer_black.text = b_txt
		lbl_timer_black.add_theme_color_override("font_color", b_col)
	if lbl_panel_timer_white != null:
		lbl_panel_timer_white.text = "⏱ " + w_txt
		lbl_panel_timer_white.add_theme_color_override("font_color", w_col)
	if lbl_panel_timer_black != null:
		lbl_panel_timer_black.text = "⏱ " + b_txt
		lbl_panel_timer_black.add_theme_color_override("font_color", b_col)
	if timer_pill_white != null:
		timer_pill_white.border_color = w_border
		timer_pill_white.modulate.a = 1.0 if w_active else 0.58
		timer_pill_white.queue_redraw()
	if timer_pill_black != null:
		timer_pill_black.border_color = b_border
		timer_pill_black.modulate.a = 1.0 if b_active else 0.58
		timer_pill_black.queue_redraw()

	# Final 10-second red edge warning pulse
	if _timer_danger_overlay != null:
		var paused_ui: bool = (not _is_online() and ((pause_menu != null and pause_menu.visible) or (lobby_ui != null and lobby_ui.is_guide_open())))
		var cur_sec: int = int(ceil(maxf(0.0, _safe_float_timer(current_team))))
		var show_danger: bool = (not in_lobby and not game_over and not is_drawing_intro and not paused_ui and cur_sec <= 10 and cur_sec > 0)
		_timer_danger_overlay.visible = show_danger
		if show_danger:
			var urg: float = clampf(1.0 - float(cur_sec - 1) / 9.0, 0.0, 1.0)
			var spd: float = lerpf(4.5, 12.5, urg)
			_danger_pulse_alpha = (0.14 + urg * 0.22) * (0.5 + 0.5 * sin(_bg_time * spd))
			_timer_danger_overlay.queue_redraw()


func _safe_float_timer(team: int) -> float:
	if team >= 0 and team < turn_timers.size():
		return turn_timers[team]
	return TURN_TIME_LIMIT


func _draw_timer_danger_overlay() -> void:
	if _timer_danger_overlay == null or _danger_pulse_alpha <= 0.005:
		return
	var sz: Vector2 = _timer_danger_overlay.size
	var w: float = sz.x if sz.x > 1.0 else 1280.0
	var h: float = sz.y if sz.y > 1.0 else 720.0
	var a: float = _danger_pulse_alpha
	var bands: int = 3
	for bi: int in range(bands):
		var thickness: float = 10.0 + float(bi) * 14.0
		var ba: float = a * (1.0 - float(bi) * 0.30)
		var col: Color = Color(1.0, 0.14, 0.28, ba)
		_timer_danger_overlay.draw_rect(Rect2(0.0, 0.0, w, thickness), col, true)
		_timer_danger_overlay.draw_rect(Rect2(0.0, h - thickness, w, thickness), col, true)
		_timer_danger_overlay.draw_rect(Rect2(0.0, 0.0, thickness, h), col, true)
		_timer_danger_overlay.draw_rect(Rect2(w - thickness, 0.0, thickness, h), col, true)


func _clear_action_log() -> void:
	_action_log_entries.clear()
	for lbl: Label in _action_log_labels:
		lbl.text = ""


func _push_action_log(msg: String, col: Color = COL_WHITE) -> void:
	_action_log_entries.append({"text": msg, "color": col})
	while _action_log_entries.size() > 4:
		_action_log_entries.remove_at(0)
	var cnt: int = _action_log_entries.size()
	for i: int in range(_action_log_labels.size()):
		var lbl: Label = _action_log_labels[i]
		if i < cnt:
			var ent: Dictionary = _action_log_entries[i] as Dictionary
			lbl.text = str(ent["text"])
			var base_c: Color = ent["color"] as Color
			var age_fade: float = lerpf(0.62, 1.0, float(i + 1) / float(maxi(1, cnt)))
			lbl.add_theme_color_override("font_color", Color(base_c.r, base_c.g, base_c.b, age_fade))
		else:
			lbl.text = ""


@rpc("authority", "reliable")
func rpc_sync_timer(team: int, left: float) -> void:
	if team == ChessRules.TEAM_WHITE or team == ChessRules.TEAM_BLACK:
		if team == current_team:
			turn_timers[team] = clampf(left, 0.0, TURN_TIME_LIMIT)


@rpc("authority", "call_local", "reliable")
func rpc_timeout_loss(loser_team: int) -> void:
	_apply_timeout_loss(loser_team)


func _apply_timeout_loss(loser_team: int) -> void:
	if game_over:
		return
	game_over = true
	turn_timers[loser_team] = 0.0
	_close_radial_menu()
	_close_promo_menu()
	if draw_dir != null:
		draw_dir.clear_flying_cards()
	is_drawing_intro = false
	_clear_all_selections()
	var winner: int = ChessRules.opponent(loser_team)
	var accent: Color = COL_CYAN if winner == ChessRules.TEAM_WHITE else COL_RED
	if sfx != null:
		sfx.play("check", 0.02)
	_show_game_over_overlay(
		GameSettings.text("timeout_title"),
		COL_RED,
		(GameSettings.text("timeout_sub") % _team_name(loser_team).to_upper()) + "  •  " + (GameSettings.text("win_suffix") % _team_name(winner).to_upper())
	)
	_last_log = lbl_overlay_sub.text
	_push_action_log(_last_log, COL_RED)
	if dealer != null:
		var viewer_won: bool = (winner == local_team) if (_is_online() or _is_vs_ai()) else true
		dealer.react_event("timeout_win" if viewer_won else "timeout_loss", accent)
	if _timer_danger_overlay != null:
		_timer_danger_overlay.visible = false
	_update_turn_timer_visuals()
	_refresh_hud()


@rpc("authority", "call_local", "reliable")
func rpc_sync_king_cutin(attacker_type: String, winner: int, reason: String) -> void:
	game_over = true
	_clear_all_selections()
	var state: Dictionary = ChessRules.build_state_map(pieces)
	var target_cell: Vector2i = ChessRules.find_king_cell(state, ChessRules.opponent(winner))
	var target_world: Vector2 = cell_to_world(target_cell) if target_cell != Vector2i(-1, -1) else cell_to_world(last_move_to if last_move_to != Vector2i(-1, -1) else Vector2i(3, 3))
	_play_king_finisher(winner, reason, target_world, attacker_type)


func _trigger_game_over(winner: int, reason: String, attacker_type: String = "") -> void:
	if game_over:
		return
	var atk_t: String = attacker_type if attacker_type != "" else _last_attacker_type
	if game_mode == GameMode.MODE_ONLINE_HOST:
		if net_transport == NetTransport.TRANSPORT_RELAY:
			_relay_send("sync_king_cutin", {"attacker_type": atk_t, "winner": winner, "reason": reason})
			rpc_sync_king_cutin(atk_t, winner, reason)
		else:
			rpc_sync_king_cutin.rpc(atk_t, winner, reason)
		return
	game_over = true
	_clear_all_selections()
	var state: Dictionary = ChessRules.build_state_map(pieces)
	var target_cell: Vector2i = ChessRules.find_king_cell(state, ChessRules.opponent(winner))
	var target_world: Vector2 = cell_to_world(target_cell) if target_cell != Vector2i(-1, -1) else cell_to_world(last_move_to if last_move_to != Vector2i(-1, -1) else Vector2i(3, 3))
	_play_king_finisher(winner, reason, target_world, atk_t)


func _play_king_finisher(winner: int, reason: String, target_world: Vector2, attacker_type: String = "queen") -> void:
	if _finisher_active:
		return
	_finisher_active = true
	var my_match: int = _match_id
	var accent: Color = COL_CYAN if winner == ChessRules.TEAM_WHITE else COL_RED

	# 0. Honor player Cut-In preference (auto / random / fixed / off)
	var cutin_pick: String = GameSettings.resolve_cutin_piece(attacker_type)
	if cutin_pick == "":
		sfx.play("checkmate", 0.02)
		sfx.play("win", 0.02)
		_finisher_active = false
		_show_game_over_overlay(GameSettings.text("win_suffix") % _team_name(winner).to_upper(), accent, reason)
		_refresh_hud()
		return
	if king_cutin != null:
		await king_cutin.play_king_cutin(cutin_pick, winner, sfx, bgm_player, Callable(self, "_spawn_cut_in"))
		if my_match != _match_id:
			_finisher_active = false
			return

	# 1. Sound + camera punch zoom + diagonal glass-shatter slash lines
	sfx.play("checkmate", 0.02)
	_add_screen_shake(22.0)

	var zoom_tw: Tween = create_tween()
	zoom_tw.tween_property(camera, "zoom", Vector2(1.24, 1.24), 0.14).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	zoom_tw.parallel().tween_property(camera, "position", Vector2(640.0, 360.0).lerp(target_world, 0.35), 0.14).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)

	_spawn_finisher_slash(target_world, -0.58, accent, 18.0)
	_spawn_finisher_slash(target_world, 0.32, COL_WHITE, 12.0)
	_spawn_shockwave(target_world, accent, 118.0)
	_spawn_shockwave(target_world, COL_WHITE, 78.0)
	_spawn_burst_particles(target_world, accent, 38, Vector2.UP, 180.0, 380.0)
	_spawn_burst_particles(target_world, COL_WHITE, 26, Vector2.UP, 180.0, 320.0)
	_spawn_burst_particles(target_world, COL_YELLOW, 18, Vector2.UP, 180.0, 260.0)

	# 2. Dramatic P3R hit-stop freeze (uses ignore_time_scale = true so it never hangs!)
	_hit_stop_active = true
	Engine.time_scale = 0.08
	await get_tree().create_timer(0.22, true, false, true).timeout
	Engine.time_scale = 1.0
	_hit_stop_active = false

	if my_match != _match_id:
		camera.zoom = Vector2.ONE
		camera.position = Vector2(640.0, 360.0)
		_finisher_active = false
		return

	# 3. Full-width P3R Finisher Cut-In Slash Banner
	_spawn_cut_in(GameSettings.text("finisher_title"), GameSettings.text("finisher_sub"), accent, 0.78)
	sfx.play("win", 0.02)

	await get_tree().create_timer(0.76).timeout
	var reset_tw: Tween = create_tween()
	reset_tw.tween_property(camera, "zoom", Vector2.ONE, 0.22).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	reset_tw.parallel().tween_property(camera, "position", Vector2(640.0, 360.0), 0.22).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)

	_finisher_active = false
	if my_match != _match_id:
		return

	_show_game_over_overlay(GameSettings.text("win_suffix") % _team_name(winner).to_upper(), accent, reason)
	_refresh_hud()


func _spawn_finisher_slash(center_w: Vector2, angle_rad: float, col: Color, width: float) -> void:
	var dir: Vector2 = Vector2(cos(angle_rad), sin(angle_rad))
	var line: Line2D = Line2D.new()
	line.points = PackedVector2Array([center_w - dir * 560.0, center_w + dir * 560.0])
	line.width = width
	line.default_color = col
	line.begin_cap_mode = Line2D.LINE_CAP_ROUND
	line.end_cap_mode = Line2D.LINE_CAP_ROUND
	fx_layer.add_child(line)
	var tw: Tween = create_tween()
	tw.tween_property(line, "width", 0.0, 0.34).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(line, "modulate:a", 0.0, 0.36)
	tw.tween_callback(line.queue_free)


func _trigger_draw(reason: String) -> void:
	game_over = true
	_clear_all_selections()
	_show_game_over_overlay(GameSettings.text("draw_title"), COL_YELLOW, reason)
	_refresh_hud()


func _on_toggle_mute() -> void:
	sfx.muted = not sfx.muted
	btn_mute.set_text("SFX: OFF" if sfx.muted else "SFX: ON")


# ==============================================================================
# BOARD, TRAPS, WALLS & SNAPPY RETICLE DRAWING
# ==============================================================================

func _draw_board() -> void:
	var board_rect: Rect2 = Rect2(BOARD_ORIGIN, Vector2(BOARD_PX, BOARD_PX))
	var active_col: Color = _team_color(current_team)
	var mood_shadow: Color = COL_CYAN if _arena_mood == 0 else (Color("#ff2a5f") if _arena_mood == 1 else Color("#ffd447"))

	board_drawer.draw_rect(Rect2(BOARD_ORIGIN + Vector2(14.0, 14.0), Vector2(BOARD_PX, BOARD_PX)), mood_shadow, true)
	board_drawer.draw_rect(Rect2(BOARD_ORIGIN + Vector2(8.0, 8.0), Vector2(BOARD_PX, BOARD_PX)), COL_BG_DARK, true)
	board_drawer.draw_rect(board_rect.grow(9.0), COL_BG_DARK, true)
	board_drawer.draw_rect(board_rect.grow(9.0), COL_WHITE, false, 3.0)
	board_drawer.draw_rect(board_rect.grow(2.0), active_col, false, 2.2)

	for row: int in range(BOARD_SIZE):
		for col: int in range(BOARD_SIZE):
			var is_light: bool = ((row + col) % 2) == 0
			var vx: int = (BOARD_SIZE - 1 - col) if board_flipped else col
			var vy: int = (BOARD_SIZE - 1 - row) if board_flipped else row
			var rect: Rect2 = Rect2(BOARD_ORIGIN + Vector2(float(vx) * TILE_SIZE, float(vy) * TILE_SIZE), Vector2(TILE_SIZE, TILE_SIZE))
			board_drawer.draw_rect(rect, COL_IVORY if is_light else COL_CHARCOAL, true)
			if not is_light:
				var tr: Vector2 = Vector2(rect.end.x, rect.position.y)
				board_drawer.draw_colored_polygon(PackedVector2Array([tr + Vector2(-7.0, 0.0), tr, tr + Vector2(0.0, 7.0)]), Color(COL_RED.r, COL_RED.g, COL_RED.b, 0.28))

	for lm: Vector2i in [last_move_from, last_move_to]:
		if ChessRules.is_valid(lm):
			var lw: Vector2 = cell_to_world(lm)
			var lmr: Rect2 = Rect2(lw - Vector2(TILE_SIZE, TILE_SIZE) * 0.5, Vector2(TILE_SIZE, TILE_SIZE))
			board_drawer.draw_rect(lmr, Color(COL_YELLOW.r, COL_YELLOW.g, COL_YELLOW.b, 0.28), true)

	# Persistent subtle Battle Scars (2 turns, below pieces for clean readability)
	for key_sc: Variant in battle_scars.keys():
		var sc_cell: Vector2i = key_sc as Vector2i
		var sc_data: Dictionary = battle_scars[sc_cell] as Dictionary
		_draw_battle_scar(sc_cell, sc_data)

	var font: Font = GameFontsScript.get_display_font()
	for i: int in range(BOARD_SIZE):
		var file_idx: int = (BOARD_SIZE - 1 - i) if board_flipped else i
		var rank_idx: int = (i + 1) if board_flipped else (BOARD_SIZE - i)
		board_drawer.draw_string(font, BOARD_ORIGIN + Vector2(float(i) * TILE_SIZE + TILE_SIZE * 0.42, BOARD_PX + 11.0), String.chr(65 + file_idx), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, COL_WHITE)
		board_drawer.draw_string(font, BOARD_ORIGIN + Vector2(-10.5, float(i) * TILE_SIZE + TILE_SIZE * 0.58), str(rank_idx), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, COL_WHITE)

	# Decoy Walls (visible to both players)
	for key: Variant in walls.keys():
		var wc: Vector2i = key as Vector2i
		var wdata: Dictionary = walls[wc] as Dictionary
		_draw_wall(wc, int(wdata["turns_left"]))

	# Hidden Traps: ONLY visible to owning player!
	if game_mode == GameMode.MODE_ONLINE_CLIENT:
		for key: Variant in client_own_traps.keys():
			var tc_c: Vector2i = key as Vector2i
			var td_c: Dictionary = client_own_traps[tc_c] as Dictionary
			_draw_hidden_trap(tc_c, str(td_c["type"]), int(td_c["turns_left"]))
	else:
		var viewer_team: int = ChessRules.TEAM_WHITE if (game_mode == GameMode.MODE_ONLINE_HOST or game_mode == GameMode.MODE_VS_AI) else current_team
		for key: Variant in traps.keys():
			var tc: Vector2i = key as Vector2i
			var tdata: Dictionary = traps[tc] as Dictionary
			if int(tdata["owner"]) == viewer_team:
				_draw_hidden_trap(tc, str(tdata["type"]), int(tdata["turns_left"]))

	if game_over:
		return

	if selected_card_ui != null:
		var pulse: float = 0.72 + 0.28 * sin(_bg_time * 11.0)
		var ac: Color = selected_card_ui.card_data.accent_color
		for tc_h: Vector2i in valid_card_cells:
			var r: Rect2 = Rect2(cell_to_world(tc_h) - Vector2(TILE_SIZE, TILE_SIZE) * 0.5, Vector2(TILE_SIZE, TILE_SIZE)).grow(-2.0)
			var hov: bool = (tc_h == hovered_cell)
			board_drawer.draw_rect(r, Color(ac.r, ac.g, ac.b, (0.45 if hov else 0.22) * pulse), true)
			board_drawer.draw_rect(r, COL_WHITE if hov else ac, false, 2.4 if hov else 1.8)

	elif selected_piece_cell != Vector2i(-1, -1):
		var sr: Rect2 = Rect2(cell_to_world(selected_piece_cell) - Vector2(TILE_SIZE, TILE_SIZE) * 0.5, Vector2(TILE_SIZE, TILE_SIZE))
		board_drawer.draw_rect(sr.grow(-2.0), Color(COL_YELLOW.r, COL_YELLOW.g, COL_YELLOW.b, 0.34), true)
		for mc: Vector2i in legal_move_cells:
			var mr: Rect2 = Rect2(cell_to_world(mc) - Vector2(TILE_SIZE, TILE_SIZE) * 0.5, Vector2(TILE_SIZE, TILE_SIZE))
			var hov: bool = (mc == hovered_cell)
			var is_cap: bool = pieces.has(mc) or (mc == en_passant_cell and pieces.has(selected_piece_cell) and (pieces[selected_piece_cell] as ChessPiece).piece_type == "pawn")
			var hcol: Color = COL_RED if is_cap else COL_CYAN
			board_drawer.draw_rect(mr.grow(-2.0), Color(hcol.r, hcol.g, hcol.b, 0.34 if hov else 0.16), true)
			if is_cap:
				board_drawer.draw_rect(mr.grow(-3.0), hcol, false, 3.6 if hov else 2.6)
			else:
				var dc: Vector2 = mr.get_center()
				var dm: float = 10.0 if hov else 7.0
				var diamond: PackedVector2Array = PackedVector2Array([dc + Vector2(0.0, -dm), dc + Vector2(dm, 0.0), dc + Vector2(0.0, dm), dc + Vector2(-dm, 0.0)])
				board_drawer.draw_colored_polygon(diamond, hcol)
				board_drawer.draw_polyline(PackedVector2Array([diamond[0], diamond[1], diamond[2], diamond[3], diamond[0]]), COL_BG_DARK, 1.8, false)

	if ChessRules.is_valid(hovered_cell):
		var hr: Rect2 = Rect2(cell_to_world(hovered_cell) - Vector2(TILE_SIZE, TILE_SIZE) * 0.5, Vector2(TILE_SIZE, TILE_SIZE)).grow(-1.0)
		var is_cap_hov: bool = (selected_piece_cell != Vector2i(-1, -1)) and (hovered_cell in legal_move_cells) and pieces.has(hovered_cell)
		var snap_flash: bool = fmod(_bg_time * 9.0, 2.0) < 1.0
		var bcol: Color = COL_CYAN
		if is_cap_hov:
			bcol = COL_RED if snap_flash else COL_YELLOW
		elif selected_card_ui != null:
			bcol = selected_card_ui.card_data.accent_color
		_draw_corner_brackets(hr, COL_BG_DARK, 13.0, 5.2)
		_draw_corner_brackets(hr, bcol, 12.0, 3.0)


func _add_battle_scar(cell: Vector2i, scar_type: String, angle_rad: float) -> void:
	if not ChessRules.is_valid(cell):
		return
	battle_scars[cell] = {
		"type": scar_type,
		"angle": angle_rad,
		"turns_left": 2,
	}
	if board_drawer != null:
		board_drawer.queue_redraw()


func _tick_battle_scars() -> void:
	var to_erase: Array[Vector2i] = []
	for key: Variant in battle_scars.keys():
		var c: Vector2i = key as Vector2i
		var entry: Dictionary = battle_scars[c] as Dictionary
		var left: int = int(entry["turns_left"]) - 1
		entry["turns_left"] = left
		if left <= 0:
			to_erase.append(c)
	for ec: Vector2i in to_erase:
		battle_scars.erase(ec)
	if board_drawer != null:
		board_drawer.queue_redraw()


func _draw_battle_scar(cell: Vector2i, scar: Dictionary) -> void:
	var c: Vector2 = cell_to_world(cell)
	var stype: String = str(scar["type"])
	var ang: float = float(scar["angle"])
	var turns_left: int = int(scar["turns_left"])
	var alpha: float = 0.72 if turns_left >= 2 else 0.36

	match stype:
		"shoot":
			# Charred circular scorch + 2 tiny spent brass shell casings
			board_drawer.draw_circle(c, 19.0, Color(0.04, 0.03, 0.02, 0.48 * alpha))
			board_drawer.draw_circle(c, 12.0, Color(0.02, 0.02, 0.02, 0.62 * alpha))
			board_drawer.draw_arc(c, 19.0, 0.0, TAU, 20, Color(1.0, 0.42, 0.12, 0.32 * alpha), 1.6)
			for si: int in range(2):
				var off: Vector2 = Vector2(-12.0 + float(si) * 24.0, 12.0 - float(si) * 5.0)
				board_drawer.draw_set_transform(c + off, 0.45 - float(si) * 0.9, Vector2.ONE)
				board_drawer.draw_rect(Rect2(-4.0, -1.8, 8.0, 3.6), Color(0.95, 0.76, 0.22, 0.85 * alpha), true)
				board_drawer.draw_rect(Rect2(-4.0, -1.8, 2.2, 3.6), Color(0.85, 0.18, 0.22, 0.85 * alpha), true)
				board_drawer.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		"slash":
			# Faint glowing diagonal blade gouge
			var sd: Vector2 = Vector2(cos(ang), sin(ang))
			board_drawer.draw_line(c - sd * 21.0, c + sd * 21.0, Color(0.0, 0.0, 0.0, 0.65 * alpha), 5.0)
			board_drawer.draw_line(c - sd * 20.0, c + sd * 20.0, Color(0.0, 0.85, 1.0, 0.75 * alpha), 2.4)
			board_drawer.draw_line(c - sd * 14.0, c + sd * 14.0, Color(1.0, 1.0, 1.0, 0.70 * alpha), 1.1)
		"slam":
			# Cracked crater lines radiating inside tile
			board_drawer.draw_circle(c, 14.0, Color(0.03, 0.02, 0.03, 0.45 * alpha))
			for ri: int in range(6):
				var ra: float = float(ri) * (TAU / 6.0) + 0.35
				var p1: Vector2 = c + Vector2(cos(ra), sin(ra)) * 6.0
				var p2: Vector2 = c + Vector2(cos(ra + 0.18), sin(ra + 0.18)) * 21.0
				board_drawer.draw_line(p1, p2, Color(0.08, 0.06, 0.05, 0.75 * alpha), 2.6)
				board_drawer.draw_line(p1, p2, Color(0.95, 0.72, 0.26, 0.42 * alpha), 1.1)
		"snipe":
			# Neon scorch ring + tiny ash specks
			board_drawer.draw_arc(c, 16.0, 0.0, TAU, 24, Color(0.78, 0.36, 1.0, 0.62 * alpha), 2.2)
			board_drawer.draw_circle(c, 10.0, Color(0.10, 0.02, 0.18, 0.50 * alpha))
			for ai: int in range(5):
				var aa: float = float(ai) * (TAU / 5.0) + ang
				var ap: Vector2 = c + Vector2(cos(aa), sin(aa)) * 11.0
				board_drawer.draw_rect(Rect2(ap - Vector2(1.5, 1.5), Vector2(3.0, 3.0)), Color(0.88, 0.56, 1.0, 0.68 * alpha), true)


func _quake_neighbor_pieces(center_cell: Vector2i, strength: float) -> void:
	for dir: Vector2i in ChessRules.ALL_DIRS:
		var nc: Vector2i = center_cell + dir
		if not pieces.has(nc):
			continue
		var pv: ChessPiece = pieces[nc] as ChessPiece
		if pv == null or not is_instance_valid(pv):
			continue
		var base_p: Vector2 = cell_to_world(nc)
		var push: Vector2 = Vector2(float(dir.x), float(dir.y)).normalized() * strength
		var tw: Tween = create_tween()
		tw.set_ignore_time_scale(true)
		tw.tween_property(pv, "position", base_p + push + Vector2(0.0, -7.0), 0.07).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
		tw.tween_property(pv, "position", base_p - push * 0.35, 0.07)
		tw.tween_property(pv, "position", base_p, 0.09).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _draw_wall(cell: Vector2i, turns_left: int) -> void:
	var r: Rect2 = Rect2(cell_to_world(cell) - Vector2(TILE_SIZE, TILE_SIZE) * 0.5, Vector2(TILE_SIZE, TILE_SIZE)).grow(-4.0)
	board_drawer.draw_rect(Rect2(r.position + Vector2(3.0, 3.0), r.size), COL_BG_DARK, true)
	board_drawer.draw_rect(r, Color("#495066"), true)
	board_drawer.draw_rect(r, COL_WHITE, false, 2.4)
	var mid_y: float = r.position.y + r.size.y * 0.5
	board_drawer.draw_line(Vector2(r.position.x, mid_y), Vector2(r.end.x, mid_y), COL_BG_DARK, 2.2)
	board_drawer.draw_line(Vector2(r.get_center().x, r.position.y), Vector2(r.get_center().x, mid_y), COL_BG_DARK, 2.2)
	board_drawer.draw_line(Vector2(r.position.x + r.size.x * 0.25, mid_y), Vector2(r.position.x + r.size.x * 0.25, r.end.y), COL_BG_DARK, 2.2)
	board_drawer.draw_line(Vector2(r.position.x + r.size.x * 0.75, mid_y), Vector2(r.position.x + r.size.x * 0.75, r.end.y), COL_BG_DARK, 2.2)
	var font: Font = GameFontsScript.get_display_font()
	board_drawer.draw_rect(Rect2(r.end - Vector2(18.0, 17.0), Vector2(18.0, 17.0)), COL_BG_DARK, true)
	board_drawer.draw_string(font, r.end - Vector2(12.5, 4.0), str(turns_left), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, COL_YELLOW)


func _draw_hidden_trap(cell: Vector2i, trap_type: String, turns_left: int) -> void:
	var c: Vector2 = cell_to_world(cell)
	var col: Color = COL_ORANGE if trap_type == "bear_trap" else COL_RED
	var r: Rect2 = Rect2(c - Vector2(TILE_SIZE, TILE_SIZE) * 0.5, Vector2(TILE_SIZE, TILE_SIZE)).grow(-6.0)
	board_drawer.draw_rect(r, Color(col.r, col.g, col.b, 0.20), true)
	var dm: PackedVector2Array = PackedVector2Array([c + Vector2(0.0, -18.0), c + Vector2(18.0, 0.0), c + Vector2(0.0, 18.0), c + Vector2(-18.0, 0.0)])
	board_drawer.draw_polyline(PackedVector2Array([dm[0], dm[1], dm[2], dm[3], dm[0]]), Color(col.r, col.g, col.b, 0.75), 2.2, false)
	var font: Font = GameFontsScript.get_display_font()
	var glyph: String = "T%d" % turns_left if trap_type == "bear_trap" else "M%d" % turns_left
	board_drawer.draw_string(font, c + Vector2(-9.0, 4.5), glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(col.r, col.g, col.b, 0.95))


func _draw_corner_brackets(r: Rect2, col: Color, length: float, w: float) -> void:
	var p: Vector2 = r.position
	var e: Vector2 = r.end
	board_drawer.draw_line(p, p + Vector2(length, 0.0), col, w)
	board_drawer.draw_line(p, p + Vector2(0.0, length), col, w)
	board_drawer.draw_line(Vector2(e.x, p.y), Vector2(e.x - length, p.y), col, w)
	board_drawer.draw_line(Vector2(e.x, p.y), Vector2(e.x, p.y + length), col, w)
	board_drawer.draw_line(Vector2(p.x, e.y), Vector2(p.x + length, e.y), col, w)
	board_drawer.draw_line(Vector2(p.x, e.y), Vector2(p.x, e.y - length), col, w)
	board_drawer.draw_line(e, e - Vector2(length, 0.0), col, w)
	board_drawer.draw_line(e, e - Vector2(0.0, length), col, w)


# ==============================================================================
# GAME FEEL, CUT-IN & VFX HELPERS
# ==============================================================================

func _spawn_cut_in(title: String, sub: String, col: Color, duration: float = 0.44, show_eye: bool = true) -> void:
	if sfx != null:
		sfx.play("cutin", 0.04)
	var banner: CutInBanner = CutInBanner.new()
	cutin_layer.add_child(banner)
	banner.play(title, sub, col, duration, show_eye)


func _add_screen_shake(strength: float) -> void:
	_shake_strength = maxf(_shake_strength, strength)


func _add_vertical_bounce(strength: float) -> void:
	_vbounce_strength = maxf(_vbounce_strength, strength)


func _update_screen_shake(delta: float) -> void:
	var off: Vector2 = Vector2.ZERO
	if _shake_strength > 0.1:
		off += Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * _shake_strength
		_shake_strength = lerpf(_shake_strength, 0.0, minf(1.0, delta * 20.0))
	else:
		_shake_strength = 0.0
	if _vbounce_strength > 0.1:
		off.y += sin(_bg_time * 52.0) * _vbounce_strength
		_vbounce_strength = lerpf(_vbounce_strength, 0.0, minf(1.0, delta * 14.0))
	else:
		_vbounce_strength = 0.0
	camera.offset = off


func _spawn_shockwave(pos_w: Vector2, col: Color, end_radius: float) -> void:
	var ring: Node2D = Node2D.new()
	ring.position = pos_w
	ring.scale = Vector2(0.20, 0.20)
	ring.draw.connect(func() -> void:
		ring.draw_arc(Vector2.ZERO, end_radius, 0.0, TAU, 32, col, 5.0)
	)
	fx_layer.add_child(ring)
	ring.queue_redraw()
	var tw: Tween = create_tween()
	tw.tween_property(ring, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(ring, "modulate:a", 0.0, 0.24)
	tw.tween_callback(ring.queue_free)


func _spawn_burst_particles(pos_w: Vector2, col: Color, count: int, dir: Vector2, spread_deg: float, speed_max: float) -> void:
	var p: CPUParticles2D = CPUParticles2D.new()
	p.position = pos_w
	p.emitting = false
	p.one_shot = true
	p.explosiveness = 0.96
	p.amount = count
	p.lifetime = 0.42
	p.direction = dir
	p.spread = spread_deg
	p.initial_velocity_min = speed_max * 0.35
	p.initial_velocity_max = speed_max
	p.gravity = Vector2(0.0, 300.0)
	p.damping_min = 95.0
	p.damping_max = 180.0
	p.scale_amount_min = 4.0
	p.scale_amount_max = 7.5
	p.color = col
	var grad: Gradient = Gradient.new()
	grad.set_color(0, col)
	grad.set_color(1, Color(col.r, col.g, col.b, 0.0))
	p.color_ramp = grad
	fx_layer.add_child(p)
	p.emitting = true
	get_tree().create_timer(0.65).timeout.connect(p.queue_free)


func _spawn_floating_text(pos_w: Vector2, txt: String, col: Color, font_sz: int = 26, drift: Vector2 = Vector2(0.0, -64.0), life: float = 0.85) -> void:
	var ft: FloatingText = FloatingText.new()
	ft.position = pos_w
	ft.z_index = 45
	fx_layer.add_child(ft)
	ft.setup(txt, col, font_sz, drift, life)


# ==============================================================================
# HUD REFRESH
# ==============================================================================

func _team_name(team: int) -> String:
	return "Trắng" if team == ChessRules.TEAM_WHITE else "Đen"


func _team_color(team: int) -> Color:
	return COL_CYAN if team == ChessRules.TEAM_WHITE else COL_RED


func _join_strings(arr: Array) -> String:
	var packed: PackedStringArray = PackedStringArray()
	for item: Variant in arr:
		packed.append(str(item))
	return " ".join(packed)


func _safe_array_at(arr: Array, idx: int) -> Array:
	if idx >= 0 and idx < arr.size() and arr[idx] is Array:
		return arr[idx] as Array
	return []


func _safe_int_at(arr: Array[int], idx: int, fallback: int = 0) -> int:
	if idx >= 0 and idx < arr.size():
		return arr[idx]
	return fallback


func _refresh_hud() -> void:
	if in_lobby:
		return

	var w_active: bool = (current_team == ChessRules.TEAM_WHITE) and (not game_over)
	var b_active: bool = (current_team == ChessRules.TEAM_BLACK) and (not game_over)

	panel_white.border_color = COL_CYAN if w_active else Color("#4a4859")
	panel_white.shadow_color = COL_CYAN if w_active else Color("#050507")
	panel_white.queue_redraw()

	panel_black.border_color = COL_RED if b_active else Color("#4a4859")
	panel_black.shadow_color = COL_RED if b_active else Color("#050507")
	panel_black.queue_redraw()
	if turn_banner_node != null:
		turn_banner_node.queue_redraw()

	if _is_online():
		lbl_white_role.text = "★ BẠN (HOST)" if local_team == ChessRules.TEAM_WHITE else "ĐỐI THỦ (HOST)"
		lbl_black_role.text = "★ BẠN (CLIENT)" if local_team == ChessRules.TEAM_BLACK else "ĐỐI THỦ (CLIENT)"
	elif _is_vs_ai():
		lbl_white_role.text = "★ BẠN (PLAYER)"
		lbl_black_role.text = "🤖 MÁY (AI)"
	else:
		lbl_white_role.text = "LOCAL 2P"
		lbl_black_role.text = "LOCAL 2P"

	var w_turn: int = maxi(1, _safe_int_at(turn_counts, 0, 1))
	var b_turn: int = maxi(1, _safe_int_at(turn_counts, 1, 0))
	lbl_white_turn.text = "▶ ĐANG ĐI (Lượt %d)" % w_turn if w_active else "CHỜ LƯỢT..."
	lbl_white_turn.add_theme_color_override("font_color", COL_YELLOW if w_active else COL_TEXT_DIM)
	lbl_black_turn.text = "▶ ĐANG ĐI (Lượt %d)" % b_turn if b_active else "CHỜ LƯỢT..."
	lbl_black_turn.add_theme_color_override("font_color", COL_YELLOW if b_active else COL_TEXT_DIM)

	var w_e: int = _safe_int_at(energy, 0, 0)
	var b_e: int = _safe_int_at(energy, 1, 0)
	lbl_white_energy_num.text = "%d / %d" % [w_e, MAX_ENERGY]
	lbl_black_energy_num.text = "%d / %d" % [b_e, MAX_ENERGY]
	bar_white_energy.set_energy(w_e, MAX_ENERGY)
	bar_black_energy.set_energy(b_e, MAX_ENERGY)

	lbl_white_plays.text = "LƯỢT BÀI: %d" % (card_plays_left if w_active else 0)
	lbl_white_plays.add_theme_color_override("font_color", COL_GREEN if (w_active and card_plays_left > 0) else COL_TEXT_DIM)
	lbl_black_plays.text = "LƯỢT BÀI: %d" % (card_plays_left if b_active else 0)
	lbl_black_plays.add_theme_color_override("font_color", COL_GREEN if (b_active and card_plays_left > 0) else COL_TEXT_DIM)

	# Show card-back strip ONLY for opponent (hide opponent's card faces!)
	var show_w_backs: bool = (_is_online() and local_team != ChessRules.TEAM_WHITE) or (not _is_online() and not _is_vs_ai() and current_team != ChessRules.TEAM_WHITE)
	var show_b_backs: bool = (_is_online() and local_team != ChessRules.TEAM_BLACK) or _is_vs_ai() or (not _is_online() and current_team != ChessRules.TEAM_BLACK)

	var w_hand_cnt: int = _safe_int_at(hand_counts, 0, 0)
	var b_hand_cnt: int = _safe_int_at(hand_counts, 1, 0)
	var w_deck: Array = _safe_array_at(decks, 0)
	var b_deck: Array = _safe_array_at(decks, 1)
	var w_discard: Array = _safe_array_at(discards, 0)
	var b_discard: Array = _safe_array_at(discards, 1)

	strip_white_backs.visible = show_w_backs
	strip_white_backs.set_count(w_hand_cnt, COL_CYAN)
	strip_black_backs.visible = show_b_backs
	strip_black_backs.set_count(b_hand_cnt, COL_RED)

	if show_w_backs:
		lbl_white_deck.text = "TRÊN TAY: %d LÁ (ẨN)" % w_hand_cnt
	else:
		lbl_white_deck.text = "BỘ BÀI: %d   |   BỎ: %d" % [w_deck.size(), w_discard.size()]
	if show_b_backs:
		lbl_black_deck.text = "TRÊN TAY: %d LÁ (ẨN)" % b_hand_cnt
	else:
		lbl_black_deck.text = "BỘ BÀI: %d   |   BỎ: %d" % [b_deck.size(), b_discard.size()]

	var w_caps: Array = _safe_array_at(captured_by, 0)
	var b_caps: Array = _safe_array_at(captured_by, 1)
	lbl_white_cap.text = _join_strings(w_caps) if not w_caps.is_empty() else "—"
	lbl_black_cap.text = _join_strings(b_caps) if not b_caps.is_empty() else "—"

	var state: Dictionary = ChessRules.build_state_map(pieces)
	lbl_white_check.text = "⚠ CHECK // CHIẾU!" if ChessRules.is_in_check(state, walls, ChessRules.TEAM_WHITE) else ""
	lbl_black_check.text = "⚠ CHECK // CHIẾU!" if ChessRules.is_in_check(state, walls, ChessRules.TEAM_BLACK) else ""

	if compact_white_panel != null:
		compact_white_panel.visible = GameSettings.compact_mode
		compact_black_panel.visible = GameSettings.compact_mode
		panel_white.visible = not GameSettings.compact_mode
		panel_black.visible = not GameSettings.compact_mode
		_reposition_dealer(GameSettings.compact_mode)
		lbl_cmp_white.text = "%s: %d/%d  (%d %s)" % [GameSettings.text("white_team"), w_e, MAX_ENERGY, w_hand_cnt, "LÁ" if not GameSettings.is_en() else "CARDS"]
		lbl_cmp_black.text = "%s: %d/%d  (%d %s)" % [GameSettings.text("black_team"), b_e, MAX_ENERGY, b_hand_cnt, "LÁ" if not GameSettings.is_en() else "CARDS"]
		bar_cmp_white.set_energy(w_e, MAX_ENERGY)
		bar_cmp_black.set_energy(b_e, MAX_ENERGY)

	var hand_team: int = _get_active_hand_team()
	if _is_online():
		lbl_hand_you.text = GameSettings.text("you_tag") % _team_name(local_team).to_upper()
	elif _is_vs_ai():
		lbl_hand_you.text = GameSettings.text("vs_ai_tag")
	else:
		lbl_hand_you.text = GameSettings.text("local_tag")
	lbl_hand_header.text = _team_name(hand_team).to_upper()
	lbl_hand_header.add_theme_color_override("font_color", _team_color(hand_team))

	var my_turn_ok: bool = (not _is_online() and not _is_vs_ai()) or (current_team == local_team)
	if is_promoting:
		if _is_online() and _pending_promo_team != -1 and _pending_promo_team != local_team:
			lbl_hand_plays.text = "OPPONENT PROMOTING..." if GameSettings.is_en() else "CHỜ ĐỐI THỦ PHONG CẤP..."
		else:
			lbl_hand_plays.text = "CHOOSE PROMOTION!" if GameSettings.is_en() else "CHỌN QUÂN PHONG CẤP!"
		lbl_hand_plays.add_theme_color_override("font_color", COL_YELLOW)
	elif selected_card_ui != null:
		lbl_hand_plays.text = GameSettings.text("select_target")
		lbl_hand_plays.add_theme_color_override("font_color", COL_CYAN)
	elif not my_turn_ok:
		lbl_hand_plays.text = GameSettings.text("wait_opponent")
		lbl_hand_plays.add_theme_color_override("font_color", COL_TEXT_DIM)
	elif not has_moved_piece:
		lbl_hand_plays.text = GameSettings.text("need_move_and_play") % card_plays_left
		lbl_hand_plays.add_theme_color_override("font_color", COL_YELLOW)
	else:
		lbl_hand_plays.text = GameSettings.text("moved_and_play") % card_plays_left
		lbl_hand_plays.add_theme_color_override("font_color", COL_GREEN)
	lbl_log.text = _last_log

	btn_cancel.set_disabled(selected_card_ui == null and selected_piece_cell == Vector2i(-1, -1))
	var can_end_turn: bool = _can_local_act() and (has_moved_piece or _pass_turn_available)
	btn_end_turn.set_disabled(not can_end_turn)
	if can_end_turn and has_moved_piece and not _prev_has_moved:
		btn_end_turn.pivot_offset = btn_end_turn.size * 0.5
		var et_tw: Tween = create_tween()
		et_tw.tween_property(btn_end_turn, "scale", Vector2(1.18, 1.18), 0.11).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		et_tw.tween_property(btn_end_turn, "scale", Vector2.ONE, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_prev_has_moved = has_moved_piece
	if _pass_turn_available and not game_over:
		btn_end_turn.set_text(GameSettings.text("pass_turn"))
	elif _can_local_act() and not has_moved_piece:
		btn_end_turn.set_text("🔒 " + GameSettings.text("move_first_btn"))
	else:
		btn_end_turn.set_text(GameSettings.text("end_turn"))

	if btn_bgm != null and bgm_player != null:
		if not bgm_player.has_track:
			btn_bgm.set_text("BGM: NO FILE")
		else:
			btn_bgm.set_text("BGM: ON" if bgm_player.is_enabled else "BGM: OFF")

	var cur_e: int = _safe_int_at(energy, hand_team, 0)
	if not is_drawing_intro:
		var opp_t: int = ChessRules.opponent(hand_team)
		if deck_player_ui != null:
			deck_player_ui.set_count(_safe_array_at(decks, hand_team).size())
			deck_player_ui.accent_color = COL_CYAN if hand_team == ChessRules.TEAM_WHITE else COL_RED
		if deck_opp_ui != null:
			deck_opp_ui.set_count(_safe_array_at(decks, opp_t).size())
			deck_opp_ui.accent_color = COL_RED if opp_t == ChessRules.TEAM_BLACK else COL_CYAN
	for card_ui: CardUI in hand_cards:
		if card_ui != null and is_instance_valid(card_ui) and card_ui.card_data != null:
			var can_use: bool = my_turn_ok and (card_plays_left > 0) and (card_ui.card_data.cost <= cur_e) and (not game_over) and (not is_promoting) and (not is_drawing_intro)
			card_ui.set_usable(can_use)
			card_ui.locked = game_over or is_busy or is_animating or is_promoting or is_drawing_intro
