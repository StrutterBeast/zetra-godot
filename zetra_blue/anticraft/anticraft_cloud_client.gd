extends Node
## AntiCraft Cloud client: talks to YOUR verification server (never to a server of ours).
## 1. GET  <server>/nonce   -> a random hex string, either plain text or {"nonce": "..."}
## 2. the TPM signs the boot measurements together with that nonce (AntiCraft.make_quote)
## 3. POST <server>/verify  <- {"nonce", "message", "signature", "pcrs", "verdict", "checks": [{"label", "status"}]}
##    (all values base64 / text; "verdict" and "checks" are left out when with_checks is false)
## The server answers with any 2xx status when it accepts the machine; the reply text is handed back as is.
## Nothing is sent unless a game or the Cloud tab calls verify(). Works in a game too:
##   var cloud := preload("res://addons/zetra_blue/anticraft/anticraft_cloud_client.gd").new()
##   add_child(cloud)
##   var result: Dictionary = await cloud.verify("https://anticheat.example.com")
##   if not result["ok"]: get_tree().quit(1)

const Core := preload("res://addons/zetra_blue/anticraft/anticraft.gd")


## Only https is allowed, except for a server on your own computer (testing).
static func url_ok(url: String) -> bool:
	var u := url.strip_edges().to_lower()
	return u.begins_with("https://") or u.begins_with("http://127.0.0.1") or u.begins_with("http://localhost")


func verify(server_url: String, with_checks: bool = true) -> Dictionary:
	var base := server_url.strip_edges().trim_suffix("/")
	if not url_ok(base):
		return {"ok": false, "message": "Use an https:// address (http:// only for localhost or 127.0.0.1)."}
	var n: Dictionary = await _request(base + "/nonce", HTTPClient.METHOD_GET, "")
	if not n["ok"]:
		return n
	var nonce := _parse_nonce(String(n["text"]))
	var q: Dictionary = Core.make_quote(nonce)
	if not q["ok"]:
		return q
	var payload := {"nonce": q["nonce"], "message": q["message_b64"], "signature": q["signature_b64"], "pcrs": q["pcrs_b64"]}
	if with_checks:
		var report: Dictionary = Core.run_checks()
		var items: Array = []
		for c in report["checks"]:
			items.append({"label": c["label"], "status": c["status"]})
		payload["verdict"] = report["verdict"]
		payload["checks"] = items
	var v: Dictionary = await _request(base + "/verify", HTTPClient.METHOD_POST, JSON.stringify(payload))
	v["reply"] = v.get("text", "")
	v["message"] = ("Server accepted this machine. " if v["ok"] else "Server did not accept this machine. ") + String(v.get("message", ""))
	return v


func _parse_nonce(text: String) -> String:
	var t := text.strip_edges()
	var parsed: Variant = JSON.parse_string(t)
	if parsed is Dictionary and (parsed as Dictionary).has("nonce"):
		return String((parsed as Dictionary)["nonce"]).strip_edges().to_lower()
	return t.to_lower()


func _request(url: String, method: int, body: String) -> Dictionary:
	var http := HTTPRequest.new()
	http.timeout = 20.0
	add_child(http)
	var err := http.request(url, PackedStringArray(["Content-Type: application/json"]), method, body)
	if err != OK:
		http.queue_free()
		return {"ok": false, "message": "Could not start the request (error %d)." % err}
	var res: Array = await http.request_completed
	http.queue_free()
	if int(res[0]) != HTTPRequest.RESULT_SUCCESS:
		return {"ok": false, "message": "Network error (%d). Is the server address right?" % int(res[0])}
	var code := int(res[1])
	return {"ok": code >= 200 and code < 300, "code": code, "text": (res[3] as PackedByteArray).get_string_from_utf8(), "message": "(HTTP %d)" % code}
