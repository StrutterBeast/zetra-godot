# ObCraft (Zetra Red > StreamingCraft)

An OBS-style scene designer, laid out like OBS Studio: a menu bar, docks and a status bar. A **scene** is a stack of **sources**, and a scene can contain other scenes.

**Menu bar:** File (Save, Check, Build, Settings), Edit, View (Studio Mode, status bar, scale to window), Docks (show or hide each dock), Profile, Scene Collection, Tools, Help.

**Docks**
- **Scenes** (top left): `+` add, `-` remove, rename, up and down. Double-click a scene to rename it.
- **Sources** (bottom left): the sources of the scene with a Visible tick box. `+` picks the type (Image, Text, Colour, Video, Audio input, Audio output, Scene), `-` removes, the gear opens **Properties** (name, value, X / Y / width / height, visible, volume), up and down change the order (the top of the list is drawn on top). Right-click for a menu.
- **Preview** (middle): the canvas at the size you set. Drag a source to move it. Zoom - / + and **Scale to Window** are under it, with the selected source and a **Properties** button.
- **Audio Mixer**: one strip per audio or video source, with a fader, dB readout and Mute.
- **Scene Transitions**: Fade, Cut, Swipe, Slide, Fade to Color or Luma Wipe, and a duration in ms. Written to the OBS file.
- **Controls**: Start Streaming, Start Recording and Start Virtual Camera add or remove those parts of the output **plan** (ObCraft does not record or stream by itself). **Studio Mode** shows Preview and Program side by side with a Transition button. **Settings** holds the canvas size, FPS, mode, encoder, bitrate, container, service, server and record folder.

**Problems:** File > Check lists errors (two sources with one name, a scene that contains itself, a scene that does not exist) and warnings (missing files, sources outside the canvas) in a Problems window.

**Build** (File menu) checks, then writes `res://obcraft/obcraft.json` (what ObCraft reopens) and `res://obcraft/obs_scene_collection.json`. In OBS Studio use **Scene Collection > Import** and pick the second file. The OBS file is experimental.

ObCraft does not use the other Zetra tools and they do not use it.
