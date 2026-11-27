class_name RaceFinishOverlay
extends CanvasLayer

## Tela de Finalização de Corrida estilo Forza Horizon 5!
## Fase 1: Banner diagonal animado de chegada + posição final sobre a câmera orbital em slow-mo.
## Fase 2: Painel completo de Classificação Final, Estatísticas detalhadas, Recompensas (CR & XP)
##         e transição automática/manual direta para a Seleção de Pista!

signal track_selection_requested
signal restart_requested

const FORZA_CORAL := Color(1.0, 0.14, 0.36, 1.0)
const FORZA_ORANGE := Color(1.0, 0.48, 0.08, 1.0)
const FORZA_GOLD := Color(1.0, 0.82, 0.18, 1.0)
const FORZA_SILVER := Color(0.82, 0.87, 0.94, 1.0)
const FORZA_BRONZE := Color(0.88, 0.52, 0.24, 1.0)
const FORZA_CYAN := Color(0.0, 0.88, 1.0, 1.0)
const FORZA_LIME := Color(0.82, 1.0, 0.04, 1.0)

var _summary: Dictionary = {}
var _banner_layer: Control = null
var _dashboard_root: Control = null
var _countdown_bar: ProgressBar = null
var _lbl_countdown: Label = null
var _btn_continue: Button = null
var _btn_restart: Button = null

# Labels animados (count-up estilo Forza)
var _lbl_cr_earned: Label = null
var _lbl_xp_earned: Label = null
var _lbl_level: Label = null
var _xp_bar: ProgressBar = null
var _lbl_drift_score: Label = null
var _lbl_top_speed: Label = null
var _lbl_avg_speed: Label = null

var _dashboard_active: bool = false
var _auto_continue_enabled: bool = true
var _auto_continue_duration: float = 16.0
var _auto_continue_timer: float = 16.0
var _action_sent: bool = false
var _finish_sfx: Node = null

func _ready() -> void:
	layer = 60
	process_mode = Node.PROCESS_MODE_ALWAYS

func show_finish_sequence(summary: Dictionary) -> void:
	_summary = summary
	_action_sent = false
	_dashboard_active = false
	_auto_continue_enabled = true
	_auto_continue_timer = _auto_continue_duration

	_play_finish_fanfare(int(summary.get("final_position", 1)))
	_build_finish_banner()
	_build_results_dashboard()

	if _dashboard_root:
		_dashboard_root.visible = false
		_dashboard_root.modulate.a = 0.0

	# Anima entrada dramática do banner de chegada (ignorando time_scale!)
	_animate_banner_sequence()

func _play_finish_fanfare(pos: int) -> void:
	var sm_script = load("res://scripts/sound_manager.gd")
	if sm_script:
		_finish_sfx = sm_script.new()
		add_child(_finish_sfx)
		if _finish_sfx.has_method("play_click"):
			_finish_sfx.play_click()
		# Pequena sequência de feedback sonoro
		var tw := create_tween()
		tw.set_ignore_time_scale(true)
		tw.tween_interval(0.18)
		tw.tween_callback(func():
			if _finish_sfx and _finish_sfx.has_method("play_rev"):
				_finish_sfx.play_rev(1.25 if pos <= 3 else 0.75)
		)

