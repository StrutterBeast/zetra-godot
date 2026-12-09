extends Node
## DropCraft runtime (written by DropCraft, installed as the autoload "DropCraft").
## Runs the node graph you built: a trigger (chat command, bits, channel point redeem, hotkey, raid or manual)
## goes through optional logic (cooldown, chance, scale by bits) to a drop effect that lets items fall on your avatar.
##
## In your game:
##     DropCraft.bind_target($Avatar/Head)     # where items land (a Control, Node2D or Node3D). Optional.
##     DropCraft.fire("manual", "anvil")        # run a trigger yourself
## From other tools (Streamer.bot, a Stream Deck, a browser...): open
##     http://127.0.0.1:PORT/fire?kind=redeem&value=Anvil&amount=1&user=Name
## Twitch chat commands and bits are read from the channel named in DropCraft (read only, no login needed).
## Channel point redeems: have Streamer.bot (or any redeem tool) call the address above, or use kind=redeem.
## If the VTuberTracker autoload exists, every hit also bonks the head (extra_euler).
## Signals: fired(kind, value), dropped(item_id, count), hit(item_id).

signal fired(kind: String, value: String)
signal dropped(item_id: String, count: int)
signal hit(item_id: String)

const GRAPH_PATH := "res://dropcraft/graph.json"
const STAGE_PATH := "res://dropcraft/drop_stage.gd"

var data: Dictionary = {}
var stage
var running := false

var _layer: CanvasLayer
var _nodes: Dictionary = {}
var _out: Dictionary = {}
var _cool: Dictionary = {}
var _http: TCPServer
var _clients: Array = []
var _irc: WebSocketPeer
var _irc_state := -1
var _irc_retry := 0
var _channel := ""
var _target: Node
var _wobble := Vector3.ZERO


func _ready() -> void:
	if not FileAccess.file_exists(GRAPH_PATH):
		return
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(GRAPH_PATH))
	if not (parsed is Dictionary):
		return
	data = parsed
	for n in (data.get("nodes", []) as Array):
		_nodes[String(n["id"])] = n
	for l in (data.get("links", []) as Array):
		var from := String(l["from"])
		if not _out.has(from):
			_out[from] = []
		(_out[from] as Array).append(String(l["to"]))
	if ResourceLoader.exists(STAGE_PATH):
		_layer = CanvasLayer.new()
		_layer.layer = 60
		add_child(_layer)
		stage = load(STAGE_PATH).new()
		stage.items = data.get("items", {})
		stage.hit.connect(_on_hit)
		_layer.add_child(stage)
	if bool(data.get("auto_start", true)):
		start()


## Starts the local address and (when a channel is set) the Twitch chat reader.
func start() -> void:
	stop()
	var port := int(data.get("port", 8750))
	_http = TCPServer.new()
	if _http.listen(port, "127.0.0.1") != OK:
		push_warning("DropCraft: could not listen on port %d (already in use?)" % port)
		_http = null
	_channel = String(data.get("twitch_channel", "")).strip_edges().trim_prefix("#").to_lower()
	if _channel != "":
		_connect_irc()
	running = true


func stop() -> void:
	if _http != null:
		_http.stop()
		_http = null
	for c in _clients:
		(c["peer"] as StreamPeerTCP).disconnect_from_host()
	_clients.clear()
	if _irc != null:
		_irc.close()
		_irc = null
	running = false


func bind_target(node: Node) -> void:
	_target = node


func _exit_tree() -> void:
	stop()


# --- firing and the graph ---------------------------------------------------------------------------

func fire(kind: String, value: String = "", amount: int = 1, user: String = "") -> void:
	fired.emit(kind, value)
	for id in _nodes:
		var n: Dictionary = _nodes[id]
		if String(n["type"]) == "trigger" and _matches(n["params"], kind, value, amount):
			_run_from(String(id), {"count": 1, "amount": amount, "user": user})


func _matches(p: Dictionary, kind: String, value: String, amount: int) -> bool:
	if String(p.get("kind", "")) != kind:
		return false
	var want := String(p.get("value", "")).strip_edges().to_lower()
	match kind:
		"bits":
			return amount >= maxi(int(want if want.is_valid_int() else "1"), 1)
		"raid":
			return true
		"redeem":
			return want == "" or want == value.strip_edges().to_lower()
	return want == value.strip_edges().to_lower()


func _run_from(id: String, ctx: Dictionary) -> void:
	for next_id in (_out.get(id, []) as Array):
		var n: Dictionary = _nodes.get(String(next_id), {})
		if n.is_empty():
			continue
		var p: Dictionary = n["params"]
		var c := ctx.duplicate()
		match String(n["type"]):
			"cooldown":
				var now := Time.get_ticks_msec()
				if now < int(_cool.get(String(next_id), 0)):
					continue
				_cool[String(next_id)] = now + int(float(p.get("seconds", 5)) * 1000.0)
			"chance":
				if randf() * 100.0 >= float(p.get("percent", 100)):
					continue
			"scale":
				var per := maxi(int(p.get("bits_per_item", 100)), 1)
				c["count"] = clampi(int(c["amount"]) / per, 1, maxi(int(p.get("max_items", 10)), 1))
			"drop":
				_do_drop(p, c)
				continue
		_run_from(String(next_id), c)


