# Zetra Blue patch notes

## v2.53.5
- **Customize Styles, part 2: Background and Characters.** Two more parts, listed first. Background: how the picture fills the screen (fill, fit, stretch, tile), texture filter (project, nearest, linear), texture repeat (project, off, repeat, mirror), the colour with no picture and the fade time. Characters: size mode (share of screen height, share of screen width, original size), the left, centre and right standing spots, a vertical offset and the fade-in time. Nothing changes until you set a value: the defaults are exactly what the player did before (85% height, spots at 20 / 50 / 80%, 0.5 s and 0.25 s fades), and your player's Sprite Height Ratio is still used until you set a height here. The previews use a made-up picture (so fit, filter and repeat are visible) and three stand-in figures positioned by the same function the player uses.
- **VN Builder: new "Customize Styles" tab, in front of Menus.** Style sets (New, Copy, ★ Use, Del, rename) and, for each set, five parts: Text box (fill, border, corners, padding, size and place, text size, colour, alignment, line spacing, font), Name tag (size, alignment, font, character or custom colour, outline, hide), Choices (width, button height, gap, text, optional own button look with fill / hover / pressed colours, border, corners), History screen (background, margins, title, name and text sizes, name column, Return text) and Next arrow (symbol, size, colour, position, hide). A live preview sits above the settings and is drawn by the same functions the player uses. Reset buttons put each group back to the defaults. The layout is original to Zetra Blue: it is a different arrangement from other visual novel style editors and shares no code or assets with them.
- Styles are saved in the story file under `styles`, and only values you change are stored. A story you never customise is written exactly as before and looks exactly as before. The player applies the active set in `start()` (`apply_style()`, also callable by hand), the History screen is now built by the shared style code, and the `line_started` signal sends the plain line text. New files: `vn/vn_styles.gd` (settings, defaults, apply functions) and `vn/vn_styles_page.gd` (the tab); both are in the Self-Check module list.
- Not run in Godot here: the scripts were read through and checked for balanced code, not loaded in the editor.

## v2.53.4 (folders)
- **Craft tools are now separate folders instead of sharing one `craft/` folder.** Each tool has its own folder inside Zetra Blue with its original files unchanged: `photocraft/`, `lightcraft/`, `filmcraft/` (with the fc_ files), `effectcraft/` (with the ec_ files), `vectorcraft/` (with the vc_ files), `zia/` and `fexcraft/`. The `craft/` folder is gone. Every path that pointed into it was updated (studio tabs, Self-Check module list, docs and the file comments). Saved data locations such as `res://craft/catalog.lightcraft` are unchanged so existing catalogs still load.
- `craft/zb_look.gd` was an unused copy of `studio/zb_look.gd`; it is removed, and its one difference (LightCraft in the compact look) is now in `studio/zb_look.gd`, the file everything loads.
- Not run in Godot here: the move was checked by listing every path in the scripts, not by opening the editor.

## v2.52.9
- **One combined licence.** LICENSE.md at the top of the project is now the single licence (EULA, Terms of Service and Policies as Parts 2, 3 and 4, with shared definitions as Part 1), numbered 1 to 36 and tightened: defined terms, no-loophole rules for Large Organizations, shipping Output, contributions, changes, remedies, whole-agreement and severability. The EULA, Terms of Service and Policies pages in the White tab show the same text.
- **Owner named in the legal pages.** The EULA, Terms of Service, Policies and third-party list now name Raymond Rey Quiles as the owner of Zetra Blue (Aober Aura Studio); the "draft" notice is removed; the plugin author fields match. The dictionary list no longer contains the words anthropic or claude.
- **AntiCraft: the Chat tab is removed entirely and replaced by a Cloud tab.** Nothing in Zetra Blue talks to any AI service any more (anticraft_chat.gd deleted). The new **Cloud** tab (anticraft_cloud.gd) and runtime client (anticraft_cloud_client.gd) send the TPM quote and check results to YOUR OWN verification server: GET /nonce, then POST /verify. https only (http for localhost). Nothing is sent until you press Send to cloud. See docs/anticraft.md. Not run in Godot yet.
- **EULA, Policies and Terms of Service rewritten and fused into the package** (docs/EULA.md, docs/POLICIES.md, docs/TERMS_OF_SERVICE.md). The company name, contact email and governing law (Wisconsin) are filled in, so the White tab pages and the first-run agreement show the new text with no manual update. New: permission to ship what the tools generate, files you import or convert, other companies' formats and harassment, an honest data and privacy list (AntiCraft Cloud sends only to your own server), developer duties for AntiCraft, online templates and face tracking, and trademark non-affiliation. Effective date is November 21, 2026. Still blank: revenue threshold and headcount threshold. They are marked in [SQUARE BRACKETS].
- docs/THIRD_PARTY.md lists the programs and services Zetra can use (ffmpeg, Blender, Python, tpm2-tools, OpenSeeFace). Lucide's licence text still needs checking.

## v2.52.8
Drawn in a test display only (not in your editor): PaintCraft and BleCraft with the new icons, and all 21 icons on a sheet at full and small size.
- **PaintCraft and BleCraft tool buttons show icons again instead of letters.** Those two files were not changed to letters: they ask Godot for a built-in icon, and when Godot has none of that name the button falls back to a letter (B E F P in PaintCraft, S M R S in BleCraft). They now use small icons drawn in code, in the same style as PhotoCraft's (`studio/zb_icons.gd`): brush, eraser, bucket, colour picker, select, move, rotate, scale, plus the layer buttons (add, duplicate, up, down, clear, delete), undo and redo, and the small outliner icons (node, folder, mesh, camera, light). Layout, sizes and everything else are unchanged.
- **PhotoCraft toolbox is more compact.** The left toolbox (the two columns of tool icons) is narrower and has tighter padding. The foreground / background colour swatch and the swap / reset buttons now sit centred under both tool columns instead of inside the second column, which is what made the toolbox wide. It keeps the same panel colour and thin outline as the other panels, and the tool icons, their order and everything else in PhotoCraft are unchanged (`craft/photocraft_editor.gd`). Not checked in a Godot editor: the margins were set from screenshots, so they may be a few pixels off.
- **New Patch notes button in the Zetra White tab.** It sits between Overview and Godoban. The old Patch notes line is gone from the Overview list. Every version is listed on the left; click one and only that version is shown on the right, like the Overview page. It reads `docs/PATCH_NOTES.md`, so each new "## vX.Y.Z" heading appears in the list by itself (`studio/patchnotes_editor.gd`). Not run in Godot here; the script has not been loaded by the editor.
- **New EULA, Policies and Terms of Service buttons in the Zetra White tab** (after Patch notes, before Godoban). Each shows its page one section at a time, like Patch notes. Drafts of the text are in `docs/EULA.md`, `docs/POLICIES.md` and `docs/TERMS_OF_SERVICE.md`; the pages are `studio/eula_editor.gd`, `studio/policies_editor.gd` and `studio/terms_editor.gd`, built on `studio/sections_editor.gd`. They say Zetra Blue comes from a private company; allow mature content made by and for adults (never anything involving minors or non-consenting people); keep creators' work theirs; free for individuals and small teams; and need written permission for a "Large Organization" so big corporations cannot exploit it. They also forbid scraping, reverse engineering and clean-room copying, including from an iPhone, as far as the law allows. **These are drafts, not legal advice: fill in the [SQUARE BRACKET] placeholders (company name, law, contact email, size limits, date) and have a lawyer check them before you rely on them.** Not run in Godot here.
- **First-run agreement pop-up.** The first time a Zetra tab is opened, a pop-up asks the person to tick one box ("I am 18 or older, and I have read and agree to the EULA, Policies and Terms of Service") and press **I Agree**; the button stays greyed out until the box is ticked. Three buttons in it open the EULA, Policies and Terms of Service, read from the same `docs/*.md` files as the White tab pages, so there is one copy of the text. The click is stored (date and time in UTC and local, the version, and a fingerprint of the three texts, with every earlier acceptance kept in a history) in `terms_acceptance.cfg` in a `zetra_blue` folder inside the computer's own config folder (`OS.get_config_dir()`), so it is asked once per computer, not once per project. It comes back once if you raise `TERMS_VERSION` or edit any of the three texts. If someone declines or closes it, the Zetra tabs stay locked behind a "Review and agree" button; the rest of Godot works. This records the click on that person's computer only, and they can edit or delete the file, so it is not strong proof on its own (`studio/zb_terms.gd`, hooked in `studio/studio_main.gd`). Not run in Godot here.

## v2.52.7
Checked in Godot 4.7.2 with a software display: PhotoCraft, PaintCraft, VectorCraft and BleCraft drawn with and without the new look. The PhotoCraft and VectorCraft tool belts measure the same width (54 px and 61 px) and nothing moved. Not checked in your own editor, where Godot's theme padding differs slightly from the test display (the new look copies the editor's own padding, so sizes should still match).
- **PhotoCraft, PaintCraft, VectorCraft and BleCraft get the cleaner look of the other tabs, with the same layout.** Same panels, same positions, same sizes. What changes is the colour and finish only: matching panel and title-bar colours, a thin edge round fields and lists, buttons that light up when you hover and show the active one in the tab colour, tidy tab strips (the black bar beside the Properties and Layers tabs is now the same colour as the rest), and selected rows in the accent colour. This is a "compact" version of the shared look in `studio/zb_look.gd` that copies every padding from the editor's own theme, so nothing grows or shifts (the v2.52.4 version added padding, which caused the gap in the PhotoCraft tool belt).
- **Check boxes no longer turn into a blue bar when ticked** (also in the Visual Novel Builder, UICraft and the template pages).

## v2.52.6
- **PhotoCraft tool belt: the big gap in front is gone.** It was caused by my shared look (v2.52.4): its extra button and panel padding made the tool belt about 20 px wider and pushed the first column about 14 px in from the left edge. The shared look now goes only on the pages that need it, so PhotoCraft, PaintCraft, VectorCraft, EffectCraft, FilmCraft, LightCraft, BleCraft, SoundCraft, ObCraft, DotCraft, DazCraft, DeckCraft, Zia, Godoban and the Animator are exactly as they were before v2.52.4. In a test the PhotoCraft tool belt went from 74 px to 54 px wide and the first icon from 24 px to 10 px from the left. The two tool columns are unchanged. Checked in a test display only, not in your editor.

## v2.52.5
Checked in Godot 4.7.2 with a software display: all 70 tool pages from the Blue, Green, Red, White, Purple and Army tabs were drawn before and after, and the changed scripts load. Not checked: the real editor itself (some pages use editor-only parts that the test display lacks), clicking through every button, and the White tab's Godoban page, which draws blank in the test display.
- **Every tool that was a plain stack of controls now has the ObCraft layout.** A title bar on top, rows of buttons as toolbars, lists, text boxes and previews in bordered docks, long help text in a quiet note strip. This covers the Green tools (UICraft, Textures, QuestCraft, DialogCraft, LogoCraft, AvatarC, OpenXR, Terrain, ProfileCraft, BakeCraft, NavCraft, LevelCraft, SpriteCraft, TilesetCraft and the other kit tools), Red tools (AntiCraft, DropCraft, VTuberCraft), the White Overview page, and the Purple and Army tools, which share the same base. It only wraps each page's own controls in order, so what each tool does is unchanged (`ZBLook.organize` in `studio/zb_look.gd`).
- **The 16 template pages are laid out as docks**: Preview and Notes on the left; Settings and Create (folder, overwrite, Play, Test, Export) on the right, with a title bar. Map Editor gets the toolbar layout.
- **Left alone because they already had a finished layout:** PhotoCraft, PaintCraft, VectorCraft, EffectCraft, FilmCraft, LightCraft, BleCraft, SoundCraft, ObCraft, DotCraft, DazCraft, DeckCraft, the Visual Novel Builder, Zia, Godoban and the Animator. To make a tool use the automatic layout, remove its id from `ZBLook.FINISHED`.

## v2.52.4
Checked in Godot 4.7.2 with a software display: the timeline drawn and edited, dropping a block moves the event (done by calling the drop, not by dragging with a real mouse), pop-ups become embedded in the window once the Zetra tab is open, and all changed scripts load. Not checked inside the real editor: that a drop-down no longer floats over other programs (this display has no other windows to cover), and how every Zetra editor looks with the new theme. Only the Visual Novel Builder was looked at.
- **Drop-downs stay inside Godot.** While a Zetra tab is open, every pop-up (the category drop-downs, option lists, dialogs) is drawn inside the editor window instead of as a separate operating-system window, so it can no longer cover a browser or any other program, also in full screen. The setting is put back when you leave the Zetra tab (`studio/zb_embed.gd`).
- **One ObCraft-style look for all Zetra editors.** New `studio/zb_look.gd` holds the ObCraft colours and styles: bordered dark panels, lighter title bars, flat buttons that light up on hover, dark input boxes with a thin edge, tidy lists, trees and tabs. The area where every Zetra editor lives uses it, so editors that looked like plain Godot pick it up. ObCraft is unchanged. In the Visual Novel Builder the Scenes, Events and Inspector panes are now bordered docks. Individual editors were not re-laid-out one by one; any that still look off are the next ones to tidy.
- **Visual novel events as a timeline.** The Events list is now a column of coloured blocks like Dialogic: an icon square, the event's own fields inline (character, expression and text for dialogue; "Join Aoi at position center"; "Jump to scene"; and so on) and choice options indented underneath with their own "Jump to". Click a block to select it (the Inspector on the right still shows every field); you can edit directly in the block.
- **Drag to reorder.** Drag a block by its icon square or its edge to move it up or down; a blue line shows where it will land, and the list scrolls when you drag near the top or bottom. The up and down arrow buttons for events are gone. Dragging below the last block moves it to the end. Scene arrows are unchanged. The story file and event types are unchanged, so old stories open as before.

