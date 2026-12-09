class_name AntiCraft
extends RefCounted
## AntiCraft: a Linux-only "clean environment" check that is anchored in the TPM 2.0 chip.
##
## Rules this file follows:
##   * Linux only. On any other OS every check fails with "unsupported platform"; there is no Windows code path.
##   * Read-only. It only reads /sys, /proc and the TPM's measurements. It never writes to, mounts, loads
##     or changes anything in the operating system. Its own files live in user://anticraft/.
##   * No shell. External programs (tpm2-tools, optional) are started with an argument list, never "sh -c".
##
## Use it from a game (runtime, not only in the editor):
##     var report := AntiCraft.run_checks()
##     if report["verdict"] != AntiCraft.CLEAN: get_tree().quit()
##     # or just:  AntiCraft.require_clean()
##
## IMPORTANT, honest limit: checks that run inside the game process can be patched out by a determined
## cheater. The strong part is the TPM quote (make_quote): the TPM signs the boot measurements together with
## a nonce YOUR SERVER chose, and your server verifies the signature. Without a server, treat this as a
## strong first filter, not a guarantee.

## Policy profiles. Set per game in Project Settings (zetra/anticraft/content_mode) or in the AntiCraft tab.
##   standard  the normal rules.
##   adult     for games with adult (NSFW) content. Content mods are allowed, but the rules against cheat
##             software are a little stricter: debuggers, tracers and input-automation tools also stop the
##             game from starting, not just memory editors and injectors.
## In both profiles a mod may change what the game contains (art, text, scenes, scripts, .pck files) but may
## not touch the running game: no memory editors, no injected code, no native libraries shipped in a mod
## folder. The moment cheat software is detected, the game does not start.
const PROFILE_STANDARD := "standard"
const PROFILE_ADULT := "adult"
const SETTING_KEY := "zetra/anticraft/content_mode"
## Folders mods may live in. Content files here are never hashed or blocked.
const MOD_DIRS: Array = ["user://mods", "res://mods"]
## File types that run as native code. They are not allowed inside a mod folder.
const NATIVE_EXT: Array = ["so", "dll", "dylib", "gdextension"]

const CLEAN := "clean"
const NOT_CLEAN := "not_clean"

const OK := "ok"
const WARN := "warn"
const FAIL := "fail"
const INFO := "info"

const TPM_DIR := "/sys/class/tpm/tpm0"
const SECURE_BOOT_VAR := "/sys/firmware/efi/efivars/SecureBoot-8be4df61-93ca-11d2-aa0d-00e098032b8c"
## PCRs that describe the boot chain: 0 firmware, 1 firmware config, 2 option ROMs, 3 option ROM config,
## 4 boot loader, 5 boot loader config, 7 Secure Boot policy.
const PCRS: Array = [0, 1, 2, 3, 4, 5, 7]
const QUOTE_PCRS := "sha256:0,2,4,7"
const DATA_DIR := "user://anticraft/"
const BASELINE_PATH := "user://anticraft/baseline.json"

## Kernel taint bits that mean "the kernel was forced or is unsafe" (fail) and "worth knowing" (warn).
const SIGNATURES_PATH := "user://anticraft/signatures.json"

## Known cheat-related tools, matched against process names (exact) and the first two command-line words
## (contains, so a Windows tool running under Wine is caught too). level "fail" makes the machine not clean;
## "warn" only reports (developers legitimately run debuggers). Add your own in user://anticraft/signatures.json:
##   {"signatures": [{"kind": "memory_editor", "level": "fail", "exact": ["mytool"], "contains": ["mytool-x64"]}]}
const SIGNATURES: Dictionary = {
	"memory_editor": {"level": "fail", "exact": ["scanmem", "gameconqueror", "pince", "pince.py", "memwrite", "ceserver"], "contains": ["cheatengine", "cheat engine", "cheat-engine", "gameconqueror", "scanmem", "ceserver"]},
	"injector": {"level": "fail", "exact": ["frida", "frida-server", "frida-helper"], "contains": ["frida-agent", "frida-server", "frida-gadget"]},
	"debugger": {"level": "warn", "exact": ["gdb", "gdbserver", "lldb", "lldb-server", "strace", "ltrace", "rr", "radare2", "r2"], "contains": []},
	"input_automation": {"level": "warn", "exact": ["xdotool", "ydotool", "ydotoold", "autokey", "autokey-gtk", "autokey-qt"], "contains": []},
}
## Kernel module names that contain any of these are reported as not clean.
const MODULE_FLAGS: Array = ["cheat", "aimbot", "diamorphine", "reptile", "hideproc"]
## Names in the game's own memory map that mean something was injected.
const MAP_FLAGS: Array = ["frida", "cheat", "aimbot"]

