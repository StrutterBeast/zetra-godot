# SPS (plug and socket) in Zetra Blue

Merged from the SPS addon v1.0.0. Files are in `addons/zetra_blue/sps/`; no separate plugin to enable.
- **SpsPlug** and **SpsSocket** nodes appear in Add Node (see `sps/README.md` for properties).
- **Project > Tools > SPS: Import Unity Package (.unitypackage)...** converts textures, models, audio and `.mat` files. This is separate from **VRC Bridge: Import .unitypackage...**, which also reads prefabs / bones; use whichever fits.
- Custom shaders: `#include "res://addons/zetra_blue/sps/shaders/sps_deform.gdshaderinc"` then call `sps_apply(VERTEX, NORMAL);`.
- Command line: `godot --headless --path <project> -s res://addons/zetra_blue/sps/tools/import_unitypackage.gd -- <file.unitypackage> [res://dest]`
