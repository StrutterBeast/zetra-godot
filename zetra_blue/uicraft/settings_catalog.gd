@tool
extends RefCounted
## Every setting the UICraft Settings screen can offer. One row per setting:
##   [id, label, kind, default, extra, on_by_default, applied_automatically]
## kind: "t" on/off box, "s" slider (extra = [min, max, step]), "o" list (extra = choices; the value is the index),
##       "audiodev" / "res" / "lang" are filled in by the game when it runs.
## "Applied automatically" = the engine does it for you. Otherwise your game reads the value:
##   GameSettings.get_value("id")  and listens to  GameSettings.setting_changed(id, value).

const GROUPS := [
	["audio", "Audio", [
		["mute_unfocused", "Mute when the window loses focus", "t", false, [], true, true],
		["audio_device", "Output device", "audiodev", 0, [], true, true],
		["speaker_mode", "Speaker mode", "o", 0, ["Stereo", "Headphones", "Surround 5.1", "Surround 7.1"], false, false],
		["mono_audio", "Mono audio", "t", false, [], false, false],
		["dynamic_range", "Dynamic range (night mode)", "o", 0, ["Full", "Reduced", "Night"], false, false],
		["music_during_gameplay", "Music during gameplay", "t", true, [], false, false],
	]],
	["graphics", "Graphics", [
		["fullscreen", "Fullscreen", "t", false, [], true, true],
		["borderless", "Borderless window", "t", false, [], true, true],
		["resolution", "Resolution", "res", 0, [], true, true],
		["vsync", "VSync", "t", true, [], true, true],
		["fps_limit", "Frame rate limit", "o", 0, ["Unlimited", "30", "60", "90", "120", "144", "165", "240"], true, true],
		["show_fps", "Show FPS counter", "t", false, [], true, true],
		["brightness", "Brightness", "s", 1.0, [0.5, 1.5, 0.01], true, true],
		["quality", "Quality preset", "o", 2, ["Low", "Medium", "High", "Ultra", "Custom"], true, true],
		["render_scale", "Render scale (3D)", "s", 1.0, [0.5, 1.0, 0.05], true, true],
		["upscaler", "Upscaling", "o", 0, ["Bilinear", "FSR 1", "FSR 2"], true, true],
		["aa", "Anti-aliasing", "o", 0, ["Off", "FXAA", "MSAA 2x", "MSAA 4x", "MSAA 8x", "TAA"], true, true],
		["shadows", "Shadow quality", "o", 2, ["Off", "Low", "Medium", "High", "Ultra"], true, true],
		["texture_quality", "Texture quality", "o", 3, ["Low", "Medium", "High", "Ultra"], true, true],
		["aniso", "Anisotropic filtering", "o", 2, ["Off", "2x", "4x", "8x", "16x"], true, true],
		["object_detail", "Object detail (LOD)", "o", 2, ["Low", "Medium", "High", "Ultra"], true, true],
		["view_distance", "View distance", "s", 1.0, [0.25, 1.5, 0.05], true, true],
		["effects_detail", "Effects / particle detail", "o", 2, ["Low", "Medium", "High"], true, true],
		["ao", "Ambient occlusion", "t", true, [], true, true],
		["bloom", "Bloom / glow", "t", true, [], true, true],
		["ssr", "Screen-space reflections", "t", true, [], true, true],
		["volumetric", "Volumetric fog", "t", true, [], true, true],
		["dof", "Depth of field", "t", true, [], true, true],
		["motion_blur", "Motion blur", "s", 0.0, [0.0, 1.0, 0.05], true, false],
		["fov", "Field of view", "s", 75.0, [50.0, 120.0, 1.0], true, false],
		["camera_bob", "Camera bob / head bob", "t", true, [], false, false],
		["film_grain", "Film grain", "t", false, [], false, false],
		["chromatic", "Chromatic aberration", "t", false, [], false, false],
		["hdr", "HDR output", "t", false, [], false, false],
	]],
	["controls", "Controls", [
		["mouse_sens", "Mouse sensitivity", "s", 1.0, [0.1, 3.0, 0.05], true, false],
		["aim_sens", "Aim / zoom sensitivity", "s", 1.0, [0.1, 3.0, 0.05], false, false],
		["pad_sens", "Controller look sensitivity", "s", 1.0, [0.1, 3.0, 0.05], true, false],
		["deadzone", "Controller dead zone", "s", 0.2, [0.0, 0.6, 0.01], true, false],
		["invert_x", "Invert look X", "t", false, [], true, false],
		["invert_y", "Invert look Y", "t", false, [], true, false],
		["mouse_accel", "Mouse acceleration", "t", false, [], false, false],
		["raw_input", "Raw mouse input", "t", true, [], false, false],
		["vibration", "Controller vibration", "t", true, [], true, false],
		["vibration_strength", "Vibration strength", "s", 1.0, [0.0, 1.0, 0.05], true, false],
		["hold_sprint", "Hold to sprint (off = toggle)", "t", true, [], true, false],
		["hold_aim", "Hold to aim (off = toggle)", "t", true, [], true, false],
		["hold_crouch", "Hold to crouch (off = toggle)", "t", true, [], false, false],
		["auto_sprint", "Auto sprint", "t", false, [], false, false],
		["aim_assist", "Aim assist", "o", 1, ["Off", "Low", "Full"], false, false],
		["touch_layout", "Touch controls layout", "o", 0, ["Default", "Left handed", "Large buttons"], false, false],
		["gyro", "Gyro aiming", "t", false, [], false, false],
	]],
	["interface", "Interface", [
		["language", "Language", "lang", "", [], true, true],
		["ui_scale", "UI scale", "s", 1.0, [0.5, 2.0, 0.05], true, true],
		["hud_scale", "HUD scale", "s", 1.0, [0.5, 1.5, 0.05], true, false],
		["ui_opacity", "HUD opacity", "s", 1.0, [0.1, 1.0, 0.05], true, false],
		["show_hud", "Show HUD", "t", true, [], true, false],
		["crosshair", "Crosshair", "o", 0, ["Default", "Dot", "Cross", "Circle", "Off"], false, false],
		["subtitles", "Subtitles", "t", false, [], true, false],
		["subtitle_size", "Subtitle size", "o", 1, ["Small", "Medium", "Large", "Extra large"], true, false],
		["subtitle_bg", "Subtitle background", "t", true, [], true, false],
		["subtitle_names", "Show speaker names", "t", true, [], false, false],
		["text_size", "Text size", "o", 1, ["Small", "Medium", "Large", "Extra large"], true, false],
		["name_plates", "Name plates size", "o", 1, ["Off", "Small", "Medium", "Large"], false, false],
		["cursor_size", "Cursor size", "o", 0, ["Normal", "Large", "Extra large"], false, false],
		["units", "Units", "o", 0, ["Metric", "Imperial"], false, false],
		["time_format", "Clock format", "o", 0, ["24 hour", "12 hour"], false, false],
		["tooltips", "Show tooltips", "t", true, [], false, false],
		["button_prompts", "Button prompts", "o", 0, ["Auto", "Keyboard", "Xbox", "PlayStation", "Switch"], false, false],
	]],
	["accessibility", "Accessibility", [
		["colorblind", "Colour-blind mode", "o", 0, ["Off", "Protanopia", "Deuteranopia", "Tritanopia"], true, true],
		["colorblind_strength", "Colour-blind strength", "s", 1.0, [0.0, 1.0, 0.05], false, true],
		["high_contrast", "High contrast UI", "t", false, [], true, false],
		["reduce_motion", "Reduce motion", "t", false, [], true, false],
		["photosensitive", "Photosensitivity mode (no flashes)", "t", false, [], true, false],
		["camera_shake", "Camera shake", "s", 1.0, [0.0, 1.0, 0.05], true, false],
		["game_speed", "Game speed", "s", 1.0, [0.25, 2.0, 0.05], true, true],
		["difficulty", "Difficulty", "o", 1, ["Story", "Easy", "Normal", "Hard", "Brutal"], true, false],
		["assist_mode", "Assist mode (more health, slower enemies)", "t", false, [], false, false],
		["narration", "Screen reader / narration", "t", false, [], true, false],
		["tts_chat", "Read chat aloud (text to speech)", "t", false, [], false, false],
		["stt_chat", "Voice to text for chat", "t", false, [], false, false],
		["qte_alt", "Skip or simplify quick-time events", "t", false, [], true, false],
		["hold_to_press", "Replace button mashing with holding", "t", false, [], false, false],
		["gore", "Blood and gore", "o", 2, ["Off", "Reduced", "Full"], true, false],
		["strobe_warning", "Show warnings before intense scenes", "t", true, [], false, false],
		["sound_cues", "Visual cues for important sounds", "t", false, [], false, false],
		["dyslexia_font", "Dyslexia friendly font", "t", false, [], false, false],
		["one_handed", "One-handed mode", "t", false, [], false, false],
	]],
	["online", "Online", [
		["chat_size", "Chat text size", "o", 1, ["Small", "Medium", "Large"], false, false],
		["chat_opacity", "Chat opacity", "s", 0.8, [0.1, 1.0, 0.05], false, false],
		["chat_timestamps", "Chat timestamps", "t", false, [], false, false],
		["profanity_filter", "Profanity filter", "t", true, [], false, false],
		["chat_channels", "Who can message me", "o", 0, ["Everyone", "Friends", "Nobody"], false, false],
		["voice_mode", "Voice chat", "o", 1, ["Off", "Push to talk", "Open mic"], false, false],
		["mic_sens", "Microphone sensitivity", "s", 0.5, [0.0, 1.0, 0.05], false, false],
		["mic_volume", "Microphone volume", "s", 1.0, [0.0, 1.0, 0.05], false, false],
		["voice_volume", "Voice chat volume", "s", 1.0, [0.0, 1.0, 0.05], false, false],
		["auto_translate", "Auto-translate chat", "t", false, [], false, false],
		["streamer_mode", "Streamer mode (hide names and codes)", "t", false, [], false, false],
		["show_ping", "Show ping", "t", false, [], false, false],
		["notifications", "Notifications", "t", true, [], false, false],
		["allow_invites", "Allow invites", "o", 0, ["Everyone", "Friends", "Nobody"], false, false],
		["online_status", "Show online status", "o", 0, ["Online", "Away", "Appear offline"], false, false],
		["crossplay", "Crossplay", "t", true, [], false, false],
		["region", "Server region", "o", 0, ["Auto", "Americas", "Europe", "Asia", "Oceania"], false, false],
		["pvp_flag", "PvP", "t", false, [], false, false],
		["party_privacy", "Party privacy", "o", 0, ["Open", "Friends", "Invite only"], false, false],
		["block_list", "Blocked players list", "t", true, [], false, false],
	]],
	["gameplay", "Gameplay", [
		["autosave", "Autosave", "t", true, [], true, true],
		["tutorial_hints", "Tutorial hints", "t", true, [], true, false],
		["auto_loot", "Auto pick up loot", "t", false, [], false, false],
		["damage_numbers", "Damage numbers", "t", true, [], false, false],
		["enemy_bars", "Enemy health bars", "t", true, [], false, false],
		["minimap", "Minimap", "o", 1, ["Off", "On", "Rotating"], false, false],
		["quest_markers", "Quest markers", "t", true, [], false, false],
		["objective_hints", "Objective hints", "o", 1, ["Off", "Some", "Always"], false, false],
		["pause_unfocused", "Pause when the window loses focus", "t", false, [], true, true],
		["confirm_quit", "Confirm before quitting", "t", true, [], false, false],
		["auto_target", "Auto target", "t", false, [], false, false],
		["lock_on", "Target lock-on", "o", 0, ["Toggle", "Hold"], false, false],
		["cutscene_skip", "Allow skipping cutscenes", "t", true, [], false, false],
		["screenshake_hit", "Hit feedback (hit stop)", "t", true, [], false, false],
		["telemetry", "Share anonymous usage data", "t", false, [], false, false],
	]],
]


static func all_items() -> Array:
	var out: Array = []
	for g in GROUPS:
		for it in g[2]:
			out.append(it)
	return out


## The same data as plain dictionaries, written into ui_config.json for the game to read.
static func as_json() -> Array:
	var out: Array = []
	for g in GROUPS:
		var items: Array = []
		for it in g[2]:
			items.append({"id": it[0], "label": it[1], "kind": it[2], "def": it[3], "extra": it[4], "on": it[5], "auto": it[6]})
		out.append({"id": g[0], "title": g[1], "items": items})
	return out
