# Dynamic Bones (Godot 4)

1. Copy `addons/zetra_blue/dynamic_bones` into your project, enable it in Project Settings > Plugins.
2. Add a `DynamicBone` node, set `skeleton_path` and `root_bone` (e.g. a hair or tail root).
3. Tune damping / elasticity / stiffness / inertia / gravity. Add `DynamicBoneCollider`
   nodes (under BoneAttachment3D nodes on the body) for collision.
4. Coming from VRChat: Unity DynamicBone values can be loaded with
   `apply_unity_dynamic_bone(dict)`; PhysBones with `apply_physbone(dict)`.

Notes: use one DynamicBone node per chain root. Branching chains work, with each bone
aimed at its first child. Godot 4.7.2 also ships a built-in SpringBoneSimulator3D.
