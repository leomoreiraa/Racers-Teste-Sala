class_name LanLobbyPanel
extends Control

## Interface Forza Horizon para Multiplayer LAN Local (até 12 jogadores)!
## Estado 1: Navegador de Salas LAN (Descoberta Automática UDP + Criar Sala Host + Conexão por IP).
## Estado 2: Lobby da Sala (Lista de até 12 Pilotos, Seletor de Pista com Minimapa, Bots extras e Largada!).

signal open_garage_requested

const FORZA_CORAL := Color(1.0, 0.14, 0.36, 1.0)
const FORZA_ORANGE := Color(1.0, 0.48, 0.08, 1.0)
const FORZA_GOLD := Color(1.0, 0.82, 0.18, 1.0)
const FORZA_CYAN := Color(0.0, 0.88, 1.0, 1.0)
const FORZA_LIME := Color(0.82, 1.0, 0.04, 1.0)
const FORZA_WHITE := Color(0.97, 0.98, 1.0, 1.0)

var _browser_view: Control = null
var _lobby_view: Control = null

# Browser controls
var _inp_player_name: LineEdit = null
var _inp_room_name: LineEdit = null
var _inp_join_ip: LineEdit = null
var _inp_join_port: LineEdit = null
var _lbl_status: Label = null
var _rooms_list_vb: VBoxContainer = null
var _lbl_scan_hint: Label = null

# Lobby controls
var _lbl_lobby_title: Label = null
var _lbl_lobby_count: Label = null
var _lbl_lobby_ip: Label = null
var _btn_copy_ip: Button = null
var _players_list_vb: VBoxContainer = null
var _lbl_track_name: Label = null
var _lbl_track_meta: Label = null
var _track_minimap: TrackMinimap = null
var _btn_prev_track: Button = null
var _btn_next_track: Button = null
var _bot_selector_row: HBoxContainer = null
var _lobby_bot_buttons: Array[Button] = []
var _btn_start_or_ready: Button = null
var _lbl_lobby_hint: Label = null

var _tracks: Array[TrackData] = []
var _selected_track_idx: int = 0
var _last_preview_track_path: String = ""

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var reg := get_node_or_null("/root/GameRegistry")
	if reg:
		_tracks = reg.get_all_tracks()

	_build_browser_view()
	_build_lobby_view()
	_connect_lan_signals()
	refresh_ui()

func _exit_tree() -> void:
	var lan := get_node_or_null("/root/LanManager") if is_inside_tree() else null
	if lan:
		if lan.rooms_updated.is_connected(_on_rooms_updated):
			lan.rooms_updated.disconnect(_on_rooms_updated)
		if lan.wifi_scan_status_changed.is_connected(_on_wifi_scan_status):
			lan.wifi_scan_status_changed.disconnect(_on_wifi_scan_status)
		if lan.lobby_state_changed.is_connected(refresh_ui):
			lan.lobby_state_changed.disconnect(refresh_ui)
		if lan.connection_succeeded.is_connected(_on_connection_succeeded):
			lan.connection_succeeded.disconnect(_on_connection_succeeded)
		if lan.connection_failed.is_connected(_on_connection_failed):
			lan.connection_failed.disconnect(_on_connection_failed)
		if lan.disconnected_from_lan.is_connected(_on_disconnected):
			lan.disconnected_from_lan.disconnect(_on_disconnected)

func _connect_lan_signals() -> void:
	var lan := get_node_or_null("/root/LanManager")
	if not lan:
		return
	if not lan.rooms_updated.is_connected(_on_rooms_updated):
		lan.rooms_updated.connect(_on_rooms_updated)
	if not lan.wifi_scan_status_changed.is_connected(_on_wifi_scan_status):
		lan.wifi_scan_status_changed.connect(_on_wifi_scan_status)
	if not lan.lobby_state_changed.is_connected(refresh_ui):
		lan.lobby_state_changed.connect(refresh_ui)
	if not lan.connection_succeeded.is_connected(_on_connection_succeeded):
		lan.connection_succeeded.connect(_on_connection_succeeded)
	if not lan.connection_failed.is_connected(_on_connection_failed):
		lan.connection_failed.connect(_on_connection_failed)
	if not lan.disconnected_from_lan.is_connected(_on_disconnected):
		lan.disconnected_from_lan.connect(_on_disconnected)

func _on_wifi_scan_status(_scanning: bool, status_text: String) -> void:
	if _lbl_scan_hint:
		_lbl_scan_hint.text = "%s\nMesmo Wi-Fi • Portas UDP 28960-28962 • Permita o acesso no Firewall do Windows se solicitado." % status_text

