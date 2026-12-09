# FBX Support

When a NEW `.fbx` file is added to the project, Zetra Blue asks:

- **Convert to Godot format (.glb)**: writes `<name>.glb` next to the FBX. The FBX is kept (delete it yourself if you like).
- **Keep as-is (Blender / default)**: does nothing; Godot's normal importer keeps handling the FBX.

Tick **Remember my choice for this project** to stop being asked. Undo that with Project > Tools > **Zetra Blue: Reset FBX prompt**.
You can also convert on demand: Project > Tools > **Zetra Blue: Convert FBX to GLB...**

Notes
- Existing FBX files are not prompted; only files added after Zetra Blue is first enabled in a project.
- Choices are stored in `res://.zetra_blue/fbx_choices.json` (you may want it in .gitignore).
- Godot 4.7.2 imports FBX natively (ufbx).
- Converting needs the FBX to be imported by Godot first; the plugin does this automatically.
- A real `.blend` file can't be written without Blender, so "Blender / default" means leaving the file untouched.