func _build_finish_banner() -> void:
	_banner_layer = Control.new()
	_banner_layer.name = "ForzaFinishBanner"
	_banner_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_banner_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_banner_layer)

	var pos: int = int(_summary.get("final_position", 1))
	var total: int = int(_summary.get("total_racers", 1))
	var track_name: String = str(_summary.get("track_title", "CIRCUITO")).to_upper()
	var accent: Color = _position_accent_color(pos)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner_layer.add_child(center)

	var m := UIThemeHelper.get_responsive_metrics(self)
	var vp_w: float = (m["size"] as Vector2).x
	var card := PanelContainer.new()
	card.name = "BannerCard"
	card.custom_minimum_size = Vector2(clampf(vp_w * 0.68, 380.0, 680.0), 0)
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.03, 0.035, 0.06, 0.88)
	st.border_color = accent
	st.border_width_left = 8
	st.border_width_right = 8
	st.border_width_top = 2
	st.border_width_bottom = 2
	st.corner_radius_top_left = 6
	st.corner_radius_top_right = 6
	st.corner_radius_bottom_left = 6
	st.corner_radius_bottom_right = 6
	st.content_margin_left = 40
	st.content_margin_right = 40
	st.content_margin_top = 26
	st.content_margin_bottom = 26
	st.shadow_color = Color(0.0, 0.0, 0.0, 0.65)
	st.shadow_size = 28
	card.add_theme_stylebox_override("panel", st)
	center.add_child(card)

	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 6)
	card.add_child(vb)

	var lbl_top := Label.new()
	lbl_top.text = "CHEGADA  •  %s" % track_name
	lbl_top.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UIThemeHelper.style_label(lbl_top, 14, accent, true)
	vb.add_child(lbl_top)

	var lbl_big := Label.new()
	if pos == 1:
		lbl_big.text = "1º LUGAR  •  VITÓRIA!"
	elif pos <= 3:
		lbl_big.text = "%dº LUGAR  •  PÓDIO!" % pos
	else:
		lbl_big.text = "%dº LUGAR  •  FINALIZADO" % pos
	lbl_big.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UIThemeHelper.style_label(lbl_big, 44, Color.WHITE, true)
	vb.add_child(lbl_big)

	var lbl_sub := Label.new()
	var total_t: float = float(_summary.get("total_time", 0.0))
	lbl_sub.text = "TEMPO TOTAL  %s   •   %d DE %d PILOTOS" % [_fmt_time(total_t), pos, total]
	lbl_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UIThemeHelper.style_label(lbl_sub, 15, UIThemeHelper.COL_TEXT_MUTED, false)
	vb.add_child(lbl_sub)

func _animate_banner_sequence() -> void:
	if not _banner_layer:
		return
	var card := _banner_layer.find_child("BannerCard", true, false) as Control
	_banner_layer.modulate.a = 0.0
	if card:
		card.scale = Vector2(1.18, 1.18)

	var tw := create_tween()
	tw.set_ignore_time_scale(true)
	tw.set_parallel(true)
	tw.tween_property(_banner_layer, "modulate:a", 1.0, 0.28).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	if card:
		tw.tween_property(card, "scale", Vector2.ONE, 0.36).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)

	tw.chain().tween_interval(1.85)
	tw.tween_property(_banner_layer, "modulate:a", 0.0, 0.35).set_ease(Tween.EASE_IN)
	tw.tween_callback(func():
		if _banner_layer:
			_banner_layer.visible = false
		_reveal_results_dashboard()
	)

