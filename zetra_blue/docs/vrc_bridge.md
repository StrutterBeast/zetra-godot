# VRC Bridge (Godot 4.7.2)

One hub that connects **Avatar Importer**, **Dynamic Bones** and **Polygon Shaders** for VRChat-style avatars. It doesn't change those plugins; it finds them by class name and uses them, and skips a feature (with a warning) if one is missing.

## Install

Included in Zetra Blue; just enable the one plugin.

## Workflow

1. Build the avatar with Avatar Importer (Project > Tools > Build Playable Avatar...).
2. Open `<name>_player.tscn`, then Project > Tools > **VRC Bridge: Add Rig to Open Avatar**.
   This adds a `VRCRig` node and writes `<name>_player.vrcbridge.json` next to the scene, pre-filled with tail/ear/hair/wing/ribbon chains (it reads `spring_keywords` from the avatar root).
3. Edit the JSON, save, press F6.
4. **VRC Bridge: Validate Open Avatar** shows VRChat performance ranks and missing humanoid bones.
5. **VRC Bridge: Export for Unity** writes `<name>_player_vrc.glb` and `<name>_player.vrc_unity.json`.

## Importing a .unitypackage (no Unity needed)

`tools/unity2godot.py` reads a `.unitypackage` directly (it's just a gzipped tar) and translates it. Run it from **Project > Tools > VRC Bridge: Import .unitypackage...** or from a terminal:

```
python addons/zetra_blue/vrc_bridge/tools/unity2godot.py MyAvatar.unitypackage /path/to/godot_project
```

Needs Python 3 only (no extra packages). What it does:

- Copies assets to `res://unity_import/Assets/...` (scripts/DLLs are skipped).
- `.mat` -> `.tres` StandardMaterial3D (albedo, normal, emission, metallic/smoothness, cutout, cull). Custom Unity `.shader` materials are listed under `shaders` in the manifest, so Add Rig converts them with Polygon Shaders.
- Prefabs: reads DynamicBone, DynamicBoneCollider, VRC PhysBone, VRC PhysBoneCollider and the avatar descriptor's viseme blend shapes (matched by serialized field names, not script GUIDs, since those differ per package).
- `.anim` clips: GameObject on/off curves and `blendShape.*` curves become `toggles`.
- Spots GoGo Loco / VRCFury / Modular Avatar paths and sets `unity_addons`. They still only run in Unity.
- Writes `<model>_player.vrcbridge.json` next to the model, the exact name Avatar Importer's scene will have, so **Add Rig** picks it up as "your existing manifest".

Then: build the avatar from the imported model with Avatar Importer, run Add Rig, validate, and export as before. `tools/make_test_package.py` (in the bundle root) builds a tiny fake package for testing.

Limits: prefabs aren't turned into scenes (the model is); animator controllers and VRChat menus aren't translated; imported `.tres` materials aren't wired to the model's material slots (map them in the model's Import dock); `.psd` textures need converting; packages that nest prefab variants or use Unity's binary serialization (non-YAML) are skipped with a note. Tested only against a synthetic package, not real avatars.

## How the three plugins are used

| Plugin | What the bridge does with it |
|---|---|
| Avatar Importer | Reads `spring_keywords` to suggest chains; turns its built-in spring bones off when Dynamic Bones takes over (both would write the same bones). |
| Dynamic Bones | Creates `DynamicBone` chains and `DynamicBoneCollider`s (under `BoneAttachment3D`) from the manifest, using its `apply_unity_dynamic_bone` / `apply_physbone`. |
| Polygon Shaders | Converts Unity `.shader` files with its converter, then re-wraps the result as a 3D (spatial, unshaded) shader for avatar materials. Its `ShaderPolygon2D` draws the in-game toggle menu backdrop. |

## Manifest example

```json
{
  "format": "vrc_bridge/1",
  "avatar": "Fox",
  "unity_addons": { "gogoloco": true, "gogoloco_nsfw": false, "vrcfury": true, "modular_avatar": false },
  "dynamic_bones": [
    { "m_Root": "Tail_01", "m_Damping": 0.15, "m_Elasticity": 0.1, "m_Stiffness": 0.1, "m_Radius": 0.03, "m_Gravity": [0, -0.2, 0] }
  ],
  "physbones": [
    { "rootTransform": "Hair_Back_01", "pull": 0.2, "spring": 0.6, "immobile": 0.1, "stiffness": 0.2, "radius": 0.03, "gravity": 0.05, "colliders": ["head"] }
  ],
  "colliders": [
    { "id": "head", "bone": "Head", "radius": 0.1, "height": 0.0, "offset": [0, 0.05, 0] }
  ],
  "shaders": { "Body": "res://shaders/MyToon.shader" },
  "toggles": [
    { "name": "Hat", "type": "visibility", "mesh": "Hat" },
    { "name": "Smile", "type": "blendshape", "mesh": "Face", "blendshape": "Smile" }
  ],
  "visemes": { "aa": "vrc.v_aa", "oh": "vrc.v_oh" }
}
```

- Chains without a `colliders` list are affected by every collider in the scene.
- `shaders` keys match a material name or mesh name. Unity `.shader` files are converted to `.avatar.gdshader` when you run Add Rig, and the manifest is updated to point at the saved copy.
- Toggle menu opens with Tab in game.

## What this does not do

- **It can't upload to VRChat.** Uploading needs Unity and the VRChat SDK. GoGo Loco, VRCFury and Modular Avatar run in Unity only. The export records which ones you want (plus the GoGo Loco repo, https://github.com/Franada/goloco) but nothing here installs or applies them yet.
- Don't turn on both `gogoloco` and `gogoloco_nsfw`; they conflict in Unity.
- Only triangles and bones limits were checked against VRChat's docs. Skinned meshes, meshes and materials limits are in `vrc_validator.gd` (`LIMITS`) and should be double-checked.
- Humanoid bone detection is name-based and approximate.
- The Unity shader conversion is best effort. Surface/lit shaders, GrabPass, geometry shaders and AudioLink won't convert (warnings are listed). Poiyomi and lilToon will mostly fall back to Avatar Importer's toon shader.
- None of this has been run in a Godot editor. Expect to fix small things; errors print to the Output panel.
