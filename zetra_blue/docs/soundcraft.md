# SoundCraft (Zetra Blue tab)

A tiled music workstation written from scratch in `addons/zetra_blue/sound/` (clean-room: no code, samples, icons or branding from any other program). **It opens completely blank**: no channels, notes, clips or coloured strips until you add them.

## Layout
- **Menu bar**: FILE, EDIT, ADD, PATTERNS, VIEW (show / hide each panel), OPTIONS, TOOLS, HELP. Transport next to it: PAT / SONG switch, Play, Stop (Space), clock, BPM, pattern list, master volume.
- **Browser** (left): Current project, Recent files, Plugin database (double-click an instrument to add it), Channel presets, Mixer presets, Humanise, Demo projects, Templates, and file folders (Scores, Backup, Clipboard files, Envelopes, Misc, Packs, Project bones, Recorded, Rendered, Sliced audio, Soundfonts, Speech). Folder contents come from `res://soundcraft/<folder>/`; double-click a `.wav` to open it in the wave editor or a `.sndcraft` to load it.
- **Channel rack** (top left): on / off LED, volume, pan, name, 16 steps per channel. Right-click a name for Piano roll, Rename, Clone, Delete and instrument type.
- **Playlist** (top right): 8 tracks x 32 bars. Left-click or drag paints the selected pattern, right-click erases. A green line shows the playhead in SONG mode.
- **Piano roll** (bottom left): C3 to B5 over the 16-step pattern, for the selected channel, with a **velocity lane** (Control) underneath: drag the bars.
- **Mixer** (bottom right): Master plus one strip per channel (volume, pan, mute, solo), and a **Slots** panel for the selected channel's insert effects: low-pass, high-pass, echo. The **Wave editor** tab sits next to it.

## Instruments
Kick, Snare, Hi-hat, Clap, and sine / square / saw / triangle synths, and Sample channels (from the wave editor).

## Wave editor
Open WAV (8 / 16 / 24 / 32-bit and float, to mono 44.1 kHz), drag to select, wheel to zoom; Cut, Copy, Paste, Delete, Trim, Undo; effects: Amplify, Normalize, Fades, Reverse, Invert, Silence, Echo, Low-pass, High-pass, Speed; Export WAV. **Bounce song / pattern** renders your music into it; **Use as sample** makes a sample channel (saved in `soundcraft/sliced_audio/`).

## Files
Projects are `.sndcraft`. Every Save also writes `soundcraft/backup/<name>_backup.sndcraft`. Song exports default to `soundcraft/rendered/`.

## Instruments (the Plugin database)
Browser > Plugin database now has **Keys and strings**: Grand piano, Electric piano, Drawbar organ, Plucked string (guitar), Glass bell, String ensemble; and **Synths**: Synth bass, Synth lead, Warm pad (and the basic waves). They are also in the ADD menu, the channel's Type menu and as presets (Grand piano, Piano with room, Electric piano, Drawbar organ, Pluck bass, String ensemble, Guitar pluck, Glass bell, Synth lead, Warm pad). They are made by sound synthesis inside SoundCraft: no samples, and no VST, AU or CLAP plugins (hosting those needs native code that a Godot script cannot provide).

## Plugins (File > Settings...)
FILE > **Settings...** opens the Plugins window. **Add plugin...** copies the files you pick into `res://soundcraft/plugins/`; the plugin then appears in Browser > Plugin database (under Added synths / samples / Script plugins), the ADD menu, "+ Add channel" and a channel's right-click Type menu. Adding one opens a **plugin window** with its knobs (sliders, drop-downs, Play C4). Knob changes belong to that channel and are saved in the project; **Save knobs into plugin** writes them into the plugin file as the new defaults.

| File | What it becomes |
|---|---|
| `.sndplug` kind `synth` | two oscillators (sine / square / saw / triangle / noise), detune, ADSR, low-pass, volume |
| `.sndplug` kind `sample` | WAV files mapped over the keyboard (regions with lo / hi / root key) |
| `.sndplug` kind `effect` | an insert-effect recipe (`fx`: `lp`, `hp`, `echo`, `echo_mix`), listed under Mixer presets |
| `.wav` | a one-sample instrument (plays at its own pitch on C4) |
| `.sfz` | a sample instrument; `sample`, `key`, `lokey`, `hikey`, `pitch_keycenter`, `default_path` are read, WAV files only |
| `.gd` | a script plugin: `plugin_info() -> Dictionary` (`name`, `sustained`, `params`: list of `{id, label, min, max, step, value}`) and `voice(pitch, hold_frames, params) -> PackedFloat32Array` (mono, 44100 Hz). Adding one asks for confirmation because the script runs in the editor. |
| `.vst3` `.clap` `.dll` `.so` `.dylib` | listed greyed out only: Godot scripts cannot host native audio plugins (that needs a GDExtension) |

**FL Studio and other programs:** their plugin and project files (`.flp`, `.fst`, native plugins) are not read. Export the sound as a `.wav` or an `.sfz` and add that, or write a `.sndplug`. Example synth plugin:
```json
{"format": "sndplug", "version": 1, "id": "warm_saw", "name": "Warm Saw", "kind": "synth",
 "params": {"wave": "saw", "wave2": "square", "mix": 0.3, "detune": 7, "attack": 0.02, "release": 0.4, "cutoff": 5000}}
```

## Playing and recording live
- **KEYS** (transport bar): play the selected channel with the computer keyboard. Z S X D C V G B H N J M start at C4, Q 2 W 3 E R 5 T 6 Y 7 U at C5; `[` and `]` change octave.
- **MIDI**: plug in a MIDI keyboard or controller and switch MIDI on. Notes (with velocity) and the sustain pedal work. OPTIONS > Show MIDI keyboards lists what Godot found.
- **REC**: arm it, pick the instrument's channel and press Play. The pattern loops with a click, and what you play is written into the piano roll at the nearest step (drum channels switch their steps on). Recorded notes are heard from the next loop start.
- **Audio input** (guitar, bass or microphone through an audio interface): OPTIONS > Record from audio input (start / stop) records into the wave editor. It needs Project Settings > Audio > Driver > Enable Input and an editor restart; OPTIONS > Next audio input device chooses the device.
- If a project has no channel yet, playing a key adds a Grand piano.

## Limits
Songs render offline (a second or two) and then play, so edits are heard on the next Play. No automation. Patterns are 16 steps. Step-sequencer hits play C4. No MIDI file import or export yet.
