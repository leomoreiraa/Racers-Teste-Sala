extends Node

## Autoload LanManager: Multiplayer LAN / Wi-Fi Local de até 12 jogadores via ENet!
## Descoberta tripla para redes Wi-Fi reais:
##  1) Broadcast direcionado da sub-rede Wi-Fi (ex: 192.168.x.255) + 255.255.255.255
##  2) UDP Multicast (239.255.42.99)
##  3) Varredura ativa Unicast /24 no Wi-Fi (funciona mesmo quando o roteador Wi-Fi bloqueia broadcast!)

signal rooms_updated(rooms: Array[Dictionary])
signal wifi_scan_status_changed(scanning: bool, status_text: String)
signal lobby_state_changed
signal connection_succeeded
signal connection_failed(reason: String)
signal disconnected_from_lan(reason: String)
signal peer_left_race(peer_id: int, player_name: String)
signal race_starting(track_scene_path: String)
signal all_peers_loaded_race
signal remote_car_state_received(peer_id: int, state: Dictionary)
signal remote_racer_progress_received(peer_id: int, progress: Dictionary)

const MAX_PLAYERS: int = 12
const DEFAULT_GAME_PORT: int = 28960
const DISCOVERY_PORT: int = 28961
const PROBE_PORT: int = 28962
const MULTICAST_GROUP: String = "239.255.42.99"
const BROADCAST_MAGIC: String = "RACERS_LAN_V1"
const PROBE_MAGIC: String = "RACERS_LAN_PROBE_V1"
const LAN_PROFILE_PATH := "user://racers_lan_profile.cfg"

var is_lan_active: bool = false
var is_host: bool = false
var race_in_progress: bool = false

var local_player_name: String = "PILOTO"
var room_name: String = "SALA WI-FI"
var active_port: int = DEFAULT_GAME_PORT
var selected_track_path: String = ""
var selected_track_name: String = ""
var lobby_bot_count: int = 0

# Jogadores conectados: peer_id (int) -> Dictionary
var players: Dictionary = {}

# Salas encontradas na rede Wi-Fi: "ip:port" -> Dictionary
var discovered_rooms: Dictionary = {}

# Sockets UDP de descoberta (Host + Cliente)
var _broadcast_peer: PacketPeerUDP = null
var _host_probe_peer: PacketPeerUDP = null
var _listen_peer: PacketPeerUDP = null
var _probe_client_peer: PacketPeerUDP = null

var _discovery_active: bool = false
var _broadcast_timer: float = 0.0
var _cleanup_timer: float = 0.0
var _rescan_timer: float = 0.0

# Estado da varredura ativa /24 no Wi-Fi (não bloqueia FPS: envia 32 IPs por frame!)
var _sweep_queue: PackedStringArray = PackedStringArray()
var _sweep_index: int = 0
var _sweep_running: bool = false

# Controle de sincronização de carregamento da pista
var _loaded_peers: Dictionary = {}
var _load_wait_timer: float = 0.0
var _waiting_for_race_loads: bool = false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_load_lan_profile()

	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)

func _exit_tree() -> void:
	stop_discovery()
	_close_host_udp_sockets()
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer.close()
		multiplayer.multiplayer_peer = null
	is_lan_active = false
	is_host = false
	race_in_progress = false

func _close_host_udp_sockets() -> void:
	if _broadcast_peer:
		_broadcast_peer.close()
		_broadcast_peer = null
	if _host_probe_peer:
		_host_probe_peer.close()
		_host_probe_peer = null

func _load_lan_profile() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(LAN_PROFILE_PATH) == OK:
		local_player_name = str(cfg.get_value("lan", "player_name", "")).strip_edges()
		room_name = str(cfg.get_value("lan", "room_name", "SALA WI-FI")).strip_edges()
	if local_player_name.is_empty():
		local_player_name = "PILOTO %03d" % randi_range(100, 999)
	if room_name.is_empty():
		room_name = "SALA WI-FI"

func save_lan_profile() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("lan", "player_name", local_player_name)
	cfg.set_value("lan", "room_name", room_name)
	cfg.save(LAN_PROFILE_PATH)

func set_local_player_name(new_name: String) -> void:
	var cleaned := new_name.strip_edges().substr(0, 18)
	if cleaned.is_empty():
		cleaned = "PILOTO %03d" % randi_range(100, 999)
	local_player_name = cleaned
	save_lan_profile()
	if is_lan_active:
		sync_local_player_profile()

