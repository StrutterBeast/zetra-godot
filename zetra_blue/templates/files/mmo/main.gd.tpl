extends Node2D
## {{TITLE}}: an online multiplayer world starter made with Zetra Templates (Godot's ENet networking).
##
## One program is the SERVER: it owns every position, monster, hit point and level. Everyone else is a
## CLIENT that only sends what the player wants (a move direction, "attack", a chat line) and draws what
## the server says. That is what keeps a game fair: clients cannot just tell the server "I am at the
## treasure".
##
## Ways to run it
##   Host  : play and serve at once (the lobby's Host button)
##   Join  : connect to a host or server (the lobby's Join button; address like 127.0.0.1 or 1.2.3.4:7777)
##   Server: no window, no player:  godot --headless --path <project> res://templates/mmo/main.tscn -- --server
##           (add --port=7777 to change the port)
##
## Controls: WASD / arrows move, Space or left click attack, Q fireball, E heal, 1 use potion, Enter chat.
##
## v2.35 additions: accounts (name + password, first login creates the account), saving (accounts.json on
## the server, autosaved), four zones with tougher monsters, loot (gold and potions), two skills, and
## interest management (each player is only sent what is near them).
## NOTE: ENet traffic is not encrypted, so passwords travel readable. Fine for friends on a LAN; before a
## public launch add DTLS (ENetConnection.dtls_server_setup) or put the server behind a secure tunnel.

const GAME_TITLE := "{{TITLE}}"
const PORT := {{PORT}}
const MAX_PLAYERS := {{MAX_PLAYERS}}
const WORLD := float({{WORLD_SIZE}})
const MOB_COUNT := {{MOBS}}
const SPEED := {{SPEED}}
const MOB_SPEED := 70.0
const SEND_RATE := 0.05             # server sends the world 20 times a second
const SAVE_PATH := "user://mmo_accounts.json"
const SAVE_EVERY := 30.0
const INTEREST := 900.0             # a player is sent only what is within this distance
const ZONE_NAMES := ["Meadow", "Forest", "Ruins", "Peak"]
const ZONE_POWER := [1.0, 1.7, 2.6, 4.0]
const ZONE_COLOURS := [Color("27402c"), Color("1f3a2a"), Color("3a3a30"), Color("33384a")]
const FIREBALL_CD := 4.0
const HEAL_CD := 8.0

# --- server state (only used on the server) ---
var players := {}                   # peer id -> Dictionary
var mobs: Array = []                # Array of Dictionary
var send_timer := 0.0
var save_timer := 0.0
var accounts := {}                  # lower-case name -> {salt, hash, level, xp, max_hp, gold, potions}
var fx: Array = []                  # {pos, r, until} short-lived skill rings

# --- what every client draws ---
var snap_p := {}                    # id -> [pos, hp, max_hp, level, name, color_html, dead]
var snap_m := {}                    # mob index -> [pos, hp, max, dead, zone]
var snap_fx: Array = []             # [[pos, r, age], ...]
var me_info := {}                   # {gold, potions, xp, xp_next, q_cd, e_cd, zone}
var view := {}                      # smoothed positions, id -> Vector2
var mob_view := {}

var in_game := false
var dedicated := false
var last_dir := Vector2.ZERO
var resend := 0.0

var cam: Camera2D
var lobby: Control
var name_in: LineEdit
var addr_in: LineEdit
var pass_in: LineEdit
var status: Label
var hud: Label
var chat_log: RichTextLabel
var chat_in: LineEdit


func _ready() -> void:
	randomize()
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_on_connect_failed)
	multiplayer.server_disconnected.connect(_on_server_lost)
	cam = Camera2D.new()
	add_child(cam)
	cam.make_current()
	cam.position = Vector2(WORLD, WORLD) / 2.0
	_build_ui()
	var port := PORT
	var want_server := false
	for a in OS.get_cmdline_user_args():
		if a == "--server":
			want_server = true
		elif a.begins_with("--port="):
			port = int(a.substr(7))
	if want_server:
		_start_server(true, port)


# --- starting and stopping --------------------------------------------------------------------------