const TAINT_FAIL: Dictionary = {1: "module force-loaded", 3: "module force-unloaded", 5: "bad page referenced", 6: "user requested taint", 9: "kernel warning issued earlier", 10: "staging driver loaded"}
const TAINT_WARN: Dictionary = {0: "proprietary module loaded", 12: "out-of-tree module loaded", 13: "unsigned module loaded"}


# --- Public API ---------------------------------------------------------------------------------

## Runs every check. Returns {"verdict", "checks": [{id,label,status,detail}], "pcrs": {n: hex}, "kernel", "time"}.
## strict = true also treats warnings as "not clean".
static func run_checks(strict: bool = false, profile: String = "") -> Dictionary:
	if profile != PROFILE_STANDARD and profile != PROFILE_ADULT:
		profile = get_profile()
	var checks: Array = []
	var pcrs: Dictionary = {}
	if OS.get_name() != "Linux":
		checks.append(_c("platform", "Operating system", FAIL, "AntiCraft only supports Linux (this is %s)." % OS.get_name()))
		return _finish(checks, pcrs, strict, profile)
	checks.append(_c("platform", "Operating system", OK, "Linux, kernel %s" % _kernel()))
	checks.append(_check_tpm())
	checks.append(_check_secure_boot())
	checks.append(_check_lockdown())
	checks.append(_check_taint())
	checks.append(_check_tracer())
	checks.append(_check_preload())
	checks.append(_check_ptrace_scope())
	checks.append(_check_processes())
	checks.append(_check_maps())
	checks.append(_check_modules())
	checks.append(_check_input_devices())
	checks.append(_check_mods())
	pcrs = read_pcrs()
	checks.append(_check_baseline(pcrs))
	checks.append(_check_binary())
	if profile == PROFILE_ADULT:
		_harden(checks)
	return _finish(checks, pcrs, strict, profile)


## The profile the game is set to ("standard" unless the game was set to adult content).
static func get_profile() -> String:
	var v := String(ProjectSettings.get_setting(SETTING_KEY, PROFILE_STANDARD))
	return PROFILE_ADULT if v == PROFILE_ADULT else PROFILE_STANDARD


## Sets the profile in Project Settings (editor only; a running game reads the saved value).
static func set_profile(profile: String) -> void:
	ProjectSettings.set_setting(SETTING_KEY, PROFILE_ADULT if profile == PROFILE_ADULT else PROFILE_STANDARD)
	ProjectSettings.save()


static func is_clean(strict: bool = false, profile: String = "") -> bool:
	return String(run_checks(strict, profile)["verdict"]) == CLEAN


## Quits the game when the environment is not clean. Returns true when it is clean.
static func require_clean(strict: bool = false, profile: String = "") -> bool:
	var report := run_checks(strict, profile)
	if String(report["verdict"]) == CLEAN:
		return true
	push_error("AntiCraft: environment is not clean.\n%s" % to_text(report))
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null:
		tree.quit(1)
	return false


## Reads the boot PCRs (sha256) from sysfs. {0: "ab12...", 2: "..."}; empty when the TPM does not expose them.
static func read_pcrs() -> Dictionary:
	var out: Dictionary = {}
	for n in PCRS:
		var v := _read_text("%s/pcr-sha256/%d" % [TPM_DIR, int(n)]).to_lower()
		if v != "":
			out[int(n)] = v
	return out


