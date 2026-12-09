# Polygon Shaders (Godot 4.x)

1. Copy `addons/zetra_blue/polygon_shaders` into your project's `addons/` folder.
2. Project > Project Settings > Plugins > enable **Polygon Shaders**.
3. Add a **ShaderPolygon2D** node, draw a polygon, pick a `Preset`
   (Wave, Gradient, Dissolve, Scanlines, **Poiyomi Toon**, **Poiyomi Pro**, or Custom + your own Shader).

Shader uniforms appear in the inspector under "Shader Parameter".
Every shader receives `poly_min` / `poly_size` (polygon bounds), so
`(VERTEX - poly_min) / poly_size` gives a 0..1 coordinate across the polygon.

## Poiyomi Toon / Pro

Based on **Poiyomi Toon 10.0.27** from <https://github.com/poiyomi/PoiyomiToonShader>
(MIT, see `POIYOMI_LICENSE.txt`). Poiyomi's real shader is ~70k lines of 3D-only HLSL, so it can't be
translated; instead `shaders/poiyomi_toon.gdshader` is a 2D port that uses **Poiyomi's own property
names and defaults** (`_Color`, `_MainTex`, `_ShadowColor`, `_RimLightColor`, `_EmissionColor`, ...),
verified against the GitHub source.

| Preset | What it does |
|---|---|
| **Poiyomi Toon** | The bundled 2D port. |
| **Poiyomi Pro** | Same port, but uses the shader in `Poiyomi Pro Shader` (see below). Empty = falls back to the Toon port and prints a warning. |

**Pro is paid (Patreon) and isn't in the GitHub repo, so it can't be bundled.** To use yours:
Project > Tools > **Convert Unity/VRChat Shader...** > pick your Pro `.shader` > assign the generated
`.gdshader` to `Poiyomi Pro Shader`. The converter copies your file's defaults into the port. Pro-only
properties that the open-source shader doesn't have are ignored.
The same converter handles Poiyomi Toon 9.x/10.x files (Toon, World, Two Pass, URP, Lil Fur, ...).

**Ported:** base color/texture/tint, alpha mode + cutoff, color adjust + hue shift, toon lighting
(`_LightingMode`: TextureRamp, Multilayer Math, Wrapped, Flat), rim light, matcap, emission, normal map.
`_Mode` Additive/Multiply values become a `render_mode`.

**Not ported:** outlines, PBR/reflections, glitter, AudioLink, distortion, stencils, anything needing a mesh, camera or world position.

**2D caveat:** a polygon has no normals, so lighting/rim/matcap use a synthetic dome normal across the
polygon bounds. Tune with `poly_bulge` (0 = flat), `poly_light_dir`, `poly_light_color`. Default
`_LightingMode` is Flat (Poiyomi's default), so set it to *Multilayer Math* to see toon shading.
The bundled preset defaults `_Mode` to Fade (2) so transparent textures stay transparent; Poiyomi's own default is Opaque (0).

Unity stores a material's actual values in its `.mat`, not the `.shader`. The converter only sees shader
defaults, so re-enter your material's values in the inspector.
Thry-locked/optimized shaders (`Hidden/Locked/...`) have values baked into code; convert the unlocked original.

## Unity / VRChat shader import (best effort, any shader)

1. Copy the Unity `.shader` file into your project.
2. Project > Tools > **Convert Unity/VRChat Shader...** and pick it.
3. A `.gdshader` is written next to it. Assign it to a ShaderPolygon2D (Preset = Custom).

Converted: Properties -> uniforms, fragment body, tex2D/lerp/frac/saturate/_Time, blend modes.
Not convertible (reported as warnings): geometry shaders, GrabPass, surface/lit shaders,
custom vertex transforms, matrix math, AudioLink, Unity macros.
`i.uv` becomes `local_uv` (0..1 across the polygon); change it to `UV` if your polygon has proper UVs.
The final `return` becomes `COLOR = ...`; early returns are reported (Godot forbids `return` in fragment()).
