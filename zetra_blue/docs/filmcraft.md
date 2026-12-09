# FilmCraft

A video editor in the Zetra Blue tab, in the style of Premiere Pro. Written from scratch; projects are `.fcproj` (JSON). Your media files are never changed.

## What needs what
| Works on its own | Needs ffmpeg + ffprobe on the PATH |
|---|---|
| Pictures, titles, colour mattes, WAV / OGG / MP3 audio, the whole timeline, save / open | Video files (preview, proxies), waveforms of video sound, **all export** |

Without ffmpeg a video file imports but shows as offline. With it, a 640 px proxy and the audio are built in the background (status in Project > Info) so playback is smooth. Cache: `user://filmcraft_cache`.

## Layout
Top bar: Import / Edit / Export, menus, project name. Upper row: **Source** (Effect Controls, Audio Clip Mixer, Metadata), **Program**, **Properties** (Essential Graphics, Text). Lower row: **Project** (Media Browser, Libraries, Info, Effects), tools, **Timeline**, level meter.

## Getting started
Press **Open Demo Project** on an empty timeline, or File > Import Media (Ctrl+I) and drag clips from the Project panel onto the timeline. Double-click a clip in the Project panel to load it in Source, set In / Out (I / O), then Insert (,) or Overwrite (.).

## Tools (keys)
V select, A track select forward, B ripple edit, C razor (Shift: all tracks), Y slip, P pen (adds markers), H hand, T type (click a video track to add a title).

## Timeline
Drag a clip to move, drag its edges to trim, Alt ignores the audio / video link, Shift adds to the selection. Snap (S) sticks to edits, the playhead, markers and In / Out. Wheel scrolls, Alt+wheel zooms, Shift+wheel scrolls sideways, middle drag pans. Track headers: lock, eye / mute, solo.

Other keys: Space play, J K L shuttle, arrows step a frame (Shift: a second), Up / Down previous / next edit, Home / End, Ctrl+K add edit, Ctrl+L link, Delete / Shift+Delete (ripple), Ctrl+C / X / V, Ctrl+Z / Shift+Z, M marker, ; lift, ' extract, = / - / \\ zoom.

## Effects and titles
Effect Controls: position, scale, rotation, opacity, brightness / contrast / saturation, volume, fade in / out. Effects tab: double-click to apply presets (B&W, brightness, fades, gain). Titles: Type tool, Graphics and Titles menu, or Libraries; edit text, size, colour in the Text tab. Speed is in Properties (video / audio change length).

## Timeline tracks (v2.47.0)
A new sequence has no tracks. Drag a clip in and the first track is made. Drag onto the top edge of the top video track, or the bottom edge of the video / audio group (or below all tracks), to make a new track there; the same works when moving clips already on the timeline. Effects, intros and the other boxes are templates only (nothing to create yet).

## Panel layout (v2.46.0)
Bottom-left panel: **Media** with four buttons (Libraries, Info, Media, Projects) and **Effects** with six (Effects, Intros, Outros, Fonts, Audio, Text). **Intros** are video openings, **Text** holds the animated titles. Also **Outros, Lower Thirds, Overlays, Backgrounds, Social** (v2.46.0, 15 / 15 / 15 / 15 / 9 boxes, same drag / double-click use as Intros). Fonts and Audio are coming soon.

## Intros (video openings) and Text (animated titles) (v2.45.0)
**Effects > Intros** holds 60 video openings: full-frame sequences, about 6 seconds, that fill the picture (light rings, colour panels, warp speed, a countdown, fireworks, a retro sunset, doors opening and so on) and then reveal your title and an optional subtitle. They are in 20 groups of 3. Each box plays the opening on a loop. Drag one onto the timeline to add it where you let go, or double-click to add it at the playhead; then change the title and subtitle in Properties. Openings export frame by frame (needs ffmpeg).

**Effects > Text** holds the 60 animated title styles (these used to be called intros): grouped Rise & Drop, Slides & Zooms, Type & Reveal, Glitch & Neon, Decode, Flips & Swings, Orbit & Scatter, Pop & Wave, Speed. Drag one onto the timeline or double-click it.

Libraries presets and files dragged in from your computer are also added where you drop them on the timeline (text files `.txt` / `.md` / `.srt` become titles). Video Effects, Video Transitions, Audio Effects and Audio Transitions are small boxes with a looping demo; drag them onto a clip or double-click to apply.

## Export
File > Export Media (Ctrl+M): H.264 MP4, VP9 WebM, GIF, PNG sequence or WAV; size, range (whole sequence or In to Out), quality, audio on / off. Titles are drawn by Godot and overlaid by ffmpeg. Export Frame saves the current frame as a PNG.

## Meter
Peak bars from the waveform data, plus approximate M / S / I loudness and peak while playing (not a certified LUFS meter).

## Effects for sci-fi, horror and psychological horror
Project panel > Effects now has **Sci-Fi**, **Horror** and **Psychological** groups. Select a video, picture or colour matte clip and double-click an effect: it is added to the clip's Effect Controls under **Effects**, each with its own On box, settings and an x to remove it. You can stack as many as you like (they run in the order added).
- Sci-Fi: Hologram, Night Vision, Thermal Vision, Glitch, CRT Monitor, Chromatic Aberration, Pixelate, Cyber Grade (teal and orange), Signal Loss.
- Horror: Film Grain, VHS Tape, Flicker, Dark Vignette, Dead Color, Found Footage, Strobe Flash.
- Psychological: Heartbeat, Double Vision, Dream Warp, Lens Distortion, Dream Blur, Breathing Zoom, Camera Shake, Negative, Reality Tear.
The preview shows each effect exactly. The export builds ffmpeg filters that match as closely as ffmpeg allows: Pixelate, Film Grain, Flicker and Negative export the same; most others are approximations; Breathing Zoom and Reality Tear are preview only. The render dialog lists which of your effects are approximated or left out. Effects move with time (flicker, glitch, heartbeat...), measured from the start of the clip. "Reset effects" in the Effects tab also removes them.

## Limits
No keyframes, nested sequences, speed ramps or transitions beyond fades yet. Source code: `filmcraft/` (filmcraft_editor.gd and the fc_ files).
