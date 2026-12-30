extends Node
## Autoload "Net": connects players through the room server.
##
## The host's machine runs the whole fight. Guests send their input and draw what the
## host reports. Everything can travel through the room server. In a browser, the fast
## messages (inputs and positions) switch to a direct WebRTC link when one opens, which
## is quicker and saves the server's free quota.

signal room_ready ## Hosting worked, or the host let us in.
signal lobby_changed
signal closed(reason: String) ## The connection ended. Empty if we chose to leave.
signal message(from: int, kind: String, data: Variant)
signal guest_left(id: int)

enum Mode { OFFLINE, HOST, GUEST }

## Bump this when old and new versions of the game can no longer play together.
const VERSION := 1
const HOST_ID := 0
const EVERYONE := 255
const MAX_PLAYERS := 6
const REASONS := {
	"no_room": "No game with that code. Check it with the host.",
	"full": "That game is full.",
	"host_left": "The host left the game.",
	"version": "You and the host have different versions of the game. Reload or update it.",
	"lost": "Lost the connection.",
	"unreachable": "Could not reach the online server. Try again in a minute.",
}

var mode := Mode.OFFLINE
var my_id := 0
var code := ""
var my_name := "Player"
var players := {} ## id -> name. The host keeps it and sends it to guests.

var _socket: WebSocketPeer
var _was_open := false
var _open_time := 0.0
var _ping := 0.0
var _links := {} # id -> {"pc": WebRTCPeerConnection, "channel": WebRTCDataChannel}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


## Set the address in Project Settings > poop_babies/online/server_url.
func server_url() -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--server="):
			return arg.trim_prefix("--server=")
	if OS.has_feature("web") and str(JavaScriptBridge.eval("location.hostname")) == "localhost":
		var test = JavaScriptBridge.eval("new URLSearchParams(location.search).get('server') || ''")
		if str(test) != "":
			return str(test)
	return str(ProjectSettings.get_setting("poop_babies/online/server_url", "")).strip_edges().trim_suffix("/")


## A room code from an invite link such as https://example.com/?room=BKGJN
func invited_code() -> String:
	if not OS.has_feature("web"):
		return ""
	return clean_code(str(JavaScriptBridge.eval("new URLSearchParams(location.search).get('room') || ''")))


func invite_text() -> String:
	if OS.has_feature("web"):
		return str(JavaScriptBridge.eval("location.origin + location.pathname")) + "?room=" + code
	return code


static func clean_code(text: String) -> String:
	var out := ""
	for c in text.to_upper():
		if c >= "A" and c <= "Z":
			out += c
	return out.left(5)


static func clean_name(text: String) -> String:
	var out := ""
	for c in text:
		if c.unicode_at(0) >= 32:
			out += c
	out = out.strip_edges().left(14)
	return out if out != "" else "Player"


func is_online() -> bool:
	return mode != Mode.OFFLINE


func host(player_name: String) -> void:
	_connect(Mode.HOST, "/host", player_name)


func join(room: String, player_name: String) -> void:
	_connect(Mode.GUEST, "/join/" + clean_code(room), player_name)


func _connect(as_mode: Mode, path: String, player_name: String) -> void:
	leave()
	mode = as_mode
	my_name = clean_name(player_name)
	_socket = WebSocketPeer.new()
	_socket.inbound_buffer_size = 1 << 18
	_socket.outbound_buffer_size = 1 << 18
	_was_open = false
	_open_time = 0.0
	if _socket.connect_to_url(server_url() + path) != OK:
		_end("unreachable")


func leave() -> void:
	if mode != Mode.OFFLINE:
		_end("")


func _end(reason: String) -> void:
	if mode == Mode.OFFLINE:
		return
	mode = Mode.OFFLINE
	for id in _links.keys():
		_drop_link(id)
	if _socket:
		_socket.close()
	_socket = null
	players.clear()
	code = ""
	my_id = 0
	closed.emit(REASONS.get(reason, reason))


# --- Sending ---------------------------------------------------------------

## Arrives, and in order. Use it for anything that matters: rounds, events, the lobby.
func send(to: int, kind: String, data: Variant) -> void:
	_relay(to, var_to_bytes([kind, data]))


## Quick and allowed to go missing, because a newer one follows right behind.
func send_fast(to: int, kind: String, data: Variant) -> void:
	var bytes := var_to_bytes([kind, data])
	if to != EVERYONE:
		if not _direct(to, bytes):
			_relay(to, bytes)
		return
	var rest := []
	for id in players:
		if id != my_id and not _direct(id, bytes):
			rest.append(id)
	if rest.size() == players.size() - 1 and not rest.is_empty():
		_relay(EVERYONE, bytes)
	else:
		for id in rest:
			_relay(id, bytes)


func _direct(to: int, bytes: PackedByteArray) -> bool:
	var channel: WebRTCDataChannel = _links.get(to, {}).get("channel")
	if channel == null or channel.get_ready_state() != WebRTCDataChannel.STATE_OPEN:
		return false
	if channel.get_buffered_amount() > 60000:
		return true # the link is choking: skip this one rather than fall behind
	return channel.put_packet(bytes) == OK


func _relay(to: int, bytes: PackedByteArray) -> void:
	if _socket and _socket.get_ready_state() == WebSocketPeer.STATE_OPEN:
		var frame := PackedByteArray([to])
		frame.append_array(bytes)
		_socket.send(frame)