func get_my_peer_id() -> int:
	if not is_lan_active or multiplayer.multiplayer_peer == null:
		return 1
	return multiplayer.get_unique_id()

# ==============================================================================
# DETECÇÃO INTELIGENTE DA REDE WI-FI / ADAPTADORES LOCAIS
# ==============================================================================
func _is_private_ipv4(addr: String) -> bool:
	if ":" in addr or addr.begins_with("127.") or addr.begins_with("169.254."):
		return false
	if addr.begins_with("192.168.") or addr.begins_with("10."):
		return true
	if addr.begins_with("172."):
		var parts := addr.split(".")
		if parts.size() == 4 and parts[1].is_valid_int():
			var second := int(parts[1])
			return second >= 16 and second <= 31
	return false

func _score_interface(friendly_low: String, name_low: String, ip: String) -> int:
	var score := 50
	# Prioridade máxima para adaptadores Wi-Fi reais!
	if "wi-fi" in friendly_low or "wifi" in friendly_low or "wlan" in friendly_low or "wireless" in friendly_low or "sem fio" in friendly_low:
		score += 100
	elif "wlan" in name_low or "wi-fi" in name_low or "wlp" in name_low:
		score += 95
	elif "ethernet" in friendly_low or "lan" in friendly_low or "eth" in name_low or "enp" in name_low:
		score += 45

	# Penaliza adaptadores virtuais (WSL, Hyper-V, VirtualBox, VMware, Docker, VPNs)
	for virt in ["vethernet", "wsl", "virtual", "vmware", "vbox", "hyper-v", "docker", "loopback", "tunnel", "tap", "tun", "zerotier", "tailscale", "hamachi", "radmin", "bluetooth"]:
		if virt in friendly_low or virt in name_low:
			score -= 120
			break
	if ip.begins_with("192.168.56.") or ip.begins_with("192.168.137."):
		score -= 70 # VirtualBox host-only / ICS
	if ip.begins_with("192.168."):
		score += 20
	elif ip.begins_with("10."):
		score += 10
	return score

func get_wifi_network_info() -> Dictionary:
	var candidates: Array[Dictionary] = []
	var all_ips: Array[String] = []
	var broadcasts: Array[String] = []
	var prefixes: Array[String] = []
	var iface_names: Array[String] = []

	for iface in IP.get_local_interfaces():
		var iname := str(iface.get("name", ""))
		var friendly := str(iface.get("friendly", iname))
		var addrs: PackedStringArray = iface.get("addresses", PackedStringArray())
		for addr in addrs:
			if not _is_private_ipv4(addr):
				continue
			var sc := _score_interface(friendly.to_lower(), iname.to_lower(), addr)
			candidates.append({
				"ip": addr,
				"name": iname,
				"friendly": friendly,
				"score": sc
			})
			if not all_ips.has(addr):
				all_ips.append(addr)
			if not iface_names.has(iname) and not iname.is_empty():
				iface_names.append(iname)

			var parts := addr.split(".")
			if parts.size() == 4:
				var pref := "%s.%s.%s." % [parts[0], parts[1], parts[2]]
				var bcast := pref + "255"
				if not prefixes.has(pref):
					prefixes.append(pref)
				if not broadcasts.has(bcast):
					broadcasts.append(bcast)

	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["score"]) > int(b["score"])
	)

	var primary_ip := "127.0.0.1"
	var primary_friendly := "REDE LOCAL"
	var primary_iface := ""
	var primary_prefix := ""
	if not candidates.is_empty():
		primary_ip = str(candidates[0]["ip"])
		primary_friendly = str(candidates[0]["friendly"])
		primary_iface = str(candidates[0]["name"])
		var pparts := primary_ip.split(".")
		if pparts.size() == 4:
			primary_prefix = "%s.%s.%s." % [pparts[0], pparts[1], pparts[2]]
		# Garante que a sub-rede primária (Wi-Fi!) venha primeiro na lista
		if not primary_prefix.is_empty() and prefixes.has(primary_prefix):
			prefixes.erase(primary_prefix)
			prefixes.insert(0, primary_prefix)

	return {
		"primary_ip": primary_ip,
		"friendly_name": primary_friendly,
		"iface_name": primary_iface,
		"primary_prefix": primary_prefix,
		"all_lan_ips": all_ips if not all_ips.is_empty() else (["127.0.0.1"] as Array[String]),
		"subnet_broadcasts": broadcasts,
		"subnet_prefixes": prefixes,
		"iface_names": iface_names
	}

