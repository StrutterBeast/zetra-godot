# Gogo Loco for Godot 4

A locomotion layer for `CharacterBody3D`, built the way VRChat's Gogo Loco is set up:
**parameters → menu → controller/animator**. Needs Godot 4.7.2.

Gogo Loco itself is by franada for VRChat. This is an independent Godot take on the same idea and uses none of its assets.

## What you get

- **Stances:** stand, crouch, prone, sit. The capsule resizes smoothly and you can't stand up under a low ceiling.
- **Flight:** fly in the direction you look, jump = up, crouch key = down, run key = boost.
- **Lock movement:** freezes you in place.
- **Tuning sliders:** walk speed, jump height, fly speed, view height.
- **In-game menu:** toggles, buttons, sliders and submenus, authored as resources.
- **AnimationTree mirroring:** every parameter is copied into your `AnimationTree`.

## How it maps to VRChat

| VRChat | Here |
|---|---|
| Expression parameters | `GogoParams` (`loco.params`) |
| Expression menu | `GogoMenu` resource |
| Menu control (toggle / button / radial / submenu) | `GogoMenuItem` (`TOGGLE` / `BUTTON` / `RADIAL` / `SUBMENU`) |
| The radial menu UI | `GogoLocoMenu` node |
| Animator layers reading parameters | `GogoLoco` controller + optional `AnimationTree` |
| Parameter names like `Grounded`, `VelocityMagnitude` | Same names, written every frame |

## Install

1. Copy `addons/zetra_blue/gogo_loco` into your project.
2. Project → Project Settings → Plugins → enable **Zetra Blue**. This adds the default key bindings to the Input Map. (The addon also adds any missing bindings at runtime, so it works without enabling the plugin.)

## Quick start

Fastest check: make a scene with a floor (`StaticBody3D` + collision shape) and an empty `CharacterBody3D`, attach `example/gogo_demo_player.gd` to the body, run, press **M**.

For your own player scene:

```
CharacterBody3D            (your player)
├─ CollisionShape3D        (CapsuleShape3D)
├─ Head (Node3D)           (camera lives under here)
│  └─ Camera3D
├─ GogoLoco                (Node)
└─ CanvasLayer
   └─ GogoLocoMenu         (Control)
```

Set on `GogoLoco`: `body`, `collision_shape`, `head`. Set on `GogoLocoMenu`: `loco`. Mouse look is yours to write; the demo script shows a minimal version.

## Default keys

| Action | Key |
|---|---|
| `gogo_forward` / `back` / `left` / `right` | W / S / A / D |
| `gogo_jump` | Space |
| `gogo_run` | Shift |
| `gogo_crouch` | C |
| `gogo_prone` | Z |
| `gogo_sit` | X |
| `gogo_fly` | F |
| `gogo_lock` | L |
| `gogo_menu` | M |

Rebind them under Project Settings → Input Map.

## Parameters

| Name | Type | Meaning |
|---|---|---|
| `GogoStance` | int | 0 stand, 1 crouch, 2 prone, 3 sit |
| `GogoFlying` | bool | |
| `GogoLocked` | bool | |
| `GogoSpeed` | float | walk/run multiplier (default 1) |
| `GogoJump` | float | jump multiplier (default 1) |
| `GogoFlySpeed` | float | fly multiplier (default 1) |
| `GogoViewHeight` | float | metres added to eye height |
| `Grounded` | bool | written by the controller |
| `VelocityMagnitude` | float | horizontal speed, written by the controller |
| `VelocityY` | float | vertical speed, written by the controller |

Use them from code:

```gdscript
loco.params.set_value(GogoLoco.P_FLYING, true)
loco.stance = GogoLoco.Stance.CROUCH
loco.stance_changed.connect(func(s): print("stance ", s))
loco.params.declare(&"WaveEmote", false)   # your own parameter
```

## Building your own menu

Create a `GogoMenu` resource (Inspector → New Resource → GogoMenu), add `GogoMenuItem` entries, and assign it to `GogoLocoMenu.root_menu`. A toggle writes its `value` when on and `0` when off, exactly like VRChat, so "Crouch" is a toggle on `GogoStance` with value `1`, "Prone" is the same parameter with value `2`.

Or in code:

```gdscript
var menu := GogoMenu.new()
menu.items.append(GogoMenuItem.make_toggle("Wave", &"WaveEmote"))
menu.items.append(GogoMenuItem.make_radial("Gravity", &"MyGravity", 0.1, 2.0))
$CanvasLayer/GogoLocoMenu.root_menu = menu
```

## AnimationTree

Parameters are copied into the tree automatically when a matching property exists:

- `GogoStance` → `parameters/GogoStance`
- bool parameters also try `parameters/conditions/<name>`, handy for state-machine transitions

Your node names rarely match that, so map explicitly with `animator_map` on `GogoLoco`:

```gdscript
loco.animator_map = {
	"GogoStance": "parameters/Stance/blend_position",
	"VelocityMagnitude": "parameters/Move/blend_position",
	"Grounded": "parameters/conditions/grounded",
}
```

Call `loco.refresh_animator_properties()` if you assign the tree or its `tree_root` after `_ready`.

## Notes and limits

- The collision shape must be a `CapsuleShape3D`. It is duplicated at startup so shared resources aren't changed.
- The body origin is expected at the feet.
- Sitting just locks horizontal movement at a lower eye height; snapping to a chair is up to your game.
- The menu is a simple panel, not a radial wheel. It is built from plain Controls, so you can theme it normally.
- Disabling the plugin leaves the added input actions in Project Settings.