## v2.52.3
Run in Godot 4.7.2 without a screen and once with a software display: the ending Return button (pressed, goes to the main menu), the Return event (jumps to the main menu in the middle of a scene) and the pop-up drawn and its Create worked. The Add event button and the Templates button were not clicked inside the real editor; those two scripts load without errors but the editor itself was not run.
- **Visual novel: Return at the ending.** When a story runs out of events a **Return** button appears at the bottom, above the text box. It goes back to the main menu (and still sends `story_finished`). Turn it off with `end_return` on the VNPlayer. It is not shown when `menus_enabled` is off, so a game that embeds the player (the VN + RPG template) is not blocked.
- **Visual novel builder: new event "Return to Main Menu".** Add it like any event; when the story reaches it, the story stops and the main menu opens. It counts as a proper way to end a scene (no "ends on..." warning). Stored as `{"type": "return"}`.
- **Add event is now a pop-up** like PhotoCraft's New Document, without the details panel: tabs **Story, Stage, Audio, Logic**, a card for each event type, and only **Create** and **Close** at the bottom. Click a card then Create, or double-click a card. It opens on the tab you used last.
- **Green > Templates opens the same kind of pop-up** instead of a drop-down: tabs **Story, Action, RPG & Online, Strategy & Sim, Tools**, one card per template (with the start of its description), Create and Close. Create opens that template's page as before. The new shared pop-up is `studio/zb_picker.gd`; a menu entry in `workspaces.gd` with a third item `"picker"` uses it.

## v2.52.2
Run in Godot 4.7.2 without a screen, and rendered once with a software display to look at the pictures (title screen, game, History, Prefs). Not run inside the editor's Play button yet.
- **Visual novel builder: Ren'Py-style quick menu.** While the story runs there is now a row under the text box: **Back, History, Skip, Auto, Save, Q.Save, Q.Load, Prefs**. Greyed out when they do nothing (Back on the first line, Q.Load with no quick save). Hidden on the main menu and on the pause, save, load and settings screens. Turn it off with `quick_menu` on the VNPlayer. The game still boots to the main menu; choose Start and the story begins with the row showing. See `docs/visual_novel.md`.
  - **Back** steps back one line or one choice, with the stage, variables, relationships and History as they were (Page Up or mouse wheel up).
  - **History** is a new screen listing every line said so far, with the speaker in their colour (H). Closes with Return, Esc or H.
  - **Skip** (Tab) fast-forwards through lines you have already read and stops at the first one you have not, and at every choice. A "Skipping" bar shows at the top left. **Auto** (A) moves on by itself after each line.
  - **Q.Save** (F5) and **Q.Load** (F9) use the quick slot. After a quick save a "Quick saved." bar fades in at the top left, like Ren'Py's notification. Save and Prefs open the existing save and settings screens.
  - **Prefs / Settings** has two new settings: **Auto-forward time** and **Skip unseen text**.
  - Save games now include the History. The thumbnail of a save made from a menu is the picture taken as the menu opened (before it was the menu covering the game).
  - Ren'Py's other textbox look (full-width box with faded edges, name and text in a centred column) is not part of this change.

## v2.52.1
Checked in Godot 4.7.2 by loading each editor without a screen (scripts compile, the screens build and lay out, buttons run). Not seen drawn on a real display yet; the ruler fix and the OBS look still need a look in the editor.
- **Fix: DeckCraft showed only the ribbon.** After New > Blank Presentation the slide list, the slide and the notes box were missing. `deck_canvas.gd` had a line Godot 4.7.2 refuses to compile (`var align := [...]`, "Cannot infer the type"), so the slide canvas could not be created and the editor stopped building after the ribbon. The line now has an explicit type. DeckCraft builds and lays out normally.
- **Fix: DazCraft's vertical ruler painted over the whole editor.** Once the page was scrolled, the ruler on the left drew its strip upward over the ribbon, the tab bar and the title area (it cut "File", "AutoSave" and "Zetra Red" in half). Both rulers now clip to their own box.
- **Fix: DazCraft's horizontal ruler was 20 px left of the page.** It started above the vertical ruler column while the page starts after it, so the margin shading did not line up with the paper edge. It is now shifted by that column's width.
- **ObCraft (StreamingCraft) rebuilt to look and work like OBS Studio.** It was one form; it is now a menu bar (File, Edit, View, Docks, Profile, Scene Collection, Tools, Help), bordered docks and a status bar. See `docs/obcraft.md`.
  - **Scenes** dock with a `+ - rename up down` toolbar (scenes can now be reordered; double-click renames).
  - **Sources** dock: a list with a Visible tick box per source, a `+` menu to pick the type, remove, Properties, up and down, right-click menu, and OBS's "You don't have any sources" hint. Properties (name, value, X, Y, width, height, visible, volume) opens in its own window.
  - **Preview** with Scale to Window, zoom `-` / `+` and a "No source selected / Properties" bar.
  - **Audio Mixer**: one strip per audio or video source with a fader, dB readout and **Mute** (saved, and written to the OBS file).
  - **Scene Transitions** (Fade, Cut, Swipe, Slide, Fade to Color, Luma Wipe, and a duration), saved and written to the OBS scene collection.
  - **Controls**: Start Streaming, Start Recording, Start Virtual Camera, Studio Mode, Settings. The first three edit the output plan only; ObCraft still does not record or stream. **Studio Mode** shows Preview and Program side by side with a Transition button. The output plan has a new mode, "None", and a virtual camera flag.
  - **Settings** window (canvas size, FPS, mode, encoder, bitrate, container, service, server, record folder) and a **Problems** window opened by Check. The old Mixer / Output / Problems tab strip, the Save / Check / Build bar and the stacked form are gone; Save, Check and Build are in the File menu.
  - Old `obcraft.json` files open as before (missing transition and virtual camera settings get defaults). Not built: Filters, level meters (nothing here captures audio), CPU and timer readouts.

## v2.52.0
Not run in Godot yet. The OBS scene collection has not been imported into OBS yet.
- **New tool: DeckCraft**, a PowerPoint-style presentation editor in the Red tab's BitCraft menu, next to DotCraft and DazCraft. A home screen with themes and recent files, a ribbon (File, Home, Insert, Draw, Design, Transitions, Animations, Slide Show, Record, Review, View), a slide panel, title and subtitle placeholders, text boxes, shapes, pictures, **tables**, **charts** (bar, line, pie) and **audio / video** you can move and resize, speaker notes, slide transitions (fade, push, cover, zoom), object animations (appear, fade, fly in, zoom), **pen drawing**, **comments**, an accessibility check, **rehearsed timings**, a slide show window, and **export to PDF and PowerPoint (.pptx)**. Saved as `.deckcraft` files. The .pptx layout was checked with python-pptx and LibreOffice and the PDF with qpdf; the editor itself has not been run in Godot yet. Not built: spelling, SmartArt, icons, equations, narration and camera recording, speaker view; the .pptx leaves out notes, transitions, animations, comments and audio / video. See `docs/deckcraft.md`.
- **New category in the Red tab: vrTuber**, with VTuberCraft and DropCraft. The Red tab menus are now BitCraft, StreamingCraft (ObCraft) and vrTuber.
- **New tool: ObCraft**, in StreamingCraft. An OBS-style scene designer: scenes made of sources (image, text, colour, video, audio input, audio output, or another scene) with position, size, visibility and volume, a drag-to-move preview, a mixer, and an output plan (canvas size, FPS, record or stream, encoder, bitrate, container, service). Its one Build button writes `res://obcraft/obcraft.json` and an OBS scene collection you can import in OBS Studio (Scene Collection > Import). It does not record or stream by itself. See `docs/obcraft.md`.
- **New tool: VTuberCraft**, in vrTuber. Face tracking for VTuber avatars: it reads the data of OpenSeeFace (an open-source webcam face tracker, run separately) and shows head pitch / yaw / roll, both eyes, mouth open and mouth wide live, with smoothing, gain, invert and blend-shape-name settings. Its one Build button writes `settings.json` and a `VTuberTracker` autoload (`bind_head`, `bind_mesh`, raw values and signals). Nothing from OpenSeeFace, VPuppr or OpenVT is bundled. The packet layout has not been checked against a live tracker. See `docs/vtubercraft.md`.
- **New tool: DropCraft**, in vrTuber. A node graph that drops things on your VTuber: triggers (chat command, bits, channel point redeem, hotkey, raid, manual) go through optional logic (cooldown, chance, scale by bits) to a drop effect (anvil, ball, crate or your own image). Setups export as one shareable pack file (images included) and import into another graph. Twitch chat commands and bits are read from your channel; redeems and other tools reach it through a local address (`/fire?kind=...`), so it works with Streamer.bot. With VTuberCraft in the project every hit bonks the head. Its one Build button writes `graph.json`, the stage and the `DropCraft` autoload. Not run against Twitch or Streamer.bot yet. See `docs/dropcraft.md`.
- ObCraft, VTuberCraft and DropCraft do not use the visual novel builder, DialogCraft, QuestCraft or UICraft, and those do not use them. VTuberCraft and DropCraft work together but each works alone.

## v2.51.4
Not run in Godot yet.
- **Fix:** `Failed loading resource: res://uicraft/pause_menu.gd` and `res://uicraft/game_hud.gd` (`File not found`) every time a game ran. UICraft had registered autoloads (PauseMenu, GameHUD, and the others it adds) whose files were no longer in the project. When Zetra starts it now removes only those autoloads, and only when the file they point at is missing. It looks only at autoloads in `res://uicraft/`, `res://dialogcraft/` and `res://questcraft/`. It prints one line saying which ones it removed. Nothing else in Project Settings is touched.
- **Known, with a fix:** `title_menu.tscn ... ext_resource, invalid UID`. A menu scene saved earlier points at a script ID that has since changed (the add-on files were replaced). The scene still loads. Press the visual novel builder's Build button once: it writes the menu scenes again with the current ID.

## v2.51.3
This covers 2.51.0 to 2.51.3 (all given out one after another). Run in Godot: the editor accepted this version.
- **DialogCraft rebuilt on the Dialogic 2 model.** Tabs: Timelines (written as text, one event per line), Characters, Quests, Glossary, Variables, UI Style and Problems. The top bar has Save, Check and the one **Build** button. New in the game: a **history log** (key H), a **glossary** (matching words show a pop-up on hover), **quests** with an on-screen tracker and a quest log (key J; `DialogCraft.quest_start / quest_report / quest_complete`) and a **UI Style** tab (colours, text size, box size and position). The dialogue box is added by the autoload, so `DialogCraft.start("intro")` is enough. New projects start with Aoi as the base character.
  - Same autoload name, file names and signals as before. An older `dialogs.json` is turned into text timelines when opened. A game that adds the dialogue box by hand keeps working.
  - A quest id DialogCraft does not know is passed to a QuestCraft `QuestLog` if the project has one.
  - DialogCraft no longer uses UICraft's theme file. It is the advanced tool and the plan is for it to replace the MMO and RPG templates; those two are unchanged and stay until it is finished.
  - Not done yet: switching styles mid-conversation (the `style` event) does nothing until style presets can be made in the editor.
- **Visual novel builder: Ren'Py-style menus.** The menu screens follow Ren'Py's default layout: a translucent navigation panel on the left, the page on the right, the game title bottom-right on the main menu, save and load as 3 x 2 slots with page tabs (A auto, Q quick, 1, 2), and a dimmed Yes / No pop-up. Settings also has Window / Fullscreen. Button ids, the `hide` list and saved menu scenes work as before. The main menu's first button is now called Start.
- **Visual novel builder: one Build button.** Build saves the story, makes every menu screen (main menu, pause, save, load, settings, relationships) from the Menus settings, and makes the visual novel itself. There is no separate Create menu button. Screens Build made are rewritten each time; a screen pointed at your own scene outside `res://vn/menus/` is kept.
- **Visual novel builder: always starts on the main menu.** Play and Build used to leave an existing player scene with the title screen off, so the game skipped the main menu. Both now switch it on.
- **The tools are separate.** The visual novel builder (the small one) and DialogCraft (the advanced one) do not reference each other, and neither references UICraft. The VN player, story, save and relationship files, QuestCraft, UICraft and the MMO / RPG templates are unchanged.
- **Known, not from this update:** if Godot prints `Failed loading resource: res://uicraft/pause_menu.gd`, a UICraft autoload (`PauseMenu`, also possibly `GameSettings`, `SaveSystem`, `Inventory`, `GameHUD`) is still registered in Project Settings > Globals but its file is missing. Delete the entry, or press Build in UICraft to recreate the files.

## v2.50.4
- **Works with Controller Icons and AT Icons with no setup.** New `studio/addon_links.gd`, run when Zetra starts. It only acts if those add-ons are in your project, and only fixes what is broken:
  - **Controller Icons:** if it is copied in but not switched on, its scripts printed hundreds of `Identifier "ControllerIcons" not declared in the current scope` / `Compilation failed` errors. Zetra now switches it on, which registers the `ControllerIcons` autoload it needs.
  - **AT Icons:** if its .svg files were never imported, Godot printed `Failed loading resource: res://addons/at-icons/node3d/*.svg` (about 700 lines) and then `Attempted to assign an object of type 'Resource' into a TypedArray`. Zetra now asks Godot to import any that are missing, once, and prints one line saying how many.
- Nothing is added to your project and neither add-on is required. Tested in Godot 4.7.2 with stand-in copies of both add-ons: the autoload was registered and the icons imported. The real add-ons were not available here.

## v2.50.3
- **Fix:** the red `Unicode parsing error ... Unexpected NUL character` lines (seven of them) every time Godot opened the project. Two scripts, the Unity package reader (`sps/importer/unity_package.gd`) and the PhotoCraft ASL reader (`craft/photocraft_asl.gd`), contained a `"\u0000"` text escape that Godot 4.7 reports as an error while it loads them. They now trim the empty bytes directly. Reproduced and checked in Godot 4.7.2: opening the editor now prints none. All 313 scripts still load.

## v2.50.2
- **Fix:** repeated red errors `Failed loading resource: res://addons/zetra_blue/godoban/fonts/geist_variable.ttf` and `Unicode parsing error ... Unexpected NUL character`. The Geist font is now read straight from the file instead of through Godot's importer, so a stale or damaged import cache can no longer cause them. If the font cannot be read, the editor's own font is used and nothing is printed.

