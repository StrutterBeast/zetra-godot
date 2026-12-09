# LogoCraft (Zetra Green tab, drop-in tool)

Design your game's startup screens: studio logo, "presents", credits, with fades, sound effects and music, and let LogoCraft wire it into your Godot project.

Files (in `logocraft/`): `logocraft_editor.gd` (the tool; the file the Green tab looks for) and `lc_player.gd` (the runtime player). Same drop-in rule as Blender and PaintCraft: delete `logocraft_editor.gd` and the button is gone.

## Making an intro
1. **Add cards** on the left: Logo (image + caption), Text, Scrolling credits. Reorder with Up / Down, Duplicate, Delete.
2. **Edit the selected card** on the right: text (credits: a line starting with `# ` is a heading), image and image size, font and font size, text colour, background colour, duration, fade in / out, motion (fade, zoom, slide up, none), **sound** (ogg, wav, mp3), its volume and delay.
3. **Whole intro** (left, bottom): player can skip (any key or click skips a card, Esc skips all), the **scene to load afterwards**, and **music** (plays under the whole intro).
4. **Preview** in the middle: Play all, Play this card, Stop.

## Studio clips (v2.48.0)
Press **+ Studio** under the card list for a 10 second clip you set up yourself. Add layers (image, text, shape, Tap screen) and give each a start and end time, a way to come in (fade, zoom, pop, slide, drop, spin, typewriter), a way to go out and an optional loop (pulse, float, glow, wobble, blink, spin, shake). The bar under the preview shows every layer on the timeline: click or drag it, or use the Time slider, to look at any moment. A **Tap screen** layer ("TAP TO START") holds the clip until the player taps, clicks or presses a key, with a ripple. In the editor preview it taps itself after about 1.5 seconds.

## Talking to Godot
- **Build scene**: writes `res://logocraft/intro.tscn`, a copy of the player script `res://logocraft/logocraft_player.gd` and your project file `res://logocraft/intro.logocraft`. The intro is stored inside the scene, so it ships with the game and works without the Zetra addon.
- **Play intro**: builds, then runs the intro in a game window.
- **Set as game startup**: builds and sets Project Settings > Application > Run > Main Scene to the intro. Your previous main scene is remembered as "scene to load afterwards" (check it under Whole intro). **Restore startup** sets the main scene back.
- **Boot splash from first logo**: fills Godot's own boot splash settings (image, background colour) from the first logo card, so the engine splash and your intro match.
- Edits are auto-saved to `intro.logocraft`; press Build scene (or Play / Set as startup) after changing cards so the scene updates.

## Notes
- Sounds and images must be files in the project (`res://`). They are exported with the game like any other resource.
- The intro plays on its own scene and then calls `change_scene_to_file` for the next scene; if none is set it only warns.
- Preview plays your sounds in the editor.
- Written from scratch for Zetra Blue. Not yet tried in a running editor window by me: please make a two-card intro, press Play intro and tell me what breaks.