func on_tab_activated() -> void:
	var lan := get_node_or_null("/root/LanManager")
	if lan:
		if lan.is_lan_active:
			if lan.race_in_progress:
				lan.notify_returned_to_lobby()
			lan.sync_local_player_profile()
		else:
			lan.start_discovery()
	refresh_ui()

func on_tab_deactivated() -> void:
	var lan := get_node_or_null("/root/LanManager")
	if lan and not lan.is_lan_active:
		lan.stop_discovery()

# ==============================================================================
# ESTADO 1: NAVEGADOR DE SALAS LAN (CRIAR / IP DIRETO / DESCOBERTA AUTOMÁTICA)
# ==============================================================================
func _build_browser_view() -> void:
	_browser_view = VBoxContainer.new()
	_browser_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	_browser_view.add_theme_constant_override("separation", 14)
	add_child(_browser_view)

	var hdr_hb := HBoxContainer.new()
	hdr_hb.add_theme_constant_override("separation", 14)
	_browser_view.add_child(hdr_hb)

	var hdr := Label.new()
	hdr.text = "MULTIPLAYER WI-FI / LAN  •  ATÉ 12 JOGADORES"
	hdr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	UIThemeHelper.style_label(hdr, 18, Color.WHITE, true)
	hdr_hb.add_child(hdr)

	var lan := get_node_or_null("/root/LanManager")
	var wifi_info: Dictionary = lan.get_wifi_network_info() if (lan and lan.has_method("get_wifi_network_info")) else {"primary_ip": "127.0.0.1", "friendly_name": "WI-FI", "primary_prefix": ""}
	var ip_pill := PanelContainer.new()
	ip_pill.add_theme_stylebox_override("panel", UIThemeHelper.make_pill_panel(Color(0.0, 0.88, 1.0, 0.14), FORZA_CYAN))
	var ip_lbl := Label.new()
	ip_lbl.text = "IP NO %s:  %s" % [str(wifi_info["friendly_name"]).to_upper(), str(wifi_info["primary_ip"])]
	UIThemeHelper.style_label(ip_lbl, 11, FORZA_CYAN, true)
	ip_pill.add_child(ip_lbl)
	hdr_hb.add_child(ip_pill)

	var body_hb := HBoxContainer.new()
	body_hb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_hb.add_theme_constant_override("separation", 14)
	_browser_view.add_child(body_hb)

	# --- COLUNA ESQUERDA: PERFIL + CRIAR SALA + CONEXÃO DIRETA (COM SCROLL RESPONSIVO!) ---
	var left_card := PanelContainer.new()
	left_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_card.size_flags_stretch_ratio = 0.82
	left_card.add_theme_stylebox_override("panel", UIThemeHelper.make_glass_panel(FORZA_CORAL, true, 12, 16, 14))
	body_hb.add_child(left_card)

	var l_scroll := ScrollContainer.new()
	l_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	l_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left_card.add_child(l_scroll)

	var lvb := VBoxContainer.new()
	lvb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lvb.add_theme_constant_override("separation", 9)
	l_scroll.add_child(lvb)

	var l_prof := Label.new()
	l_prof.text = "IDENTIDADE DO PILOTO"
	UIThemeHelper.style_label(l_prof, 13, FORZA_CORAL, true)
	lvb.add_child(l_prof)

	_inp_player_name = _make_styled_input("SEU NOME DE PILOTO", lan.local_player_name if lan else "PILOTO")
	_inp_player_name.text_changed.connect(func(txt: String):
		if lan: lan.local_player_name = txt.strip_edges().substr(0, 18)
	)
	lvb.add_child(_inp_player_name)

	lvb.add_child(HSeparator.new())

	var l_host := Label.new()
	l_host.text = "CRIAR SALA LAN (HOST)"
	UIThemeHelper.style_label(l_host, 15, Color.WHITE, true)
	lvb.add_child(l_host)

	_inp_room_name = _make_styled_input("NOME DA SALA", lan.room_name if lan else "SALA RACERS")
	lvb.add_child(_inp_room_name)

	var btn_host := Button.new()
	btn_host.text = "CRIAR SALA (ATÉ 12 JOGADORES)"
	btn_host.custom_minimum_size = Vector2(0, 46)
	UIThemeHelper.style_button(btn_host, FORZA_CORAL, true, "flag", false)
	btn_host.pressed.connect(_on_host_pressed)
	lvb.add_child(btn_host)

	lvb.add_child(HSeparator.new())

	var l_join := Label.new()
	l_join.text = "ENTRAR POR IP DIRETO"
	UIThemeHelper.style_label(l_join, 15, Color.WHITE, true)
	lvb.add_child(l_join)

	var ip_row := HBoxContainer.new()
	ip_row.add_theme_constant_override("separation", 8)
	lvb.add_child(ip_row)

	var default_join_ip: String = str(wifi_info.get("primary_prefix", ""))
	if default_join_ip.is_empty():
		default_join_ip = "192.168.1."
	_inp_join_ip = _make_styled_input("IP do PC Host (ex: %s15)" % default_join_ip, default_join_ip)
	_inp_join_ip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ip_row.add_child(_inp_join_ip)

	_inp_join_port = _make_styled_input("PORTA", str(LanManager.DEFAULT_GAME_PORT if lan else 28960))
	_inp_join_port.custom_minimum_size = Vector2(88, 38)
	ip_row.add_child(_inp_join_port)

	var btn_join := Button.new()
	btn_join.text = "CONECTAR AO IP"
	btn_join.custom_minimum_size = Vector2(0, 44)
	UIThemeHelper.style_button(btn_join, FORZA_CYAN, false, "zap", false)
	btn_join.pressed.connect(_on_direct_join_pressed)
	lvb.add_child(btn_join)

	_lbl_status = Label.new()
	_lbl_status.text = ""
	_lbl_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UIThemeHelper.style_label(_lbl_status, 12, FORZA_GOLD, false)
	lvb.add_child(_lbl_status)

	# --- COLUNA DIREITA: SALAS ENCONTRADAS AUTOMATICAMENTE NA REDE ---
	var right_card := PanelContainer.new()
	right_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_card.size_flags_stretch_ratio = 1.18
	right_card.add_theme_stylebox_override("panel", UIThemeHelper.make_glass_panel(FORZA_CYAN, true, 12, 18, 14))
	body_hb.add_child(right_card)

	var rvb := VBoxContainer.new()
	rvb.add_theme_constant_override("separation", 12)
	right_card.add_child(rvb)

	var r_hdr := HBoxContainer.new()
	rvb.add_child(r_hdr)

	var r_title := Label.new()
	r_title.text = "PCS NA MESMA REDE WI-FI (DESCOBERTA AUTOMÁTICA)"
	r_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UIThemeHelper.style_label(r_title, 15, Color.WHITE, true)
	r_hdr.add_child(r_title)

	var btn_refresh := Button.new()
	btn_refresh.text = "ESCANEAR WI-FI"
	UIThemeHelper.style_button(btn_refresh, FORZA_CYAN, false, "rotate-ccw", true)
	btn_refresh.pressed.connect(func():
		var lm := get_node_or_null("/root/LanManager")
		if lm:
			lm.start_discovery()
			lm.trigger_wifi_subnet_scan()
			_rebuild_rooms_list(lm.get_discovered_rooms_list())
	)
	r_hdr.add_child(btn_refresh)

	rvb.add_child(HSeparator.new())

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	rvb.add_child(scroll)

	_rooms_list_vb = VBoxContainer.new()
	_rooms_list_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rooms_list_vb.add_theme_constant_override("separation", 10)
	scroll.add_child(_rooms_list_vb)

	_lbl_scan_hint = Label.new()
	_lbl_scan_hint.text = "Procurando salas na sua rede Wi-Fi / LAN (porta UDP 28961)...\nDica: Você também pode abrir 2 janelas do jogo no mesmo PC e conectar via 127.0.0.1!"
	_lbl_scan_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UIThemeHelper.style_label(_lbl_scan_hint, 12, UIThemeHelper.COL_TEXT_MUTED, false)
	rvb.add_child(_lbl_scan_hint)