## v2.50.1
- **Fix:** the red Output error `editor_node.cpp:4448 - Condition "p_enabled && addon_name_to_plugin.has(addon_path)" is true` (repeated, appearing next to the LogoCraft message). Zetra asked Godot to switch on add-ons (the other Zetra colours, Terrain3D) that were already on. It now checks first and only enables an add-on that is off.

## v2.50.0
- **UICraft Settings now covers 122 settings** in seven tabs: **Audio, Graphics, Controls, Interface, Accessibility, Online, Gameplay** (plus Buttons). Every setting has its own checkbox (and Tick all / Untick all per tab); the generated Settings screen shows only what is ticked, as tabs, and skips a tab with nothing ticked. Press Build again to rewrite it.
- **Applied automatically (marked "auto"):** mute on focus loss, output device, borderless, resolution, FPS limit, FPS counter, brightness, quality preset (Low/Medium/High/Ultra/Custom), render scale, upscaler (bilinear / FSR 1 / FSR 2), anti-aliasing (FXAA, MSAA 2-8x, TAA), shadow quality, texture quality, anisotropic filtering, object detail (LOD), view distance, particle detail, ambient occlusion, bloom, reflections, volumetric fog, depth of field, UI scale, colour-blind modes (protanopia, deuteranopia, tritanopia, with strength), game speed, pause when unfocused, autosave. Cameras, environments, lights and particles that appear later are handled too.
- **Saved for your game (everything else):** motion blur, FOV, mouse / aim / controller sensitivity, dead zone, invert axes, vibration, hold-or-toggle, aim assist, subtitles (size, background, names), text and HUD size, crosshair, difficulty, assist mode, narration, text to speech / voice to text for chat, photosensitivity, reduce motion, camera shake, gore level, chat and voice options, streamer mode, privacy and invites, crossplay, region, damage numbers, minimap, quest markers, auto loot, telemetry (off by default) and more. Read them with `GameSettings.get_value("id")` and listen to `GameSettings.setting_changed(id, value)`.
- Online settings and a few others are unticked by default so a single-player game is not cluttered; tick what your game needs.
- Tested in Godot 4.7.2 headless: all 122 settings set and read back, auto ones applied to a camera / environment / light / particle test scene, unticked ones hidden and fall back to defaults, Reset restores them, autosave toggles the timer, 313 files load, editor starts clean. Nothing was looked at on a real screen (brightness, colour-blind filter and graphics changes need a real renderer).

## v2.49.0
- **Zetra B menu regrouped.** The single TeaCraft list is now five categories: **TeaCraft** (PhotoCraft, PaintCraft, VectorCraft, BleCraft), **FilmCraft**, **SoundCraft**, **Effects** (EffectCraft and LightCraft together) and **Zia**.
- **UICraft > Settings** now has sub-tabs: **Audio, Display, Controls, Language, Buttons**. Each part has a checkbox: tick it to include that part in the game's Settings screen, untick it to leave it out (Volume sliders, Fullscreen, VSync, Key rebinding, Language picker, Reset button); the text boxes (audio buses, rebindable actions, languages) sit on the same tab. The long note under "Languages" is gone. Press Build again to rewrite the Settings screen. Everything is on by default, so existing projects look the same until you untick something.
- Tested in Godot 4.7.2: with Fullscreen, Volume, Controls, Language and Reset unticked the generated Settings screen shows only VSync and Back; all 312 files load and the editor starts clean. The new Zetra B menu itself was not opened (the tools need the full editor).

## v2.48.0
- **UICraft fix:** the generated settings screen (`settings_menu.gd`) stopped with "Cannot infer the type of "ok" variable" at the key-rebinding line. Fixed in the template; press Build again in UICraft to rewrite `res://uicraft/settings_menu.gd`. All UICraft templates were loaded in Godot 4.7.2 to check.
- **UICraft > Inventory (new):** a grid inventory the player opens in game. You set the slots, slots per row, the key (an Input Map action, or I), pause while open, an Inventory button in the pause menu and one on screen (any corner), and list the items (id, name, picture, stack size, usable, description). In your game: `Inventory.add_item("potion", 3)`, `remove_item`, `count`, `has_item`, `clear`, signal `item_used`. It saves with the Save system by itself.
- **UICraft > Custom buttons (new):** build your own screens (title, text, picture) and your own buttons. A button goes on the main menu, the pause menu, the game screen (pick the corner) or on one of your screens, and can open a screen or scene, the inventory, settings, a web page, call `Autoload.method`, resume or quit; optional picture and colour.
- **LogoCraft > Studio clip (new card type):** a 10 second clip of layers you set up yourself (image, text, shape, Tap screen), each with start / end, an in animation, an out animation and a loop; timeline bar and Time slider to scrub; the Tap screen layer waits for a tap, click or key. See the LogoCraft doc.
- Tested by script in Godot 4.7.2: inventory add / remove / stack / save / load / open / use, custom buttons and screens, HUD, main and pause menu build, Studio player scrub and tap hold, editor card and layer editing. All 312 files load; the editor starts clean. Not tried with a real mouse.

## v2.47.0
**FilmCraft: templates only (no creating your own), and a new timeline that grows track by track.**
- **Removed everything that lets you create your own effects:** the **+ Intro** top-bar button, the Create Intro and Create Animated Text windows, **+ New text**, "My Intros" and "My text styles", and the saved-styles files. Intros, Outros, Lower Thirds, Overlays, Backgrounds, Social and Text are templates only for now (this can come back later as a plugin).
- **Timeline rebuilt:**
  - A new sequence starts with **no tracks**. Dragging the first clip in (media, an intro, a preset, a text file, files from your computer) makes the first track.
  - Drag onto the **top edge** of the top video track and a **new video track** is made above it. Drag onto the **bottom edge** of the video tracks (or below everything) and a new video track is made at the bottom of the video group (the tracks below are renumbered). Audio works the same: top edge of the audio group, or below the last audio track, makes a new audio track.
  - While you drag, a bright line shows where the new track will appear, with a "New video track / New audio track" ghost.
  - Moving clips already on the timeline works the same way: drag video clips up past the top track, or audio clips down past the last track, to add a track.
  - A video file with sound gets its audio track made automatically.
  - The Demo sequence still comes with 3 video and 3 audio tracks. "Delete empty tracks" can now remove all empty tracks.
- Tested by script in Godot 4.7.2 (empty timeline, drop on top / bottom edges, renumbering with clips, video + audio media, audio-only, new empty sequence, redraw); all 312 files load, editor starts clean. The dragging itself with a real mouse was not tried.

## v2.46.0
**FilmCraft: more effect categories, and the Intros tab is just the intros.**
- Effects > Intros no longer has the instruction text, the **+ Intro** button or the empty "My Intros" block; only the groups of boxes. "My Intros" shows up only once you have made one (the **+ Intro** button in the top bar still creates them).
- New buttons in the Effects tab (the button row now wraps onto a second line when the panel is narrow): **Outros, Lower Thirds, Overlays, Backgrounds, Social**. Fonts and Audio are still "coming soon"; Effects and Text are unchanged.
  - **Outros** (15, end screens): End Screen (two videos / big video / video row with subscribe circle), Credits Roll, Thank You Burst, Closing Covers (curtains, blinds, columns), Iris Close (circle, square, slit). 8 seconds, title shows over it.
  - **Lower Thirds** (15): Name Bars, Boxed Titles, Underline Titles, Tags, Tickers. Your title lands inside the graphic at the lower left or right.
  - **Overlays** (15, see-through, no title): Light Leaks, Film Damage (dust, scratches, burn), Retro Video (VHS tracking, scanlines, drift), Frames and Bars (letterbox, snapshot frame), Bokeh / snowfall. Put them on a track above your footage.
  - **Backgrounds** (15, 10 s loops): Colour Blobs, Moving Stripes, Floating Shapes, Wave Lines, Falling Streaks (rain, code, embers).
  - **Social** (9, see-through): Call-out Buttons (Subscribe / Like / Follow with a clicking cursor), Speech Bubbles (New Video / Thanks / Link Below), Pointers (arrows with a label).
- All of them work like the Intros: boxes play on a loop, drag onto the timeline or double-click, appear in the Program monitor and export frame by frame. Categories were picked from what stock editing packs commonly sell (light leaks, overlays, lower thirds, end screens, backgrounds, social call-outs).
- Checks (Godot 4.7.2, by script): 312 files load clean, editor starts clean, 129 boxes build, all 129 draw at 8 moments without errors, uniqueness test per category (closest pair in each: Intros 0.19, Outros 0.10, Lower Thirds 0.03, Overlays 0.22, Backgrounds 0.27, Social 0.77; Lower Thirds "Outline Box" vs "Double Line" are the most alike). Looks and the export were not checked on a real screen.

## v2.45.0
**FilmCraft: Intros are now video openings; the animated titles moved to Text.** (In v2.44.x the animated title text was wrongly sold as "intros".)
- **Effects > Text:** the 60 animated title styles and My text styles moved here. **+ New text** opens Create Animated Text; creating one jumps to this button.
- **Effects > Intros:** 60 new video openings in 20 groups of 3: Light Rings, Colour Panels, Particle Burst, Warp Speed, Dot Grid, Sound Bars, Falling Blocks, Spinning Shapes, Opening Doors, Retro Sunset, TV Static, Liquid Fill, Spotlights, Countdown, Viewfinder, Fireworks, Orbiting Dots, Film Strip, Diagonal Sweeps, Mosaic Tiles. Each is a full-frame opening (about 6 seconds) that reveals your title and subtitle with an animated text motion, then fades out.
- Every box plays its opening on a loop. Drag onto the timeline (ghost clip shows where it lands) or double-click to add at the playhead. Title and subtitle are edited in Properties.
- **+ Intro** (top bar, and top of the Intros list) now creates a video opening: base opening, title, subtitle, background / two accent / title colours, length 3 to 15 s. Saved to `user://zetra_filmcraft_openings.json`, listed under My Intros.
- Openings show in the Program monitor and export frame by frame.
- **Uniqueness test:** `Openings.shapes_signature()` / `distance()` draw each opening's shapes (without title or colour) on a grid at 8 moments and compare; every pair of the 60 differs (closest pair 0.19 on a 0-1 scale, the three Retro Sunset variants).
- Tested by script in Godot 4.7.2: all 311 files load, 120 cards built, drop/add/create/compose functions, all 60 openings drawn at 8 moments each without errors, editor starts clean. Looks and timing, and the export, have not been checked on a real screen.

## v2.44.2
**FilmCraft: the bottom-left panel is reorganised into two tabs with buttons.**
- **Media tab** (was "Media Browser"): four buttons, **Libraries, Info, Media, Projects**. Click a button to switch. Projects (the old Project tab) is shown first, Media is the old Media Browser. The separate Project, Libraries and Info tabs are gone; their content is the same.
- **Effects tab:** six buttons, **Effects, Intros, Outros, Fonts, Audio, Text**.
  - Effects: the normal effects, unchanged (Video Effects, Video Transitions, Audio Effects, Audio Transitions, and the Sci-Fi / Horror / Psychological boxes such as Grain).
  - Intros: the 60 built-in intros and My Intros moved here from the Effects list. Creating an intro with **+ Intro** now jumps to this button.
  - Outros, Fonts, Audio, Text: not built yet, they say "coming soon".
- Find (Edit menu) now opens Media > Projects.
- Tested by script in Godot 4.7.2 (tab structure, switching, no intros left under Effects). Not checked on a real screen.

## v2.44.1
**FilmCraft: all 60 intros now have their own motion.** In v2.44.0 the intros were 12 motions repeated in 5 colour schemes, so five of them moved the same way. They are rebuilt:
- 60 hand-designed intros in 9 groups (Rise & Drop, Slides & Zooms, Type & Reveal, Glitch & Neon, Decode, Flips & Swings, Orbit & Scatter, Pop & Wave, Speed). Each one has its own mechanic, direction, letter order (left to right, right to left, centre out, edges in, random, alternating), easing (out, back, bounce, elastic, expo, linear), rotation, scale, skew and trail.
- New mechanics: Scramble (random characters resolve into the letters), Slot Roll, Card Flip, Swing (pendulum from a pivot), Orbit, Scatter (assemble from random places), Elastic Pop, Whip (stretch and snap), Strobe Cut, Heartbeat, Domino, Matrix Rain, Comet Trail.
- Overlay effects added on top of the title: Flash, Ring, Sweep (light bar), Bars, Scan line, Burst, Frame, Corners.
- Ten colour looks (Classic, Neon, Cinema, Retro, Mono, Sunset, Ocean, Forest, Royal, Ember) now only colour the intro; they no longer decide the motion.
- **Uniqueness test:** `Intros.signature()` records where every letter is over time and `Intros.distance()` compares two intros. In the test, every pair of the 60 differs clearly (closest pair 0.42 on a 0-1 scale; before the rebuild several pairs scored 0.00 to 0.14).
- **Create Intro:** the Motion list now has 22 mechanics, and there is a new Effect picker (the overlays). Intros you already saved keep working.
- Tested by script in Godot 4.7.2 (all 60 intros drawn at several moments, all 22 motions x 9 effects, editor and Create Intro). Looks and timing have not been checked on a real screen.

## v2.44.0
**FilmCraft: 60 built-in intros, Create Intro, and dragging things onto the timeline adds them.**
- **Intros:** the Effects tab starts with 60 animated intros (rebuilt in v2.44.1 so that each one moves differently). Every box plays its intro on a loop. Drag one onto the timeline and it is added exactly where you let go (a ghost clip shows the spot), or double-click to add it at the playhead. They show in the Program monitor and are rendered frame by frame on export.
- **+ Intro button** (top bar, next to the Home / demo button): Create Intro window with a live preview. Choose title, subtitle, motion, decoration, text and accent colours, size, speed, glow and capitals. It is saved to your own list (My Intros, kept in `user://` so it belongs to this editor, not the project), added to the timeline at the playhead, and can be dragged again later. Right-click one of your own to delete it.
- **Timeline:** Title / Matte presets in Libraries can be dragged onto the timeline and are added where dropped. Files dragged in from your computer onto the timeline are added where dropped (pictures, video and audio as clips; `.txt`, `.md` and `.srt` files become title clips). Dropped anywhere else they are only imported into the project.
- **Effects tab:** Video Effects, Video Transitions, Audio Effects and Audio Transitions are now small boxes with a looping demo (a picture or a waveform) instead of drop-down lists, like the Sci-Fi group. They can be dragged onto a clip.
- Added files: `craft/film/fc_intros.gd`, `craft/film/fc_intro_preview.gd`.

