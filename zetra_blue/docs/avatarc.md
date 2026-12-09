# AvatarC (avatar construction)

Zetra Green tab, **AvatarC** button. It exists only while `avatarc/avatarc_editor.gd` exists; delete the file to remove the tool.

Open (or build) an avatar scene in Godot's editor; AvatarC works on the scene root. **Build avatar from model...** makes a playable avatar from a .glb/.gltf/.fbx first.

Everything AvatarC adds goes under one child node called **AvatarC**, and every change can be undone with Ctrl+Z.

## Layout
Left: the avatar's bone tree (search, multi-select; marks D = dynamic bone, S = squish, C = collider) and a checklist. Right: tabs.

- **Bones**: pick bones, choose a preset (Hair, Tail, Ears, Cloth, Soft) and add a DynamicBone chain; Auto-detect finds hair/tail/ear chains by name; Squish presets (Belly, Chest, Cheeks, Thigh, Tail tip); optionally turn off the Avatar Importer's own spring bones; remove.
- **Colliders**: add a humanoid collider set (sized to the avatar), a single collider (radius, height, fit to bone), and assign colliders to dynamic bones.
- **Toggles**: adds VRCFury, one toggle per mesh, show/hide from selected nodes, blend-shape toggles; list, flip or remove.
- **Locomotion**: Gogo Loco (+ menu), default input keys, tuning values.
- **SPS**: plug from a selected mesh, socket on the selected bone (offset, axis), SPS Unity package importer.
- **Unity / VRC**: SPS importer, VRC Bridge converter, Add VRC Rig, Validate, Export for Unity.

## SquishBone node
`SquishBone` (Node3D): `skeleton_path`, `bone`, `axis`, `stretch`, `spring`, `damping`, `response`, `volume`, `max_deviation`, `colliders`. The bone stretches and squashes with acceleration while keeping volume.

## AvatarCLink
Added with Gogo Loco when the avatar came from the Avatar Importer: Gogo moves the body, the link keeps the importer's camera and animation states working.
