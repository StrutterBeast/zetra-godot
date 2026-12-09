# DazCraft

A word processor in the **Red** tab: BitCraft menu > DazCraft (beside DotCraft). Original code; it follows what word
processors commonly do and uses nothing from any commercial program.

## Layout
Quick-access bar, ribbon (File, Home, Insert, Draw, Design, Layout, References, Mailings, Review, View, Developer,
Help), rulers, the page area, optional Navigation (headings) and Comments panes, and a status bar with zoom.
Type a command name into **Search commands and help** (Enter runs it, or lists the matches). Help > Commands lists all.

## Files
`.dazcraft` (JSON, keeps everything). Open / save `.docx`, open `.txt` `.md` `.html`. Export: PDF, DOCX, TXT, MD, HTML
(File > Export). AutoSave writes the open file, or `user://dazcraft_autosave.dazcraft` for an unsaved document.
Settings (author, AutoSave, recent files) live in `user://zetra_dazcraft.cfg`.

## Keys
Ctrl+B/I/U, Ctrl+L/E/R/J, Ctrl+Z/Y, Ctrl+A/C/X/V, Ctrl+F / Ctrl+H, Ctrl+K (link), Ctrl+Enter (page break),
Ctrl+S / O / N / P, Ctrl+Left/Right (word), Ctrl+Home/End, Tab / Shift+Tab (list level), Ctrl+wheel (zoom).

## How it works
`daz_doc.gd` (blocks: text paragraphs of formatted runs, pictures, tables, page breaks), `daz_page.gd` (layout, drawing,
input, undo), `daz_export.gd` (formats), `daz_core.gd` (frame, files, backstage), `daz_editor.gd` (ribbon and commands).
Every ribbon button runs `_c_<id>`; a button without a handler shows "... is not available yet" in the status bar.

## Added in v2.43.0
Ink, shapes, icons, SmartArt, charts, text boxes, WordArt, columns, hyphenation, spelling with a word list, thesaurus,
Track Changes and Compare, envelopes, labels, merge rules and preview, macros, index, authorities, cross-references,
split view, extra windows, side-to-side pages. Files: `daz_more.gd` (these commands), `en_words.txt`, `thesaurus.txt`.

## Known limits
Dictate (no speech recognition in Godot), Ink to Math, and wrapping text around objects are not built. The thesaurus has
about 130 words. Translate and Researcher open your browser. Shapes are written to `.docx` as text and charts as a table.
Fonts come from the system (Godot SystemFont); PDF uses Helvetica, so line breaks can differ slightly from the screen.