**DazCraft ribbon**
- The ribbon panel was a fixed 112 px high, which cut off Insert, Review, View, Developer, Mailings and the Home and References tabs and let the scrollbar show as a white bar. It now sizes itself to the tallest tab.

**Tab bar**
- The Zetra tabs in Godot's top bar are now labelled "Zetra A / K / B / Y / G / P / R / W" (Army, Black, Blue, Gray, Green, Purple, Red, White) so they all fit. The plugin names in Project Settings are unchanged.

**Fixed (found by loading everything in Godot 4.7.2)**
- `plugin.cfg` of Zetra Blue was an empty file, so the plugin could not be enabled. Rebuilt.
- `army/tools/missioncraft.gd` failed to compile (`_ids_from()` was only in another base class). Declared locally.
- `sci/tools/graphcraft.gd` failed to compile (a `:=` on an untyped value).
- SoundCraft printed "Couldn't open directory" errors when `res://soundcraft/` did not exist yet.
- Number formats GDScript does not support (`%e`, `%g`, `%.4g`) in `unitcraft.gd`, `sci_plot.gd`, `daz_page.gd`, `daz_export.gd` and `dc_dialogs.gd` raised errors at run time. Replaced.
- Tested: all 309 scripts, scenes and shaders load with no errors in Godot 4.7.2 and the editor starts with all plugins enabled. The intro drawing, Create Intro window and timeline drops were exercised by script; looks and timing have not been checked on a real screen.

## v2.43.1
- Fixed DazCraft failing to load ("Could not resolve class daz_more.gd"): `daz_more.gd` called `_touch()` and `_c_select_recipients()`, which only existed in the child `daz_editor.gd`. They are now declared in `daz_more.gd` and overridden in the editor.

## v2.43.0
**DazCraft: the buttons that said "not available yet" are built.**
- **Draw tab:** Pen, Pencil, Highlighter, Eraser (draw straight on the page), pen colour and width, Add Pen, Lasso (loop ink, then Delete or arrow keys), Ink to Shape (line / rectangle / ellipse), Drawing Canvas, Ink Replay, Hide Ink. Ink is saved in the file and exported to PDF.
- **Insert:** Shapes (12), Icons, SmartArt (process / list / cycle), Chart (column / line / pie from "label, value" lines), Text Box, WordArt, Drop Cap (large first letter), Text Effects (shadow / outline / glow). Pictures are now written into `.docx` and PDF.
- **Layout:** Columns (1-3), Text Direction (right to left aligns right), Hyphenation (simple English rules), Position, Bring Forward / Send Backward, Selection Pane, Borders, Multilevel lists (1.1.1).
- **Review:** real spelling check with an English word list (red squiggles, suggestions, Ignore, Add to dictionary), Track Changes (insertions and deletions, Accept / Reject, Accept All / Reject All, Previous / Next, Reviewing Pane, All Markup), Compare (marks the differences against another file), Block Authors (locks paragraphs), Thesaurus (about 130 common words), Language.
- **Translate / Researcher:** DazCraft has no engine of its own, so these open your browser with the selected text.
- **Mailings:** Envelopes, Labels, Start Mail Merge, Match Fields, Rules (If...Then...Else), Highlight Merge Fields, Preview Results with Previous / Next record, Find Recipient, Check for Errors, Finish & Merge with rules.
- **References:** Index (Mark Entry + Insert Index), Table of Authorities, Cross-reference (heading / bookmark / caption, as text or page number).
- **View / Developer:** Macros (record, run, edit, delete; saved in the document), Split (two views of one document), New Window, Arrange All, Side to Side, Hide White Space, Interface Theme, Set as Default, Theme Effects, content controls (rich text, date, drop-down), Design Mode.
- **Still not built:** Dictate (Godot has no speech recognition), Ink to Math (needs handwriting recognition), wrapping text around pictures and shapes. Shapes in `.docx` are written as text only; charts as a table.
- Added files: `daz/daz_more.gd`, `daz/en_words.txt` (word list expanded from the SCOWL / Hunspell en_US dictionary, see THIRD_PARTY.md), `daz/thesaurus.txt`.
- Nothing was run in Godot while writing this. Please open DazCraft and send me any Output-panel errors.

## v2.42.0
**DazCraft: a Word-style word processor in the Red tab (BitCraft menu, beside DotCraft).** Built from your screenshots.
- **Window:** quick-access bar (AutoSave, Save, Undo, Redo, title, command search, Comments, Editing / Reviewing / Viewing, Share), ribbon tabs File, Home, Insert, Draw, Design, Layout, References, Mailings, Review, View, Developer, Help, horizontal and vertical rulers, white pages on grey, status bar (page, words, language, Focus / Read / Print / Web, zoom slider).
- **Editing:** type, select with the mouse or Shift+arrows, double-click a word, Ctrl+A/C/X/V/Z/Y, bold / italic / underline / strike / sub / super, font, size, colour, highlight, case, clear formatting, Format Painter, bullets, numbering with levels, indents, alignment (left / centre / right / justify), line spacing, shading, styles (Normal, No Spacing, Heading 1-3, Title, Subtitle, Quote, Caption), Find and Replace, sort.
- **Insert:** cover page, page break, blank page, tables (add / delete rows and columns, edit text), pictures, links, bookmarks, comments, header / footer / page numbers, quick parts, equation text, symbols.
- **Design / Layout:** themes, 7 style sets, heading colours, fonts, paragraph spacing, watermark, page colour, page border, margins, orientation, paper size, line numbers, indents and spacing.
- **References:** table of contents (updates with page numbers), footnotes, citations and bibliography (APA / MLA / Chicago-style), captions, table of figures.
- **Mailings:** load a CSV, insert merge fields, address block, greeting line, Finish & Merge.
- **Review / View:** word count, basic spelling check, read aloud (system voice), accessibility check, comment pane, restrict editing, Print / Read / Web / Draft views, navigation pane, gridlines, zoom, dark backdrop.
- **Files:** `.dazcraft` (JSON), open and save `.docx` (text, headings, lists, tables, basic formatting), `.txt`, `.md`, `.html`, and PDF export (standard Helvetica).
- **Not built yet (the button says so in the status bar):** Draw tab ink tools, shapes / icons / SmartArt / charts, text boxes, WordArt, drop caps, columns, Track Changes and Compare, thesaurus, translate, spelling dictionary, envelopes and labels, merge preview, macros, new window / split. Pictures are not written into `.docx` or PDF yet.
- Nothing was run in Godot while writing this. Please open DazCraft and send me any Output-panel errors.

## v2.41.0
**Blecraft: all eleven workspace tabs now work.** Before, the tabs only changed a label. The tab list follows Blender's default workspaces: Layout, Modeling, Sculpting, UV Editing, Texture Paint, Shading, Animation, Rendering, Compositing, Geometry Nodes, Scripting (Compositing, Geometry Nodes and Scripting are new).
- **Layout:** the original viewport. Add menu now has Cube, Sphere, High-res Sphere, Cylinder, Plane; Object menu has Shade Smooth / Flat. Selection is now a tint on top of the material.
- **Modeling (Edit Mode):** select vertices or faces, move / rotate / scale with the tool column, Extrude Faces, Subdivide, Delete Faces, Flip Normals.
- **Sculpting:** Draw, Smooth, Inflate, Pinch, Grab brushes with radius and strength. Use Add > High-res Sphere.
- **UV Editing:** a UV editor beside the 3D view: Box, Planar, Sphere, Cylinder and Lightmap-pack unwraps, select / box-select / drag corners, scale, flip, fit, checker preview.
- **Texture Paint:** paint on the mesh through its UVs (Draw, Erase, Soften, Fill), image view you can also paint on, Save PNG.
- **Shading:** node editor (Principled BSDF, RGB, Value, Checker, Noise, Image Texture, Mix, Material Output) that builds the object's material live.
- **Animation:** dope sheet with Insert / Delete keyframe for location, rotation and scale; Linear, Smooth or Constant; export to a Godot Animation .tres.
- **Rendering:** Render Image with Godot at any size (transparent option), and Render with Blender (Eevee / Cycles / Workbench) on a project .blend through the bridge.
- **Compositing:** node editor (Render Layers, Image, Brightness/Contrast, Hue/Saturation, Invert, Blur, Mix, Composite, Viewer) with a viewer.
- **Geometry Nodes:** node editor (Mesh Primitive, Transform, Subdivide, Set Position with noise, Array, Join, Group Output), a spreadsheet of the result, and Apply.
- **Scripting:** Python editor that runs in your real Blender (empty scene or a project .blend), templates, one-line evaluate, save / open scripts, output panel.
- Bridge: new `render` and `script` modes. New files: `blecraft/bc_mesh.gd`, `blecraft/ws/*.gd`. Each tab loads by path, so a script error only loses that tab.
- These are Godot-built tools in Blender's layout. They are not Blender and do not read or write .blend files by themselves; the Blender bridge does that.
- Run in Godot: the editor accepted this version.

## v2.40.1
**BleCraft works with the current Blender (5.2 LTS) and older ones back to 4.2.**
- The Python bridge now calls each Blender operator with only the options that Blender version still has, and skips the rest with a note instead of failing (Blender renames options between versions).
- FBX to .blend uses Blender 5's built-in importer (`wm.fbx_import`) and falls back to the old add-on on 4.x.
- A clear message if a Blender has no glTF exporter.
- Blender detection sorts versions properly (so Blender 10 will not lose to Blender 5) and also checks Steam installs.
- Notes: .blend files saved by Blender 5.0 and later open only in Blender 4.5 or newer. Collada (.dae) was removed in 5.0.
- Run in Godot and against a real Blender: it works.

## v2.40.0
**Zetra Army is on: tools for building a military simulation game.** Abstract game mechanics only. There are no weapon-design, real-world weapon-effect or targeting tools, and none are planned.
- **Forces:** RosterCraft (unit types and stats), FactionCraft (sides, colours, relations), FormationCraft (squads and shapes).
- **Battlefield:** BattleMapCraft (paint terrain with move cost, cover and sight blocking, plus spawn markers; path and line-of-sight runtime), MissionCraft (briefing, objectives, waves, win and lose rules).
- **Command:** DoctrineCraft (rule-based unit AI), SupplyCraft (ammo, fuel, money pools with regeneration).
- **Balance:** CombatCraft (class-vs-class multipliers, armor, morale; simulates many battles between two groups and shows win rates).
- Each tool writes data into `res://armycraft/` and a small runtime script (autoloads Roster, Factions, Formations, BattleMap, Mission, Doctrine, Supply, Combat). See docs/army.md.
- `kit/timeline_tool.gd` now accepts the optional `src` spec key like DataTool.
- Run in Godot: the editor accepted this version.

## v2.39.1
- **Zetra Camouflage is now Zetra Army.** The addon folder is `addons/zetra_army` (delete the old `addons/zetra_camouflage` if it is still there). The tab is on and empty until its tools are built; it is for military simulation game tools.

## v2.39.0
**Zetra Purple is on: professional tools with their own categories.** None of these copy an existing tool.
- **Math:** GraphCraft (functions, parametric and polar curves, sliders a, b, c, pan and zoom), MatrixCraft (determinant, inverse, solve, rank, eigenvalues, 2x2 transform picture), StatCraft (CSV summary statistics, histogram, scatter with a fitted line and r squared).
- **Science:** FieldCraft (electric field of point charges you can drag), OrbitCraft (N-body gravity with presets, trails and an energy readout), ChemCraft (periodic table, molar mass of a formula, equation balancer), UnitCraft (unit converter).
- **Biology:** SeqCraft (FASTA: GC content, reverse complement, translation, ORFs, motif search), GenCraft (Punnett squares for one or two genes), CellCraft (logistic growth, predator and prey, SIR epidemic), MolCraft (XYZ and PDB viewer, rotate, measure distances).
- **Engineering:** StructCraft (2D truss solver with tension and compression colours), CircuitCraft (DC circuit solver from a netlist), ControlCraft (PID on a second-order plant, overshoot and settling time).
- These are for learning and quick checks. They show their method and are not certified engineering software.
- New files: `sci/sci_plot.gd` (shared plot) and `sci/tools/*.gd`. Each tool is loaded by path, so a script error in one skips only that tool. See docs/purple.md.
- Run in Godot: the editor accepted this version.

## v2.38.0
**Sixteen new tools in Zetra Green.** Every one is an editor tool; the table-style ones write plain runtime scripts into your project (no addon needed at run time).
- **Bolt:** InputCraft (Input Map editor with presets and press-a-key capture), AchieveCraft (achievements and stats, popup, list screen), CutsceneCraft (timeline of camera, move, animation, dialogue, sound, fade), ConfigCraft (balance tables as CSV), LootCraft (weighted loot tables with a drop-rate preview).
- **Assets:** ItemCraft (items, stats, recipes), ActorCraft (stat sheet, behaviour, creates a character scene), TilesetCraft (slice a sheet, click tiles solid, save a TileSet), SpriteCraft (sheet to SpriteFrames, preview with onion skin), AudioCraft (sound library, tags, buses, WAV loudness), FontCraft (bitmap fonts via .fnt, and font sets with fallbacks).
- **Worlds:** LevelCraft (paint scenes on a 2D grid and save a level), NavCraft (find, bake and report navigation regions), WeatherCraft (weather presets and a day/night cycle for 3D), BakeCraft (lightmap checklist and presets).
- **Ship (new category):** ProfileCraft (heaviest files, oversized textures, long scripts, big scenes; saves a report).
- New autoloads installed on Build: Achievements, Items, Loot, Config, Audio, Cutscene, SkyWeather. Shared code is in `kit/`.
- Run in Godot: the editor accepted this version.

## v2.37.2
- SoundCraft instruments (`sound/sc_instruments.gd`): `floor()` replaced with `floorf()` so Godot 4.7 can infer the types (fixes "Cannot infer the type of saw" and two more at lines 194 and 260).