## Saves the current boot PCRs as "known good". Later runs fail if they change (new firmware, new boot
## loader, Secure Boot turned off...). Record it once on a machine you trust, again after a legitimate update.
static func record_baseline() -> Dictionary:
	var pcrs := read_pcrs()
	if pcrs.is_empty():
		return {"ok": false, "message": "No PCR values are readable (needs a TPM 2.0 and Linux 5.12 or newer)."}
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DATA_DIR))
	var f := FileAccess.open(BASELINE_PATH, FileAccess.WRITE)
	if f == null:
		return {"ok": false, "message": "Could not write %s" % BASELINE_PATH}
	var data: Dictionary = {"kernel": _kernel(), "time": Time.get_datetime_string_from_system(true), "exe": _exe_hash(), "pcrs": {}}
	for k in pcrs.keys():
		(data["pcrs"] as Dictionary)[str(k)] = pcrs[k]
	f.store_string(JSON.stringify(data, "\t"))
	return {"ok": true, "message": "Baseline saved for PCRs %s." % str(pcrs.keys())}


static func clear_baseline() -> void:
	if FileAccess.file_exists(BASELINE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(BASELINE_PATH))


static func has_baseline() -> bool:
	return FileAccess.file_exists(BASELINE_PATH)


static func to_text(report: Dictionary) -> String:
	var lines: PackedStringArray = []
	lines.append("AntiCraft (%s mode): %s" % [report.get("profile", PROFILE_STANDARD), "CLEAN" if String(report["verdict"]) == CLEAN else "NOT CLEAN"])
	for c in (report["checks"] as Array):
		var d: Dictionary = c
		lines.append("[%s] %s: %s" % [String(d["status"]).to_upper(), d["label"], d["detail"]])
	return "\n".join(lines)


# --- TPM quote (optional, needs tpm2-tools) -----------------------------------------------------

## True when the tpm2-tools command is installed and runnable.
static func has_tpm2_tools() -> bool:
	var out: Array = []
	return OS.execute("tpm2_getcap", PackedStringArray(["--version"]), out, true) == 0


## Creates an Endorsement Key context and an Attestation Key in user://anticraft/. Enrol ak.pub (and the EK
## certificate chain) on your server once per machine. Needs tpm2-tools and access to /dev/tpmrm0 (group "tss").
static func create_attestation_key() -> Dictionary:
	if OS.get_name() != "Linux":
		return {"ok": false, "message": "Linux only."}
	var dir := ProjectSettings.globalize_path(DATA_DIR)
	DirAccess.make_dir_recursive_absolute(dir)
	var out: Array = []
	var r := OS.execute("tpm2_createek", PackedStringArray(["-c", dir + "ek.ctx", "-G", "rsa", "-u", dir + "ek.pub"]), out, true)
	if r != 0:
		return {"ok": false, "message": "tpm2_createek failed (%d): %s" % [r, _join(out)]}
	out.clear()
	r = OS.execute("tpm2_createak", PackedStringArray(["-C", dir + "ek.ctx", "-c", dir + "ak.ctx", "-G", "rsa", "-g", "sha256", "-s", "rsassa", "-u", dir + "ak.pub", "-n", dir + "ak.name"]), out, true)
	if r != 0:
		return {"ok": false, "message": "tpm2_createak failed (%d): %s" % [r, _join(out)]}
	return {"ok": true, "message": "Attestation key created. Send %sak.pub and %sek.pub to your server." % [dir, dir]}


## Asks the TPM to sign the boot PCRs together with a nonce from your server (hex string).
## Returns {"ok", "message_b64", "signature_b64", "pcrs_b64", "nonce"}. Your server checks the signature with
## the enrolled ak.pub, checks the nonce is the one it sent, and compares the PCR digest with what it expects.
static func make_quote(nonce_hex: String) -> Dictionary:
	if OS.get_name() != "Linux":
		return {"ok": false, "message": "Linux only."}
	var nonce := nonce_hex.strip_edges().to_lower()
	if nonce.length() < 16 or nonce.length() > 128 or not nonce.is_valid_hex_number():
		return {"ok": false, "message": "The nonce must be 16 to 128 hex characters from your server."}
	var dir := ProjectSettings.globalize_path(DATA_DIR)
	if not FileAccess.file_exists(DATA_DIR + "ak.ctx"):
		return {"ok": false, "message": "No attestation key yet. Press Create attestation key first."}
	var out: Array = []
	var r := OS.execute("tpm2_quote", PackedStringArray(["-c", dir + "ak.ctx", "-l", QUOTE_PCRS, "-q", nonce, "-m", dir + "quote.msg", "-s", dir + "quote.sig", "-o", dir + "quote.pcrs", "-g", "sha256"]), out, true)
	if r != 0:
		return {"ok": false, "message": "tpm2_quote failed (%d): %s" % [r, _join(out)]}
	return {
		"ok": true, "message": "Quote created.", "nonce": nonce,
		"message_b64": Marshalls.raw_to_base64(FileAccess.get_file_as_bytes(DATA_DIR + "quote.msg")),
		"signature_b64": Marshalls.raw_to_base64(FileAccess.get_file_as_bytes(DATA_DIR + "quote.sig")),
		"pcrs_b64": Marshalls.raw_to_base64(FileAccess.get_file_as_bytes(DATA_DIR + "quote.pcrs")),
	}


