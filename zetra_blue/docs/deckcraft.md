# DeckCraft (Zetra Red > BitCraft)

A PowerPoint-style presentation editor, next to DotCraft (spreadsheets) and DazCraft (word processor) in the BitCraft menu.

**Home screen:** New (Blank Presentation, or a theme: DeckCraft, Harbor, Ember, Meadow, Nocturne), Open, and a Recent list.

**Editor:** the slide panel on the left, the slide in the middle (a Title Slide starts with "Click to add title" and "Click to add subtitle"), speaker notes underneath. Quick bar: Home, Save, Undo, Redo and **Present**.

**Ribbon tabs**
- **File:** New, Open, Save, Save As, **Export PDF**, **Export PowerPoint (.pptx)**. Presentations are saved as `.deckcraft` files (JSON, pictures embedded).
- **Home:** New Slide with a layout (Title Slide, Title and Content, Blank), change the layout, Reset, Duplicate, Delete slide; font size, bold, italic, underline, text colour, alignment; Text Box, Shapes, Picture; bring forward / send back.
- **Insert:** Text Box, Shapes (rectangle, rounded, ellipse, triangle), Picture, **Table** (set Rows and Columns first), **Chart** (bar, line, pie), **Audio** (.ogg, .mp3) and **Video** (.ogv).
- **Draw:** Select, Eraser, Black / Red / Blue Pen, Pencil, Highlighter, pen width, Clear ink. Drawings are saved with the slide and show in the slide show.
- **Design:** themes, Slide Size (16:9 or 4:3), slide background colour.
- **Transitions:** None, Fade, Push, Cover, Zoom, with a duration; Apply To All; Preview.
- **Animations:** for the selected item, None, Appear, Fade, Fly In or Zoom; start On click, With previous or After previous; duration and delay; Preview.
- **Slide Show:** Play from Start, Play from Current Slide, **Use Timings**. In the show: click, Space or Right = next, right-click, Backspace or Left = back, Esc = end.
- **Record:** **Rehearse Timings** plays the show and saves the time you spend on each slide; **Clear Timings**.
- **Review:** alt text for the selected item, **Check Accessibility** (pictures and charts without alt text, slides without a title), **New Comment**, Delete, Show Comments.
- **View:** Normal, Slide Sorter, show or hide Notes, Gridlines.

**Working with items:** click an item to select it, drag to move, drag a corner to resize, double-click to type, press Delete to remove it. When an item is selected a bar shows its X, Y, width, height and fill colour (and the chart type for a chart).
- **Tables:** double-click and type lines of comma-separated cells. The first line is the header row.
- **Charts:** double-click and type an optional first line `# Title`, then lines `label, value`.
- **Audio and video** play in the slide show. The files stay where they are, so keep them next to the presentation.

**Export**
- **PDF:** one picture per slide (the text in it can not be selected).
- **PowerPoint (.pptx):** text, shapes, tables and pictures become real PowerPoint objects. Charts and pen drawings are pictures. Speaker notes, transitions, animations, comments, audio and video are not included. The file layout was checked with python-pptx and LibreOffice, not with PowerPoint itself.

**Not built:** spelling and translation, SmartArt, icons, equations, narration and camera recording, speaker view, `.ppt` / older formats. Underline only shows on single-line text. Table cells can not contain commas. Video must be Ogg Theora (`.ogv`).

DeckCraft does not use the other Zetra tools and they do not use it.