## v2.37.1
- Blecraft: the right-click menu and the play timer no longer use lambdas with a `match` or a `var` inside; they are normal functions now.

## v2.37.0
**QuestCraft and DialogCraft (Green > Assets), LogoCraft moves to Bolt.**
- **QuestCraft:** design quests in a list and form: title, description, category, giver, prerequisites, objectives (kill, collect, talk, reach or your own kind, with target and amount), rewards (gold, XP, items), auto-complete, repeatable, hidden. "Check quests" finds missing prerequisites and loops. Build writes `res://questcraft/quests.json`, the autoload `QuestLog` (`start`, `report`, `complete`, `status`, signals, saved with the SaveSystem) and a `quest_tracker.gd` HUD node.
- **DialogCraft:** a Dialogic-style timeline editor (named DialogCraft so it does not clash with the Dialogic addon). Events: say, choice (with conditions), label, jump, set, if, signal, wait, quest, end. Characters (name, colour, portrait), starting variables, `{variable}` text, Preview selected timeline. Build writes `res://dialogcraft/dialogs.json`, the autoload `DialogCraft` and a typewriter `dialog_box.gd` that uses your UICraft theme when present. A quest event talks to QuestLog.
- **LogoCraft** is now in the Bolt category next to UICraft.
- **Fixes:** two inline lambda statements rewritten as normal functions (`save_system.gd.tpl`, `textures/texture_editor.gd`), and the new editors avoid lambdas with bodies.
- Run in Godot: the editor accepted this version.

## v2.36.0
**Bolt: a new category in the Green tab, with UICraft.** Fill in a form, press Build, and UICraft writes the menus every game needs into `res://uicraft/` as plain scripts that need no addon at run time (they export with your game).
- **Main menu:** title, subtitle, background colour or picture, music, New game / Continue / Load game / Settings / Credits / Quit.
- **Settings screen:** a volume slider per audio bus (missing buses like Music and SFX are created), fullscreen, vsync, language, and key rebinding for the actions you list. Saved to `user://settings.cfg` and applied at every start.
- **Pause menu:** Esc opens Resume, Save game, Settings, Main menu and Quit while a game is running.
- **Save system:** slots (1 to 30), autosave, atomic writes, a save list with date and play time. Put nodes in the group `persist` with `save_data()` and `load_data()` and they are saved and restored; loading also returns to the scene you saved in.
- **UI theme:** colours, font size and roundness, with a live preview, saved as `ui_theme.tres` for the menus and for your own Control nodes.
- Build installs three autoloads: `GameSettings`, `SaveSystem`, `PauseMenu`. Button words use translation keys (MENU_NEW_GAME and so on) when you have translations, English otherwise.
- New files: `uicraft/uicraft_editor.gd` and the scripts it writes in `uicraft/runtime/*.tpl`. See docs/bolt.md.
- Run in Godot: the editor accepted this version.

## v2.35.0
**More templates, and tools around them.** All in Zetra Green > Templates.
- **Eight new game templates:** Top-down Shooter, Tower Defense, Racing, Card Battler, Farming Sim, Roguelike Dungeon, Point-and-Click Adventure, Rhythm Game.
- **VN + RPG (your tools):** an RPG that plays your Visual Novel Builder story when you talk to villagers, starts with your LogoCraft intro, plays a SoundCraft song and uses a PaintCraft picture for the hero. Missing assets are skipped.
- **Rhythm game and SoundCraft:** point it at a song rendered in SoundCraft (a .wav in your project) and set the BPM; with no song it generates its own beat.
- **Live preview:** every template shows a small looping animation of its kind of game before you create it.
- **Test (headless):** runs the created game in a second Godot with no window for a few seconds and lists script errors. The editor waits while it runs.
- **Export build:** Windows, Linux and Web buttons. They add the export preset if missing, make the template the main scene and run Godot's exporter (needs export templates installed). Zetra's own tools are left out of the build (VN + RPG keeps the VN player).
- **Template packs:** **Save as pack...** writes any template as one `.zetratemplate` file (options and source). **Template packs** lists, imports and creates from packs. A pack may only write inside its folder and change screen / rendering settings.
- **Map editor:** paint the RPG map and the platformer level with the mouse instead of editing text (left click paints, right click erases), then Save writes it back into `main.gd`.
- **MMO upgrades:** accounts (name + password, first login creates it) saved on the server, autosave, four zones with tougher monsters, gold and potion loot, Q fireball / E heal / 1 potion, and interest management (each player only receives what is near them). Passwords are not encrypted on the wire yet; the README explains what to add before a public launch.
- New files: `templates/tpl_*.gd` (one per template), `tpl_preview.gd`, `tpl_packs.gd`, `tpl_mapedit.gd`, sources in `templates/files/`.
- Run in Godot: the editor accepted this version.

## v2.34.0
**Game templates.** Zetra Green > **Templates** now holds four ready-to-play game starters next to the VN Builder. Pick a few options, press **Create template**, press **Play**. The files are written into your project (default `res://templates/<name>/`) as plain Godot scripts and a scene that need no addon, so you can edit and ship them.
- **MMO:** online multiplayer over ENet with a server that owns the rules. Host, Join, or run a dedicated server with no window (`-- --server`). Walk, fight monsters, level up, chat. Includes a README on what a real MMO still needs.
- **RPG:** top-down tile world (map is a text block), villagers to talk to, chests, turn-based battles, XP and levels, potions.
- **Blockgame:** first-person voxel sandbox in 3D: generated hills, trees, break and place blocks, six block types, chunked meshes, save and load (F5 / F9).
- **2D Pixel Art Game:** pixel-art platformer with sprites drawn from text pictures, coins, slimes you can stomp, lives and a goal flag. Optional button applies pixel-art project settings (low-res screen, integer scaling, nearest filter).
- New files: `templates/tpl_base.gd` (shared screen), `tpl_mmo.gd`, `tpl_rpg.gd`, `tpl_blockgame.gd`, `tpl_pixel2d.gd`, and the game sources in `templates/files/` (`*.tpl`, where `{{OPTION}}` markers are filled in). Delete a `tpl_*.gd` and its tool disappears. See docs/templates.md.
- Also: file names and patch notes no longer carry "step" numbers; the zip is named `zetra_blue_v2_34_0.zip`.
- Run in Godot: the editor accepted this version.

**Also in this version (FilmCraft and SoundCraft, previously unreleased):**
- **FilmCraft:** the Sci-Fi / Horror / Psychological effects in the Effects tab are now small boxes that play a looping demo of the effect on a sample picture. Drag a box onto a clip on the timeline (the clip lights up; audio and title clips refuse it), or double-click it to add it to the selected clips. Files: `film/fc_fx.gd` (`demo_texture`, `demo_material`), `film/fc_panels.gd` (`FxCard`), `film/fc_timeline.gd`, `filmcraft_editor.gd` (`drop_effect`).
- **SoundCraft:** **File > Settings...** opens a Plugins window: Add plugin, New synth plugin, Remove, Rescan, Open plugins folder. Plugins live in `res://soundcraft/plugins/` and show up in Browser > Plugin database, the ADD menu, "+ Add channel" and each channel's Type menu. A plugin window with its knobs pops up when you add one (and from the channel's right-click > Plugin window...). Supported: `.sndplug` (synth, sample or effect recipe), `.wav` (one-sample instrument), `.sfz` (keyboard-mapped samples exported from FL Studio or other programs), `.gd` script plugins, and native VST3 / CLAP / DLL files as list-only placeholders (Godot scripts cannot host them). New files: `sound/sc_plugins.gd`, `sound/sc_plugin_ui.gd`. See docs/soundcraft.md.

## v2.33.0
- **PaintCraft** has a Substance Painter style screen: menu row (File, Edit, Viewport, Help), a tool options row (Size, Flow, Hardness, Spacing, Symmetry X, Undo / Redo), a tool column, the **3D viewport and a new 2D texture viewport side by side** (each with its own drop-down: camera preset / channel), a **Layers** list (visibility check, thumbnail, name, blend and opacity) and tabs **Properties - Paint** (brush and material previews, one block per channel), **Texture Set Settings** (mesh, texture size, bump) and **Export**. Status bar shows texture size, layer count and version.
- You can paint in the 2D view too (Brush, Eraser, Fill, Picker); symmetry works in the 3D view only.
- Not in PaintCraft yet: stroke opacity, distance, projection / polygon fill / smudge / clone tools, UV wireframe, zoom in the 2D view. "Flow" is the existing per-dab opacity.
- Run in Godot: the editor accepted this version.

## v2.32.0
- **PhotoCraft:** the Pen path (line and anchor squares), Lasso and Gradient previews are now clipped to the document instead of drawing across the whole viewport (`photocraft_editor.gd`: new `_overlay_clip` / `_draw_overlay_clipped`). Several documents at once (tabs) is not done yet.
- **Blecraft (was Blender):** new Blender-style screen: top menu + workspace tabs, tool column and 3D viewport, Outliner, Properties, Timeline, status bar. The old Blender features moved into **File > Blender Bridge...**. Folder `blender/` is now `blecraft/` (`blecraft_editor.gd`, `blecraft_bridge.py`).
- Run in Godot: the editor accepted this version.

## v2.31.0
**Menu-bar layout for the Zetra tabs.** Instead of one long row of tool buttons, a tab can now show a Photoshop-style bar of category drop-downs. Click a category, pick a tool from its list, and the tool opens in the area under the bar. The category button shows the open tool (for example `TeaCraft: PhotoCraft`).
- **Blue:** one flat **TeaCraft** drop-down with every tool and no sub-groups: PhotoCraft, PaintCraft, VectorCraft, EffectCraft, FilmCraft, LightCraft, Blecraft, SoundCraft, Zia.
- **Green:** categories **Templates** (VN Builder), **Effects** (FexCraft), **Characters** (LogoCraft, Animator, AvatarC), **Assets** (Textures), **Worlds** (Terrain, OpenXR).
- **Red:** **BitCraft** (DotCraft). AntiCraft is in no menu and keeps its own button.
- A tool that no menu lists keeps its own plain button after the menus, so a new drop-in never becomes unreachable.
- Change the layout in `studio/workspaces.gd` under `"menus"` (a list of `[title, [editor ids]]`). A workspace with no `"menus"` still uses the old button row (and `"groups"`).
- Code: `studio/studio_main.gd` (`_arrange_menus`, `_add_menu`, `_refresh_menus`).
- **Two new tabs, each its own addon like the other colours:** **Zetra Purple** (enterprise) and **Zetra Camouflage** (military). Both show "Coming soon" with the note "This plugin has been disabled." Tab order is now Blue, Red, Green, White, Gray, Black, Purple, Camouflage. New folders: `addons/zetra_purple`, `addons/zetra_army` (copy them next to the others; enabling Zetra Blue turns them on). A workspace can now carry a `"note"` that shows under "Coming soon".
- Run in Godot: the editor accepted this version.

## v2.30.0
**FilmCraft effects for sci-fi, horror and psychological horror, and SoundCraft instruments with live playing.**
- **FilmCraft (video editor):** 25 new clip effects in the Effects tab (Sci-Fi, Horror, Psychological), each with its own settings in Effect Controls, stackable, with a shader preview and ffmpeg export (some approximated; the render dialog says which). See docs/filmcraft.md. New file: `craft/film/fc_fx.gd`.
- **SoundCraft (audio):** nine built-in instruments in the Plugin database, the ADD menu and as presets: Grand piano, Electric piano, Drawbar organ, Synth bass, String ensemble, Plucked string (guitar), Glass bell, Synth lead, Warm pad. New file: `sound/sc_instruments.gd`.
- **Play live:** KEYS (computer keyboard piano), MIDI (a MIDI keyboard or controller, with velocity and sustain pedal), REC (the pattern loops with a click and what you play is written into the piano roll). Notes are polyphonic (up to 12 at once).
- **Audio input:** OPTIONS > Record from audio input records a guitar, bass or microphone into the wave editor (needs Enable Input in Project Settings and a restart).
- **Fixes:** repeated notes are now made once per render (songs with many repeated notes render much faster); the piano roll's note preview and the channel step buttons are now polyphonic instead of cutting the previous sound; a static check of the FilmCraft, PhotoCraft and SoundCraft scripts for calls to functions that do not exist found none.
- Not done: VST, AU and CLAP plugin hosting (needs native code), MIDI file import and export, automation.
- Run in Godot: the editor accepted this version.

## v2.29.0
**Type directly on the canvas, and a Magic Wand button.**
- **Typing on the canvas (the text box is gone).** Click with the Type tool and type right on the picture; a caret blinks where you are, and the text shows in its real font, size, colour, alignment, line and letter spacing, case and underline as you type. **Enter** finishes and places it, **Shift+Enter** starts a new line, **Esc** cancels. Arrow keys, Home, End, Backspace, Delete and Ctrl+V work; clicking inside the text moves the caret; clicking away or switching tools finishes it. Curve, Warp, Background, Outline, Shadow and custom effects are applied when you finish (they are not shown while typing).
- **Double-click placed text to edit it again.** The text comes back on the canvas with its font, size, colour, alignment and Format/Styles settings restored, and replaces the same layer when you press Enter (Esc keeps the original). Text layers remember their text, so this also works after saving and reopening a project. Text on layers made before this version cannot be re-edited (it was only pixels).
- **Magic Wand** is now a button in the second column, right under Timeline (it had code but no button before). Options: selection mode buttons, Tolerance, Anti-alias, Contiguous. Shortcut: Shift+W (W is still Object Selection).
- Run in Godot: the editor accepted this version.