# ==============================================================================
# ESTADO 2: LOBBY DA SALA LAN (GRID DE ATÉ 12 JOGADORES + PISTA + INICIAR)
# ==============================================================================
func _build_lobby_view() -> void:
	_lobby_view = VBoxContainer.new()
	_lobby_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	_lobby_view.add_theme_constant_override("separation", 14)
	_lobby_view.visible = false
	add_child(_lobby_view)

	# Cabeçalho da Sala
	var top_card := PanelContainer.new()
	top_card.add_theme_stylebox_override("panel", UIThemeHelper.make_glass_panel(FORZA_CORAL, true, 10, 20, 12))
	_lobby_view.add_child(top_card)

	var thb := HBoxContainer.new()
	thb.add_theme_constant_override("separation", 16)
	top_card.add_child(thb)

	var t_vb := VBoxContainer.new()
	t_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t_vb.add_theme_constant_override("separation", 2)
	thb.add_child(t_vb)

	_lbl_lobby_title = Label.new()
	_lbl_lobby_title.text = "SALA LAN"
	_lbl_lobby_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	UIThemeHelper.style_label(_lbl_lobby_title, 19, Color.WHITE, true)
	t_vb.add_child(_lbl_lobby_title)

	_lbl_lobby_ip = Label.new()
	_lbl_lobby_ip.text = "IP: 127.0.0.1 : 28960"
	_lbl_lobby_ip.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	UIThemeHelper.style_label(_lbl_lobby_ip, 11, FORZA_CYAN, true)
	t_vb.add_child(_lbl_lobby_ip)

	_lbl_lobby_count = Label.new()
	_lbl_lobby_count.text = "1 / 12 JOGADORES"
	UIThemeHelper.style_label(_lbl_lobby_count, 16, FORZA_LIME, true)
	thb.add_child(_lbl_lobby_count)

	_btn_copy_ip = Button.new()
	_btn_copy_ip.text = "COPIAR IP"
	UIThemeHelper.style_button(_btn_copy_ip, FORZA_CYAN, false, "", true)
	_btn_copy_ip.pressed.connect(func():
		var lm := get_node_or_null("/root/LanManager")
		if lm:
			var ips: Array[String] = lm.get_local_lan_ips()
			DisplayServer.clipboard_set(ips[0])
			_btn_copy_ip.text = "IP COPIADO!"
			var tw := create_tween()
			tw.tween_interval(1.4)
			tw.tween_callback(func():
				if _btn_copy_ip and is_instance_valid(_btn_copy_ip):
					_btn_copy_ip.text = "COPIAR IP"
			)
	)
	thb.add_child(_btn_copy_ip)

	var btn_leave := Button.new()
	btn_leave.text = "SAIR DA SALA"
	UIThemeHelper.style_button(btn_leave, FORZA_CORAL, false, "log-out", true)
	btn_leave.pressed.connect(func():
		var lm := get_node_or_null("/root/LanManager")
		if lm:
			lm.leave_room(true)
			lm.start_discovery()
		refresh_ui()
	)
	thb.add_child(btn_leave)

	# Corpo em 2 colunas: Pilotos (Esq) + Pista & Ações (Dir)
	var body_hb := HBoxContainer.new()
	body_hb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_hb.add_theme_constant_override("separation", 18)
	_lobby_view.add_child(body_hb)

	# Lista de Pilotos (até 12!)
	var p_card := PanelContainer.new()
	p_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p_card.size_flags_stretch_ratio = 1.35
	p_card.add_theme_stylebox_override("panel", UIThemeHelper.make_glass_panel(Color(1, 1, 1, 0.16), false, 10, 18, 14))
	body_hb.add_child(p_card)

	var p_vb := VBoxContainer.new()
	p_vb.add_theme_constant_override("separation", 8)
	p_card.add_child(p_vb)

	var p_hdr := Label.new()
	p_hdr.text = "GRID DE LARGADA  (MÁX. 12 PILOTOS)"
	UIThemeHelper.style_label(p_hdr, 14, Color.WHITE, true)
	p_vb.add_child(p_hdr)
	p_vb.add_child(HSeparator.new())

	var p_scroll := ScrollContainer.new()
	p_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	p_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	p_vb.add_child(p_scroll)

	_players_list_vb = VBoxContainer.new()
	_players_list_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_players_list_vb.add_theme_constant_override("separation", 6)
	p_scroll.add_child(_players_list_vb)

	# Coluna Direita: Pista Selecionada + Bots Extras + Iniciar/Pronto (com scroll responsivo)
	var c_card := PanelContainer.new()
	c_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c_card.size_flags_stretch_ratio = 1.0
	c_card.add_theme_stylebox_override("panel", UIThemeHelper.make_glass_panel(FORZA_CYAN, true, 10, 16, 12))
	body_hb.add_child(c_card)

	var c_scroll := ScrollContainer.new()
	c_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	c_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	c_card.add_child(c_scroll)

	var cvb := VBoxContainer.new()
	cvb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cvb.add_theme_constant_override("separation", 8)
	c_scroll.add_child(cvb)

	var t_nav := HBoxContainer.new()
	t_nav.add_theme_constant_override("separation", 8)
	cvb.add_child(t_nav)

	_btn_prev_track = Button.new()
	_btn_prev_track.custom_minimum_size = Vector2(36, 34)
	UIThemeHelper.style_button(_btn_prev_track, FORZA_WHITE, false, "chevron-left", true)
	_btn_prev_track.pressed.connect(func(): _cycle_lobby_track(-1))
	t_nav.add_child(_btn_prev_track)

	_lbl_track_name = Label.new()
	_lbl_track_name.text = "CIRCUITO"
	_lbl_track_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lbl_track_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UIThemeHelper.style_label(_lbl_track_name, 18, Color.WHITE, true)
	t_nav.add_child(_lbl_track_name)

	_btn_next_track = Button.new()
	_btn_next_track.custom_minimum_size = Vector2(36, 34)
	UIThemeHelper.style_button(_btn_next_track, FORZA_WHITE, false, "chevron-right", true)
	_btn_next_track.pressed.connect(func(): _cycle_lobby_track(1))
	t_nav.add_child(_btn_next_track)

	_lbl_track_meta = Label.new()
	_lbl_track_meta.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UIThemeHelper.style_label(_lbl_track_meta, 11, FORZA_CORAL, true)
	cvb.add_child(_lbl_track_meta)

	var map_panel := PanelContainer.new()
	map_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	map_panel.custom_minimum_size = Vector2(0, 155)
	map_panel.add_theme_stylebox_override("panel", UIThemeHelper.make_glass_panel(Color(1, 1, 1, 0.1), false, 8, 8, 8))
	_track_minimap = TrackMinimap.new()
	_track_minimap.set_anchors_preset(Control.PRESET_FULL_RECT)
	map_panel.add_child(_track_minimap)
	cvb.add_child(map_panel)

	# Seletor de Bots Extras (só para Host)
	_bot_selector_row = HBoxContainer.new()
	_bot_selector_row.add_theme_constant_override("separation", 6)
	cvb.add_child(_bot_selector_row)

	var blbl := Label.new()
	blbl.text = "BOTS EXTRAS:"
	blbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UIThemeHelper.style_label(blbl, 12, UIThemeHelper.COL_TEXT_MUTED, true)
	_bot_selector_row.add_child(blbl)

	_lobby_bot_buttons.clear()
	for cnt in [0, 2, 4, 6]:
		var bb := Button.new()
		bb.text = "0" if cnt == 0 else "+%d" % cnt
		bb.custom_minimum_size = Vector2(44, 30)
		bb.set_meta("bots", cnt)
		var b_val: int = cnt
		bb.pressed.connect(func():
			var lm := get_node_or_null("/root/LanManager")
			if lm and lm.is_host:
				lm.host_set_lobby_bots(b_val)
		)
		_bot_selector_row.add_child(bb)
		_lobby_bot_buttons.append(bb)

	var btn_garage := Button.new()
	btn_garage.text = "TROCAR CARRO / PINTURA NA GARAGEM"
	btn_garage.custom_minimum_size = Vector2(0, 40)
	UIThemeHelper.style_button(btn_garage, FORZA_WHITE, false, "palette", false)
	btn_garage.pressed.connect(func(): open_garage_requested.emit())
	cvb.add_child(btn_garage)

	_btn_start_or_ready = Button.new()
	_btn_start_or_ready.text = "INICIAR CORRIDA LAN"
	_btn_start_or_ready.custom_minimum_size = Vector2(0, 50)
	UIThemeHelper.style_button(_btn_start_or_ready, FORZA_CORAL, true, "flag", false)
	_btn_start_or_ready.pressed.connect(_on_start_or_ready_pressed)
	cvb.add_child(_btn_start_or_ready)

	_lbl_lobby_hint = Label.new()
	_lbl_lobby_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UIThemeHelper.style_label(_lbl_lobby_hint, 11, UIThemeHelper.COL_TEXT_MUTED, false)
	cvb.add_child(_lbl_lobby_hint)

