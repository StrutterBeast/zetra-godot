# SPS for Godot 4: plug / socket deformation and Unity package import

Two tools in one addon. Needs **Godot 4.3+**.

1. **Plug and socket.** A `SpsPlug` mesh bends along a curve to follow a nearby `SpsSocket`, then runs straight into it. The socket can stretch the surrounding body mesh open around the plug. It is all done in a vertex shader, so there are no blendshapes or animations to set up. This is the same idea as VRChat's SPS/DPS-style systems, written from scratch for Godot; it contains no Unity code or assets.
2. **Unity `.unitypackage` importer.** Unpacks a Unity package into your project and converts what Godot can use.

## Install

1. Included in Zetra Blue; nothing to copy.
2. Project → Project Settings → Plugins → enable it. That adds **Project → Tools → SPS: Import Unity Package...**

`SpsPlug` and `SpsSocket` work without enabling the plugin.

## Plug and socket

```
MeshInstance3D  (body: the mesh that should stretch)
Node3D          (SpsSocket, placed at the opening)

SpsPlug         (a MeshInstance3D itself: the plug mesh)
```

**Rules (same as SPS):**
- The plug mesh's **origin is its base**, and it runs away from the origin along `mesh_axis` (default +Z). You get a warning in the editor if most of the mesh is behind its origin.
- The socket's `inward_axis` (default +Z) points **from the opening into the body**.
- A plug is attracted to a socket when they share a `channel_mask` bit, the entry is within `max_angle_degrees` of the plug's axis, and the entry is closer than the plug's length plus `engage_margin`.

### SpsPlug

| Property | What it does |
|---|---|
| `mesh_axis` | Which local axis the plug extends along. All six work (checked by rendering each). |
| `plug_length`, `plug_radius` | 0 = measured from the mesh bounds. |
| `channel_mask` | Which sockets can attract it. |
| `engage_margin` | Metres beyond the plug length where it starts to bend. |
| `full_engage_at` | Fraction of the length at which it is fully bent. |
| `max_angle_degrees` | Cone around the plug axis that counts. |
| `convert_materials` | Upgrade StandardMaterial3D surfaces at runtime (below). |

Read-only values: `engage`, `insertion`, `active_socket`, `world_radius`.

### SpsSocket

| Property | What it does |
|---|---|
| `inward_axis` | Direction into the body. |
| `depth` | How far a plug may go in (metres). If the plug is longer, it shortens so the tip stops here. |
| `ring_radius` | Resting radius of the opening. |
| `body_mesh` | The mesh to stretch. Empty = guide only, nothing stretches. |
| `deform_reach`, `rim_pull`, `max_stretch` | Size and feel of the stretch. |
| `channel_mask` | Which plugs it accepts. |

Read-only: `openness`.

### Materials

At runtime, the plug mesh and the socket's `body_mesh` get their `StandardMaterial3D` surfaces swapped for an SPS `ShaderMaterial` (`shaders/sps.gdshader`). Albedo, normal, emission, metallic, roughness, UV scale/offset, alpha scissor / blend and double-sided carry over. Other BaseMaterial3D features (rim, clearcoat, detail maps ...) do not.

Each mesh gets **its own** material copy, because the deformation values live in the material. Nothing is converted inside the editor, so your scene file is never changed.

**Your own shader?** Add this to any spatial shader:

```glsl
#include "res://addons/zetra_blue/sps/shaders/sps_deform.gdshaderinc"
void vertex() { sps_apply(VERTEX, NORMAL); }
```

The nodes drive the `sps_*` uniforms for you.

Uses plain uniforms, so it does not depend on instance uniforms (which the Compatibility renderer lacks). Rendering was verified in the Compatibility renderer; Forward+ and Mobile use the same shader code but were not run.

### Not included
- Collision or physics between plugs and sockets. This only moves vertices.
- Skinned (skeleton) meshes as the plug or body: not tested. The deformation runs in the mesh node's local space.
- One active socket per body mesh at a time; the last one to write wins.
- Bending the plug's own base: the base stays where the node is.

## Unity package importer

**Project → Tools → SPS: Import Unity Package...**, pick the `.unitypackage`, choose a destination (default `res://unity_import`). Files land in a sub-folder named after the package.

Command line (good for big packages):

```
godot --headless --path <project> -s res://addons/zetra_blue/sps/tools/import_unitypackage.gd -- <file.unitypackage> [res://dest]
```

| In the package | What happens |
|---|---|
| Textures: png jpg tga bmp webp exr hdr svg dds | Copied. Godot imports them. |
| Models: fbx obj gltf glb dae blend | Copied. Godot 4.3 imports FBX natively. |
| Audio: wav ogg mp3 | Copied. |
| `.mat` materials (text YAML) | Converted to `StandardMaterial3D` `.tres`, textures re-linked by GUID. |
| Everything else (scripts, shaders, prefabs, scenes, animations, controllers, psd/tif ...) | Kept under `_unity_source/` with a `.gdignore`, so you can read it but Godot won't compile or import it. |

Materials map: main texture + colour, normal map and scale, emission, occlusion, metallic, smoothness (→ roughness), cutout / transparent modes, culling, tiling and offset. It recognises the usual property names used by Unity Standard, URP/HDRP Lit, lilToon and Poiyomi. Anything else is listed in the import report.

**What it cannot do (be aware):**
- **Prefabs, scenes and avatar setups are not converted.** A plug or socket configured in Unity (VRCFury components, DPS lights, etc.) has to be recreated with `SpsPlug` / `SpsSocket` in Godot.
- Unity shaders and C# scripts cannot be translated; Poiyomi/lilToon looks will be approximated by a standard material.
- Materials are not auto-assigned to imported FBX meshes (Unity keeps that mapping in `.meta` files). Assign the `.tres` files yourself.
- If a normal map looks wrong, set **Normal Map → Enabled** in that texture's Import tab.
- `.mat` files saved as binary can't be read. In Unity set Project Settings → Editor → Asset Serialization to **Force Text** and re-export.
- Packages whose decompressed size exceeds about 2 GB won't load.
- Paths inside a package that try to escape the destination folder (`..`) are rejected and listed as skipped.

Only import packages you are licensed to use.
