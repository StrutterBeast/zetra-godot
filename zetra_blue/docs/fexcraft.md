# FexCraft: build your own shader

FexCraft is the shader-making editor in the **Zetra Green** tab. You do not write code: you stack effects, watch the picture change, and Zetra Blue writes a normal Godot `.gdshader` for you. It is written from scratch in GDScript and runs inside the editor like the other Craft tabs.

The layout follows how ArtCraft's scene editor works (build the look first, generate after): a left **Stack** outliner with an eye and a lock on every row, a live preview in the middle, an inspector on the right, an add menu and a prompt-style quick-add bar on top. FexCraft does not use any ArtCraft code or art, and it has no AI: the quick-add bar is a keyword list.

## Using it

1. **+ Add effect** (or type words in the quick-add bar, e.g. `retro vhs`, `anime outline`, `burn away`, `crt`) adds a layer under the selected one.
2. Click a layer to edit it in the **Inspector**: sliders and colours change the preview at once, without recompiling.
3. Eye = show / hide, lock = freeze (blocks edits, moving and delete), arrows = move, copy = duplicate, minus = delete.
4. **Original** (toggle) shows the picture without the shader. **Picture** picks any PNG / JPG / WebP to preview on; empty uses a built-in badge with transparency.
5. **Code** tab shows the generated shader; **Copy code** copies it.
6. **Save / Open** use `.fexcraft` project files (JSON, format 1). **Export .gdshader** writes `<project name>.gdshader` next to the project (default `res://fexcraft/untitled.gdshader`). Assign it as the shader of a `ShaderMaterial` on any Sprite2D, TextureRect or ShaderPolygon2D.
7. **Animate it** on the timeline at the bottom of the same screen (see below). There is no separate Animate tab or tool any more.

Keys (when the tab is shown): Ctrl+Z / Ctrl+Y or Ctrl+Shift+Z undo / redo (60 steps, dragging one slider is one step), Ctrl+D duplicate, Del delete, Alt+Up / Alt+Down move.

## How the stack becomes a shader

Layers run top to bottom, in two phases:

1. **Distort** layers bend the sampling coordinate (`uv`): Wave, Ripple, Pixelate, Shake, Glitch slices, Mirror.
2. The picture is sampled once at the bent `uv`.
3. **Colour** layers change the colour: Tint, Brightness / Contrast, Hue shift, Saturation, Posterize, Gradient map, Toon bands, Chromatic split, Scanlines, Vignette, Outline, Dissolve, Opacity.

So a Distort layer below a Colour layer still runs first; order only matters inside each phase. Hidden layers are left out of the code completely. Each parameter becomes a uniform named `fx<layer id>_<name>` with `hint_range` (floats) or `source_color` (colours), so the Godot inspector picks them up.

The result is a `shader_type canvas_item` shader (2D). It does not make 3D materials.

## Adding your own effect

Open `fexcraft/fexcraft_modules.gd` and add an entry to `MODULES`: a title, category, stage (`"uv"` or `"color"`), parameters, and a few lines of shader code where `{p}` stands for the layer's uniform prefix. Inside `uv` code you can change `uv`; inside `color` code you can change `col` and sample `TEXTURE`. Shared helper functions go in `FUNCS` and are listed in the module's `funcs`. Nothing else needs changing.

## Notes and limits

- Tested by compiling and rendering every effect alone and all together on Godot 4.4.1 (OpenGL compatibility renderer), and by parse-checking the editor scripts. The tab itself has not been clicked through by a person yet.
- Project files from other sources are checked on load: unknown effects are skipped and out of range values are clamped.
- Not there yet: easing curves between keys, node-graph view, 3D (spatial) shaders, texture or vector parameters, drag-and-drop reordering, masks.

## Animating (the timeline)

FexCraft is both the shader maker and the shader animator. The timeline sits under the stack, preview and inspector.

1. Every parameter in the Inspector ends with a keyframe diamond (`◇`) and a clear button (`✕`). Move the time slider, set the value, press the diamond. `◆` means there is a key at this exact time, `◈` means the parameter has keys elsewhere.
2. Between keys, numbers and colours blend smoothly. Before the first key and after the last, the value is held.
3. Once a parameter has keys, changing its value at the current time updates (or adds) the key there.
4. **Play / Pause**, **⏮** (back to 0), the time slider, **Length (s)** and **FPS** control playback.
5. **Export PNG frames** renders `frame_0000.png` ... with transparency into a folder you choose (up to 900 frames).
6. **Save / Open**: keys, length and FPS are stored in the same `.fexcraft` project as the stack. Older `.fexcraft` files open as before, just without keys.
7. Keyframes and undo / redo work together; deleting an effect deletes its keys, duplicating copies them.

The preview and the PNG export read time from the timeline instead of the shader's `TIME`, so scrubbing and exporting give the same frames every time. **Export .gdshader** keeps the real `TIME`, so Wave, Ripple, Shake, Glitch and Scanlines still run by themselves in your game, but keyframes are not part of a `.gdshader`: use the PNG frames, or animate the uniforms yourself with an AnimationPlayer.

## Shader source: animate any shader file

The **Shader source** row under the project row chooses what the preview and timeline work on:

- **Effect stack** (default): the effects you stack here.
- A **Polygon Shader** from the list (wave, gradient, dissolve, scanlines, poiyomi_toon), or **your own `.gdshader`** (type a `res://` path and press Enter, or Browse), for example one made by the Unity shader converter.

With a file selected, the Stack panel shows a note, the Inspector lists the shader's float, int, bool and colour uniforms (vector and texture ones are skipped), and every one has a keyframe diamond. Play, scrub and Export PNG frames work the same. `TIME` is replaced by the timeline time, `poly_min` / `poly_size` are filled in for you. **Use effect stack** goes back; your stack is untouched meanwhile. Project files remember the source and its values. Switching to another shader drops the keys of the old one. **Export .gdshader** does nothing for a file source because it already is a file.

Old `.fexanim` files and shader-animation `.effectcraft` files (v2.0) are not opened any more.

For motion graphics, text, shapes and compositing, use EffectCraft in the Zetra Blue tab.
