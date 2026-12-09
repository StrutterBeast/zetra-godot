# Zetra Blue: what is bundled, and under which terms

Zetra Blue and the Zetra colour tabs are copyright 2026 Raymond Rey Quiles, Aober Aura Studio. All rights reserved except as the EULA says.

Zetra Blue's own scripts are original GDScript written for this plugin. They are not copies of the
tools below. Several of those tools are not open source, so this plugin only re-implements the idea
and, where needed, the field names (so Unity data can be imported). Not affiliated with any of them.
Not legal advice: check each license yourself before you distribute anything.

Checked on 2026-10-24 (public GitHub / store / wiki pages):

- Poiyomi Toon Shader (free edition): MIT license. The bundled 2D port is based on it, and its
  license text is in polygon_shaders/POIYOMI_LICENSE.txt. Poiyomi Pro is a paid Patreon shader and
  is NOT included. You convert your own copy with Tools > Convert Unity/VRChat Shader...
- VRCFury: its repo calls itself source-available, not OSI open source. No VRCFury code is included.
  The `VRCFury` node here is an independent, much smaller toggle helper that borrows the name.
- Gogo Loco (by franada): distributed free (pay-what-you-want) on Gumroad. I found no open-source
  license for it. No code or assets are included; `GogoLoco` here is an independent Godot
  re-implementation of the same idea (stances, flight, menu).
- Dynamic Bone (Will Hong): a paid Unity Asset Store asset, closed source. `DynamicBone` here is an
  independent Verlet-style simulation that accepts the same field names (m_Damping, ...).
- VRChat PhysBones: part of the VRChat SDK (free to use, not open source). Values are mapped
  approximately in `apply_physbone`.
- VRChat performance limits (VRC Bridge validator): from VRChat's creator docs and wiki. They change,
  so verify them before relying on them.

Terrain3D (TokisanGames, MIT), Godot XR Tools (GodotVR, MIT) and Godot OpenXR Vendors (GodotVR, MIT) are used as
references and detected / enabled through `xr/xr_bridge.gd`. None of their code or binaries is included.

Related community plugins, referenced but NOT bundled: Unidot Importer (V-Sekai, .unitypackage import)
and FBX Batch Importer (Tydorius).

Godot 4.7.2 imports .fbx natively (ufbx).


## Added in v2.5.0
- **Terrain3D 1.0.2** (`addons/terrain_3d`, bundled unchanged): MIT, Cory Petkovsek & Roope Palmroos / Tokisan Games. Licence: `addons/terrain_3d/LICENSE.txt`.
- **Godoban 1.6.0** (`godoban/`): MIT, Jael Gonzalez. Licence: `godoban/LICENSE`. Includes the Geist font (SIL OFL 1.1, `godoban/fonts/OFL.txt`).
- **SPS** (`sps/`): written for this toolkit, no Unity code or assets.
- **Zia** (ex PdfCraft): its feature map references storytold/pdfcraft and storytold/wordcraft (MIT OR Apache-2.0, ArtCraft team). No code, assets or branding were copied.
- **SoundCraft** (`sound/`): written for this toolkit; no code, samples or assets from other music or audio programs.

## Blecraft / Blender Bridge (optional drop-in tool, not bundled)
The Blender Bridge in Blecraft (`blecraft/`) starts a Blender the user installed themselves (blender.org, GPL v3) as a separate program and calls its public Python API and its glTF 2.0 exporter. No Blender code or files are included in Zetra Blue. Zetra is not affiliated with or endorsed by the Blender Foundation.

## PaintCraft (optional drop-in tool)
Written from scratch for Zetra Blue. It is inspired by the kind of tool ArmorPaint (armory3d, zlib licence) is, a 3D PBR texture painter, but contains none of its code, shaders or assets. Zetra is not affiliated with or endorsed by Armory3D.

## AvatarC (optional drop-in tool)
Written for Zetra Blue, including the SquishBone node. It drives the toolkit's own DynamicBone, VRCFury, Gogo Loco and SPS modules. No code or assets from VRChat, VRCFury, Unity, Poiyomi or any other avatar tool. Not affiliated with or endorsed by VRChat Inc.

## Visual novel relationships, saves, menus and 3D characters (v2.13.0)
Written for Zetra Blue. FBX files are read by Godot's own importer (ufbx, MIT, part of Godot). No other code or assets.


## DazCraft word list (`daz/en_words.txt`)
Expanded from the Hunspell `en_US` dictionary, which is built from SCOWL (Spell Checker Oriented Word Lists).
Copyright 2000-2011 by Kevin Atkinson. Permission to use, copy, modify, distribute and sell these word lists, the associated
scripts, the output created from the scripts, and its documentation for any purpose is hereby granted without fee, provided
that the above copyright notice appears in all copies and that both that copyright notice and this permission notice appear
in supporting documentation. Kevin Atkinson makes no representations about the suitability of this array for any purpose.
It is provided "as is" without express or implied warranty. http://wordlist.sourceforge.net/


## Added in v2.52.9: Programs and services Zetra Blue can use (not bundled)
- **ffmpeg** (FilmCraft, EffectCraft export): installed by you, run as a separate program. Its own licence applies.
- **Blender** (Blecraft): installed by you, GPL v3, run as a separate program. No Blender code is included.
- **Python** (VRC Bridge .unitypackage import) and **tpm2-tools** (AntiCraft TPM quote): installed by you.
- **OpenSeeFace** (VTuberCraft): run by you as a separate program; Zetra only reads its UDP packets. Nothing from OpenSeeFace is bundled.
- **Your verification server** (AntiCraft Cloud): optional, run by you; Zetra only sends to the address you enter.

## Added in v2.52.9: Icons
- **Lucide** (godoban/ui/icons.gd mentions lucide-static icons): CHECK that its licence text (ISC) is included in godoban/ and add the name, version and licence here.

## Added in v2.52.9: Trademarks
Zetra is not affiliated with or endorsed by Microsoft, Google, Adobe, Unity, VRChat, Poiyomi, Blender Foundation, Krita, OpenSeeFace or Valve. All trademarks belong to their owners.

Update the "Checked on" date at the top when you re-check these.
