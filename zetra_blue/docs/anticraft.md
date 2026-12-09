# AntiCraft

A clean-environment check for **Linux**, anchored in the **TPM 2.0** chip. Open the **Zetra Red** tab and click **AntiCraft**.

It only **reads**. It never changes, mounts, loads or installs anything in the operating system. Its own files go in `user://anticraft/`. There is no Windows code path: on another OS every check fails with "unsupported platform".

## What it checks

| Check | Clean when | Fails when |
|---|---|---|
| TPM 2.0 | `/sys/class/tpm/tpm0` reports version 2 | no TPM or TPM 1.2 |
| Secure Boot | EFI variable says enabled | disabled or not UEFI |
| Kernel lockdown | `integrity` or `confidentiality` | `none` (warning if the kernel has no lockdown) |
| Kernel taint | not tainted (warns for proprietary / out-of-tree / unsigned modules, such as NVIDIA) | forced module load / unload, bad page, user taint |
| Debugger | `TracerPid` is 0 | something is ptrace-attached to the game |
| Injected libraries | no `LD_PRELOAD`, empty `/etc/ld.so.preload` | either is set |
| Yama | `ptrace_scope` 1 or higher | (warning at 0) |
| Cheat tools running | no known memory editor or injector process (scanmem, GameConqueror, PINCE, Cheat Engine / ceserver, Frida) | one is running (debuggers, tracers and xdotool-style tools only warn) |
| Game memory | no library mapped from memfd, a deleted file, /tmp or /dev/shm, or with a cheat-tool name | any of those (warning for writable + executable anonymous regions) |
| Kernel modules | no module with a cheat or rootkit name | one is loaded |
| Virtual input devices | none | (warning only) uinput devices, which aimbots and macros use; Steam Input and remote play do too |
| Game program | same file hash as when the baseline was recorded | the file changed |
| Boot measurements | PCRs 0-5 and 7 match your recorded baseline (record it also saves the game program hash) | any PCR changed (info until a baseline exists) |

Verdict: **clean** when nothing fails. Tick **Strict** to make warnings count too.

## Adult content games and mods

In the AntiCraft tab, set **Adult content game** (or set Project Setting `zetra/anticraft/content_mode` to `adult`). Standard is the default.

| | Standard | Adult content |
|---|---|---|
| Mods that change the game (art, text, scenes, scripts, .pck) in `user://mods` or `res://mods` | allowed | allowed |
| Native code (`.so`, `.dll`, `.dylib`, `.gdextension`) inside a mod folder | not allowed | not allowed |
| Memory editors and injectors (Cheat Engine, scanmem, PINCE, Frida) | game does not start | game does not start |
| Debuggers, tracers, input-automation tools (gdb, strace, xdotool) | warning | game does not start |
| Injected libraries, changed game program, bad boot measurements | game does not start | game does not start |

The rule is simple: a mod may change **what the game contains**, never **the running game**. Anything that edits or hooks memory counts as cheat software.
AntiCraft does not check anyone's age and does not restrict adult content itself; this switch only sets the cheat rules.

## Adding your own cheat signatures

New tools appear all the time. Create `user://anticraft/signatures.json` (Godot's user data folder for the project):

```json
{"signatures": [{"kind": "memory_editor", "level": "fail", "exact": ["mytool"], "contains": ["mytool-x64"]}]}
```
`exact` matches the process name; `contains` matches inside the name or the first two words of its command line. `level` is `fail` or `warn`.

## Baseline

On a machine you trust, press **Record baseline**. Record it again after a legitimate firmware or boot loader update. PCRs are read from `/sys/class/tpm/tpm0/pcr-sha256/` (Linux 5.12 or newer).

## In a game

```gdscript
func _ready() -> void:
	AntiCraft.require_clean()          # quits when not clean
	# or: var report := AntiCraft.run_checks(); print(AntiCraft.to_text(report))
```

## TPM quote (for your server)

Needs `tpm2-tools` and access to `/dev/tpmrm0` (usually group `tss`).
1. **Create attestation key** once per machine. Enrol `user://anticraft/ak.pub` (and the EK certificate chain) on your server.
2. Your server sends a random **nonce** (hex).
3. **Create quote**: the TPM signs PCRs 0, 2, 4, 7 with the nonce. Send the message, signature and PCRs to your server, which verifies the signature with `ak.pub`, checks the nonce, and compares the PCR digest with the value it expects.

## Honest limits

- Checks inside the game process can be patched out by a determined cheater. The TPM quote checked **on your server** is the part that is hard to fake. Without a server this is a strong first filter, not a guarantee.
- The tool list only knows names. A renamed or custom tool will not match it; the memory-map, input-device and server-side checks are what catch those.
- It cannot see cheats that run outside the checked list (for example a hardware device or a screen reader on another machine).
- Run in Godot: the editor accepted this version.

## Cloud tab

The AntiCraft tab has two tabs: **Checks** (everything above) and **Cloud**.

**Cloud** sends this machine's TPM quote to **your own verification server** and shows the answer. We do not run a server and never receive this data.

1. Type your server address (https only; http is allowed for localhost or 127.0.0.1 while testing) and press **Save address**. Only the address is saved, in your Godot editor settings, not in the project.
2. Press **Create attestation key** once per machine and enrol `ak.pub` on your server.
3. Press **Send to cloud**. It asks your server for a nonce, the TPM signs it with the boot measurements, and the quote is posted back. Nothing is sent until you press the button.

Your server needs two routes:
- `GET /nonce` returns a random hex string (plain text, or `{"nonce": "..."}`).
- `POST /verify` receives JSON `{"nonce", "message", "signature", "pcrs", "verdict", "checks": [{"label", "status"}]}` (base64 for the quote parts). It checks the signature with the enrolled `ak.pub`, checks the nonce is the one it issued, compares the PCR digest with what it expects, and answers with a 2xx status to accept the machine. "Include check results" adds `verdict` and `checks`; the checks carry only each check's name and status, no process names or file paths.

In a game, the same client works at runtime:

```gdscript
var cloud := preload("res://addons/zetra_blue/anticraft/anticraft_cloud_client.gd").new()
add_child(cloud)
var result: Dictionary = await cloud.verify("https://anticheat.example.com")
if not result["ok"]:
	get_tree().quit(1)
```

The checks still run on the player's machine, so a determined cheater can patch the game; the server's verdict on the TPM quote is the part that is hard to fake. Run in Godot: not run yet; the Cloud tab and client are new in v2.52.9.