# ==============================================================================
# AÇÕES E ATUALIZAÇÃO DINÂMICA
# ==============================================================================
func _on_host_pressed() -> void:
	var lan := get_node_or_null("/root/LanManager")
	if not lan:
		return
	var pname := _inp_player_name.text.strip_edges() if _inp_player_name else "PILOTO"
	var rname := _inp_room_name.text.strip_edges() if _inp_room_name else "SALA RACERS"
	var port: int = int(_inp_join_port.text) if (_inp_join_port and _inp_join_port.text.is_valid_int()) else LanManager.DEFAULT_GAME_PORT
	port = clampi(port, 1024, 65535)
	_set_status("Abrindo sala LAN na porta %d..." % port, FORZA_CYAN)
	var err: Error = lan.host_room(rname, pname, port)
	if err == OK:
		if not _tracks.is_empty():
			var td: TrackData = _tracks[_selected_track_idx % _tracks.size()]
			lan.host_set_track(td.scene_path, td.display_name)
		refresh_ui()

func _on_direct_join_pressed() -> void:
	var lan := get_node_or_null("/root/LanManager")
	if not lan:
		return
	var ip := _inp_join_ip.text.strip_edges() if _inp_join_ip else "127.0.0.1"
	var port: int = int(_inp_join_port.text) if (_inp_join_port and _inp_join_port.text.is_valid_int()) else LanManager.DEFAULT_GAME_PORT
	port = clampi(port, 1024, 65535)
	var pname := _inp_player_name.text.strip_edges() if _inp_player_name else "PILOTO"
	_set_status("Conectando a %s:%d..." % [ip, port], FORZA_CYAN)
	lan.join_room(ip, port, pname)