func get_local_lan_ips() -> Array[String]:
	var info := get_wifi_network_info()
	var list: Array[String] = [str(info["primary_ip"])]
	for ip in info["all_lan_ips"]:
		if not list.has(ip):
			list.append(ip)
	return list

func _ensure_default_track() -> void:
	if not selected_track_path.is_empty():
		return
	var reg := get_node_or_null("/root/GameRegistry")
	if reg:
		var tracks: Array[TrackData] = reg.get_all_tracks()
		if not tracks.is_empty():
			selected_track_path = tracks[0].scene_path
			selected_track_name = tracks[0].display_name

func _get_local_car_info() -> Dictionary:
	var reg := get_node_or_null("/root/GameRegistry")
	var cid := "skoda_ferat"
	var cname := "SKODA 110 FERAT"
	var pcol := Color(0.85, 0.08, 0.12, 1.0)
	if reg and reg.selected_car:
		cid = reg.selected_car.car_id
		cname = reg.selected_car.display_name
		pcol = reg.selected_paint_color
	return {"car_id": cid, "car_name": cname, "paint_color": pcol}

# ==============================================================================
# DESCOBERTA TRIPLA NA REDE WI-FI (BROADCAST + MULTICAST + VARREDURA /24)
# ==============================================================================
func start_discovery() -> void:
	if _discovery_active:
		trigger_wifi_subnet_scan()
		return
	discovered_rooms.clear()
	_discovery_active = true
	_rescan_timer = 0.0

	var net_info := get_wifi_network_info()

	# 1. Receptor passivo de broadcasts & multicast (porta 28961)
	_listen_peer = PacketPeerUDP.new()
	if _listen_peer.bind(DISCOVERY_PORT) == OK:
		for iname in net_info["iface_names"]:
			_listen_peer.join_multicast_group(MULTICAST_GROUP, iname)
	else:
		_listen_peer = null

	# 2. Cliente ativo de varredura Wi-Fi (porta efêmera: nunca conflita com outra janela!)
	_probe_client_peer = PacketPeerUDP.new()
	_probe_client_peer.set_broadcast_enabled(true)
	_probe_client_peer.bind(0)

	trigger_wifi_subnet_scan()

func stop_discovery() -> void:
	if _listen_peer:
		_listen_peer.close()
		_listen_peer = null
	if _probe_client_peer:
		_probe_client_peer.close()
		_probe_client_peer = null
	_discovery_active = false
	_sweep_running = false
	_sweep_queue = PackedStringArray()
	_sweep_index = 0

func trigger_wifi_subnet_scan() -> void:
	if not _discovery_active or not _probe_client_peer:
		return

	var net_info := get_wifi_network_info()
	var probe_bytes := JSON.stringify({"magic": PROBE_MAGIC}).to_utf8_buffer()

	# A) Envia probe imediato para Multicast + Broadcast Global + Broadcasts direcionados de cada sub-rede Wi-Fi
	_probe_client_peer.set_dest_address(MULTICAST_GROUP, PROBE_PORT)
	_probe_client_peer.put_packet(probe_bytes)
	_probe_client_peer.set_dest_address("255.255.255.255", PROBE_PORT)
	_probe_client_peer.put_packet(probe_bytes)
	for bcast in net_info["subnet_broadcasts"]:
		_probe_client_peer.set_dest_address(bcast, PROBE_PORT)
		_probe_client_peer.put_packet(probe_bytes)
	_probe_client_peer.set_dest_address("127.0.0.1", PROBE_PORT)
	_probe_client_peer.put_packet(probe_bytes)

	# B) Monta fila de varredura direta Unicast /24 na sub-rede Wi-Fi primária (contorna bloqueio de broadcast de roteadores!)
	var targets := PackedStringArray()
	var primary_pref: String = str(net_info.get("primary_prefix", ""))
	if not primary_pref.is_empty():
		var my_ip: String = str(net_info.get("primary_ip", ""))
		for host_num in range(1, 255):
			var ip_str := "%s%d" % [primary_pref, host_num]
			if ip_str != my_ip:
				targets.append(ip_str)
		wifi_scan_status_changed.emit(true, "Escaneando PCs na rede Wi-Fi (%s1-254)..." % primary_pref)
	else:
		wifi_scan_status_changed.emit(true, "Procurando salas na rede local...")

	_sweep_queue = targets
	_sweep_index = 0
	_sweep_running = not targets.is_empty()