## v2.28.0
**Custom effects in Styles, and Photoshop .asl import.** At the bottom of the Styles popup (not Format) there is now **+ Add effect** and **Import .asl...**.
- **+ Add effect:** name it and pick a type. The types are the ones Photoshop's Layer Style uses: Drop Shadow, Inner Shadow, Outer Glow, Inner Glow, Bevel and Emboss, Satin, Color Overlay, Gradient Overlay, Stroke. Your effect joins the Styles list as its own section with a switch; turning it on opens its sliders in place, like the built-in ones. The **...** button renames it, adds another part (so one effect can be a drop shadow plus a stroke, say), or deletes it. Custom effects are saved and come back next time.
- **Import .asl...:** reads a Photoshop styles file (the Styles panel's / Preset Manager's .asl). Each style becomes a custom effect with its effects as parts (colours, opacity, angle, distance, size, blend mode, gradient colours, bevel style and so on). Pattern effects and contours are not supported and are skipped.
- Blend modes mix an inside effect (overlays, inner shadow and glow, satin, bevel) with the text colour. Outer effects (drop shadow, outer glow, outside stroke) are drawn normally, because what is under the text is not part of the text picture.
- The effects run when you press Place, after Curve, Warp, Background, Outline and Shadow. Big text with many effects can take a few seconds.
- Not done: saving styles back to .asl (it would need testing against real Photoshop first).
- The .asl reader follows Adobe's documented file layout and reads a synthetic file built to it; it has not been tried on real Photoshop styles files yet. The effect drawing has not been run in a Godot editor yet.
- New files: `craft/photocraft_texteffects.gd`, `craft/photocraft_asl.gd`.