func _on_start_or_ready_pressed() -> void:
	var lan := get_node_or_null("/root/LanManager")
	if not lan or not lan.is_lan_active:
		return
	if lan.is_host:
		lan.host_start_race()
	else:
		lan.toggle_local_ready()

func _cycle_lobby_track(delta_idx: int) -> void:
	var lan := get_node_or_null("/root/LanManager")
	if not lan or not lan.is_host or _tracks.is_empty():
		return
	_selected_track_idx = posmod(_selected_track_idx + delta_idx, _tracks.size())
	var td: TrackData = _tracks[_selected_track_idx]
	lan.host_set_track(td.scene_path, td.display_name)

func _on_rooms_updated(rooms: Array[Dictionary]) -> void:
	_rebuild_rooms_list(rooms)

func _on_connection_succeeded() -> void:
	_set_status("Conectado à sala LAN!", FORZA_LIME)
	refresh_ui()

func _on_connection_failed(reason: String) -> void:
	_set_status(reason, FORZA_CORAL)
	refresh_ui()

func _on_disconnected(reason: String) -> void:
	_set_status(reason, FORZA_GOLD)
	refresh_ui()

func _set_status(msg: String, col: Color) -> void:
	if _lbl_status:
		_lbl_status.text = msg
		_lbl_status.add_theme_color_override("font_color", col)