func _step_wifi_subnet_sweep() -> void:
	if not _sweep_running or not _probe_client_peer:
		return
	var probe_bytes := JSON.stringify({"magic": PROBE_MAGIC}).to_utf8_buffer()
	var batch_end: int = mini(_sweep_index + 32, _sweep_queue.size())
	for i in range(_sweep_index, batch_end):
		_probe_client_peer.set_dest_address(_sweep_queue[i], PROBE_PORT)
		_probe_client_peer.put_packet(probe_bytes)
	_sweep_index = batch_end
	if _sweep_index >= _sweep_queue.size():
		_sweep_running = false
		var cnt := discovered_rooms.size()
		var msg := "Rede Wi-Fi escaneada • %d sala(s) encontrada(s)" % cnt if cnt > 0 else "Rede Wi-Fi escaneada • Nenhuma sala ativa ainda (atualizando automaticamente...)"
		wifi_scan_status_changed.emit(false, msg)

func get_discovered_rooms_list() -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	for k in discovered_rooms.keys():
		list.append(discovered_rooms[k])
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a.get("room_name", "")) < str(b.get("room_name", ""))
	)
	return list

func _make_room_announce_bytes() -> PackedByteArray:
	var host_name := local_player_name
	if players.has(1):
		host_name = str(players[1].get("name", local_player_name))
	var net_info := get_wifi_network_info()
	var payload := {
		"magic": BROADCAST_MAGIC,
		"room_name": room_name,
		"host_name": host_name,
		"host_ip": str(net_info["primary_ip"]),
		"track_name": selected_track_name,
		"port": active_port,
		"player_count": players.size(),
		"max_players": MAX_PLAYERS,
		"in_race": race_in_progress
	}
	return JSON.stringify(payload).to_utf8_buffer()

func _send_host_broadcast() -> void:
	if not is_lan_active or not is_host:
		return
	if _broadcast_peer == null:
		_broadcast_peer = PacketPeerUDP.new()
		_broadcast_peer.set_broadcast_enabled(true)

	var bytes := _make_room_announce_bytes()
	var net_info := get_wifi_network_info()

	# 1. Broadcast direcionado de TODAS as sub-redes Wi-Fi / LAN (resolve multi-NIC do Windows!)
	for bcast in net_info["subnet_broadcasts"]:
		_broadcast_peer.set_dest_address(bcast, DISCOVERY_PORT)
		_broadcast_peer.put_packet(bytes)

	# 2. Broadcast global + Multicast Wi-Fi + Localhost
	_broadcast_peer.set_dest_address("255.255.255.255", DISCOVERY_PORT)
	_broadcast_peer.put_packet(bytes)
	_broadcast_peer.set_dest_address(MULTICAST_GROUP, DISCOVERY_PORT)
	_broadcast_peer.put_packet(bytes)
	_broadcast_peer.set_dest_address("127.0.0.1", DISCOVERY_PORT)
	_broadcast_peer.put_packet(bytes)

func _poll_host_probes() -> void:
	if not is_lan_active or not is_host or not _host_probe_peer:
		return
	var reply_bytes := PackedByteArray()
	while _host_probe_peer.get_available_packet_count() > 0:
		var pkt := _host_probe_peer.get_packet()
		var sender_ip := _host_probe_peer.get_packet_ip()
		var sender_port := _host_probe_peer.get_packet_port()
		var parsed = JSON.parse_string(pkt.get_string_from_utf8())
		if parsed is Dictionary and str(parsed.get("magic", "")) == PROBE_MAGIC:
			if reply_bytes.is_empty():
				reply_bytes = _make_room_announce_bytes()
			# Responde diretamente via Unicast ao PC cliente no Wi-Fi!
			_host_probe_peer.set_dest_address(sender_ip, sender_port)
			_host_probe_peer.put_packet(reply_bytes)