# --- Checks (all read-only) ---------------------------------------------------------------------

static func _check_tpm() -> Dictionary:
	if not DirAccess.dir_exists_absolute(TPM_DIR):
		return _c("tpm", "TPM 2.0", FAIL, "No TPM found (%s is missing). Enable fTPM / PTT in the firmware." % TPM_DIR)
	var major := _read_text(TPM_DIR + "/tpm_version_major")
	if major == "":
		# Older kernels: the caps file says "TCG version: 2.0".
		major = "2" if _read_text(TPM_DIR + "/caps").contains("TCG version: 2") else ""
	if major != "2":
		return _c("tpm", "TPM 2.0", FAIL, "A TPM is present but it is not version 2.0 (reports '%s')." % major)
	if not FileAccess.file_exists("/dev/tpmrm0") and not FileAccess.file_exists("/dev/tpm0"):
		return _c("tpm", "TPM 2.0", WARN, "TPM 2.0 found, but no /dev/tpmrm0 device node (quotes will not work).")
	return _c("tpm", "TPM 2.0", OK, "TPM 2.0 present.")


static func _check_secure_boot() -> Dictionary:
	if not DirAccess.dir_exists_absolute("/sys/firmware/efi"):
		return _c("secureboot", "Secure Boot", FAIL, "Not booted in UEFI mode.")
	var b := _read_bytes(SECURE_BOOT_VAR, 8)
	if b.size() < 5:
		return _c("secureboot", "Secure Boot", FAIL, "Secure Boot state could not be read.")
	if b[4] == 1:
		return _c("secureboot", "Secure Boot", OK, "Enabled.")
	return _c("secureboot", "Secure Boot", FAIL, "Disabled.")


static func _check_lockdown() -> Dictionary:
	var t := _read_text("/sys/kernel/security/lockdown")
	if t == "":
		return _c("lockdown", "Kernel lockdown", WARN, "Not available (the kernel has no lockdown, or securityfs is not mounted).")
	if t.contains("[integrity]") or t.contains("[confidentiality]"):
		return _c("lockdown", "Kernel lockdown", OK, t)
	return _c("lockdown", "Kernel lockdown", FAIL, "Off (%s). Root could load unsigned code into the kernel." % t)


static func _check_taint() -> Dictionary:
	var t := _read_text("/proc/sys/kernel/tainted")
	if t == "" or not t.is_valid_int():
		return _c("taint", "Kernel taint", WARN, "Could not read /proc/sys/kernel/tainted.")
	var mask := int(t)
	var fails: PackedStringArray = []
	var warns: PackedStringArray = []
	for bit in TAINT_FAIL.keys():
		if mask & (1 << int(bit)):
			fails.append(String(TAINT_FAIL[bit]))
	for bit in TAINT_WARN.keys():
		if mask & (1 << int(bit)):
			warns.append(String(TAINT_WARN[bit]))
	if not fails.is_empty():
		return _c("taint", "Kernel taint", FAIL, ", ".join(fails))
	if not warns.is_empty():
		return _c("taint", "Kernel taint", WARN, ", ".join(warns))
	return _c("taint", "Kernel taint", OK, "Not tainted." if mask == 0 else "Taint value %d (harmless)." % mask)


