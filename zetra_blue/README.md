# Zetra Blue v2.2.1 (Godot 4.7.2 and newer)

One plugin that bundles VRChat-style avatar tools and a visual novel builder. Enable **Zetra Blue** once in
Project > Project Settings > Plugins; everything below comes with it.

| Module | What you get | Docs |
|---|---|---|
| Zetra tabs | Six main-screen tabs next to 2D / 3D / Script, one per colour, left to right: **Blue** (PhotoCraft, LightCraft, VectorCraft, EffectCraft, FilmCraft, Zia), **Red** (DotCraft, DazCraft, DeckCraft, AntiCraft), **Green** (FexCraft, Animator, Textures, VN Builder), **White** (miscellaneous: Overview), **Gray** (Terrain / VR bridge: Terrain3D, OpenXR), **Black** (experimental, coming soon). Copy all six `zetra_*` folders; enabling Zetra Blue turns the rest on | docs/studio.md |
| AntiCraft | Linux-only clean-environment check in the **Red** tab, anchored in the TPM 2.0: Secure Boot, kernel lockdown, taint, debugger, injected libraries, boot measurements, optional TPM quote for your server. Read-only | docs/anticraft.md |
| DotCraft | Spreadsheet editor in the **Red** tab: ten ribbon tabs, 150+ formulas, charts, conditional formatting, filters, validation, macros, command palette, `.dotcraft` files, CSV and PDF export | docs/dotcraft.md |
| DazCraft | Word-style word processor in the **Red** tab (BitCraft menu): ribbon, rulers, pages, styles, tables, pictures, TOC, comments, mail merge, ink, shapes, charts, columns, Track Changes, spelling, mail merge, macros, `.dazcraft` / `.docx` / `.txt` / `.md` / `.html`, PDF export | docs/dazcraft.md |
| DeckCraft | PowerPoint-style presentation editor in the **Red** tab (BitCraft menu): home screen with themes, ribbon, slide panel, text boxes, shapes, pictures, tables, charts, audio / video, pen drawing, notes, comments, transitions, animations, slide show, `.deckcraft` files, PDF and .pptx export | docs/deckcraft.md |
| Animator / Textures / Terrain + VR | Unity-style animation state machine (.animated files, AnimatedController node), drag and drop texture browser, Terrain3D + OpenXR bridge (not bundled) | docs/animator.md |
| Visual Novel Builder | Scenes, characters, dialogue, choices, variables and conditions, with undo/redo, in the tab; `VNPlayer` plays the result; Project > Tools > Zetra Blue: Visual Novel Builder | docs/visual_novel.md |
| PhotoCraft | Layered paint editor in the tab: brush, eraser, fill, colour picker, layers with opacity and blend modes, PNG import / export, .photocraft project files | docs/craft.md |
| VectorCraft | Full vector editor in the tab: Bezier pen, shapes, text, gradients and meshes, Pathfinder, blends, repeat, envelope, perspective grid, 3D revolve, dimensions, artboards, layers, SVG import / export, .vectorcraft project files | docs/craft.md |
| FexCraft | Build your own shader by stacking effects (or load a Polygon Shader / your own .gdshader), preview it live, keyframe any parameter on a timeline, export a .gdshader or PNG frames (shader maker and animator in one tool) | docs/fexcraft.md |
| FilmCraft | Video editor, Premiere style: Source / Program monitors, multi-track timeline, razor / ripple / slip tools, titles, fades, colour, audio mixer and level meter, export with ffmpeg | docs/filmcraft.md |
| EffectCraft | Motion graphics and compositing, After Effects style: compositions, layers, keyframes, text animators, effects, RAM preview and a render queue | docs/craft.md |
| LightCraft | Lightroom-style photo editor: filmstrip, ratings / flags, histogram, Light / Color / Effects / Detail / Optics / Calibration, crop, presets, history, export; edits are non-destructive | docs/craft.md |
| Zia | Acrobat-style window; lay out pages (text, rectangles, lines, images) and export real PDF files; PDF Info for existing PDFs; .zia project files | docs/craft.md |
| Patch notes | Every version, what changed | docs/PATCH_NOTES.md |
| Avatar Importer | Project > Tools > Build Playable Avatar... (FBX/GLB to playable character) | docs/avatar_importer.md |
| Dynamic Bones | `DynamicBone`, `DynamicBoneCollider` nodes | docs/dynamic_bones.md |
| Polygon Shaders | `ShaderPolygon2D` node, Poiyomi Toon port, Project > Tools > Convert Unity/VRChat Shader... | docs/polygon_shaders.md |
| VRC Bridge | Add Rig / Validate / Export for Unity / Import .unitypackage (Project > Tools) | docs/vrc_bridge.md |
| VRCFury | `VRCFury` node for avatar toggles | script header in vrcfury/vrcfury.gd |
| FBX Support | Popup when a new .fbx is added: convert to Godot format (.glb) or keep default. Tools menu: Convert FBX to GLB... / Reset FBX prompt | docs/fbx_support.md |
| Self-Check / Licenses | Tools menu: Zetra Blue: Self-Check, Zetra Blue: About & Licenses | docs/THIRD_PARTY.md |
| Gogo Loco | `GogoLoco`, `GogoLocoMenu` etc. for CharacterBody3D; default keys added to the Input Map on enable | docs/gogo_loco.md |