func _ingest_discovery_socket(sock: PacketPeerUDP) -> bool:
	if sock == null:
		return false
	var changed := false
	while sock.get_available_packet_count() > 0:
		var pkt := sock.get_packet()
		var sender_ip := sock.get_packet_ip()
		var parsed = JSON.parse_string(pkt.get_string_from_utf8())
		if parsed is Dictionary and str(parsed.get("magic", "")) == BROADCAST_MAGIC:
			var port: int = int(parsed.get("port", DEFAULT_GAME_PORT))
			var target_ip: String = sender_ip
			if target_ip.is_empty() or target_ip == "0.0.0.0":
				target_ip = str(parsed.get("host_ip", "127.0.0.1"))
			# Evita duplicar a mesma sala sob 127.0.0.1 e IP Wi-Fi quando na mesma máquina
			var host_reported_ip: String = str(parsed.get("host_ip", ""))
			if target_ip == "127.0.0.1" and not host_reported_ip.is_empty() and discovered_rooms.has("%s:%d" % [host_reported_ip, port]):
				continue
			if target_ip != "127.0.0.1" and discovered_rooms.has("127.0.0.1:%d" % port):
				discovered_rooms.erase("127.0.0.1:%d" % port)
			var key := "%s:%d" % [target_ip, port]
			parsed["ip"] = target_ip
			parsed["last_seen"] = Time.get_ticks_msec() / 1000.0
			discovered_rooms[key] = parsed
			changed = true
	return changed

func _poll_discovery(delta: float) -> void:
	if not _discovery_active:
		return

	_step_wifi_subnet_sweep()

	var changed := false
	if _ingest_discovery_socket(_listen_peer):
		changed = true
	if _ingest_discovery_socket(_probe_client_peer):
		changed = true

	_cleanup_timer += delta
	if _cleanup_timer >= 1.2:
		_cleanup_timer = 0.0
		var now_s: float = Time.get_ticks_msec() / 1000.0
		var to_del: Array[String] = []
		for k in discovered_rooms.keys():
			if now_s - float(discovered_rooms[k].get("last_seen", 0.0)) > 6.5:
				to_del.append(k)
		for k in to_del:
			discovered_rooms.erase(k)
			changed = true

	# Re-varre silenciosamente o Wi-Fi a cada 4.5s para detectar novas salas rapidamente!
	_rescan_timer += delta
	if _rescan_timer >= 4.5 and not _sweep_running:
		_rescan_timer = 0.0
		trigger_wifi_subnet_scan()

	if changed:
		rooms_updated.emit(get_discovered_rooms_list())

func _process(delta: float) -> void:
	if is_lan_active and is_host:
		_poll_host_probes()
		_broadcast_timer += delta
		if _broadcast_timer >= 0.85:
			_broadcast_timer = 0.0
			_send_host_broadcast()

		if _waiting_for_race_loads:
			_load_wait_timer += delta
			if _loaded_peers.size() >= players.size() or _load_wait_timer >= 4.0:
				_waiting_for_race_loads = false
				_rpc_begin_synchronized_countdown.rpc()
	elif not is_lan_active:
		_poll_discovery(delta)

# ==============================================================================
# CRIAR SALA (HOST) / ENTRAR NA SALA (CLIENTE) / SAIR
# ==============================================================================
func host_room(p_room_name: String, p_player_name: String, port: int = DEFAULT_GAME_PORT) -> Error:
	leave_room(false)
	stop_discovery()

	var clean_room := p_room_name.strip_edges().substr(0, 24)
	room_name = clean_room if not clean_room.is_empty() else "SALA WI-FI"
	set_local_player_name(p_player_name)
	save_lan_profile()
	_ensure_default_track()

	var peer := ENetMultiplayerPeer.new()
	peer.set_bind_ip("*")
	var err := peer.create_server(port, MAX_PLAYERS - 1)
	if err != OK:
		connection_failed.emit("Não foi possível abrir a porta UDP %d (erro %d)." % [port, err])
		return err

	multiplayer.multiplayer_peer = peer
	active_port = port
	is_lan_active = true
	is_host = true
	race_in_progress = false
	players.clear()

	# Abre receptor de probes diretos dos PCs no Wi-Fi (porta 28962)
	_host_probe_peer = PacketPeerUDP.new()
	if _host_probe_peer.bind(PROBE_PORT) == OK:
		var net_info := get_wifi_network_info()
		for iname in net_info["iface_names"]:
			_host_probe_peer.join_multicast_group(MULTICAST_GROUP, iname)
	else:
		_host_probe_peer = null

	var cinfo := _get_local_car_info()
	players[1] = {
		"peer_id": 1,
		"name": local_player_name,
		"car_id": cinfo["car_id"],
		"car_name": cinfo["car_name"],
		"paint_color": cinfo["paint_color"],
		"ready": true,
		"slot": 0,
		"is_host": true
	}

	_broadcast_timer = 0.8
	lobby_state_changed.emit()
	connection_succeeded.emit()
	return OK