static func _check_tracer() -> Dictionary:
	for line in _read_text("/proc/self/status").split("\n"):
		if line.begins_with("TracerPid:"):
			var pid := line.get_slice(":", 1).strip_edges()
			if pid == "0":
				return _c("tracer", "Debugger attached", OK, "None.")
			return _c("tracer", "Debugger attached", FAIL, "Process %s is tracing this game (ptrace)." % pid)
	return _c("tracer", "Debugger attached", WARN, "Could not read /proc/self/status.")


static func _check_preload() -> Dictionary:
	var env := OS.get_environment("LD_PRELOAD")
	if env != "":
		return _c("preload", "Injected libraries", FAIL, "LD_PRELOAD is set: %s" % env)
	var file := _read_text("/etc/ld.so.preload")
	if file != "":
		return _c("preload", "Injected libraries", FAIL, "/etc/ld.so.preload lists libraries: %s" % file.replace("\n", " "))
	return _c("preload", "Injected libraries", OK, "None.")


static func _check_ptrace_scope() -> Dictionary:
	var v := _read_text("/proc/sys/kernel/yama/ptrace_scope")
	if v == "":
		return _c("ptrace", "Process isolation (Yama)", INFO, "Yama is not enabled on this kernel.")
	if v == "0":
		return _c("ptrace", "Process isolation (Yama)", WARN, "ptrace_scope is 0: any program of the same user may attach to the game.")
	return _c("ptrace", "Process isolation (Yama)", OK, "ptrace_scope = %s" % v)


static func _check_baseline(pcrs: Dictionary) -> Dictionary:
	if pcrs.is_empty():
		return _c("pcr", "Boot measurements", WARN, "PCR values are not readable (needs Linux 5.12+ with a TPM 2.0).")
	if not has_baseline():
		return _c("pcr", "Boot measurements", INFO, "No baseline recorded yet. Press Record baseline on a machine you trust.")
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(BASELINE_PATH))
	if typeof(parsed) != TYPE_DICTIONARY or not (parsed as Dictionary).has("pcrs"):
		return _c("pcr", "Boot measurements", WARN, "The baseline file is damaged. Record it again.")
	var saved: Dictionary = (parsed as Dictionary)["pcrs"]
	var changed: PackedStringArray = []
	for k in saved.keys():
		var n := int(String(k))
		if not pcrs.has(n) or String(pcrs[n]) != String(saved[k]):
			changed.append("PCR %d" % n)
	if changed.is_empty():
		return _c("pcr", "Boot measurements", OK, "Match the recorded baseline (%d PCRs)." % saved.size())
	return _c("pcr", "Boot measurements", FAIL, "Changed since the baseline: %s." % ", ".join(changed))


# --- Cheat scans (all read-only) ----------------------------------------------------------------

## Looks at every running process for known cheat tools (see SIGNATURES).
static func _check_processes() -> Dictionary:
	var dir := DirAccess.open("/proc")
	if dir == null:
		return _c("processes", "Cheat tools running", WARN, "Could not read /proc.")
	var sigs := _signatures()
	var me := OS.get_process_id()
	var fails: PackedStringArray = []
	var warns: PackedStringArray = []
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		if dir.current_is_dir() and entry.is_valid_int() and int(entry) != me:
			var comm := _read_text("/proc/%s/comm" % entry).to_lower()
			if comm != "":
				var hit := _match_signature(comm, _cmdline_words(entry), sigs)
				if not hit.is_empty():
					var label := "%s (pid %s, %s)" % [comm, entry, String(hit["kind"])]
					if String(hit.get("level", "fail")) == "fail":
						fails.append(label)
					else:
						warns.append(label)
		entry = dir.get_next()
	dir.list_dir_end()
	if not fails.is_empty():
		return _c("processes", "Cheat tools running", FAIL, ", ".join(fails))
	if not warns.is_empty():
		return _c("processes", "Cheat tools running", WARN, ", ".join(warns))
	return _c("processes", "Cheat tools running", OK, "None found.")


