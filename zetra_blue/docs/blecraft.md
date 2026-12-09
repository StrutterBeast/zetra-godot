# Blecraft workspaces

Blecraft follows Blender's default window and workspace tabs. The tools inside are built in Godot; Blender itself is only used through the Blender Bridge (File menu).

| Tab | Mode | What you can do |
|---|---|---|
| Layout | Object | Move / rotate / scale, outliner, properties, Add menu (Cube, Sphere, High-res Sphere, Cylinder, Plane) |
| Modeling | Edit | Select vertices or faces, transform with the tool column, Extrude Faces, Subdivide, Delete Faces, Flip Normals |
| Sculpting | Sculpt | Draw, Smooth, Inflate, Pinch, Grab; radius, strength, Ctrl to subtract |
| UV Editing | Edit | Unwrap (Box, Planar, Sphere, Cylinder, Lightmap pack), select and move UVs, scale, flip, fit, checker preview |
| Texture Paint | Paint | Draw, Erase, Soften, Fill on the mesh or in the image view, Save PNG to res://blecraft_textures |
| Shading | Object | Node material editor, shown live on the object |
| Animation | Pose | Dope sheet, keyframes for location / rotation / scale, interpolation, export a Godot Animation |
| Rendering | Object | Godot render of the camera view, or a real Blender render (Eevee, Cycles, Workbench) of a project .blend |
| Compositing | Object | Node post-processing of the last render or the live view, with a viewer |
| Geometry Nodes | Object | Node-built geometry with a spreadsheet; Apply bakes it into the mesh |
| Scripting | Object | Python in your real Blender, templates, saved scripts in res://blecraft_scripts |

Tips
- Mesh tools need a mesh object selected in the Outliner. Edit Mode and Sculpt Mode take over left click in the 3D view; middle mouse still orbits.
- Sculpting needs many triangles. Use Add > High-res Sphere, or Subdivide in Edit Mode.
- Rendering with Blender and Scripting need the Blender program set: File > Blender Bridge > Detect.
- Scripts only run when you press Run; .blend files are opened with scripts and drivers disabled.
- Renders go to res://blecraft_renders, animations to res://blecraft_animations.
- The viewport hides the grid and the camera/light markers from renders (they sit on a separate layer).