func refresh_ui() -> void:
	if not is_inside_tree():
		return
	var lan := get_node_or_null("/root/LanManager")
	var in_room: bool = (lan != null and bool(lan.is_lan_active))

	if _browser_view:
		_browser_view.visible = not in_room
	if _lobby_view:
		_lobby_view.visible = in_room

	if not in_room:
		if lan:
			_rebuild_rooms_list(lan.get_discovered_rooms_list())
		return

	# Atualiza Lobby
	var is_host_flag: bool = bool(lan.is_host)
	var my_id: int = lan.get_my_peer_id()
	var total_p: int = lan.players.size()

	if _lbl_lobby_title:
		_lbl_lobby_title.text = "SALA: %s" % str(lan.room_name).to_upper()
	if _lbl_lobby_count:
		_lbl_lobby_count.text = "%d / %d JOGADORES" % [total_p, LanManager.MAX_PLAYERS]
	if _lbl_lobby_ip:
		if is_host_flag:
			var winfo: Dictionary = lan.get_wifi_network_info() if lan.has_method("get_wifi_network_info") else {"primary_ip": "127.0.0.1", "friendly_name": "WI-FI"}
			_lbl_lobby_ip.text = "IP NO %s:  %s : %d" % [str(winfo["friendly_name"]).to_upper(), str(winfo["primary_ip"]), int(lan.active_port)]
		else:
			_lbl_lobby_ip.text = "CONECTADO VIA WI-FI  •  PORTA %d" % int(lan.active_port)
	if _btn_copy_ip:
		_btn_copy_ip.visible = is_host_flag

	# Pista selecionada
	if _lbl_track_name:
		_lbl_track_name.text = str(lan.selected_track_name if not str(lan.selected_track_name).is_empty() else "CIRCUITO").to_upper()
	if _btn_prev_track: _btn_prev_track.visible = is_host_flag
	if _btn_next_track: _btn_next_track.visible = is_host_flag
	if _bot_selector_row: _bot_selector_row.visible = is_host_flag

	var cur_tpath: String = str(lan.selected_track_path)
	if cur_tpath != _last_preview_track_path and _track_minimap:
		_last_preview_track_path = cur_tpath
		if not cur_tpath.is_empty():
			_track_minimap.setup_preview_from_scene(cur_tpath, FORZA_WHITE)

	var max_extra_bots: int = maxi(LanManager.MAX_PLAYERS - total_p, 0)
	var eff_bots: int = clampi(int(lan.lobby_bot_count), 0, max_extra_bots)
	if _lbl_track_meta:
		var bot_txt := "  •  +%d BOTS" % eff_bots if eff_bots > 0 else "  •  APENAS JOGADORES"
		_lbl_track_meta.text = "GRID TOTAL: %d CARROS%s" % [total_p + eff_bots, bot_txt]

	for bb in _lobby_bot_buttons:
		var bv: int = int(bb.get_meta("bots"))
		var act: bool = (bv == int(lan.lobby_bot_count))
		UIThemeHelper.style_button(bb, FORZA_CYAN if act else FORZA_WHITE, act, "", true)
		bb.add_theme_font_size_override("font_size", 11)

	# Botão principal (Host inicia / Cliente marca Pronto)
	if _btn_start_or_ready:
		if is_host_flag:
			_btn_start_or_ready.text = "INICIAR CORRIDA LAN (%d PILOTOS)" % total_p
			UIThemeHelper.style_button(_btn_start_or_ready, FORZA_CORAL, true, "flag", false)
		else:
			var am_ready: bool = bool(lan.players.get(my_id, {}).get("ready", false))
			_btn_start_or_ready.text = "PRONTO! (CLIQUE PARA CANCELAR)" if am_ready else "MARCAR COMO PRONTO"
			UIThemeHelper.style_button(_btn_start_or_ready, FORZA_LIME if am_ready else FORZA_CYAN, true, "play", false)

	if _lbl_lobby_hint:
		_lbl_lobby_hint.text = "Você é o Host! Escolha o circuito e clique em INICIAR quando todos entrarem." if is_host_flag else "Aguardando o Host iniciar a corrida..."

	_rebuild_players_list(lan.players, my_id)