## Looks through the game's own memory map for injected code: libraries loaded from memfd, from deleted files,
## from /tmp or /dev/shm, or with a cheat-tool name.
static func _check_maps() -> Dictionary:
	var text := _read_text("/proc/self/maps", 50000)
	if text == "":
		return _c("maps", "Game memory", WARN, "Could not read /proc/self/maps.")
	var fails: PackedStringArray = []
	var rwx := 0
	for line in text.split("\n"):
		var f := line.split(" ", false)
		if f.size() < 5:
			continue
		var perms := f[1]
		var path := ""
		if f.size() > 5:
			path = " ".join(f.slice(5))
		var low := path.to_lower()
		var bad := ""
		if low.begins_with("/memfd:") or low.begins_with("memfd:"):
			bad = "memfd mapping"
		elif low.ends_with("(deleted)") and low.contains(".so"):
			bad = "library from a deleted file"
		elif (low.begins_with("/tmp/") or low.begins_with("/dev/shm/") or low.begins_with("/var/tmp/")) and low.contains(".so"):
			bad = "library from a temporary folder"
		elif low.contains("/mods/") and low.contains(".so"):
			bad = "native code from a mod folder"
		else:
			for flag in MAP_FLAGS:
				if low.contains(String(flag)):
					bad = "cheat-tool name"
					break
		if bad != "" and fails.size() < 5:
			fails.append("%s: %s" % [bad, path])
		if path == "" and perms == "rwxp":
			rwx += 1
	if not fails.is_empty():
		return _c("maps", "Game memory", FAIL, "; ".join(fails))
	if rwx > 0:
		return _c("maps", "Game memory", WARN, "%d anonymous writable + executable regions (some graphics drivers do this)." % rwx)
	return _c("maps", "Game memory", OK, "No injected libraries found.")


static func _check_modules() -> Dictionary:
	var text := _read_text("/proc/modules", 5000)
	if text == "":
		return _c("modules", "Kernel modules", INFO, "No module list (modules disabled, or not readable).")
	var hits: PackedStringArray = []
	for line in text.split("\n"):
		var mod := line.get_slice(" ", 0).to_lower()
		for flag in MODULE_FLAGS:
			if mod.contains(String(flag)):
				hits.append(mod)
				break
	if hits.is_empty():
		return _c("modules", "Kernel modules", OK, "No suspicious module names.")
	return _c("modules", "Kernel modules", FAIL, "Suspicious module: %s" % ", ".join(hits))


## Virtual input devices (uinput) are how aimbots and macros send fake mouse and keyboard input.
## They are also used by legitimate tools (Steam Input, remote play), so this is a warning, not a failure.
static func _check_input_devices() -> Dictionary:
	var text := _read_text("/proc/bus/input/devices", 5000)
	if text == "":
		return _c("input", "Virtual input devices", INFO, "Input device list not readable.")
	var names: PackedStringArray = []
	for block in text.split("\n\n"):
		if block.contains("/devices/virtual/"):
			for line in block.split("\n"):
				if line.begins_with("N: Name="):
					names.append(line.substr(8).strip_edges().trim_prefix("\"").trim_suffix("\""))
	if names.is_empty():
		return _c("input", "Virtual input devices", OK, "None.")
	return _c("input", "Virtual input devices", WARN, "%s (legitimate tools such as Steam Input also create these)." % ", ".join(names))


## The game program itself must be the same file as when the baseline was recorded.
static func _check_binary() -> Dictionary:
	if not has_baseline():
		return _c("binary", "Game program", INFO, "No baseline recorded yet.")
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(BASELINE_PATH))
	if typeof(parsed) != TYPE_DICTIONARY or not (parsed as Dictionary).has("exe"):
		return _c("binary", "Game program", INFO, "The baseline has no program hash. Record the baseline again.")
	if String((parsed as Dictionary)["exe"]) == _exe_hash():
		return _c("binary", "Game program", OK, "Unchanged since the baseline.")
	return _c("binary", "Game program", FAIL, "The game program changed since the baseline was recorded.")


## Content mods are allowed. This lists them, and rejects native code hidden inside a mod folder, because a
## .so in a mods folder would run inside the game and could edit its memory like a cheat.
static func _check_mods() -> Dictionary:
	var count: Array = [0]
	var native: PackedStringArray = []
	for d in MOD_DIRS:
		_walk_mods(String(d), native, count, 0)
	if not native.is_empty():
		return _c("mods", "Mods", FAIL, "Native code in a mod folder is not allowed: %s" % ", ".join(native))
	if int(count[0]) == 0:
		return _c("mods", "Mods", OK, "No mods installed.")
	return _c("mods", "Mods", OK, "%d mod files found. Content mods are allowed." % int(count[0]))