func _start_server(as_dedicated: bool, port: int) -> void:
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(port, MAX_PLAYERS)
	if err != OK:
		_set_status("Could not start the server on port %d (error %d). Is it already running?" % [port, err])
		return
	multiplayer.multiplayer_peer = peer
	dedicated = as_dedicated
	_load_accounts()
	_spawn_mobs()
	if not dedicated:
		var res := _login(1, name_in.text, pass_in.text)
		if res != "":
			multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
			mobs.clear()
			_set_status(res)
			return
	print("[server] listening on port %d, %d monsters" % [port, mobs.size()])
	_enter_game()


func _join() -> void:
	var address := addr_in.text.strip_edges()
	var port := PORT
	if address.contains(":"):
		port = int(address.get_slice(":", 1))
		address = address.get_slice(":", 0)
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(address, port)
	if err != OK:
		_set_status("Could not connect (error %d)." % err)
		return
	multiplayer.multiplayer_peer = peer
	_set_status("Connecting to %s:%d ..." % [address, port])


func _on_connected() -> void:
	srv_login.rpc_id(1, name_in.text, pass_in.text)


func _on_connect_failed() -> void:
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	_set_status("Connection failed. Check the address, port and that the server is running.")


func _on_server_lost() -> void:
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	get_tree().reload_current_scene()


@rpc("authority", "call_remote", "reliable")
func cl_login_result(ok: bool, msg: String) -> void:
	if ok:
		_enter_game()
	else:
		multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
		_set_status(msg)


func _enter_game() -> void:
	in_game = true
	lobby.hide()
	hud.visible = not dedicated
	chat_log.visible = not dedicated
	chat_in.visible = not dedicated


# --- server: the rules ------------------------------------------------------------------------------

func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


func _rand_pos() -> Vector2:
	var centre := Vector2(WORLD, WORLD) / 2.0
	for i in 20:
		var p := Vector2(randf_range(80.0, WORLD - 80.0), randf_range(80.0, WORLD - 80.0))
		if p.distance_to(centre) > 300.0:
			return p
	return Vector2(100, 100)


func _zone_rect(z: int) -> Rect2:
	var half := WORLD / 2.0
	return Rect2(Vector2((z % 2) * half, (z / 2) * half), Vector2(half, half))


func _zone_of(p: Vector2) -> int:
	var half := WORLD / 2.0
	return (1 if p.x >= half else 0) + (2 if p.y >= half else 0)


func _zone_pos(z: int) -> Vector2:
	var r := _zone_rect(z).grow(-80.0)
	return Vector2(randf_range(r.position.x, r.end.x), randf_range(r.position.y, r.end.y))


func _spawn_mobs() -> void:
	mobs.clear()
	for i in MOB_COUNT:
		var z := i % 4
		var power: float = ZONE_POWER[z]
		mobs.append({"pos": _zone_pos(z), "zone": z, "hp": int(30 * power), "max": int(30 * power), "atk": int(6 * power),
				"xp": int(12 * power), "gold": int(3 * power), "vel": Vector2.ZERO, "wander": 0.0, "cooldown": 0.0, "dead_until": 0.0})


## Returns "" on success, otherwise the reason it failed. First login with a new name makes the account.
func _login(id: int, wanted: String, password: String) -> String:
	var pname := wanted.strip_edges().strip_escapes()
	if pname.length() < 3 or pname.length() > 16 or not _plain(pname):
		return "Names are 3-16 letters, digits or underscores."
	if password.length() < 4:
		return "The password needs at least 4 characters."
	var key := pname.to_lower()
	for pid in players:
		if String((players[pid] as Dictionary)["name"]).to_lower() == key:
			return "That character is already online."
	var acc: Dictionary
	if accounts.has(key):
		acc = accounts[key]
		if String(acc["hash"]) != (String(acc["salt"]) + password).sha256_text():
			return "Wrong password for that name."
	else:
		var salt := "%d%d" % [randi(), Time.get_ticks_usec()]
		acc = {"salt": salt, "hash": (salt + password).sha256_text(), "level": 1, "xp": 0, "max_hp": 50, "gold": 0, "potions": 2}
		accounts[key] = acc
		_save_accounts()
	_add_player(id, pname, acc)
	return ""