func _rebuild_rooms_list(rooms: Array[Dictionary]) -> void:
	if not _rooms_list_vb:
		return
	for c in _rooms_list_vb.get_children():
		c.queue_free()

	if rooms.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "Nenhuma sala LAN encontrada ainda.\nClique em 'CRIAR SALA' ou peça ao Host o IP local dele."
		empty_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		UIThemeHelper.style_label(empty_lbl, 13, UIThemeHelper.COL_TEXT_MUTED, false)
		_rooms_list_vb.add_child(empty_lbl)
		return

	for rm in rooms:
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", UIThemeHelper.make_glass_panel(Color(1, 1, 1, 0.14), false, 8, 14, 10))
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 12)
		card.add_child(hb)

		var vb := VBoxContainer.new()
		vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		vb.add_theme_constant_override("separation", 2)
		hb.add_child(vb)

		var l_name := Label.new()
		l_name.text = "%s  •  HOST: %s" % [str(rm.get("room_name", "SALA")).to_upper(), str(rm.get("host_name", "HOST")).to_upper()]
		UIThemeHelper.style_label(l_name, 14, Color.WHITE, true)
		vb.add_child(l_name)

		var in_race: bool = bool(rm.get("in_race", false))
		var p_cnt: int = int(rm.get("player_count", 1))
		var p_max: int = int(rm.get("max_players", 12))
		var l_sub := Label.new()
		l_sub.text = "PISTA: %s  •  %s:%d  •  %s" % [
			str(rm.get("track_name", "CIRCUITO")).to_upper(),
			str(rm.get("ip", "127.0.0.1")),
			int(rm.get("port", 28960)),
			"EM CORRIDA" if in_race else "NO LOBBY"
		]
		UIThemeHelper.style_label(l_sub, 11, FORZA_ORANGE if in_race else UIThemeHelper.COL_TEXT_MUTED, false)
		vb.add_child(l_sub)

		var l_cnt := Label.new()
		l_cnt.text = "%d / %d" % [p_cnt, p_max]
		UIThemeHelper.style_label(l_cnt, 15, FORZA_LIME if p_cnt < p_max else FORZA_CORAL, true)
		hb.add_child(l_cnt)

		var btn := Button.new()
		btn.text = "ENTRAR"
		btn.disabled = in_race or p_cnt >= p_max
		btn.custom_minimum_size = Vector2(96, 36)
		UIThemeHelper.style_button(btn, FORZA_CORAL if not btn.disabled else Color(0.4, 0.4, 0.45), not btn.disabled, "", true)
		var r_ip: String = str(rm.get("ip", "127.0.0.1"))
		var r_port: int = int(rm.get("port", 28960))
		btn.pressed.connect(func():
			var lan := get_node_or_null("/root/LanManager")
			if lan:
				var pname := _inp_player_name.text.strip_edges() if _inp_player_name else "PILOTO"
				_set_status("Entrando na sala %s..." % r_ip, FORZA_CYAN)
				lan.join_room(r_ip, r_port, pname)
		)
		hb.add_child(btn)
		_rooms_list_vb.add_child(card)