## v2.27.0
**Type tool: Format and Styles.** Two new dropdowns in the Type tool's bar (they replace the three separate align buttons).
- **Format:** Line space and Letter space sliders (0 = the font's own spacing), an **Align** row (left, centre, right, justify) and a **Style** row (Tt all capitals, Italic, Bold, Underline). Every button is a toggle: click it on, click it again to turn it off. Left, centre and right replace each other; justify can stay on with them (it spreads every line but the last across the widest line, so it suits text you break into lines yourself). Italic and Bold are linked to the Style dropdown, so they stay in step.
- **Styles:** Curve, Warp, Background, Outline and Shadow, each with its own switch. Turning a switch on opens that effect's own sliders right there in the same popup (an accordion; the arrow also folds a section open or closed, and turning the switch off folds it away).
  - Curve: Amount (bends the text along an arc, up or down).
  - Warp: Bend, Horizontal distortion, Vertical distortion.
  - Background: colour, Opacity, Roundness, Spread (a rounded box behind the text).
  - Outline: colour, Thickness, Opacity.
  - Shadow: colour, Offset, Direction, Blur, Opacity.
- The effects are applied when you press Place, to the finished text, and the text stays where you clicked. Big text with Outline or Shadow on can take a few seconds.
- New files: `craft/photocraft_textfx.gd` (the effects), `craft/photocraft_textpanel.gd` (the popups). `photocraft_text.gd` now handles line space, letter space, justify and underline.
- The outline distance maths and the curve mapping were checked outside Godot; the popups themselves were run in Godot, and the editor accepted them.

## v2.26.1
**16-bit files open.** Photoshop (.psd) files in 16 bits per channel and Krita (.kra) layers in RGBA16 now open (before, a 16-bit PSD was refused and 16-bit Krita layers were skipped).
- PhotoCraft edits in 8-bit, so 16-bit pictures are converted down when opened, and the status bar says so.
- PSD: handles both Photoshop's 0..32768 scale and the full 0..65535 scale. Krita: if the file uses a linear-light profile the colours are converted to sRGB.
- Still not supported: CMYK, grayscale, 32-bit/float files, and Krita float layers. Saving (PSD, KRA, ORA export) is still 8-bit.
- Not tried on real 16-bit Photoshop or Krita files yet; the readers follow the formats' layouts.

## v2.26.0
**File > Open now opens Photoshop (.psd), Krita (.kra), OpenRaster (.ora) and GIF files**, as well as PNG, JPG, WebP, BMP, TGA and PhotoCraft projects (the Open dialog has a filter for each).
- **PSD:** every pixel layer with its name, opacity, visibility and blend mode (RLE and uncompressed). Groups and adjustment layers have no pixels and are left out. Only 8-bit RGB files; others get a message saying how to convert. If the layers cannot be read, the flattened picture is opened instead.
- **KRA:** paint layers in 8-bit RGBA, with name, opacity, visibility and blend mode. Group layers are flattened out. Other layer types and 16-bit or CMYK layers are skipped and counted in the status bar.
- **ORA:** all layers, with position, opacity, visibility and blend mode.
- **GIF:** opens as one layer per picture (up to 200), already set up on the Timeline: the frame rate is taken from the GIF's delays and each layer shows for its own stretch, so it plays straight away and can be edited or exported again.
- The GIF reader was checked against a real GIF decoder outside Godot (including partial frames and transparency). The PSD, KRA and ORA readers follow the file formats and read the files this plugin writes; they have not been tried on many files from Photoshop and Krita yet.
- New file: `craft/photocraft_import.gd`. Run in Godot: the editor accepted it.

## v2.25.0
**Timeline: layer lengths and a resizable panel. File: PSD, Krita and OpenRaster export.**
- **Layer length:** each layer's bar can now be shorter than the timeline. Drag its left or right end to trim, drag the middle to slide it, or double-click it to type exact start and end frames. The layer only shows between its start and end, in the preview, GIF/PNG export and PSD/KRA/ORA export. The timeline menu also has Trim Layer Start / End to Playhead, Set Layer Start and End, and Reset All Layer Lengths. Lengths are saved with the project.
- **Panel size:** drag the grip along the top edge of the Timeline to make the whole panel taller or shorter.
- **File > Export PSD (Photoshop), Export Krita (.kra), Export OpenRaster (.ora):** keep every layer with its name, opacity, visibility and blend mode. Layers are written as they stand at the playhead (animated Position and Opacity applied; layers outside their start and end hidden). Masks and layer styles are baked into the layer picture. Krita also opens the PSD and ORA files with layers.
- The PSD layout was checked against a real PSD reader outside Godot. The .kra writer follows Krita's own layer format but has not been opened in Krita; if Krita refuses a .kra, use the PSD or ORA export.
- New file: `craft/photocraft_export.gd`. Run in Godot: the editor accepted it.

## v2.24.1
- The Type tool's font drop-down now shows 10 rows and scrolls, instead of one list that covers the whole screen.

## v2.24.0
**Add fonts and brushes from files.**
- **Fonts:** a **+** next to the font list in the Type tool's bar. Pick one or several font files (TTF, OTF, TTC, WOFF, WOFF2). They appear right under Default, are selected at once, and are copied to your user data so they are there next time. Bold and italic on an added font are simulated, like Default.
- **Brushes:** a **+** next to the search box in the brush picker. Pick images (PNG, JPG, WebP, BMP, TGA) or Photoshop `.abr` files. An image with transparency uses its alpha as the brush shape; an image without it uses brightness (black paints, white is empty). Each one shows under **Imported**, paints as a real brush tip at the brush size (Hardness does not apply to a tip), and is kept for next time. Right-click an imported brush to remove it. Picking a round preset goes back to the round brush.
- `.abr`: version 6 and newer, sampled brushes only. Written from the format's layout and not yet tried on real Photoshop files; if one reads nothing, the status bar says so.
- New file: `craft/photocraft_brushes.gd`. Run in Godot: the editor accepted it.

## v2.23.0
**Timeline export.** **Export...** in the Timeline bar renders every frame (first to last) with animated Position and Opacity.
- **GIF:** one animated file at the timeline's frame rate (Loop Playback in the menu = loop forever, otherwise plays once). A built-in encoder (`craft/photocraft_gif.gd`): one 256-colour palette for the whole animation, no dithering, 1-bit transparency, optional transparent background, max width setting (default 480 px, to keep it fast).
- **PNG sequence:** one full-size PNG per frame in a folder you choose (`name_0001.png`, ...).
- **Export PNG** (File menu) now includes the animated Position of the frame at the playhead, not just opacity.
- GIF frame delays are whole hundredths of a second, so 30 fps plays at about 33 fps and anything above 50 fps is capped by GIF viewers.
- The encoder's compression was checked against a real GIF decoder outside Godot; the export dialog itself has not been run in a Godot editor yet.

## v2.22.0
**PhotoCraft Timeline.** A second tool column now sits in front of the main one; its first button (a square) shows or hides a Timeline panel under the canvas.
- One track per layer (click the arrow to open its **Position** and **Opacity** rows). Stopwatch = start animating that property, diamond = add or remove a keyframe at the playhead. Drag a keyframe to move it, double-click to type its value, Delete removes it.
- Transport: first frame, previous, Play/Pause, next, last frame. Timecode and frame rate shown; Zoom slider; the menu sets timeline length, frame rate (12, 24, 25, 30, 60) and loop.
- Changing a layer's opacity by hand while its Opacity stopwatch is on adds a keyframe at the playhead.
- The animation previews on the canvas. It is saved in the PhotoCraft project file with each layer; PNG export saves the frame at the playhead (opacity only).
- Not in this version: Style animation, audio (the Audio Track row is a placeholder), video or GIF export, frame animation mode.
- New file: `craft/photocraft_timeline.gd`. Run in Godot: the editor accepted it.

## v2.21.0

- AntiCraft: new Chat tab beside Checks (anticraft/anticraft_chat.gd, a drop-in; anticraft_editor.gd now shows Checks + Chat).
- PhotoCraft: tool belt update (craft/photocraft_editor.gd and craft/photocraft_text.gd replaced).

## v2.20.0
**PhotoCraft New Document** (File > New, Ctrl+N) is now a template picker. Only the parts PhotoCraft was missing were added; the editor itself is unchanged.
- Category tabs: **Recent, Photo, Print, Art & Illustration, Web, Mobile, Film & Video**. Each shows template cards with a thumbnail in the template's shape (landscape, portrait, square), its name and its size. Double-click a card to create at once.
- Details panel: name, **width and height in pixels, inches, centimeters or millimeters**, **orientation** buttons, **resolution** (pixels per inch) and the existing background choices. Changing the unit keeps the same pixel size.
- Recent remembers your last 8 sizes. A new document records its resolution.
- Not added: color mode and bit depth, because PhotoCraft works in 8-bit RGB only.
- New file: `craft/photocraft_newdoc.gd`. Run in Godot: the editor accepted it.

## v2.19.0
**AntiCraft adult content mode.** See `docs/anticraft.md`.
- New **Standard game / Adult content game** switch in the AntiCraft tab (saved as the Project Setting `zetra/anticraft/content_mode`). `AntiCraft.run_checks()` and `require_clean()` use it automatically, or take a profile argument.
- **Mods are allowed** in `user://mods` and `res://mods`: they can change the game (art, text, scenes, scripts, .pck files). They are never hashed or blocked.
- **Cheat software still stops the game from starting**, mods or not. Native code (`.so`, `.dll`, `.dylib`, `.gdextension`) inside a mod folder is rejected, because it would run inside the game and could edit its memory.
- Adult content mode is **stricter**: debuggers, tracers and input-automation tools also fail, not only memory editors and injectors.

## v2.18.0
**AntiCraft** now scans for cheats, not only for a clean boot. See `docs/anticraft.md`.
- **Cheat tools running**: memory editors (scanmem, GameConqueror, PINCE, Cheat Engine and its Linux server, also under Wine) and injectors (Frida) make the machine not clean; debuggers, tracers and input-automation tools (gdb, strace, xdotool...) are reported as warnings.
- **Game memory**: injected code in the game's own memory map (memfd, deleted files, libraries from /tmp or /dev/shm, cheat-tool names).
- **Kernel modules**: suspicious module names.
- **Virtual input devices**: uinput devices, the way aimbots and macros send fake input (warning, because Steam Input and remote play use them too).
- **Game program**: the game executable must match the hash saved with the baseline.
- **Your own signatures**: add tool names in `user://anticraft/signatures.json` without changing code.

## v2.17.0
**AntiCraft** (new, Zetra Red tab, its own **AntiCraft** button). See `docs/anticraft.md`.
- A clean-environment check for **Linux only**, anchored in the **TPM 2.0**: TPM 2.0 present, Secure Boot on, kernel lockdown, kernel taint, no debugger attached, no injected libraries (`LD_PRELOAD`), Yama process isolation, and the boot measurements (PCRs) compared with a baseline you record on a trusted machine.
- Optional **TPM quote** (needs tpm2-tools): the TPM signs the boot PCRs with a nonce from your server, so the server can verify the machine.
- **Read-only**: it never changes the operating system. There is no Windows code path; on any other OS it reports "unsupported platform".
- Game API: `AntiCraft.run_checks()`, `AntiCraft.is_clean()`, `AntiCraft.require_clean()`.
- **Red tab cleanup**: the "Spreadsheets" caption in front of the buttons and the "Windows tools" wording are gone. The tab shows only its tool buttons. DotCraft itself is unchanged.
- New files: `anticraft/anticraft.gd`, `anticraft/anticraft_editor.gd`. Run in Godot: the editor accepted it.

## v2.16.0
**DotCraft** (Zetra Red tab) now has the full ribbon. Everything below is a working feature, not a placeholder.
- **File backstage**: Info, New, Open (with recent files and CSV import), Save, Save As, Export (PDF of a sheet or the whole workbook, CSV), Print, Options, About. **AutoSave** toggle in the quick-access bar (saves a `.dotcraft` file every 30 seconds).
- **Home**: font family and size, bold / italic / underline / strikethrough, borders menu, fill and font colour, alignment, wrap text, merge & centre, indent, number formats with comma style and increase / decrease decimals, format painter, conditional formatting (highlight rules, top / bottom, above / below average, duplicates, colour scales, data bars, icon sets, custom formula, manage / clear rules), format as table, cell styles, Insert / Delete / Format menus, AutoSum menu, Fill and Clear menus, Sort & Filter (with per-column filter drop-downs), Find & Select (find, replace, go to, go to special).
- **Insert**: tables, shapes (rectangle, ellipse, triangle, diamond, line, arrow, star), charts (column, bar, line, pie, scatter, area; drag to move, drag the corner to resize), insert / delete rows, columns and sheets, comments, notes, Insert Function.
- **Draw**: Select Objects, pens (blue, black, red), highlighter, eraser, Ink to Shape.
- **Page Layout**: themes, margins, orientation, paper size, print area, page breaks, print titles, gridlines and headings (view and print).
- **Formulas**: Insert Function, AutoSum, function categories (Financial, Logical, Text, Date & Time, Lookup & Reference, Math & Trig, Statistical, Information), Name Manager, Define Name, Use in Formula, Create from Selection, Trace Precedents / Dependents, Remove Arrows, Show Formulas, Error Checking, Evaluate Formula, Watch Window, Calculation Options, Calculate Now. 150+ functions, references to other sheets, whole-column ranges and named ranges.
- **Data**: Get Data (CSV, pasted text), sort and filter, Text to Columns, Flash Fill, Remove Duplicates, Data Validation (and Circle Invalid Data), Goal Seek, Forecast Sheet, Group / Ungroup / Subtotal, Show / Hide Detail, Data Analysis (descriptive statistics, correlation, moving average, regression).
- **Review**: Workbook Statistics, Check Accessibility, comments and notes (new, delete, previous, next, show all), Protect Sheet, Protect Workbook, Allow Edit Ranges.
- **View**: Normal / Page Break Preview / Page Layout, ruler, formula bar, gridlines, headings, zoom, 100%, zoom to selection, freeze panes, display theme (Light, Dark, Sepia, Contrast, Mint), interface size, animations.
- **Automate**: macro recorder and manager (macros are saved inside the workbook), Command Palette (Ctrl+Shift+P, searches every ribbon button and menu item), Agent Control script runner, Action Journal, About.
- **Status bar and sheet bar**: view-mode buttons, zoom slider, sheet list menu, sheet tab colours, rename by double-click.
- **Grid**: drag to resize columns and rows (double-click to auto-fit), fill handle, merged cells, frozen panes, wrapped text, text overflow, notes and comment markers.
- **Not included**: Spelling, Solver and Sheet Right-to-Left. Ink strokes, shapes and charts show on screen but are not drawn in the PDF export.
- New files: `dc_formula.gd`, `dc_lib.gd`, `dc_ops.gd`, `dc_analysis.gd`, `dc_pdf.gd`, `dc_tools.gd`, `dc_core.gd`, `dc_dialogs.gd`; `dc_model.gd`, `dc_grid.gd` and `dotcraft_editor.gd` were rewritten. Old `.dotcraft` files open unchanged.
- Tested on Godot 4.7.2: engine checks for formulas, reference rewriting, filters, rules, validation, analysis and PDF output, plus a real editor window (all ten tabs screenshotted, 100+ commands and 50 dialogs and handlers run, save and reopen, macro record and replay).

## v2.15.0
- **DotCraft** (new, Zetra Red tab, its own **DotCraft** button in the tab's top bar): a spreadsheet editor with ribbon tabs (Home, Insert, Formulas, Data, View), name box, formula bar, 52 x 1000 grid, in-cell editing, formulas (operators, ranges and 30-odd functions, with `#DIV/0!`, `#CIRC!` and friends), number formats, fonts and colours, copy / paste with formula shifting, insert / delete rows and columns that rewrite formulas, sort, remove duplicates, several sheets, undo / redo, `.dotcraft` workbooks and CSV import / export. See `docs/dotcraft.md`.
- The Red tab now shows DotCraft instead of "Coming soon".
- Files: `dotcraft/dc_model.gd` (data and formulas), `dotcraft/dc_grid.gd` (the grid), `dotcraft/dotcraft_editor.gd` (the tab).
- Tested on Godot 4.7.2: 30 engine checks (formulas, errors, shifting, insert / delete, sort, de-duplicate, JSON, CSV) and a real editor window (typing through the key path, formats, sort, undo, AutoSum, second sheet, save).


## v2.14.0
Zetra Green tab, VN Builder. See `docs/visual_novel.md`.
- **Category tabs in the VN Builder**: Story, Characters, Backgrounds, Music, Sound FX, Effects, Variables and Menus, each with a counter. The inspector moves to the page you are on. Story keeps scenes, events and the inspector; Characters has the full character editor on its own page.
- **Backgrounds / Music / Sound FX libraries**: import files once, see everything the story uses (thumbnails for pictures, a play button and length for audio, which scenes use each file, missing files in red), and add one to the current scene with a click. The list is saved in the story file under `library` (older versions ignore it).
- **New Effect event** (shake, white flash, fade to black, fade from black, with a length) and an **Effects** page to add them. `VNPlayer` plays them.
- **Variables page** lists every variable used by Set Variable / If / choice conditions with usage counts, and can add a Set Variable event.
- **Menus page** holds the six menu screen designers that used to live in the story inspector.
- **Tidier Zetra Green top bar**: tools are grouped under captions (Story, Effects, Characters, Assets, World) instead of one long row. Other workspaces are unchanged; any workspace can opt in with a `groups` list in `studio/workspaces.gd`.
- Tested in a real Godot 4.7.2 editor window (software GL): every tab opened and screenshotted, events added from the libraries and the Effects page, save and Check clean.

## v2.13.0
Zetra Green tab, VN Builder. See `docs/visual_novel.md` for details.
- **Relationships**: love, trust, friendship, rivalry, jealousy (0 to 100) and a status per character: friend, crush, dating, engaged, married, separated, divorced, rival, enemy and more. New **Relationship** event, a toggle and starting values on every character, and everything readable in conditions and text (`rel.aoi.love >= 30`, `rel.aoi.married`, `{rel.aoi.love}`, `player.partner`). Toast on change, `relationship_changed` signal, `get_relationship()` / `change_relationship()`.
- **Safe save system** (`vn/vn_save.gd`): 12 slots + Quick save + Autosave, thumbnails, verified atomic writes, checksum, `.bak` backup and automatic recovery, damaged or outdated saves refused with a clear message instead of crashing.
- **Menu screens** (`vn/vn_menus.gd`): title, pause (Esc), save, load, relationships and settings. Restyle each in the builder (heading, background, colours, button names, hide buttons), preview it, and save it as its own scene that the player then uses.
- **3D characters, FBX included** (`vn/vn_model_view.gd`): an expression or a whole character can be a `.glb`, `.gltf`, `.fbx`, `.tscn` or `.scn` instead of an image. FBX keeps skeleton, skin, materials, units and animations (centimetre files are fitted automatically; files not imported yet are read directly). Expressions pick an animation or blend shape (`Talk|Smile` for both). Zoom, turn, per-expression mapping and a live 3D preview in the builder.
- VNPlayer gained `menus_enabled`, `title_screen`, `autosave`, `relationship_toasts`; story format is now 3 (older stories load unchanged).
- Tested headless and under software GL on Godot 4.7.2: relationship rules, save / corrupt / recover / tamper cases, load and resume, menus, and an FBX rendered as a character. Not yet clicked through in a real editor window: please try the builder panels and menu preview and report what breaks.

## v2.12.0
- **AvatarC** (Zetra Green tab, new "AvatarC" button = avatar construction), a drop-in file: `avatarc/avatarc_editor.gd` (+ `avatarc_ops.gd`, `squish_bone.gd`, `avatarc_link.gd`). One window that drives all the VRChat-style avatar tools on the scene open in the editor: bone tree with marks, Dynamic Bones (Hair / Tail / Ears / Cloth / Soft presets, auto-detect chains), Squish Bones, colliders (humanoid set, single, assign), VRCFury toggles, Gogo Loco (+ menu, default keys, tuning), SPS plugs and sockets, Unity package import, VRC rig / validate / export. Everything is created under one "AvatarC" node and supports undo. See `docs/avatarc.md`.
- **New node: SquishBone**: spring-driven stretch and squash on a bone, with volume preservation and collider squash.
- **AvatarCLink**: lets Gogo Loco move an avatar made by the Avatar Importer without the two controllers fighting.
- Existing modules (DynamicBone, VRCFury, Gogo Loco, SPS, VRC Bridge) are used as they are.
- Operations are tested headless on 4.7.2; the window loads without errors but has not been clicked through in a real editor: please try it and report what breaks.

## v2.11.0
- **LogoCraft** (Zetra Green tab, new "LogoCraft" button), a drop-in file: `logocraft/logocraft_editor.gd` (+ the runtime `lc_player.gd`). Design your game's startup sequence: logo cards (image + caption), text cards and scrolling credits, each with duration, fade in / out, motion (fade, zoom, slide up), colours, font and a sound effect with delay; optional music for the whole intro; live 16:9 preview. See `docs/logocraft.md`.
- **Talks to Godot**: Build scene writes `res://logocraft/intro.tscn` and a copy of the player script (the game needs no addon); Play intro runs it; Set as game startup makes it the project's main scene and stores your old main scene as the one to load afterwards (Restore startup undoes it); Boot splash from first logo fills Godot's own boot splash settings.
- Generic drop-in loading now also works for the Green tab.

## v2.10.1
- Fixed SoundCraft not loading on Godot 4.7.2: `sound/sc_engine.gd` line 100 now types `fr2` as a float. A full headless editor load now reports no script errors.

## v2.10.0
- **PaintCraft** (Zetra Blue tab, new "PaintCraft" button), another drop-in file: `paintcraft/paintcraft_editor.gd` (+ `pc_doc.gd`, `pc_brush.gd`, `pc_mesh.gd`, `pc_export.gd`). Paint PBR textures directly on a 3D model: base colour, roughness, metallic, height and emission at once; Brush, Eraser, Fill, Picker; X symmetry; layers with opacity, visibility and blend modes; undo / redo; built-in shapes, imported models or the selected scene node; Godot / generic / glTF ORM / Unity / Unreal export presets and a ready StandardMaterial3D .tres; `.paintcraft` project files. See `docs/paintcraft.md`.
- Original code, written from scratch. It was planned by looking at what a 3D PBR texture painter does (feature list and export-channel conventions); no code or assets from ArmorPaint or any other program are used.
- Not yet checked in a running editor with a GPU view: please paint a sphere, check the layers and an export, and tell me what breaks.

## v2.9.0
- **Blender tool** (Zetra Blue tab, new "Blender" button), its own drop-in file: `blender/blender_editor.gd` (+ helper `blender/zetra_blender_bridge.py`). The tab loads it when the file exists; delete the file and the button disappears. See `docs/blender.md`.
- Runs your installed Blender in the background: Open in Blender, Convert .blend to .glb / .gltf, Scene info, Model (.glb / .gltf / .fbx) to .blend, Auto-convert on save, optional hook-up of Godot's own .blend importer.
- Blender is GPL v3 and not bundled or compiled in; it is used as a separate program. `.blend` files open with `--disable-autoexec`.
- `studio/studio_main.gd` got a small `DROP_INS` list so other single-file tools can be added the same way.
- Run in Godot and against a real Blender: it works.

## v2.8.0
- **SoundCraft re-laid out as a tiled workstation**: menu bar and transport on top, Browser on the left, Channel rack + Playlist (8 tracks x 32 bars, painted clips) above, Piano roll with a velocity lane + Mixer / Wave editor below, with draggable splitters and a VIEW menu to hide panels.
- **Opens blank**: no channels, notes, clips or coloured strips. The old demo beat is in Browser > Demo projects; File > New project returns to blank.
- New: mixer insert effects (low-pass, high-pass, echo), per-note velocity, channel presets, mixer presets, humanise, project backup on save, Space to play / stop.
- Songs saved with the old bar list ("song") are converted to playlist clips when opened.
- Run in Godot: the editor accepted this version.

## v2.7.1
- Fixed `zia_editor.gd` line 762 ("Cannot infer the type of lit"): `lit` is now an explicit `bool`.
- Fixed `lightcraft_editor.gd` lines 393 / 406 (match inside a one-line lambda): the gear menu now uses a normal function, `_on_gear_pressed`.
- Fixed one more Variant type inference in SoundCraft's effect menu, found by scanning for the same mistake.

## v2.7.0
- **SoundCraft**: new tab in the Zetra Blue row. Music side (channel rack, piano roll, playlist, mixer, synth + drums) and audio side (wave editor, effects, WAV import / export) in one self-contained folder, `sound/`. Bounce a song into the wave editor, or make a sample channel from any clip. Clean-room, no code or assets from other programs. Docs: `docs/soundcraft.md`.
- Run in Godot: the editor accepted this version.

## v2.6.0
- **PdfCraft is now Zia**, one tool for PDF layout and Word-style writing. Same Zetra Blue tab, new name; `.zia` project files (old `.pdfcraft` files still open; the tab id changed from `pdfcraft` to `zia`).
- **Write mode and Write menu**: Title / Heading 1 / Heading 2 / Body styles, bulleted and numbered lists, tables, table of contents, header and footer with page numbers, find and replace (Ctrl+F), word count, document properties.
- **Documents**: Extract pages, Split document, Combine with project, and **Export as Word (.docx)**. Bullets and curly quotes now survive into the PDF.
- **Feature map**: `docs/zia_map.md` compares Zia with the GitHub projects storytold/pdfcraft and storytold/wordcraft. Ideas only, no code copied.
- Run in Godot: the editor accepted this version.

## v2.5.0
- **Terrain and OpenXR moved to Zetra Green** and are now two separate buttons (Terrain, OpenXR). Zetra Gray is empty again and shows Coming soon.
- **Terrain3D v1.0.2 is bundled** unchanged as `addons/terrain_3d`; Zetra Blue enables it. Restart Godot once after the first install.
- **Godoban 1.6.0** is a new tab in Zetra White (`godoban/`). Same boards, same `res://godoban_boards/` files. Disable the standalone Godoban addon if you have it.
- **SPS merged in** (`sps/`): SpsPlug and SpsSocket nodes, and Project > Tools > SPS: Import Unity Package. Its paths now point at `addons/zetra_blue/sps/`.
- Self-Check covers the new scripts, classes and Terrain3D. Overview lists the new docs.
- **PdfCraft tools fixed**: the Text tool now types straight onto the page (click, type; double-click text to edit it; Esc or clicking elsewhere finishes; empty text is dropped). Pressed / toggled buttons (tools, modes, side icons) are now filled with a strong blue and drawn in white, in both the light and dark looks; normal buttons have a visible border and hover shade.
- Godot 4.7.2 only, as before. Godoban is documented as tested on 4.7.2; Terrain3D's extension has minimum 4.4 and no maximum; SPS was written for 4.3+. **Run in Godot: the editor accepted this version.**

## v2.4.0
- **PdfCraft has a new window**, laid out like an Acrobat-style PDF viewer: a tab strip (document name, a dot while there are unsaved changes, **+ Open**), a **Menu** with File / Edit / Pages / View / Help sub-menus, the **All tools / Read / Edit / Convert / E-Sign** buttons, a **Find tools and commands** box (Ctrl+K, Enter runs the first match), a floating tool strip on the left (select, hand, text, box / highlight, line, image), an icon sidebar on the right (comments, bookmarks, pages, layers, properties, attachments, signatures, tags) and page number, zoom %, fit, rotate, 100%, zoom in / out at the bottom right. Light by default; the **Light / Dark** button switches. Pages are centred, Ctrl + mouse wheel zooms, new **Save as**, **E-Sign** (typed signature and date stamp).
- The PDF writer, `.pdfcraft` files and PDF Info are unchanged. The red scribble in your menu screenshot was left out on purpose.
- Not in PdfCraft: showing or editing existing PDF pages (Godot cannot draw PDFs), the Discord button from the screenshot, certificate-based signatures, tags.
- **LightCraft** (new, Zetra Blue tab, after PhotoCraft): a Lightroom-style photo editor written from scratch. Menu bar (File / Edit / View / Photo / Window / Help), Search Photos and a filter, the photo in the middle, a filmstrip with name, format, stars and flags, and an Edit panel with histogram, Auto / B&W / Reset, Profile (Color, Monochrome, Vivid, Portrait, Landscape, Flat) and the Light, Color, Effects, Detail, Optics and Calibration sections (double-click a slider name to reset it). Side tabs: Edit, Crop (crop, straighten, rotate, flip), Presets, History, Info. Bottom bar: Grid / Loupe, star rating, Pick / Reject, Copy Edit Settings (and paste), Before, Fit / 1:1. Keys: 0-5, P, X, U, G, E, \ (hold for before), arrows.
- Edits are non-destructive: slider values per photo in `res://craft/catalog.lightcraft`, shown live by one shader; **Export** bakes them into a JPEG, PNG or WebP. Three demo pictures are built in code so it works without files. LightCraft is loaded by path, so an error in it cannot stop the other editors.
- Not in LightCraft: masks, healing, red-eye, tone curve, per-colour mixer, RAW files, EXIF (the info line shows size and format), compare view. Optics and Calibration are simple approximations.
- Version 2.4.0. Built for Godot 4.7.2 only. Run in Godot: the editor accepted this version.

## v2.3.0
- **FilmCraft** (new tab in Zetra Blue): a Premiere-style video editor written from scratch. Source and Program monitors, Project panel (icon / list views, search, thumbnails, Media Browser, Libraries, Info, Effects), tools (Selection, Track Select Forward, Ripple Edit, Razor, Slip, Pen markers, Hand, Type), multi-track timeline (snapping, trimming, linked audio / video, markers, In / Out, lift / extract, fades), Effect Controls (position, scale, rotation, opacity, brightness / contrast / saturation, speed, volume), Properties, Essential Graphics and Text for titles, Audio Clip Mixer, loudness meter, undo / redo and `.fcproj` projects. **Open Demo Project** builds a small sequence with no outside files. Export (MP4, WebM, GIF, PNG sequence, WAV) and video import use ffmpeg when installed. See docs/filmcraft.md.
- Checked against Godot 4.7.2.

## v2.2.1
- **Godot 4.7.2 only.** New `studio/compat.gd` holds the single target version. On any other Godot the plugin still loads, but warns once in the Output panel and Self-Check reports it. No code paths for older engines are kept. The Godot 4.6 to 4.7 upgrade notes list no changes to the APIs these scripts use, but the plugin has not been run on 4.7.2 yet.
- Self-Check now also checks the v2.2.0 scripts (Animator, Textures, Terrain / VR) and the `AnimatedController` class.
- Terrain3D and the XR add-ons are separate downloads: install builds made for Godot 4.7.
- Version 2.2.1. File formats are unchanged; older `.vn`, `.vectorcraft` and other project files still open.

## v2.2.0
- **Zetra Green > Animator**: Unity / Unreal style animation state machine editor. Parameters, draggable states, transitions with conditions and blend time, `.animated` files, Apply to AnimationTree, and a new `AnimatedController` node for run time. Optional redirect that opens the Animator when you select an AnimationTree.
- **Zetra Green > Textures**: drag and drop texture browser. Drag thumbnails onto Inspector texture slots or onto material slots here, drop files from your computer to import, save / apply the material.
- **Zetra Gray > Terrain / VR**: detects and drives Terrain3D (add node, select, jump to 3D view) and switches Godot's OpenXR on / off (button or middle-click on the tab button); optional Godot XR Tools and OpenXR Vendors are enabled if installed; Add XR rig. Terrain3D and the XR add-ons are not bundled.
- Zetra Gray no longer shows Coming soon. New editors are loaded by path with a safety check, so an error in one can never stop the older editors from loading. No existing file format or editor was changed.
- Run in Godot: the editor accepted this version.

## v2.1.1
- **FexCraft can animate any shader file again**, inside the merged screen: a new **Shader source** row picks the Effect stack, one of the Polygon Shaders (wave, gradient, dissolve, scanlines, Poiyomi Toon) or your own `.gdshader`. The inspector lists that shader's float / int / bool / colour parameters, each with a keyframe diamond, and the same timeline and PNG export work on it. "Use effect stack" goes back. The source and its values are saved in the `.fexcraft` project. Export .gdshader does nothing for an external shader (it is already a file).
- Version 2.1.1.

## v2.1.0
- **Five new workspace tabs**, one per colour, in this order after Zetra Blue: **Zetra Red** (Windows tools), **Zetra Green**, **Zetra White** (miscellaneous), **Zetra Gray** (early access / alpha), **Zetra Black** (experimental). Each is its own small addon (`addons/zetra_<colour>/`) because Godot gives one main-screen tab per plugin; the code is shared from `zetra_blue`. Enabling Zetra Blue enables them in tab order.
- **Moved**: FexCraft and the Visual Novel Builder are now in **Zetra Green**; the Overview page is now in **Zetra White**. Zetra Blue keeps PhotoCraft, VectorCraft, EffectCraft and PdfCraft and opens on PhotoCraft.
- Red, Gray and Black have nothing in them yet and show **Coming soon**. Blue, Green and White do not.
- Each tab has a coloured name chip and a coloured icon. Opening an editor from anywhere (`studio.open_editor(id)`, the Overview buttons, the EffectCraft home button) switches to the tab that owns it.
- Tools menu: "Zetra Blue: Visual Novel Builder" is now "Zetra: Visual Novel Builder". Self-Check lists the five colour addons.
- **FexCraft is one tool now**: the shader maker and the old shader animator (the first EffectCraft) are merged into a single screen. The Design / Animate tabs are gone. The timeline (Play, scrub, Length, FPS, Export PNG frames) sits under the stack, preview and inspector, and every inspector parameter has a keyframe button. Keys, length and FPS are saved in the `.fexcraft` file. Preview and export use a timeline-driven time, so frames repeat exactly. Removed: `.fexanim` / old shader-animation `.effectcraft` files (animating any `.gdshader` came back in v2.1.1).
- Run in Godot: the editor accepted this version.

## v2.0.0
- **EffectCraft rebuilt** as its own motion-graphics / compositing editor in the style of After Effects: menu bar, tools, Project panel, Composition viewer, Preview / Info / Audio, Properties, Timeline and Render Queue. Layers: text, solid, shape, null, image, audio and nested compositions; parenting, blending modes, keyframes with easing, text animators, trim paths, layer effects (blur, glow, drop shadow, tint, fill, brightness / contrast, hue / saturation, invert, gradient ramp), RAM preview, pre-compose, split, work area and a render queue (PNG sequence, MP4 / GIF with ffmpeg). Source in `craft/effect/`.
- **Shader animation moved to FexCraft**: FexCraft now has Design and Animate tabs. Animate is the old EffectCraft (keyframe shader parameters, export PNG frames) and saves `.fexanim`; old shader-animation `.effectcraft` files open there. "Send to EffectCraft" is now "Animate this shader".
- New `.effectcraft` format 2 (whole project). Format-1 files are not opened by EffectCraft.

## v1.9.0
- **VectorCraft rebuilt** as a full vector editor (menu bar, toolbox, document tabs, Properties / Layers / Libraries dock, hint bar, status bar). Old `.vectorcraft` files (format 1) still open; new files are format 2. Everything the old editor did is still there: rectangles, ellipses, lines, paths, fill and stroke, select / move, duplicate, arrange, delete, clear, undo / redo, save / open, SVG export.
- **Paths**: Pen with Bezier handles, Add / Delete / Convert anchor, Direct Selection with a floating anchor bar, Pencil, Paintbrush, Blob brush, Eraser, Scissors, Join, Simplify, Offset Path, Outline Stroke, compound paths and clipping masks, Shape Builder.
- **Appearance**: solid / linear / radial gradients with a stop editor, stroke caps / joins / dashes, opacity, Drop Shadow, Round Corners, Zig Zag, Warp (10 styles), Envelope Mesh, 3D Revolve with lighting, Recolor.
- **Pathfinder**: Unite, Minus Front, Intersect, Exclude, Divide, Trim, Merge, Crop, Outline, Minus Back.
- **Live tools**: Blend (steps, smooth colour, spine), Repeat (radial, grid, mirror), Gradient Mesh, Perspective Grid with Perspective Selection, Dimension tool (linear, angular, radial), Type tool with Create Outlines.
- **Document**: several artboards and tabs, units, rulers, guides, grid, snap to point / grid, isolation mode, layers with sublayers, align / distribute, transform panel, keyboard nudge, swatches / gradients / stroke styles library, SVG import and Place, PNG export.
- Source split into `craft/vector/` (vc_math, vc_doc, vc_geo, vc_render, vc_svg, vc_icons, vc_widgets, vc_cmds, vc_canvas, vc_panels).

## v1.8.0
- **FexCraft** (new tab): your own shader maker. Stack effects (Wave, Ripple, Pixelate, Shake, Glitch, Mirror, Tint, Brightness / Contrast, Hue, Saturation, Posterize, Gradient map, Toon bands, Chromatic split, Scanlines, Vignette, Outline, Dissolve, Opacity), see the result live, then export a normal `.gdshader`. Left Stack outliner with eye / lock / reorder / duplicate, inspector, generated-code view, quick-add bar, undo / redo, `.fexcraft` project files. See docs/fexcraft.md.
- **Send to EffectCraft**: EffectCraft now accepts a shader and picture from FexCraft, so the new parameters can be keyframed straight away.

## v1.7.2
- **PhotoCraft** redone to follow the PhotoCraft desktop layout, in the Godot editor theme: welcome page with Recent files, menu bar, options bar, toolbox, Color / Properties / Layers docks, status bar.
- New: rectangular selection, crop, move, gradient, hand and zoom tools, brush hardness / opacity / flow / smoothing / mode, layer thumbnails, Save As / Open Recent / open images, canvas size, rotate and flip, simple filters. `.photocraft` files are unchanged (format 1).

## v1.7.1
- The Zetra Blue tab can no longer be blank: if the studio fails to load, the tab shows what went wrong and how to fix it.
- Checked in the editor on Godot 4.4.1, 4.5.1, 4.6 and 4.7.2.

## v1.7
- **EffectCraft** (new tab): pick a picture and a Polygon Shaders shader (Wave, Gradient, Dissolve, Scanlines, Poiyomi Toon) or your own `.gdshader`. Every float / int / bool / colour parameter gets a control and a keyframe button. Timeline with play, scrub, length and FPS. Export a PNG sequence. Save / open `.effectcraft` projects.
- Shaders that use `TIME` are rewritten when loaded so they read a parameter called `effect_time`. Scrubbing and exporting then give the same frames every time. Your shader files are not changed.
- **PdfCraft** (new tab): pages with text, rectangles, lines and images, move items with the mouse, reorder pages, A4 / Letter / A5 / Legal in portrait or landscape. **Export PDF** writes a PDF 1.4 file (built-in PDF fonts, images with transparency). **PDF Info** shows the page count, title and size of an existing PDF. Save / open `.pdfcraft` projects.
- Patch notes added (this file), listed on the Overview page.

## v1.6
- **PhotoCraft** (new tab): layered painting with brush, eraser, fill, colour picker; layers with opacity and blend modes (normal, multiply, add); import an image as a layer; export a flattened PNG; `.photocraft` projects; undo / redo for strokes.
- **VectorCraft** (new tab): rectangles, ellipses, lines and paths with fill and stroke; select, move, duplicate, reorder; export SVG; `.vectorcraft` projects; undo / redo.

## v1.5
- **Visual Novel Builder:** undo / redo (buttons and Ctrl+Z / Ctrl+Y, 100 steps).
- Story variables: a **Set Variable** event (`=`, `+=`, `-=`, `toggle`) and `{name}` in dialogue.
- Conditions: an **If** event with true / false jumps, and a "Show only if..." condition on every choice option. Story files are now format 2; format 1 still loads.
- `VNPlayer` gained `variables`, `set_variable()`, `get_variable()`, the `variable_changed` signal, and `start(scene_id, reset_variables)`.
- **Check** understands the new events.

## v1.4
- New **Zetra Blue** editor tab (next to 2D / 3D / Script) with an Overview page and the **Visual Novel Builder** (`VNStory`, `VNPlayer`).
- Fixed a type-inference parse error in `vrc_bridge/vrc_validator.gd` that stopped VRC Bridge loading on Godot 4.4.
- Fixed a Self-Check false alarm for scripts without `@tool`.

## v1.3
- Fixes: wrong Gogo Loco link, VRCFury blendshape toggles hiding their mesh, spring-bone tip length.
- PhysBone ranks in the validator.
- License review (docs/THIRD_PARTY.md).

## v1.2 and earlier
- Avatar Importer, Dynamic Bones, Polygon Shaders (with the Poiyomi Toon port and the Unity shader converter), VRC Bridge (with the .unitypackage importer), VRCFury toggles, Gogo Loco and the optional FBX popup merged into one plugin, Zetra Blue.