func _build_results_dashboard() -> void:
	_dashboard_root = Control.new()
	_dashboard_root.name = "ForzaResultsDashboard"
	_dashboard_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_dashboard_root)

	# Vinheta cinematográfica escura translúcida (permite ver o carro 3D girando ao fundo!)
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.02, 0.025, 0.045, 0.72)
	_dashboard_root.add_child(bg)

	var m := UIThemeHelper.get_responsive_metrics(self)
	var is_compact: bool = bool(m["is_compact"])
	var is_narrow: bool = bool(m["is_narrow"])

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", int(m["margin_h"]))
	margin.add_theme_constant_override("margin_right", int(m["margin_h"]))
	margin.add_theme_constant_override("margin_top", int(m["margin_v"]) + 10)
	margin.add_theme_constant_override("margin_bottom", int(m["margin_v"]))
	_dashboard_root.add_child(margin)

	var main_vb := VBoxContainer.new()
	main_vb.add_theme_constant_override("separation", 10 if is_compact else 14)
	margin.add_child(main_vb)

	# ==========================================================================
	# 1. CABEÇALHO FORZA HORIZON (POSIÇÃO GIGANTE + TÍTULO DO EVENTO + PÓDIO)
	# ==========================================================================
	var pos: int = int(_summary.get("final_position", 1))
	var total: int = int(_summary.get("total_racers", 1))
	var track_name: String = str(_summary.get("track_title", "CIRCUITO")).to_upper()
	var total_laps: int = int(_summary.get("total_laps", 3))
	var weather_name: String = str(_summary.get("weather_label", "ENSOLARADO")).to_upper()
	var accent: Color = _position_accent_color(pos)

	var header_panel := PanelContainer.new()
	header_panel.add_theme_stylebox_override("panel", UIThemeHelper.make_glass_panel(accent, true, 10, 24, 16))
	main_vb.add_child(header_panel)

	var header_hb := HBoxContainer.new()
	header_hb.add_theme_constant_override("separation", 22)
	header_panel.add_child(header_hb)

	# Posição em destaque
	var pos_box := PanelContainer.new()
	var pst := StyleBoxFlat.new()
	pst.bg_color = accent
	pst.corner_radius_top_left = 6; pst.corner_radius_top_right = 6
	pst.corner_radius_bottom_left = 6; pst.corner_radius_bottom_right = 6
	pst.content_margin_left = 20; pst.content_margin_right = 20
	pst.content_margin_top = 8; pst.content_margin_bottom = 8
	pos_box.add_theme_stylebox_override("panel", pst)
	var pos_lbl := Label.new()
	pos_lbl.text = "%dº" % pos
	UIThemeHelper.style_label(pos_lbl, 38, Color(0.03, 0.04, 0.06), true)
	pos_box.add_child(pos_lbl)
	header_hb.add_child(pos_box)

	var title_vb := VBoxContainer.new()
	title_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_vb.alignment = BoxContainer.ALIGNMENT_CENTER
	title_vb.add_theme_constant_override("separation", 2)
	header_hb.add_child(title_vb)

	var lbl_event_tag := Label.new()
	lbl_event_tag.text = "RESULTADO FINAL DO EVENTO  •  %d VOLTAS  •  %s" % [total_laps, weather_name]
	UIThemeHelper.style_label(lbl_event_tag, 12, accent, true)
	title_vb.add_child(lbl_event_tag)

	var lbl_track := Label.new()
	lbl_track.text = track_name
	UIThemeHelper.style_label(lbl_track, 28, Color.WHITE, true)
	title_vb.add_child(lbl_track)

	# Badge de conquista à direita
	var badge_vb := VBoxContainer.new()
	badge_vb.alignment = BoxContainer.ALIGNMENT_CENTER
	header_hb.add_child(badge_vb)

	var badge_status := Label.new()
	if pos == 1:
		badge_status.text = "CAMPEÃO DO CIRCUITO"
	elif pos <= 3:
		badge_status.text = "PÓDIO CONQUISTADO"
	else:
		badge_status.text = "CORRIDA CONCLUÍDA"
	badge_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	UIThemeHelper.style_label(badge_status, 15, accent, true)
	badge_vb.add_child(badge_status)

	var badge_sub := Label.new()
	badge_sub.text = "POSIÇÃO %d DE %d PILOTOS" % [pos, total]
	badge_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	UIThemeHelper.style_label(badge_sub, 12, UIThemeHelper.COL_TEXT_MUTED, false)
	badge_vb.add_child(badge_sub)

	# ==========================================================================
	# 2. CORPO EM 2 COLUNAS FORZA: CLASSIFICAÇÃO (ESQ) + ESTATÍSTICAS & XP (DIR)
	# ==========================================================================
	var body_hb := HBoxContainer.new()
	body_hb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_hb.add_theme_constant_override("separation", 18)
	main_vb.add_child(body_hb)

	# --- COLUNA ESQUERDA: CLASSIFICAÇÃO FINAL ---
	var lb_card := PanelContainer.new()
	lb_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lb_card.size_flags_stretch_ratio = 1.28
	lb_card.add_theme_stylebox_override("panel", UIThemeHelper.make_glass_panel(Color(1, 1, 1, 0.16), false, 10, 20, 16))
	body_hb.add_child(lb_card)

	var lb_vb := VBoxContainer.new()
	lb_vb.add_theme_constant_override("separation", 8)
	lb_card.add_child(lb_vb)

	var lb_hdr := Label.new()
	lb_hdr.text = "CLASSIFICAÇÃO FINAL"
	UIThemeHelper.style_label(lb_hdr, 16, Color.WHITE, true)
	lb_vb.add_child(lb_hdr)

	# Cabeçalho das colunas
	lb_vb.add_child(_make_table_header_row())
	lb_vb.add_child(HSeparator.new())

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	lb_vb.add_child(scroll)

	var rows_vb := VBoxContainer.new()
	rows_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows_vb.add_theme_constant_override("separation", 6)
	scroll.add_child(rows_vb)

	var standings: Array = _summary.get("standings", [])
	for entry in standings:
		rows_vb.add_child(_make_standing_row(entry))

	# --- COLUNA DIREITA: ESTATÍSTICAS DA CORRIDA + RECOMPENSAS (COM SCROLL SEGURO) ---
	var right_scroll := ScrollContainer.new()
	right_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_scroll.size_flags_stretch_ratio = 1.0
	right_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body_hb.add_child(right_scroll)

	var right_vb := VBoxContainer.new()
	right_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_vb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_vb.add_theme_constant_override("separation", 10 if is_compact else 12)
	right_scroll.add_child(right_vb)

	# Card Estatísticas
	var stats_card := PanelContainer.new()
	stats_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stats_card.add_theme_stylebox_override("panel", UIThemeHelper.make_glass_panel(FORZA_CYAN, true, 10, 20, 16))
	right_vb.add_child(stats_card)

	var st_vb := VBoxContainer.new()
	st_vb.add_theme_constant_override("separation", 10)
	stats_card.add_child(st_vb)

	var st_hdr := Label.new()
	st_hdr.text = "ESTATÍSTICAS DA CORRIDA"
	UIThemeHelper.style_label(st_hdr, 16, Color.WHITE, true)
	st_vb.add_child(st_hdr)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 10)
	st_vb.add_child(grid)

	var best_lap: float = float(_summary.get("best_lap_time", -1.0))
	var total_time: float = float(_summary.get("total_time", 0.0))
	var drift_time: float = float(_summary.get("total_drift_time", 0.0))
	var max_angle: float = float(_summary.get("max_drift_angle_deg", 0.0))
	var start_pos: int = int(_summary.get("start_position", pos))
	var pos_delta: int = start_pos - pos
	var delta_str: String = ("+%d POS" % pos_delta) if pos_delta > 0 else ("%d POS" % pos_delta if pos_delta < 0 else "MANTIDA")

	_add_stat_tile(grid, "TEMPO TOTAL", _fmt_time(total_time), Color.WHITE)
	_add_stat_tile(grid, "MELHOR VOLTA", _fmt_time(best_lap) if best_lap > 0.0 else "--:--.--", FORZA_LIME)
	_lbl_top_speed = _add_stat_tile(grid, "VELOCIDADE MÁX.", "0 KM/H", FORZA_CORAL)
	_lbl_avg_speed = _add_stat_tile(grid, "VELOCIDADE MÉDIA", "0 KM/H", FORZA_CYAN)
	_add_stat_tile(grid, "DRIFT  /  ÂNGULO MÁX.", "%.1fs  •  %d°" % [drift_time, int(round(max_angle))], FORZA_ORANGE)
	_lbl_drift_score = _add_stat_tile(grid, "PONTOS DE ESTILO", "0 PTS", FORZA_GOLD)
	_add_stat_tile(grid, "LARGADA -> CHEGADA", "%dº -> %dº  (%s)" % [start_pos, pos, delta_str], FORZA_LIME if pos_delta >= 0 else UIThemeHelper.COL_TEXT_MUTED)
	_add_stat_tile(grid, "VEÍCULO", str(_summary.get("player_car_name", "CARRO")).to_upper(), Color.WHITE)

	# Card Recompensas Forza (Créditos + XP / Nível)
	var rew_card := PanelContainer.new()
	rew_card.add_theme_stylebox_override("panel", UIThemeHelper.make_glass_panel(FORZA_GOLD, true, 10, 20, 14))
	right_vb.add_child(rew_card)

	var rew_vb := VBoxContainer.new()
	rew_vb.add_theme_constant_override("separation", 8)
	rew_card.add_child(rew_vb)

	var rewards: Dictionary = _summary.get("rewards", {})
	var rew_top := HBoxContainer.new()
	rew_vb.add_child(rew_top)

	var lbl_rtitle := Label.new()
	lbl_rtitle.text = "RECOMPENSAS HORIZON"
	lbl_rtitle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UIThemeHelper.style_label(lbl_rtitle, 14, FORZA_GOLD, true)
	rew_top.add_child(lbl_rtitle)

	_lbl_cr_earned = Label.new()
	_lbl_cr_earned.text = "+0 CR"
	UIThemeHelper.style_label(_lbl_cr_earned, 20, FORZA_LIME, true)
	rew_top.add_child(_lbl_cr_earned)

	var xp_row := HBoxContainer.new()
	rew_vb.add_child(xp_row)

	_lbl_level = Label.new()
	_lbl_level.text = "NÍVEL %d" % int(rewards.get("prev_level", 1))
	_lbl_level.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UIThemeHelper.style_label(_lbl_level, 13, Color.WHITE, true)
	xp_row.add_child(_lbl_level)

	_lbl_xp_earned = Label.new()
	_lbl_xp_earned.text = "+0 XP"
	UIThemeHelper.style_label(_lbl_xp_earned, 13, FORZA_CYAN, true)
	xp_row.add_child(_lbl_xp_earned)

	_xp_bar = ProgressBar.new()
	_xp_bar.min_value = 0.0
	_xp_bar.max_value = 100.0
	_xp_bar.value = float(rewards.get("xp_progress_from", 0.0)) * 100.0
	_xp_bar.show_percentage = false
	_xp_bar.custom_minimum_size = Vector2(0, 10)
	var xbg := StyleBoxFlat.new()
	xbg.bg_color = Color(1, 1, 1, 0.12)
	xbg.corner_radius_top_left = 4; xbg.corner_radius_top_right = 4
	xbg.corner_radius_bottom_left = 4; xbg.corner_radius_bottom_right = 4
	_xp_bar.add_theme_stylebox_override("background", xbg)
	var xfill := StyleBoxFlat.new()
	xfill.bg_color = FORZA_CYAN
	xfill.corner_radius_top_left = 4; xfill.corner_radius_top_right = 4
	xfill.corner_radius_bottom_left = 4; xfill.corner_radius_bottom_right = 4
	_xp_bar.add_theme_stylebox_override("fill", xfill)
	rew_vb.add_child(_xp_bar)

	# ==========================================================================
	# 3. BARRA INFERIOR: CONTAGEM AUTOMÁTICA + BOTÕES DE AÇÃO
	# ==========================================================================
	var foot_vb := VBoxContainer.new()
	foot_vb.add_theme_constant_override("separation", 8)
	main_vb.add_child(foot_vb)

	var foot_hb := HBoxContainer.new()
	foot_hb.add_theme_constant_override("separation", 14)
	foot_vb.add_child(foot_hb)

	var is_lan: bool = bool(_summary.get("is_lan", false))
	_lbl_countdown = Label.new()
	_lbl_countdown.text = ("VOLTANDO AO LOBBY LAN EM %ds..." if is_lan else "AVANÇANDO PARA SELEÇÃO DE PISTA EM %ds...") % int(_auto_continue_duration)
	_lbl_countdown.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lbl_countdown.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	UIThemeHelper.style_label(_lbl_countdown, 12 if is_compact else 13, UIThemeHelper.COL_TEXT_MUTED, true)
	foot_hb.add_child(_lbl_countdown)

	_btn_restart = Button.new()
	_btn_restart.text = "CORRER NOVAMENTE [R]"
	_btn_restart.custom_minimum_size = Vector2(195 if is_narrow else 215, 42 if is_compact else 46)
	_btn_restart.visible = not is_lan
	UIThemeHelper.style_button(_btn_restart, FORZA_CYAN, false, "rotate-ccw", false)
	_btn_restart.mouse_entered.connect(func(): _auto_continue_enabled = false)
	_btn_restart.pressed.connect(_trigger_restart)
	foot_hb.add_child(_btn_restart)

	_btn_continue = Button.new()
	_btn_continue.text = "LOBBY LAN [ENTER]" if is_lan else "SELEÇÃO DE PISTA [ENTER]"
	_btn_continue.custom_minimum_size = Vector2(215 if is_narrow else 260, 42 if is_compact else 46)
	UIThemeHelper.style_button(_btn_continue, FORZA_CORAL, true, "flag", false)
	_btn_continue.pressed.connect(_trigger_track_selection)
	foot_hb.add_child(_btn_continue)

	_countdown_bar = ProgressBar.new()
	_countdown_bar.min_value = 0.0
	_countdown_bar.max_value = _auto_continue_duration
	_countdown_bar.value = _auto_continue_duration
	_countdown_bar.show_percentage = false
	_countdown_bar.custom_minimum_size = Vector2(0, 4)
	var cbg := StyleBoxFlat.new()
	cbg.bg_color = Color(1, 1, 1, 0.12)
	_countdown_bar.add_theme_stylebox_override("background", cbg)
	var cfill := StyleBoxFlat.new()
	cfill.bg_color = FORZA_CORAL
	_countdown_bar.add_theme_stylebox_override("fill", cfill)
	foot_vb.add_child(_countdown_bar)