func _rebuild_players_list(players_dict: Dictionary, my_id: int) -> void:
	if not _players_list_vb:
		return
	for c in _players_list_vb.get_children():
		c.queue_free()

	var list: Array[Dictionary] = []
	for pid in players_dict.keys():
		list.append(players_dict[pid])
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("slot", 0)) < int(b.get("slot", 0))
	)

	for p in list:
		var is_me: bool = int(p.get("peer_id", -1)) == my_id
		var is_h: bool = bool(p.get("is_host", false))
		var is_rdy: bool = bool(p.get("ready", false))
		var pcol: Color = p.get("paint_color", Color.WHITE)

		var row := PanelContainer.new()
		var st := StyleBoxFlat.new()
		st.bg_color = Color(1.0, 0.14, 0.36, 0.18) if is_me else Color(1.0, 1.0, 1.0, 0.045)
		st.border_color = FORZA_CORAL if is_me else Color(1.0, 1.0, 1.0, 0.08)
		st.border_width_left = 4 if is_me else 2
		st.corner_radius_top_left = 6; st.corner_radius_top_right = 6
		st.corner_radius_bottom_left = 6; st.corner_radius_bottom_right = 6
		st.content_margin_left = 10; st.content_margin_right = 12
		st.content_margin_top = 8; st.content_margin_bottom = 8
		row.add_theme_stylebox_override("panel", st)

		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 10)
		row.add_child(hb)

		var slot_lbl := Label.new()
		slot_lbl.text = "P%d" % (int(p.get("slot", 0)) + 1)
		slot_lbl.custom_minimum_size = Vector2(36, 0)
		UIThemeHelper.style_label(slot_lbl, 14, FORZA_GOLD if is_h else Color.WHITE, true)
		hb.add_child(slot_lbl)

		var sw := ColorRect.new()
		sw.custom_minimum_size = Vector2(8, 20)
		sw.color = pcol
		hb.add_child(sw)

		var n_lbl := Label.new()
		var tags := ""
		if is_h: tags += "  [HOST]"
		if is_me: tags += "  ★"
		n_lbl.text = str(p.get("name", "PILOTO")).to_upper() + tags
		n_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		UIThemeHelper.style_label(n_lbl, 14, Color.WHITE, is_me or is_h)
		hb.add_child(n_lbl)

		var car_lbl := Label.new()
		car_lbl.text = str(p.get("car_name", "CARRO")).to_upper()
		UIThemeHelper.style_label(car_lbl, 12, UIThemeHelper.COL_TEXT_MUTED, false)
		hb.add_child(car_lbl)

		var rdy_lbl := Label.new()
		rdy_lbl.text = "HOST" if is_h else ("PRONTO" if is_rdy else "AGUARDANDO")
		rdy_lbl.custom_minimum_size = Vector2(96, 0)
		rdy_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		UIThemeHelper.style_label(rdy_lbl, 11, FORZA_GOLD if is_h else (FORZA_LIME if is_rdy else UIThemeHelper.COL_TEXT_MUTED), true)
		hb.add_child(rdy_lbl)

		_players_list_vb.add_child(row)

func _make_styled_input(placeholder: String, initial_val: String) -> LineEdit:
	var le := LineEdit.new()
	le.placeholder_text = placeholder
	le.text = initial_val
	le.custom_minimum_size = Vector2(0, 38)
	var f := UIThemeHelper.font_bold()
	if f: le.add_theme_font_override("font", f)
	le.add_theme_font_size_override("font_size", 14)
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.03, 0.04, 0.07, 0.90)
	st.border_color = Color(1, 1, 1, 0.22)
	st.border_width_left = 1; st.border_width_top = 1; st.border_width_right = 1; st.border_width_bottom = 2
	st.corner_radius_top_left = 6; st.corner_radius_top_right = 6
	st.corner_radius_bottom_left = 6; st.corner_radius_bottom_right = 6
	st.content_margin_left = 12; st.content_margin_right = 12
	var st_f := st.duplicate() as StyleBoxFlat
	st_f.border_color = FORZA_CYAN
	le.add_theme_stylebox_override("normal", st)
	le.add_theme_stylebox_override("focus", st_f)
	le.add_theme_color_override("font_color", Color.WHITE)
	le.add_theme_color_override("font_placeholder_color", UIThemeHelper.COL_TEXT_MUTED)
	return le