## About other companies' formats

Zetra is not affiliated with or endorsed by Microsoft, Google, Adobe or Unity. Support for their formats is optional and only added where there is a clear basis to do so.

If you'd like a format supported, ask politely through the company's official channels. If they say no, that's final. Harassment of any company, its staff, or anyone else is not tolerated in this community, and I do not condone it. Anyone who does it will be removed.

Install: copy `addons/zetra_blue` and the five colour folders (`zetra_red`, `zetra_green`, `zetra_white`, `zetra_gray`, `zetra_black`) into your project's `addons/` folder.

Notes
- Polygon Shaders is the newer 1.2.0 version (with Poiyomi); the older copy inside the VRC Bridge bundle was dropped.
- Built on Godot 4.7.2; runs on 4.7.2 and newer (4.8+) with no warning, older versions get one (see studio/compat.gd). It was last run headless on Godot 4.4.1, before this retarget, and has not been run on 4.7.2 yet. The older modules have not been exercised by hand yet; expect to fix small things.
- Related community plugins (not bundled): Unidot Importer by V-Sekai (full .unitypackage import), FBX Batch Importer by Tydorius.

v1.3: bug fixes (wrong Gogo Loco link, VRCFury blendshape toggles hiding their mesh, spring-bone tip length), PhysBone ranks in the validator, license review (docs/THIRD_PARTY.md).

v1.4: new Zetra Blue editor tab (layout idea borrowed from Dialogic 2's tab) with an Overview page and a Visual Novel Builder (`VNStory`, `VNPlayer`). Fixes: a type-inference parse error in vrc_bridge/vrc_validator.gd that stopped the VRC Bridge module from loading on Godot 4.4, and a Self-Check false alarm for scripts without @tool.

v1.5: Visual Novel Builder gets undo / redo (buttons plus Ctrl+Z / Ctrl+Y, 100 steps), story variables (`Set Variable` event, `{name}` in dialogue), conditions (`If` event with a true / false jump, and a "show only if" condition on every choice option), and the checker understands the new events. `VNPlayer` gained `variables`, `set_variable()`, `get_variable()` and a `variable_changed` signal, and `start()` takes `reset_variables`. Story files are now format 2; format 1 files still load. Run in Godot: the editor accepted it.

v1.6: new PhotoCraft and VectorCraft editors in the Zetra Blue tab (see docs/craft.md). They are small original tools written from scratch, inspired by what layer-based photo editors and vector editors do; no code or files from any commercial program are used. First version. Run in Godot: the editor accepted it.

v1.7: new EffectCraft and Zia editors, and patch notes (docs/PATCH_NOTES.md, also in the Overview page). Run in Godot: the editor accepted it.

v1.7.2: PhotoCraft rebuilt with the PhotoCraft desktop layout (welcome page, menu bar, options bar, toolbox, Color / Properties / Layers docks) using the Godot editor theme. Checked in a headless Godot 4.4.1 editor with a scripted test (painting, undo, selection, crop, filters, layers, save / open).

v2.1.0: five new workspace tabs (Red, Green, White, Gray, Black). FexCraft and the VN Builder moved to Green, Overview to White. See docs/studio.md. Run in Godot: the editor accepted it.

v2.1.1: FexCraft can animate any .gdshader again (Polygon Shaders or your own) from a new Shader source row, in the same merged screen.


v2.2.0: Animator (.animated) and Textures in Zetra Green, Terrain / VR bridge in Zetra Gray. See docs/animator.md. Run in Godot: the editor accepted it.


v2.2.1: Godot 4.7.2 only. Version check with a warning and a Self-Check line on any other version.

v2.4.0: Zia gets an Acrobat-style window and LightCraft is new (Lightroom-style photo editor). See docs/PATCH_NOTES.md. Run in Godot: the editor accepted it.