func _do_drop(p: Dictionary, ctx: Dictionary) -> void:
	if stage == null:
		return
	var item := String(p.get("item", ""))
	var count := maxi(int(p.get("count", 1)), 1) * int(ctx["count"])
	stage.drop(item, count, float(p.get("spread", 40)), float(p.get("speed", 500)), float(p.get("height", 100)))
	dropped.emit(item, count)
	var snd := String(p.get("sound", ""))
	if snd != "" and ResourceLoader.exists(snd):
		var player := AudioStreamPlayer.new()
		player.stream = load(snd) as AudioStream
		add_child(player)
		player.finished.connect(player.queue_free)
		player.play()


func _on_hit(item_id: String, strength: float) -> void:
	hit.emit(item_id)
	_wobble += Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * 12.0 * strength


# --- every frame -------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	_update_target()
	_wobble = _wobble.lerp(Vector3.ZERO, clampf(delta * 6.0, 0.0, 1.0))
	var tracker := get_node_or_null("/root/VTuberTracker")
	if tracker != null:
		tracker.set("extra_euler", _wobble)
	_poll_http()
	_poll_irc()


func _update_target() -> void:
	if stage == null or _target == null or not is_instance_valid(_target):
		return
	if _target is Control:
		stage.target = (_target as Control).global_position + (_target as Control).size * 0.5
	elif _target is CanvasItem:
		stage.target = (_target as CanvasItem).get_global_transform_with_canvas().origin
	elif _target is Node3D:
		var cam := get_viewport().get_camera_3d()
		if cam != null:
			stage.target = cam.unproject_position((_target as Node3D).global_position)


# --- local address (Streamer.bot and friends) --------------------------------------------------------

func _poll_http() -> void:
	if _http == null:
		return
	while _http.is_connection_available():
		_clients.append({"peer": _http.take_connection(), "buf": ""})
	var alive: Array = []
	for c in _clients:
		var peer: StreamPeerTCP = c["peer"]
		peer.poll()
		if peer.get_status() != StreamPeerTCP.STATUS_CONNECTED:
			continue
		var n := peer.get_available_bytes()
		if n > 0:
			c["buf"] = String(c["buf"]) + peer.get_utf8_string(n)
		var buf := String(c["buf"])
		if buf.contains("\r\n") or buf.length() > 4096:
			_answer(peer, buf.get_slice("\r\n", 0))
			peer.disconnect_from_host()
			continue
		alive.append(c)
	_clients = alive


func _answer(peer: StreamPeerTCP, request_line: String) -> void:
	var parts := request_line.split(" ")
	var ok := false
	if parts.size() >= 2:
		var url := parts[1]
		var path := url.get_slice("?", 0)
		if path == "/fire":
			var q := {}
			if url.contains("?"):
				for kv in url.get_slice("?", 1).split("&"):
					q[kv.get_slice("=", 0).uri_decode()] = kv.get_slice("=", 1).uri_decode().replace("+", " ")
			fire(String(q.get("kind", "manual")), String(q.get("value", "")), int(String(q.get("amount", "1"))), String(q.get("user", "")))
			ok = true
	var body := "ok" if ok else "not found"
	peer.put_data(("HTTP/1.1 %s\r\nContent-Length: %d\r\nConnection: close\r\n\r\n%s" % ["200 OK" if ok else "404 Not Found", body.length(), body]).to_utf8_buffer())


# --- Twitch chat (read only) ------------------------------------------------------------------------

func _connect_irc() -> void:
	_irc = WebSocketPeer.new()
	_irc_state = -1
	if _irc.connect_to_url("wss://irc-ws.chat.twitch.tv:443") != OK:
		_irc = null
		_irc_retry = Time.get_ticks_msec() + 10000


func _poll_irc() -> void:
	if _irc == null:
		if _channel != "" and running and Time.get_ticks_msec() > _irc_retry and _irc_retry > 0:
			_irc_retry = 0
			_connect_irc()
		return
	_irc.poll()
	var st := _irc.get_ready_state()
	if st == WebSocketPeer.STATE_OPEN:
		if _irc_state != st:
			_irc.send_text("CAP REQ :twitch.tv/tags twitch.tv/commands")
			_irc.send_text("PASS SCHMOOPIIE")
			_irc.send_text("NICK justinfan%d" % (10000 + randi() % 80000))
			_irc.send_text("JOIN #%s" % _channel)
		while _irc.get_available_packet_count() > 0:
			for line in _irc.get_packet().get_string_from_utf8().split("\r\n"):
				_irc_line(line)
	elif st == WebSocketPeer.STATE_CLOSED:
		_irc = null
		_irc_retry = Time.get_ticks_msec() + 5000
	_irc_state = st


func _irc_line(line: String) -> void:
	if line.begins_with("PING"):
		_irc.send_text("PONG :tmi.twitch.tv")
		return
	var at := line.find("PRIVMSG")
	if at < 0:
		return
	var tags := {}
	if line.begins_with("@"):
		for kv in line.get_slice(" ", 0).substr(1).split(";"):
			tags[kv.get_slice("=", 0)] = kv.get_slice("=", 1)
	var msg := line.substr(at).get_slice(" :", 1).strip_edges()
	var user := String(tags.get("display-name", ""))
	if tags.has("bits") and int(String(tags["bits"])) > 0:
		fire("bits", msg, int(String(tags["bits"])), user)
	elif tags.has("custom-reward-id"):
		fire("redeem", String(tags["custom-reward-id"]), 1, user)
	elif msg.begins_with("!"):
		fire("command", msg.get_slice(" ", 0).to_lower(), 1, user)


func _input(event: InputEvent) -> void:
	if event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo:
		fire("hotkey", OS.get_keycode_string((event as InputEventKey).keycode))