func join_room(ip: String, port: int = DEFAULT_GAME_PORT, p_player_name: String = "") -> Error:
	leave_room(false)
	stop_discovery()

	var clean_ip := ip.strip_edges()
	if clean_ip.is_empty():
		clean_ip = "127.0.0.1"
	if not p_player_name.is_empty():
		set_local_player_name(p_player_name)

	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(clean_ip, port)
	if err != OK:
		connection_failed.emit("Falha ao conectar em %s:%d (erro %d)." % [clean_ip, port, err])
		return err

	multiplayer.multiplayer_peer = peer
	active_port = port
	is_lan_active = true
	is_host = false
	race_in_progress = false
	players.clear()
	return OK

func leave_room(emit_disconnect_signal: bool = true) -> void:
	_close_host_udp_sockets()
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer.close()
		multiplayer.multiplayer_peer = null

	var was_active := is_lan_active
	is_lan_active = false
	is_host = false
	race_in_progress = false
	_waiting_for_race_loads = false
	_loaded_peers.clear()
	players.clear()
	lobby_state_changed.emit()
	if was_active and emit_disconnect_signal:
		disconnected_from_lan.emit("Você saiu da sala LAN.")

# ==============================================================================
# CALLBACKS ENET
# ==============================================================================
func _on_peer_connected(peer_id: int) -> void:
	if is_host:
		if players.size() >= MAX_PLAYERS or race_in_progress:
			if multiplayer.multiplayer_peer is ENetMultiplayerPeer:
				(multiplayer.multiplayer_peer as ENetMultiplayerPeer).disconnect_peer(peer_id)

func _on_peer_disconnected(peer_id: int) -> void:
	var departed_name := "PILOTO"
	if players.has(peer_id):
		departed_name = str(players[peer_id].get("name", "PILOTO"))
		players.erase(peer_id)
	_loaded_peers.erase(peer_id)
	if is_host:
		_reassign_slots()
		_broadcast_lobby_state()
	else:
		lobby_state_changed.emit()
	if race_in_progress:
		peer_left_race.emit(peer_id, departed_name)

func _on_connected_to_server() -> void:
	is_lan_active = true
	is_host = false
	sync_local_player_profile()
	connection_succeeded.emit()

func _on_connection_failed() -> void:
	leave_room(false)
	connection_failed.emit("Não foi possível conectar ao PC Host. Verifique se estão no mesmo Wi-Fi e se o Firewall permitiu o jogo.")

func _on_server_disconnected() -> void:
	leave_room(false)
	disconnected_from_lan.emit("O Host encerrou a sala Wi-Fi.")

# ==============================================================================
# SINCRONIZAÇÃO DE LOBBY (CARRO, COR, PRONTO, PISTA, BOTS)
# ==============================================================================
func sync_local_player_profile() -> void:
	if not is_lan_active:
		return
	var cinfo := _get_local_car_info()
	if is_host:
		if players.has(1):
			players[1]["name"] = local_player_name
			players[1]["car_id"] = cinfo["car_id"]
			players[1]["car_name"] = cinfo["car_name"]
			players[1]["paint_color"] = cinfo["paint_color"]
		_broadcast_lobby_state()
	else:
		_rpc_register_or_update_player.rpc_id(1, local_player_name, cinfo["car_id"], cinfo["car_name"], cinfo["paint_color"])

func toggle_local_ready() -> void:
	if not is_lan_active or is_host:
		return
	var my_id := get_my_peer_id()
	var next_ready := true
	if players.has(my_id):
		next_ready = not bool(players[my_id].get("ready", false))
	_rpc_set_player_ready.rpc_id(1, next_ready)

func host_set_track(track_path: String, track_name: String) -> void:
	if not is_lan_active or not is_host:
		return
	selected_track_path = track_path
	selected_track_name = track_name
	_broadcast_lobby_state()

func host_set_lobby_bots(count: int) -> void:
	if not is_lan_active or not is_host:
		return
	lobby_bot_count = clampi(count, 0, MAX_PLAYERS - 1)
	_broadcast_lobby_state()

func host_start_race() -> void:
	if not is_lan_active or not is_host:
		return
	_ensure_default_track()
	if selected_track_path.is_empty():
		return
	_reassign_slots()
	race_in_progress = true
	_loaded_peers.clear()
	_load_wait_timer = 0.0
	_waiting_for_race_loads = true

	var max_bots: int = maxi(MAX_PLAYERS - players.size(), 0)
	var eff_bots: int = clampi(lobby_bot_count, 0, max_bots)
	_rpc_start_race.rpc(selected_track_path, selected_track_name, players, eff_bots)