func _make_table_header_row() -> HBoxContainer:
	var m := UIThemeHelper.get_responsive_metrics(self)
	var show_car: bool = (m["size"] as Vector2).x >= 1100.0
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	var defs := [
		["POS", 38, HORIZONTAL_ALIGNMENT_CENTER],
		["PILOTO", 110, HORIZONTAL_ALIGNMENT_LEFT]
	]
	if show_car:
		defs.append(["CARRO", 118, HORIZONTAL_ALIGNMENT_LEFT])
	defs.append(["MELHOR", 76, HORIZONTAL_ALIGNMENT_RIGHT])
	defs.append(["TEMPO / DIF.", 82, HORIZONTAL_ALIGNMENT_RIGHT])
	for d in defs:
		var l := Label.new()
		l.text = d[0]
		l.custom_minimum_size = Vector2(d[1], 0)
		if d[0] == "PILOTO":
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.horizontal_alignment = d[2]
		UIThemeHelper.style_label(l, 10, UIThemeHelper.COL_TEXT_MUTED, true)
		hb.add_child(l)
	return hb

func _make_standing_row(entry: Dictionary) -> PanelContainer:
	var m := UIThemeHelper.get_responsive_metrics(self)
	var show_car: bool = (m["size"] as Vector2).x >= 1100.0
	var is_player: bool = bool(entry.get("is_player", false))
	var pos: int = int(entry.get("position", 1))
	var pcol: Color = entry.get("paint_color", Color.WHITE)

	var row_panel := PanelContainer.new()
	var st := StyleBoxFlat.new()
	if is_player:
		st.bg_color = Color(1.0, 0.14, 0.36, 0.24)
		st.border_color = FORZA_CORAL
		st.border_width_left = 4
		st.border_width_top = 1; st.border_width_right = 1; st.border_width_bottom = 1
	else:
		st.bg_color = Color(1.0, 1.0, 1.0, 0.045 if pos % 2 == 1 else 0.025)
		st.border_color = Color(1.0, 1.0, 1.0, 0.06)
		st.border_width_left = 2
	st.corner_radius_top_left = 5; st.corner_radius_top_right = 5
	st.corner_radius_bottom_left = 5; st.corner_radius_bottom_right = 5
	st.content_margin_left = 8; st.content_margin_right = 8
	st.content_margin_top = 6; st.content_margin_bottom = 6
	row_panel.add_theme_stylebox_override("panel", st)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	row_panel.add_child(hb)

	# Posição
	var lbl_pos := Label.new()
	lbl_pos.text = "%dº" % pos
	lbl_pos.custom_minimum_size = Vector2(34, 0)
	lbl_pos.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UIThemeHelper.style_label(lbl_pos, 14, _position_accent_color(pos) if pos <= 3 else Color.WHITE, true)
	hb.add_child(lbl_pos)

	# Swatch da cor do carro
	var dot := ColorRect.new()
	dot.custom_minimum_size = Vector2(5, 16)
	dot.color = pcol
	hb.add_child(dot)

	# Nome do piloto
	var lbl_name := Label.new()
	var d_name: String = str(entry.get("name", "PILOTO")).to_upper()
	if is_player:
		d_name += " ★"
	lbl_name.text = d_name
	lbl_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	UIThemeHelper.style_label(lbl_name, 13, Color.WHITE if is_player else Color(0.90, 0.93, 0.98), is_player)
	hb.add_child(lbl_name)

	# Nome do carro (oculto automaticamente em telas estreitas para nunca quebrar a tabela)
	if show_car:
		var lbl_car := Label.new()
		lbl_car.text = str(entry.get("car_name", "CARRO")).to_upper()
		lbl_car.custom_minimum_size = Vector2(114, 0)
		lbl_car.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		UIThemeHelper.style_label(lbl_car, 11, UIThemeHelper.COL_TEXT_MUTED, false)
		hb.add_child(lbl_car)

	# Melhor volta
	var bl: float = float(entry.get("best_lap", -1.0))
	var lbl_bl := Label.new()
	lbl_bl.text = _fmt_time(bl) if bl > 0.0 else "--:--.--"
	lbl_bl.custom_minimum_size = Vector2(74, 0)
	lbl_bl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	UIThemeHelper.style_label(lbl_bl, 12, FORZA_LIME if is_player and bl > 0.0 else Color(0.78, 0.84, 0.92), false)
	hb.add_child(lbl_bl)

	# Tempo total ou Gap para o líder
	var lbl_t := Label.new()
	var gap: float = float(entry.get("gap_sec", 0.0))
	if pos == 1:
		lbl_t.text = _fmt_time(float(entry.get("total_time", 0.0)))
	else:
		lbl_t.text = "+%.2fs" % maxf(gap, 0.01)
	lbl_t.custom_minimum_size = Vector2(80, 0)
	lbl_t.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	UIThemeHelper.style_label(lbl_t, 13, FORZA_GOLD if pos == 1 else (Color.WHITE if is_player else UIThemeHelper.COL_TEXT_MUTED), pos == 1 or is_player)
	hb.add_child(lbl_t)

	return row_panel

