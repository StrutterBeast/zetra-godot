# PaintCraft (Zetra Blue tab, drop-in tool)

Paint PBR textures straight onto a 3D model, then export them for Godot or other engines.

Files (all in `paintcraft/`): `paintcraft_editor.gd` (the tool and its window, the file the tab looks for), `pc_doc.gd` (layers, undo, compositing), `pc_brush.gd` (brush stamps), `pc_mesh.gd` (finding the UV under the mouse, built-in shapes), `pc_export.gd` (export presets, .tres writer). Same drop-in rule as the Blecraft tool: if `paintcraft_editor.gd` exists the PaintCraft button appears in the Zetra Blue tab; delete it and the button is gone.

## Using it
- **Mouse in the 3D view:** left = paint, right = orbit, middle = pan, wheel = zoom, Alt + left = orbit. Click the view once for the keyboard.
- **Keys:** B brush, E eraser, G fill, I picker, X symmetry, [ ] brush size, Ctrl+Z undo, Ctrl+Y or Ctrl+Shift+Z redo.
- **Tools:** Brush, Eraser (removes paint from the current layer so lower layers show), Fill (fills the whole current layer with the ticked channel values), Picker (reads all channels under the cursor). Brush size is in screen pixels and is converted to texels where you paint. Size, opacity, hardness, spacing.
- **Channels:** tick Base color, Roughness, Metallic, Height, Emission. One stroke paints every ticked channel with its own value (colour picker or slider). Height 0.5 is flat, higher is raised. Height feeds a generated normal map ("Bump" slider).
- **Layers:** Add, Duplicate, Delete, Up, Down, Clear ticked. Name, Visible, Opacity, Blend (Normal, Add, Subtract, Multiply). Top of the list is on top.
- **Model:** built-in Sphere, Cube, Cylinder, Torus, Capsule, Plane; Import model (.glb, .gltf, .fbx, .obj, mesh resource, first mesh found); Use selected node (MeshInstance3D from the scene tree). The mesh needs UV coordinates, with no overlapping islands if you want separate paint.
- **Texture size:** 512 to 4096. Changing it resamples existing paint and clears undo.
- **View:** Material (lit), or a single channel: Base color, Roughness, Metallic, Height, Normal, Emission.
- **Project files:** New, Open, Save, Save as (`.paintcraft`, layers stored as PNG).

## Export
Folder and name, then a preset:

| Preset | Files |
|---|---|
| Godot | albedo, roughness, metallic, normal, emission |
| Generic | base, normal, roughness, metallic, height, emission |
| glTF ORM | base, normal, orm (occlusion R, roughness G, metallic B), emission |
| Unity | base, normal, metal_smooth (metallic RGB, smoothness in alpha), height |
| Unreal | base, DirectX normal (green flipped), orm |

**Godot material (.tres) + textures** writes the Godot preset and a `StandardMaterial3D` file that uses them; drag it onto a mesh. Textures are PNG.

## How it works (short)
Each layer keeps one RGBA image per channel. Strokes ray-cast the mouse onto the mesh (Godot's `TriangleMesh`), read the UV of the hit triangle and stamp a soft round brush into the layer image. For every channel a hidden viewport stacks the layers on the GPU (opacity, blend mode); the result is read back into the textures of the 3D material. A second pass turns the height result into a normal map.

## Not in this version
Layer masks, clone and blur tools, stencils and brush textures, decals and text, baking (curvature, ambient occlusion), seam padding / dilation on export, painting directly in a 2D UV view, an HDR environment picker. All good next steps.

## Originality
Written from scratch. It was planned from what a 3D PBR texture painter does; no code, shaders or assets from ArmorPaint or any other program are used.

## Screen layout (v2.33.0)
Menu row, tool options row (Size, Flow, Hardness, Spacing), tool column, 3D viewport and 2D texture viewport side by side, Layers on the right with the Properties - Paint, Texture Set Settings and Export tabs below it, and a status bar. The two small buttons on the far right show or hide the Layers and Properties panels. The 2D view paints straight onto the texture (symmetry applies to the 3D view only).