static func _walk_mods(path: String, native: PackedStringArray, count: Array, depth: int) -> void:
	if depth > 8 or int(count[0]) > 20000:
		return
	var dir := DirAccess.open(path)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		if entry != "." and entry != "..":
			if dir.current_is_dir():
				_walk_mods(path.path_join(entry), native, count, depth + 1)
			else:
				count[0] = int(count[0]) + 1
				if NATIVE_EXT.has(entry.get_extension().to_lower()) and native.size() < 5:
					native.append(path.path_join(entry))
		entry = dir.get_next()
	dir.list_dir_end()


## Adult content mode: cheat-tool warnings (debuggers, tracers, input automation) become failures.
static func _harden(checks: Array) -> void:
	for c in checks:
		var d: Dictionary = c
		if String(d["id"]) == "processes" and String(d["status"]) == WARN:
			d["status"] = FAIL
			d["detail"] = "%s (adult content mode does not allow these)" % d["detail"]


static func _exe_hash() -> String:
	return FileAccess.get_sha256(OS.get_executable_path())


static func _signatures() -> Array:
	var list: Array = []
	for k in SIGNATURES.keys():
		var d: Dictionary = (SIGNATURES[k] as Dictionary).duplicate()
		d["kind"] = String(k)
		list.append(d)
	if FileAccess.file_exists(SIGNATURES_PATH):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(SIGNATURES_PATH))
		if typeof(parsed) == TYPE_DICTIONARY and typeof((parsed as Dictionary).get("signatures")) == TYPE_ARRAY:
			for e in ((parsed as Dictionary)["signatures"] as Array):
				if typeof(e) == TYPE_DICTIONARY:
					list.append(e)
	return list


## The first two words of the command line, lower case. NUL separators become spaces.
static func _cmdline_words(pid: String) -> String:
	var b := _read_bytes("/proc/%s/cmdline" % pid, 512)
	for i in b.size():
		if b[i] == 0:
			b[i] = 32
	var words := b.get_string_from_utf8().strip_edges().to_lower().split(" ", false)
	return " ".join(words.slice(0, 2))


static func _match_signature(comm: String, cmd: String, sigs: Array) -> Dictionary:
	var first := cmd.get_slice(" ", 0).get_file()
	for sig in sigs:
		var d: Dictionary = sig
		for e in (d.get("exact", []) as Array):
			if comm == String(e) or first == String(e):
				return d
		for c in (d.get("contains", []) as Array):
			if comm.contains(String(c)) or cmd.contains(String(c)):
				return d
	return {}


# --- Helpers ------------------------------------------------------------------------------------

static func _c(id: String, label: String, status: String, detail: String) -> Dictionary:
	return {"id": id, "label": label, "status": status, "detail": detail}


static func _finish(checks: Array, pcrs: Dictionary, strict: bool, profile: String) -> Dictionary:
	var clean := true
	for c in checks:
		var s := String((c as Dictionary)["status"])
		if s == FAIL or (strict and s == WARN):
			clean = false
	var pc: Dictionary = {}
	for k in pcrs.keys():
		pc[str(k)] = pcrs[k]
	return {"verdict": CLEAN if clean else NOT_CLEAN, "profile": profile, "checks": checks, "pcrs": pc, "kernel": _kernel(), "time": Time.get_datetime_string_from_system(true)}


static func _kernel() -> String:
	var k := _read_text("/proc/sys/kernel/osrelease")
	return k if k != "" else "unknown"


## Reads a text file line by line. /proc files report a size of 0, so get_as_text() would come back empty.
static func _read_text(path: String, max_lines: int = 2000) -> String:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return ""
	var lines: PackedStringArray = []
	while not f.eof_reached():
		lines.append(f.get_line())
		if lines.size() > max_lines:
			break
	return "\n".join(lines).strip_edges()


static func _read_bytes(path: String, count: int) -> PackedByteArray:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return PackedByteArray()
	return f.get_buffer(count)


static func _join(out: Array) -> String:
	var parts: PackedStringArray = []
	for o in out:
		parts.append(String(o).strip_edges())
	return " ".join(parts)