func notify_race_scene_loaded() -> void:
	if not is_lan_active:
		return
	if is_host:
		_loaded_peers[1] = true
		if _loaded_peers.size() >= players.size():
			_waiting_for_race_loads = false
			_rpc_begin_synchronized_countdown.rpc()
	else:
		_rpc_client_race_loaded.rpc_id(1)

func notify_returned_to_lobby() -> void:
	if is_host:
		race_in_progress = false
		_waiting_for_race_loads = false
		_loaded_peers.clear()
		for pid in players.keys():
			if pid != 1:
				players[pid]["ready"] = false
		_broadcast_lobby_state()
	else:
		race_in_progress = false
		lobby_state_changed.emit()

func _reassign_slots() -> void:
	var pids: Array = players.keys()
	pids.sort()
	for i in range(pids.size()):
		players[pids[i]]["slot"] = i

func _broadcast_lobby_state() -> void:
	if not is_host or not is_lan_active:
		return
	_rpc_sync_lobby_state.rpc(players, room_name, selected_track_path, selected_track_name, lobby_bot_count)

@rpc("any_peer", "reliable")
func _rpc_register_or_update_player(p_name: String, car_id: String, car_name: String, paint_col: Color) -> void:
	if not is_host:
		return
	var sender_id := multiplayer.get_remote_sender_id()
	if sender_id <= 0:
		return
	if not players.has(sender_id) and players.size() >= MAX_PLAYERS:
		return
	var prev_ready: bool = bool(players[sender_id].get("ready", false)) if players.has(sender_id) else false
	players[sender_id] = {
		"peer_id": sender_id,
		"name": p_name.strip_edges().substr(0, 18),
		"car_id": car_id,
		"car_name": car_name,
		"paint_color": paint_col,
		"ready": prev_ready,
		"slot": players.size(),
		"is_host": false
	}
	_reassign_slots()
	_broadcast_lobby_state()

@rpc("any_peer", "reliable")
func _rpc_set_player_ready(is_ready: bool) -> void:
	if not is_host:
		return
	var sender_id := multiplayer.get_remote_sender_id()
	if players.has(sender_id):
		players[sender_id]["ready"] = is_ready
		_broadcast_lobby_state()

@rpc("authority", "call_local", "reliable")
func _rpc_sync_lobby_state(p_players: Dictionary, p_room_name: String, p_track_path: String, p_track_name: String, p_bots: int) -> void:
	players = p_players
	room_name = p_room_name
	selected_track_path = p_track_path
	selected_track_name = p_track_name
	lobby_bot_count = p_bots
	lobby_state_changed.emit()

@rpc("authority", "call_local", "reliable")
func _rpc_start_race(track_path: String, track_name: String, p_players: Dictionary, p_bots: int) -> void:
	players = p_players
	selected_track_path = track_path
	selected_track_name = track_name
	lobby_bot_count = p_bots
	race_in_progress = true
	race_starting.emit(track_path)
	get_tree().change_scene_to_file(track_path)

@rpc("any_peer", "reliable")
func _rpc_client_race_loaded() -> void:
	if not is_host:
		return
	var sender_id := multiplayer.get_remote_sender_id()
	if sender_id > 0:
		_loaded_peers[sender_id] = true

@rpc("authority", "call_local", "reliable")
func _rpc_begin_synchronized_countdown() -> void:
	all_peers_loaded_race.emit()

# ==============================================================================
# SINCRONIZAÇÃO DE CORRIDA EM TEMPO REAL (25 Hz CARROS + PROGRESSO/VOLTAS)
# ==============================================================================
func send_local_car_state(
	pos: Vector3,
	rot_q: Quaternion,
	vel: Vector3,
	steer: float,
	rpm: float,
	speed_kmh: float,
	drift_deg: float,
	is_drifting: bool,
	rear_slip: float
) -> void:
	if not is_lan_active or multiplayer.multiplayer_peer == null:
		return
	if is_host:
		_rpc_receive_car_state.rpc(1, pos, rot_q, vel, steer, rpm, speed_kmh, drift_deg, is_drifting, rear_slip)
	else:
		_rpc_client_car_state.rpc_id(1, pos, rot_q, vel, steer, rpm, speed_kmh, drift_deg, is_drifting, rear_slip)

