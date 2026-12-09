# Avatar Importer (Godot 4.x editor plugin)

Turns an imported avatar (FBX / GLB / GLTF / BLEND) into a playable character scene plus a small test world.

## Install

1. Unzip into your project so you have `res://addons/zetra_blue/avatar_importer/`.
2. Project > Project Settings > Plugins > enable **Avatar Importer**.
3. Drop your avatar file into the project and let Godot import it.

## Use

1. Project > Tools > **Build Playable Avatar...**
2. Pick the avatar file.
3. Optionally pick extra animation files (e.g. separate walk/run/idle FBXs). Cancel to skip.
4. The plugin creates, next to the model:
   - `<name>_player.tscn`: the playable character (collision, camera, controller)
   - `<name>_test.tscn`: a floor, light and the character
5. Open the test scene and press **F6**.

Controls: WASD / arrows move, Shift runs, Space jumps, mouse looks, Esc frees the mouse.

## What it does at runtime

- Finds the AnimationPlayer in the model (or makes one) and merges any extra animation files into it.
- Detects idle / walk / run / jump / fall clips by name. Override them in the Inspector (`anim_idle`, etc.) if auto-detect picks wrong.
- Optionally swaps opaque materials for a simple toon shader (`toon_shading`).
- Optionally builds SpringBoneSimulator3D chains for bones named like tail, ear, hair, wing, ribbon (`spring_bones`, `spring_keywords`).

Select the root node of `<name>_player.tscn` to tweak speeds, camera, clip names and spring settings.

## Known limits

- Written without access to a Godot editor, so it hasn't been run. Expect to fix small things. Errors and warnings print to the Output panel.
- Extra animations only play if their bone names match the avatar's skeleton. Mismatches are listed as warnings.
- Toon shading skips transparent and double-sided materials. It's a basic two-tone shader, not a Poiyomi replacement.
- Spring bones skip single-bone chains. Adjust `spring_keywords` for your rig.
- If the model walks sideways or backwards, change `model_forward_offset_degrees` (try 90, 180, -90).
- Unity-only data (PhysBones, animator controllers, shaders) isn't carried over from VRChat avatars. Use the FBX export.
- Check the avatar's license before using it outside VRChat.