func _plain(t: String) -> bool:
	for c in t:
		if not (c == "_" or (c >= "a" and c <= "z") or (c >= "A" and c <= "Z") or (c >= "0" and c <= "9")):
			return false
	return true


func _add_player(id: int, pname: String, acc: Dictionary) -> void:
	var spawn := Vector2(WORLD, WORLD) / 2.0
	players[id] = {
		"name": pname, "key": pname.to_lower(), "pos": spawn + Vector2(randf_range(-60, 60), randf_range(-60, 60)),
		"input": Vector2.ZERO, "hp": int(acc["max_hp"]), "max_hp": int(acc["max_hp"]), "level": int(acc["level"]), "xp": int(acc["xp"]),
		"gold": int(acc["gold"]), "potions": int(acc["potions"]),
		"color": Color.from_hsv(float(pname.hash() % 360) / 360.0, 0.6, 1.0).to_html(false),
		"attack_ready": 0.0, "chat_ready": 0.0, "dead_until": 0.0, "q_ready": 0.0, "e_ready": 0.0,
	}
	_say("%s joined." % pname)


func _load_accounts() -> void:
	if FileAccess.file_exists(SAVE_PATH):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
		if parsed is Dictionary:
			accounts = parsed
	print("[server] %d account(s) loaded from %s" % [accounts.size(), ProjectSettings.globalize_path(SAVE_PATH)])


func _save_accounts() -> void:
	for id in players:
		var p: Dictionary = players[id]
		if accounts.has(p["key"]):
			var a: Dictionary = accounts[p["key"]]
			for k in ["level", "xp", "max_hp", "gold", "potions"]:
				a[k] = p[k]
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(accounts))
		f.close()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and multiplayer.is_server():
		_save_accounts()


func _say(line: String) -> void:
	print("[chat] ", line)
	cl_chat.rpc(line)


func _on_peer_disconnected(id: int) -> void:
	if multiplayer.is_server() and players.has(id):
		var pname: String = players[id]["name"]
		_save_accounts()
		players.erase(id)
		_say("%s left." % pname)


func _simulate(delta: float) -> void:
	var now := _now()
	save_timer += delta
	if save_timer >= SAVE_EVERY:
		save_timer = 0.0
		_save_accounts()
	fx = fx.filter(func(f): return float(f["until"]) > now)
	for id in players:
		var p: Dictionary = players[id]
		if float(p["dead_until"]) > 0.0:
			if now >= float(p["dead_until"]):
				p["dead_until"] = 0.0
				p["hp"] = p["max_hp"]
				p["pos"] = Vector2(WORLD, WORLD) / 2.0
			continue
		var moved: Vector2 = (p["pos"] as Vector2) + (p["input"] as Vector2) * SPEED * delta
		p["pos"] = moved.clamp(Vector2.ZERO, Vector2(WORLD, WORLD))
	for m in mobs:
		_simulate_mob(m, delta, now)


func _simulate_mob(m: Dictionary, delta: float, now: float) -> void:
	if float(m["dead_until"]) > 0.0:
		if now >= float(m["dead_until"]):
			m["dead_until"] = 0.0
			m["hp"] = m["max"]
			m["pos"] = _zone_pos(int(m["zone"]))
		return
	var mpos: Vector2 = m["pos"]
	var target: Dictionary = {}
	var best := 220.0
	for id in players:
		var p: Dictionary = players[id]
		if float(p["dead_until"]) > 0.0:
			continue
		var d := mpos.distance_to(p["pos"])
		if d < best:
			best = d
			target = p
	if target.is_empty():
		m["wander"] = float(m["wander"]) - delta
		if float(m["wander"]) <= 0.0:
			m["wander"] = randf_range(1.0, 3.0)
			m["vel"] = Vector2.from_angle(randf() * TAU) * 40.0 if randf() < 0.7 else Vector2.ZERO
		mpos += (m["vel"] as Vector2) * delta
	else:
		if best > 20.0:
			mpos += (mpos.direction_to(target["pos"])) * MOB_SPEED * delta
		elif now >= float(m["cooldown"]):
			m["cooldown"] = now + 1.0
			target["hp"] = int(target["hp"]) - int(m["atk"])
			if int(target["hp"]) <= 0:
				target["hp"] = 0
				target["dead_until"] = now + 3.0
				_say("%s was slain by a monster in the %s." % [target["name"], ZONE_NAMES[int(m["zone"])]])
	# Monsters stay in their own zone, so each zone keeps its own difficulty.
	var zr := _zone_rect(int(m["zone"]))
	m["pos"] = mpos.clamp(zr.position, zr.end)