func host_send_bot_car_state(
	bot_net_id: int,
	pos: Vector3,
	rot_q: Quaternion,
	vel: Vector3,
	steer: float,
	rpm: float,
	speed_kmh: float,
	drift_deg: float,
	is_drifting: bool,
	rear_slip: float
) -> void:
	if not is_lan_active or not is_host or multiplayer.multiplayer_peer == null:
		return
	_rpc_receive_car_state.rpc(bot_net_id, pos, rot_q, vel, steer, rpm, speed_kmh, drift_deg, is_drifting, rear_slip)

@rpc("any_peer", "unreliable_ordered")
func _rpc_client_car_state(
	pos: Vector3,
	rot_q: Quaternion,
	vel: Vector3,
	steer: float,
	rpm: float,
	speed_kmh: float,
	drift_deg: float,
	is_drifting: bool,
	rear_slip: float
) -> void:
	if not is_host:
		return
	var sender_id := multiplayer.get_remote_sender_id()
	if sender_id <= 0:
		return
	var st := {
		"pos": pos, "rot": rot_q, "vel": vel, "steer": steer,
		"rpm": rpm, "speed_kmh": speed_kmh, "drift_deg": drift_deg,
		"is_drifting": is_drifting, "rear_slip": rear_slip
	}
	remote_car_state_received.emit(sender_id, st)
	_rpc_receive_car_state.rpc(sender_id, pos, rot_q, vel, steer, rpm, speed_kmh, drift_deg, is_drifting, rear_slip)

@rpc("authority", "unreliable_ordered")
func _rpc_receive_car_state(
	net_id: int,
	pos: Vector3,
	rot_q: Quaternion,
	vel: Vector3,
	steer: float,
	rpm: float,
	speed_kmh: float,
	drift_deg: float,
	is_drifting: bool,
	rear_slip: float
) -> void:
	if net_id == get_my_peer_id():
		return
	var st := {
		"pos": pos, "rot": rot_q, "vel": vel, "steer": steer,
		"rpm": rpm, "speed_kmh": speed_kmh, "drift_deg": drift_deg,
		"is_drifting": is_drifting, "rear_slip": rear_slip
	}
	remote_car_state_received.emit(net_id, st)

func send_local_race_progress(
	lap: int,
	race_dist: float,
	best_lap: float,
	total_time: float,
	finished: bool,
	finish_time: float
) -> void:
	if not is_lan_active or multiplayer.multiplayer_peer == null:
		return
	if is_host:
		_rpc_receive_race_progress.rpc(1, lap, race_dist, best_lap, total_time, finished, finish_time)
	else:
		_rpc_client_race_progress.rpc_id(1, lap, race_dist, best_lap, total_time, finished, finish_time)

func host_send_bot_race_progress(
	bot_net_id: int,
	lap: int,
	race_dist: float,
	best_lap: float,
	total_time: float,
	finished: bool,
	finish_time: float
) -> void:
	if not is_lan_active or not is_host or multiplayer.multiplayer_peer == null:
		return
	_rpc_receive_race_progress.rpc(bot_net_id, lap, race_dist, best_lap, total_time, finished, finish_time)

@rpc("any_peer", "reliable")
func _rpc_client_race_progress(
	lap: int,
	race_dist: float,
	best_lap: float,
	total_time: float,
	finished: bool,
	finish_time: float
) -> void:
	if not is_host:
		return
	var sender_id := multiplayer.get_remote_sender_id()
	if sender_id <= 0:
		return
	var prog := {
		"lap": lap, "race_distance": race_dist, "best_lap": best_lap,
		"total_time": total_time, "finished": finished, "finish_time": finish_time
	}
	remote_racer_progress_received.emit(sender_id, prog)
	_rpc_receive_race_progress.rpc(sender_id, lap, race_dist, best_lap, total_time, finished, finish_time)

@rpc("authority", "reliable")
func _rpc_receive_race_progress(
	net_id: int,
	lap: int,
	race_dist: float,
	best_lap: float,
	total_time: float,
	finished: bool,
	finish_time: float
) -> void:
	if net_id == get_my_peer_id():
		return
	var prog := {
		"lap": lap, "race_distance": race_dist, "best_lap": best_lap,
		"total_time": total_time, "finished": finished, "finish_time": finish_time
	}
	remote_racer_progress_received.emit(net_id, prog)