func is_direct(id: int) -> bool:
	var channel: WebRTCDataChannel = _links.get(id, {}).get("channel")
	return channel != null and channel.get_ready_state() == WebRTCDataChannel.STATE_OPEN


# --- Receiving -------------------------------------------------------------

func _process(dt: float) -> void:
	if _socket == null:
		return
	_socket.poll()
	var state := _socket.get_ready_state()
	if state == WebSocketPeer.STATE_CONNECTING:
		_open_time += dt
		if _open_time > 12.0:
			_end("unreachable")
		return
	if state == WebSocketPeer.STATE_OPEN:
		_was_open = true
		_ping -= dt
		if _ping <= 0.0:
			_ping = 20.0
			_socket.send_text("ping")
	while _socket and _socket.get_available_packet_count() > 0:
		var packet := _socket.get_packet()
		if _socket.was_string_packet():
			_from_server(packet.get_string_from_utf8())
		elif packet.size() > 1:
			_deliver(packet[0], packet.slice(1))
	if _socket and state == WebSocketPeer.STATE_CLOSED:
		var why := _socket.get_close_reason()
		_end(why if REASONS.has(why) else ("lost" if _was_open else "unreachable"))
		return
	for id in _links.keys():
		_poll_link(id)


func _from_server(text: String) -> void:
	if text == "pong":
		return
	var msg = JSON.parse_string(text)
	if not msg is Dictionary:
		return
	match msg.get("t"):
		"welcome":
			my_id = int(msg.id)
			code = str(msg.code)
			print("Room %s, player %d" % [code, my_id])
			if mode == Mode.HOST:
				players = {HOST_ID: my_name}
				room_ready.emit()
				lobby_changed.emit()
			else:
				send(HOST_ID, "hello", {"name": my_name, "version": VERSION})
		"leave":
			_forget(int(msg.id))
		"error":
			_end(str(msg.why))


func _forget(id: int) -> void:
	_drop_link(id)
	if players.erase(id):
		guest_left.emit(id)
		_share_lobby()


func _deliver(from: int, bytes: PackedByteArray) -> void:
	# bytes_to_var never creates objects, so a stranger cannot smuggle in code.
	var msg = bytes_to_var(bytes)
	if not msg is Array or msg.size() != 2 or not msg[0] is String:
		return
	var data = msg[1]
	if mode == Mode.HOST:
		if msg[0] == "hello" and data is Dictionary and not players.has(from):
			if data.get("version") != VERSION:
				send(from, "refused", "version")
				return
			players[from] = clean_name(str(data.get("name", "")))
			_share_lobby()
			_open_link(from, true)
			message.emit(from, "joined", null)
			return
		if not players.has(from):
			return
	elif from != HOST_ID:
		return
	match msg[0]:
		"rtc": _signal_link(from, data)
		"refused":
			if mode == Mode.GUEST:
				_end(str(data))
		"lobby":
			if mode == Mode.GUEST and data is Dictionary:
				var first := players.is_empty()
				players = data
				if first:
					room_ready.emit()
				lobby_changed.emit()
		_: message.emit(from, msg[0], data)


func _share_lobby() -> void:
	send(EVERYONE, "lobby", players)
	lobby_changed.emit()


# --- Direct links (WebRTC) -------------------------------------------------
# Browsers have WebRTC built in. Desktop builds would need the webrtc-native plugin;
# without it they simply stay on the room server.

func _can_link() -> bool:
	return OS.has_feature("web") or ClassDB.class_exists("WebRTCLibPeerConnection")


func _open_link(id: int, caller: bool) -> void:
	if not _can_link():
		return
	var pc := WebRTCPeerConnection.new()
	if pc.initialize({"iceServers": [{"urls": ["stun:stun.l.google.com:19302"]}]}) != OK:
		return
	var channel := pc.create_data_channel("fast",
			{"negotiated": true, "id": 1, "ordered": false, "maxRetransmits": 0})
	if channel == null:
		return
	_links[id] = {"pc": pc, "channel": channel}
	pc.session_description_created.connect(func(type: String, sdp: String):
		pc.set_local_description(type, sdp)
		send(id, "rtc", {"type": type, "sdp": sdp}))
	pc.ice_candidate_created.connect(func(media: String, index: int, candidate: String):
		send(id, "rtc", {"media": media, "index": index, "candidate": candidate}))
	if caller:
		pc.create_offer()


func _signal_link(from: int, data: Variant) -> void:
	if not data is Dictionary:
		return
	if data.get("type") == "offer" and mode == Mode.GUEST and not _links.has(from):
		_open_link(from, false)
	if not _links.has(from):
		return
	var pc: WebRTCPeerConnection = _links[from].pc
	if data.has("sdp"):
		pc.set_remote_description(str(data.get("type")), str(data.sdp))
	elif data.has("candidate"):
		pc.add_ice_candidate(str(data.get("media")), int(data.get("index", 0)), str(data.candidate))


func _poll_link(id: int) -> void:
	var link: Dictionary = _links[id]
	link.pc.poll()
	if not link.has("said") and is_direct(id):
		link["said"] = true
		print("Direct link open with player %d" % id)
	if link.pc.get_connection_state() in [WebRTCPeerConnection.STATE_FAILED, WebRTCPeerConnection.STATE_CLOSED]:
		_drop_link(id)
		return
	while _links.has(id) and link.channel.get_available_packet_count() > 0:
		_deliver(id, link.channel.get_packet())


func _drop_link(id: int) -> void:
	if _links.has(id):
		_links[id].channel.close()
		_links[id].pc.close()
		_links.erase(id)