func _damage_mob(m: Dictionary, dmg: int, p: Dictionary, now: float) -> void:
	m["hp"] = int(m["hp"]) - dmg
	if int(m["hp"]) > 0:
		return
	m["dead_until"] = now + 6.0
	p["xp"] = int(p["xp"]) + int(m["xp"])
	var gold := randi_range(1, 2) * int(m["gold"])
	p["gold"] = int(p["gold"]) + gold
	var loot := "+%d xp, +%d gold" % [m["xp"], gold]
	if randf() < 0.25:
		p["potions"] = int(p["potions"]) + 1
		loot += ", +1 potion"
	_notice(_id_of(p), loot)
	while int(p["xp"]) >= 30 * int(p["level"]):
		p["xp"] = int(p["xp"]) - 30 * int(p["level"])
		p["level"] = int(p["level"]) + 1
		p["max_hp"] = int(p["max_hp"]) + 10
		p["hp"] = p["max_hp"]
		_say("%s reached level %d!" % [p["name"], p["level"]])


func _id_of(p: Dictionary) -> int:
	for id in players:
		if players[id] == p:
			return id
	return 0


func _attack(id: int) -> void:
	if not players.has(id):
		return
	var p: Dictionary = players[id]
	var now := _now()
	if float(p["dead_until"]) > 0.0 or now < float(p["attack_ready"]):
		return
	p["attack_ready"] = now + 0.4
	for m in mobs:
		if float(m["dead_until"]) > 0.0:
			continue
		if (m["pos"] as Vector2).distance_to(p["pos"]) > 52.0:
			continue
		_damage_mob(m, 10 + 2 * int(p["level"]), p, now)


## Skills: 0 = Fireball (a burst around you that hurts every monster close by), 1 = Heal.
func _skill(id: int, which: int) -> void:
	if not players.has(id):
		return
	var p: Dictionary = players[id]
	var now := _now()
	if float(p["dead_until"]) > 0.0:
		return
	if which == 0 and now >= float(p["q_ready"]):
		p["q_ready"] = now + FIREBALL_CD
		fx.append({"pos": p["pos"], "r": 130.0, "until": now + 0.3})
		for m in mobs:
			if float(m["dead_until"]) <= 0.0 and (m["pos"] as Vector2).distance_to(p["pos"]) <= 130.0:
				_damage_mob(m, 20 + 4 * int(p["level"]), p, now)
	elif which == 1 and now >= float(p["e_ready"]):
		p["e_ready"] = now + HEAL_CD
		p["hp"] = mini(int(p["max_hp"]), int(p["hp"]) + int(int(p["max_hp"]) * 0.3))
		fx.append({"pos": p["pos"], "r": 30.0, "until": now + 0.3})


func _use_potion(id: int) -> void:
	if not players.has(id):
		return
	var p: Dictionary = players[id]
	if float(p["dead_until"]) > 0.0 or int(p["potions"]) <= 0 or int(p["hp"]) >= int(p["max_hp"]):
		return
	p["potions"] = int(p["potions"]) - 1
	p["hp"] = mini(int(p["max_hp"]), int(p["hp"]) + int(int(p["max_hp"]) * 0.4))


func _chat_from(id: int, text: String) -> void:
	if not players.has(id):
		return
	var p: Dictionary = players[id]
	var now := _now()
	if now < float(p["chat_ready"]):
		return
	var clean := text.strip_edges().strip_escapes().left(120)
	if clean == "":
		return
	p["chat_ready"] = now + 0.5
	_say("%s: %s" % [p["name"], clean])