func _add_stat_tile(grid: GridContainer, label_text: String, val_text: String, val_color: Color) -> Label:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var st := StyleBoxFlat.new()
	st.bg_color = Color(1.0, 1.0, 1.0, 0.045)
	st.border_color = Color(1.0, 1.0, 1.0, 0.09)
	st.border_width_left = 1; st.border_width_top = 1; st.border_width_right = 1; st.border_width_bottom = 1
	st.corner_radius_top_left = 6; st.corner_radius_top_right = 6
	st.corner_radius_bottom_left = 6; st.corner_radius_bottom_right = 6
	st.content_margin_left = 12; st.content_margin_right = 12
	st.content_margin_top = 8; st.content_margin_bottom = 8
	panel.add_theme_stylebox_override("panel", st)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 2)
	panel.add_child(vb)

	var l_key := Label.new()
	l_key.text = label_text
	UIThemeHelper.style_label(l_key, 10, UIThemeHelper.COL_TEXT_MUTED, true)
	vb.add_child(l_key)

	var l_val := Label.new()
	l_val.text = val_text
	l_val.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	UIThemeHelper.style_label(l_val, 17, val_color, true)
	vb.add_child(l_val)

	grid.add_child(panel)
	return l_val

func _reveal_results_dashboard() -> void:
	if not _dashboard_root:
		return
	_dashboard_root.visible = true
	_dashboard_active = true

	var tw := create_tween()
	tw.set_ignore_time_scale(true)
	tw.tween_property(_dashboard_root, "modulate:a", 1.0, 0.42).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)

	# Anima count-up dos números principais estilo Forza!
	var top_spd: float = float(_summary.get("top_speed_kmh", 0.0))
	var avg_spd: float = float(_summary.get("avg_speed_kmh", 0.0))
	var drift_pts: int = int(_summary.get("drift_score", 0))
	var rewards: Dictionary = _summary.get("rewards", {})
	var cr_total: int = int(rewards.get("credits_total", 0))
	var xp_earned: int = int(rewards.get("xp_earned", 0))
	var xp_from: float = float(rewards.get("xp_progress_from", 0.0)) * 100.0
	var xp_to: float = float(rewards.get("xp_progress_to", 0.0)) * 100.0
	var prev_lvl: int = int(rewards.get("prev_level", 1))
	var new_lvl: int = int(rewards.get("new_level", prev_lvl))

	var tw_nums := create_tween()
	tw_nums.set_ignore_time_scale(true)
	tw_nums.set_parallel(true)

	tw_nums.tween_method(func(v: float):
		if _lbl_top_speed: _lbl_top_speed.text = "%d KM/H" % int(round(v))
	, 0.0, top_spd, 0.85).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

	tw_nums.tween_method(func(v: float):
		if _lbl_avg_speed: _lbl_avg_speed.text = "%d KM/H" % int(round(v))
	, 0.0, avg_spd, 0.85).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

	tw_nums.tween_method(func(v: float):
		if _lbl_drift_score: _lbl_drift_score.text = "%s PTS" % _fmt_int(int(round(v)))
	, 0.0, float(drift_pts), 1.0).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

	tw_nums.tween_method(func(v: float):
		if _lbl_cr_earned: _lbl_cr_earned.text = "+%s CR" % _fmt_int(int(round(v)))
	, 0.0, float(cr_total), 1.15).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

	tw_nums.tween_method(func(v: float):
		if _lbl_xp_earned: _lbl_xp_earned.text = "+%s XP" % _fmt_int(int(round(v)))
	, 0.0, float(xp_earned), 1.05).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

	if _xp_bar:
		if new_lvl > prev_lvl:
			var tw_xp := create_tween()
			tw_xp.set_ignore_time_scale(true)
			tw_xp.tween_property(_xp_bar, "value", 100.0, 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			tw_xp.tween_callback(func():
				if _lbl_level:
					_lbl_level.text = "NÍVEL %d  ★ LEVEL UP!" % new_lvl
					_lbl_level.add_theme_color_override("font_color", FORZA_GOLD)
				if _xp_bar:
					_xp_bar.value = 0.0
			)
			tw_xp.tween_property(_xp_bar, "value", xp_to, 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		else:
			tw_nums.tween_property(_xp_bar, "value", xp_to, 1.05).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

func _process(delta: float) -> void:
	if not _dashboard_active or _action_sent:
		return
	# Usa delta real (independente do time_scale de slow-motion!)
	var real_delta: float = delta / maxf(Engine.time_scale, 0.05)
	if _auto_continue_enabled:
		_auto_continue_timer = maxf(0.0, _auto_continue_timer - real_delta)
		if _countdown_bar:
			_countdown_bar.value = _auto_continue_timer
		if _lbl_countdown:
			var is_lan: bool = bool(_summary.get("is_lan", false))
			var dest_txt := "VOLTANDO AO LOBBY LAN" if is_lan else "AVANÇANDO PARA SELEÇÃO DE PISTA"
			_lbl_countdown.text = "%s EM %ds...  (ENTER PARA IR AGORA)" % [dest_txt, int(ceil(_auto_continue_timer))]
		if _auto_continue_timer <= 0.0:
			_trigger_track_selection()
	else:
		if _lbl_countdown:
			_lbl_countdown.text = "PRONTO PARA CONTINUAR  •  ESCOLHA UMA OPÇÃO"

func _unhandled_input(event: InputEvent) -> void:
	if not _dashboard_active or _action_sent:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var kc := (event as InputEventKey).keycode
		if kc == KEY_ENTER or kc == KEY_KP_ENTER or kc == KEY_SPACE:
			get_viewport().set_input_as_handled()
			_trigger_track_selection()
		elif kc == KEY_R and not bool(_summary.get("is_lan", false)):
			get_viewport().set_input_as_handled()
			_trigger_restart()

func _trigger_track_selection() -> void:
	if _action_sent:
		return
	_action_sent = true
	track_selection_requested.emit()

func _trigger_restart() -> void:
	if _action_sent:
		return
	_action_sent = true
	restart_requested.emit()

func _position_accent_color(pos: int) -> Color:
	match pos:
		1: return FORZA_GOLD
		2: return FORZA_SILVER
		3: return FORZA_BRONZE
		_: return FORZA_CORAL

func _fmt_time(sec: float) -> String:
	var mins: int = int(sec) / 60
	var rem: float = fmod(sec, 60.0)
	return "%02d:%05.2f" % [mins, rem]

func _fmt_int(val: int) -> String:
	var s := str(abs(val))
	var out := ""
	var count := 0
	for i in range(s.length() - 1, -1, -1):
		if count > 0 and count % 3 == 0:
			out = "." + out
		out = s[i] + out
		count += 1
	return ("-" + out) if val < 0 else out