## Interest management: each player gets their own snapshot with only what is within INTEREST of them,
## so bandwidth grows with how crowded your area is, not with the size of the whole world.
func _broadcast() -> void:
	var now := _now()
	for id in players:
		var me: Dictionary = players[id]
		var mpos: Vector2 = me["pos"]
		var out_p := {}
		for oid in players:
			var p: Dictionary = players[oid]
			if oid == id or mpos.distance_to(p["pos"]) <= INTEREST:
				out_p[oid] = [p["pos"], p["hp"], p["max_hp"], p["level"], p["name"], p["color"], float(p["dead_until"]) > 0.0]
		var out_m := {}
		for i in mobs.size():
			var m: Dictionary = mobs[i]
			if mpos.distance_to(m["pos"]) <= INTEREST:
				out_m[i] = [m["pos"], m["hp"], m["max"], float(m["dead_until"]) > 0.0, m["zone"]]
		var out_fx: Array = []
		for f in fx:
			if mpos.distance_to(f["pos"]) <= INTEREST:
				out_fx.append([f["pos"], f["r"], 0.3 - (float(f["until"]) - now)])
		var info := {"gold": me["gold"], "potions": me["potions"], "xp": me["xp"], "xp_next": 30 * int(me["level"]),
				"q_cd": maxf(0.0, float(me["q_ready"]) - now), "e_cd": maxf(0.0, float(me["e_ready"]) - now),
				"zone": ZONE_NAMES[_zone_of(mpos)]}
		if id == 1 and not dedicated:
			snap_p = out_p
			snap_m = out_m
			snap_fx = out_fx
			me_info = info
		else:
			cl_state.rpc_id(id, out_p, out_m, out_fx, info)


func _notice(id: int, text: String) -> void:
	if id == 1 and not dedicated:
		cl_notice(text)
	elif id > 1:
		cl_notice.rpc_id(id, text)


# --- network messages -------------------------------------------------------------------------------
# Rule of thumb: the server only believes small, checked requests ("srv_*"). It answers with "cl_*".

var login_tries := {}

@rpc("any_peer", "call_remote", "reliable")
func srv_login(wanted: String, password: String) -> void:
	if not multiplayer.is_server():
		return
	var id := multiplayer.get_remote_sender_id()
	if players.has(id):
		return
	login_tries[id] = int(login_tries.get(id, 0)) + 1
	if int(login_tries[id]) > 5:
		(multiplayer.multiplayer_peer as ENetMultiplayerPeer).disconnect_peer(id)
		return
	var res := _login(id, wanted, password)
	cl_login_result.rpc_id(id, res == "", res)


@rpc("any_peer", "call_remote", "unreliable_ordered")
func srv_input(dir: Vector2) -> void:
	if multiplayer.is_server():
		_set_input(multiplayer.get_remote_sender_id(), dir)


@rpc("any_peer", "call_remote", "reliable")
func srv_attack() -> void:
	if multiplayer.is_server():
		_attack(multiplayer.get_remote_sender_id())


@rpc("any_peer", "call_remote", "reliable")
func srv_skill(which: int) -> void:
	if multiplayer.is_server():
		_skill(multiplayer.get_remote_sender_id(), which)


@rpc("any_peer", "call_remote", "reliable")
func srv_potion() -> void:
	if multiplayer.is_server():
		_use_potion(multiplayer.get_remote_sender_id())


@rpc("any_peer", "call_remote", "reliable")
func srv_chat(text: String) -> void:
	if multiplayer.is_server():
		_chat_from(multiplayer.get_remote_sender_id(), text)


@rpc("authority", "call_remote", "unreliable")
func cl_state(out_p: Dictionary, out_m: Dictionary, out_fx: Array, info: Dictionary) -> void:
	snap_p = out_p
	snap_m = out_m
	snap_fx = out_fx
	me_info = info


@rpc("authority", "call_local", "reliable")
func cl_chat(line: String) -> void:
	if chat_log != null and not dedicated:
		chat_log.add_text(line + "\n")


@rpc("authority", "call_remote", "reliable")
func cl_notice(text: String) -> void:
	if chat_log != null and not dedicated:
		chat_log.add_text("* " + text + "\n")


func _set_input(id: int, dir: Vector2) -> void:
	if players.has(id):
		(players[id] as Dictionary)["input"] = dir.limit_length(1.0)


# --- client: input and drawing ----------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if not in_game:
		return
	if multiplayer.is_server():
		_simulate(delta)
		send_timer += delta
		if send_timer >= SEND_RATE:
			send_timer = 0.0
			_broadcast()
	if dedicated:
		return
	var dir := Vector2.ZERO
	if not chat_in.has_focus():
		dir.x = float(Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT)) - float(Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT))
		dir.y = float(Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN)) - float(Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP))
		dir = dir.normalized()
	resend -= delta
	if dir != last_dir or resend <= 0.0:
		last_dir = dir
		resend = 0.15
		if multiplayer.is_server():
			_set_input(1, dir)
		else:
			srv_input.rpc_id(1, dir)


func _unhandled_input(event: InputEvent) -> void:
	if not in_game or dedicated:
		return
	var attack := false
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER:
			chat_in.grab_focus()
		elif event.keycode == KEY_SPACE:
			attack = true
		elif event.keycode == KEY_Q:
			_do_skill(0)
		elif event.keycode == KEY_E:
			_do_skill(1)
		elif event.keycode == KEY_1:
			if multiplayer.is_server():
				_use_potion(1)
			else:
				srv_potion.rpc_id(1)
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		attack = true
	if attack:
		if multiplayer.is_server():
			_attack(1)
		else:
			srv_attack.rpc_id(1)


func _do_skill(which: int) -> void:
	if multiplayer.is_server():
		_skill(1, which)
	else:
		srv_skill.rpc_id(1, which)


func _on_chat_submitted(text: String) -> void:
	chat_in.clear()
	chat_in.release_focus()
	if text.strip_edges() == "":
		return
	if multiplayer.is_server():
		_chat_from(1, text)
	else:
		srv_chat.rpc_id(1, text)


func _process(delta: float) -> void:
	if not in_game or dedicated:
		return
	var k := 1.0 - exp(-14.0 * delta)
	for id in snap_p:
		var target: Vector2 = snap_p[id][0]
		view[id] = (view[id] as Vector2).lerp(target, k) if view.has(id) else target
	for id in view.keys():
		if not snap_p.has(id):
			view.erase(id)
	for i in snap_m:
		var mt: Vector2 = snap_m[i][0]
		mob_view[i] = (mob_view[i] as Vector2).lerp(mt, k) if mob_view.has(i) else mt
	for i in mob_view.keys():
		if not snap_m.has(i):
			mob_view.erase(i)
	var me := multiplayer.get_unique_id()
	if view.has(me):
		cam.position = view[me]
	_update_hud(me)
	queue_redraw()


func _update_hud(me: int) -> void:
	if snap_p.has(me) and not me_info.is_empty():
		var s: Array = snap_p[me]
		hud.text = "%s   Lv %d   HP %d/%d   XP %d/%d   Gold %d   Potions %d\nZone: %s   Players near you: %d   [Space attack, Q fireball %s, E heal %s, 1 potion, Enter chat]" % [
			s[4], s[3], s[1], s[2], me_info["xp"], me_info["xp_next"], me_info["gold"], me_info["potions"], me_info["zone"], snap_p.size(),
			"ready" if float(me_info["q_cd"]) <= 0.0 else "%.0fs" % me_info["q_cd"], "ready" if float(me_info["e_cd"]) <= 0.0 else "%.0fs" % me_info["e_cd"]]


func _draw() -> void:
	if not in_game or dedicated:
		return
	var font0 := ThemeDB.fallback_font
	for z in 4:
		var zr := _zone_rect(z)
		draw_rect(zr, ZONE_COLOURS[z])
		draw_string(font0, zr.position + Vector2(20, 40), "%s (monsters x%.1f)" % [ZONE_NAMES[z], ZONE_POWER[z]], HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(1, 1, 1, 0.35))
	var step := 200
	for i in range(0, int(WORLD) + 1, step):
		draw_line(Vector2(i, 0), Vector2(i, WORLD), Color(1, 1, 1, 0.06), 1.0)
		draw_line(Vector2(0, i), Vector2(WORLD, i), Color(1, 1, 1, 0.06), 1.0)
	draw_rect(Rect2(0, 0, WORLD, WORLD), Color.WHITE, false, 4.0)
	var font := ThemeDB.fallback_font
	for i in snap_m:
		var m: Array = snap_m[i]
		if m[3] or not mob_view.has(i):
			continue
		var p: Vector2 = mob_view[i]
		var hue := 0.0 + int(m[4]) * 0.08
		draw_circle(p, 14.0 + int(m[4]) * 2.0, Color.from_hsv(hue, 0.7, 0.85))
		draw_circle(p + Vector2(-5, -3), 3.0, Color.WHITE)
		draw_circle(p + Vector2(5, -3), 3.0, Color.WHITE)
		_bar(p + Vector2(-14, -28), 28.0, float(m[1]) / float(m[2]), Color("e04040"))
	for f in snap_fx:
		var fa: float = clampf(float(f[2]) / 0.3, 0.0, 1.0)
		draw_arc(f[0], float(f[1]) * (0.4 + 0.6 * fa), 0.0, TAU, 40, Color(1, 0.55, 0.15, 1.0 - fa), 4.0)
	for id in snap_p:
		var s: Array = snap_p[id]
		if s[6] or not view.has(id):
			continue
		var p: Vector2 = view[id]
		draw_circle(p, 12.0, Color(String(s[5])))
		draw_arc(p, 12.0, 0.0, TAU, 24, Color.BLACK, 2.0)
		_bar(p + Vector2(-16, -26), 32.0, float(s[1]) / float(s[2]), Color("4cd964"))
		draw_string(font, p + Vector2(-60, -32), "%s (Lv %d)" % [s[4], s[3]], HORIZONTAL_ALIGNMENT_CENTER, 120, 12, Color.WHITE)


func _bar(pos: Vector2, width: float, fraction: float, colour: Color) -> void:
	draw_rect(Rect2(pos, Vector2(width, 4)), Color(0, 0, 0, 0.6))
	draw_rect(Rect2(pos, Vector2(width * clampf(fraction, 0.0, 1.0), 4)), colour)


# --- lobby and HUD ----------------------------------------------------------------------------------

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)

	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(centre)
	lobby = centre
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(360, 0)
	centre.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	panel.add_child(v)
	var title := Label.new()
	title.text = GAME_TITLE
	title.add_theme_font_size_override("font_size", 28)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
	name_in = LineEdit.new()
	name_in.placeholder_text = "Your name"
	name_in.text = "Hero%d" % randi_range(100, 999)
	v.add_child(name_in)
	pass_in = LineEdit.new()
	pass_in.placeholder_text = "Password (first login creates your account)"
	pass_in.secret = true
	v.add_child(pass_in)
	addr_in = LineEdit.new()
	addr_in.placeholder_text = "Server address"
	addr_in.text = "127.0.0.1:%d" % PORT
	v.add_child(addr_in)
	var row := HBoxContainer.new()
	v.add_child(row)
	var join := Button.new()
	join.text = "Join"
	join.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	join.pressed.connect(_join)
	row.add_child(join)
	var host := Button.new()
	host.text = "Host a game"
	host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	host.pressed.connect(func(): _start_server(false, PORT))
	row.add_child(host)
	status = Label.new()
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(status)

	hud = Label.new()
	hud.position = Vector2(12, 8)
	hud.hide()
	layer.add_child(hud)

	var chat := VBoxContainer.new()
	chat.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	chat.offset_left = 12
	chat.offset_top = -190
	chat.offset_bottom = -12
	chat.offset_right = 420
	layer.add_child(chat)
	chat_log = RichTextLabel.new()
	chat_log.scroll_following = true
	chat_log.custom_minimum_size = Vector2(400, 140)
	chat_log.size_flags_vertical = Control.SIZE_EXPAND_FILL
	chat_log.hide()
	chat.add_child(chat_log)
	chat_in = LineEdit.new()
	chat_in.placeholder_text = "Press Enter to chat"
	chat_in.max_length = 120
	chat_in.text_submitted.connect(_on_chat_submitted)
	chat_in.hide()
	chat.add_child(chat_in)


func _set_status(text: String) -> void:
	status.text = text
	print(text)
