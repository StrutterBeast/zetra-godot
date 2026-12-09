# PhotoCraft, LightCraft, VectorCraft, EffectCraft, FilmCraft and Zia

(FilmCraft has its own page: filmcraft.md.)

Each tool has its own folder in `addons/zetra_blue/`: `photocraft/`, `lightcraft/`, `vectorcraft/`, `effectcraft/`, `filmcraft/`, `zia/` and `fexcraft/`.

Four editors in the Zetra Blue tab (FexCraft is in Zetra Green). They are original, small tools written from scratch around the ideas that layer-based photo editors and vector editors share. They do not read or write the formats of commercial programs (PSD, AI), only open ones.

## PhotoCraft

A layered paint editor with a Photoshop-style workspace, drawn with the Godot editor theme so it looks like the rest of the editor.

| Area | What it does |
|---|---|
| Welcome page | Shown when no document is open: **New document...**, **Open...** and a Recent list |
| Menu bar | File (New, Open, Open Recent, Place Image as Layer, Save, Save As, Export PNG, Close), Edit (Undo / Redo, fill, clear), Image (canvas size, crop, rotate, flip), Layer, Select, Filter, View, Window (show / hide panels), Help |
| Options bar | Per tool: brush size, hardness, mode (normal / multiply / add), opacity, flow, smoothing; fill tolerance; a hint line for the other tools |
| Toolbox (left) | Move, Rectangular Marquee, Crop, Eyedropper, Brush, Eraser, Paint Bucket, Gradient, Hand, Zoom, and the foreground / background colour |
| Canvas | Checkerboard, zoom and pan, selection outline, brush cursor |
| Right docks | **Color** (picker, hex, swatches), **Properties** (layer name, canvas, selection), **Layers** (visibility, thumbnails, blend mode, opacity, add / duplicate / move / merge / delete) |
| Status bar | Document size, zoom, pointer position |

Keys: V M C I B E G H Z pick tools, X swaps colours, D resets them, [ and ] change the brush size, Space (held) pans, Enter applies a crop, Esc deselects, mouse wheel zooms, Shift+wheel pans, middle mouse drags the view. Ctrl+N / O / S / Shift+S, Ctrl+Z, Ctrl+Shift+Z or Ctrl+Y, Ctrl+J (duplicate layer), Ctrl+E (merge down), Ctrl+A / D (select all / deselect).

Notes
- A rectangular selection limits painting, erasing, fills, gradients and filters.
- Opacity caps a whole stroke (overlapping dabs do not stack past it); flow builds up inside it.
- Undo / redo covers pixel changes to a layer (30 steps). Adding, deleting, moving or merging layers, cropping and rotating clear the history.
- Filters: invert, desaturate, brightness, contrast, blur. Export and merge with opacity or a non-normal blend run per pixel in GDScript; large canvases (over about 2000 px) take a few seconds.
- Project files (`.photocraft`, format 1 as before) store each layer as base64 PNG inside JSON. Opening a PNG / JPG / WebP / BMP / TGA makes a new document from it.

## VectorCraft

A full vector editor in the Illustrator style, written from scratch. Layout: menu bar, document tabs, toolbox (left), canvas, Properties / Layers / Libraries dock (right), hint bar, status bar.

- **Select and edit**: Selection (V, scale / rotate handles, Alt+drag duplicates, double click isolates a group), Direct Selection (A, anchors, handles, segments, Alt+click toggles corner / smooth, floating anchor bar), Lasso (Q), Rotate / Scale / Reflect (R / S / O, click sets the origin), Shape Builder, Artboard tool.
- **Draw**: Rectangle, Ellipse, Polygon (Up / Down arrows change sides), Star, Line, Pen with Bezier handles (P, click the first point to close, Enter finishes), Add / Delete / Convert anchor, Pencil, Paintbrush, Blob brush, Eraser, Scissors, Type (T). Click without dragging opens exact-size dialogs.
- **Colour**: fill and stroke chips, solid / linear / radial gradients (Gradient tool G, stop editor in the colour popup), Eyedropper (I), swatches, gradient and stroke-style libraries, Recolor.
- **Combine**: Pathfinder row (Unite, Minus Front, Intersect, Exclude, Divide, Trim, Merge, Crop, Outline, Minus Back), compound paths, clipping masks, Blend (W), Repeat (radial / grid / mirror, drag the orange centre), Gradient Mesh (U), Envelope Distort (Warp or Mesh), Perspective Grid (Shift+P) with Perspective Selection (Shift+V; keys 1 / 2 / 3 or the cube pick the plane), Dimension tool (Shift+D: linear, angular, radial, with properties), Effect menu (3D Revolve with rotation and lighting, Drop Shadow, Round Corners, Zig Zag, Warp).
- **Document**: Properties shows document settings when nothing is selected (units, artboards, rulers and grids, snap options, preferences). Layers panel with sublayers, eye / lock, rename, search, thumbnails. Artboards can be added, moved, resized and rearranged. Space pans, wheel zooms, Shift+H rotates the view.
- **Files**: `.vectorcraft` (JSON, format 2; format 1 files open and convert), **Export SVG** (live effects are flattened), **Export PNG**, Open / Place SVG (paths, shapes, text, gradients, clip paths, transforms), Place image.
- Everything is live: effects, repeats, blends and warps stay editable until you choose Object > Expand Appearance.

## EffectCraft

A motion-graphics and compositing editor, laid out like After Effects: menu bar, tool bar, **Project** panel (left), **Composition** viewer (centre), **Preview / Info / Audio** and **Properties** (right), and a **Timeline / Render Queue** at the bottom. It opens with a sample "EffectCraft Intro" composition (with a nested Lower Third) to play with. Shader work is not here: see FexCraft in the Zetra Green tab (shader maker and animator in one).

- **Project panel**: compositions, folders and footage (PNG / JPG / WebP / BMP / TGA images, WAV / OGG / MP3 audio). Search, drag items onto the viewer or timeline, drag into folders. Double-click a composition to open it; several can be open (breadcrumb tabs above the viewer).
- **Layers**: Text, Solid, Shape, Null object, Image, Audio and Composition (nested, as many levels as you like). Parenting through the pick list in the timeline. Eye / solo / lock, label colours, blending modes (Normal, Add, Multiply, Subtract), in and out points.
- **Properties**: Anchor Point, Position, Scale (link toggle), Rotation, Opacity, plus Text, Paragraph and Text Animation for text, and Shape settings (rectangle, ellipse, polygon, star, line, radial ticks, pen paths; fill, stroke, dashes, trim paths).
- **Keyframes**: the stopwatch turns animation on for a property. Changing the value at another time adds a key. In the timeline, click a key to select it, drag to move, right-click or F9 / Shift+F9 / Ctrl+Shift+F9 for Linear, Hold and Easy Ease. J / K jump between keys. P S R T A U show Position, Scale, Rotation, Opacity, Anchor, animated properties.
- **Text animators**: add an animator with a range selector (start / end / offset) to move, scale, rotate, fade, track or recolour characters one by one.
- **Effects** (Effect menu, per layer): Blur, Glow, Drop Shadow, Tint, Fill, Brightness and Contrast, Hue / Saturation, Invert, Gradient Ramp. All parameters can be keyframed.
- **Tools**: Selection (V), Hand (H or hold Space), Zoom (Z), Rotation (W), Pan Behind / anchor (Y), Shape (Q, right-click for the shape), Pen (G), Text (Ctrl+T). Snapping can be turned off.
- **Preview**: Space plays, Home / End, Page Up / Page Down step a frame. Loop, range (work area or whole comp), resolution (Auto, Full, Half, Third, Quarter). **RAM Preview** (Ctrl+0) renders the work area into memory; the green bar in the timeline shows cached frames. B / N set the work area.
- **Render Queue**: File > Add to Render Queue (Ctrl+M). Per item: PNG sequence (optional transparency), or MP4 / GIF when `ffmpeg` is installed and on the PATH. Full / Half / Quarter size, whole comp or work area.
- **Other**: Split Layer, Pre-compose, duplicate, copy / paste, undo / redo (60 steps), Save frame as PNG.
- **Files**: `.effectcraft` project files (JSON, format 2) store the whole project; footage is stored as paths. Old (format 1) shader-animation `.effectcraft` files are not opened any more; shader animation is part of FexCraft now.
- Rendering is 8 bits per channel. Playback speed depends on the composition: use RAM Preview, or a lower preview resolution, for heavy ones.

## LightCraft

A Lightroom-style photo editor. Edits are slider values, so the original file is never changed.

- **Photos**: File > Add photos / Open folder, or Add demo photos. The filmstrip shows name, format, stars and flags; click to open, arrows to move. Grid and Loupe views; Search Photos and Filter (picked, rejected, 3+ stars, 5 stars, edited).
- **Rate and flag**: keys 0-5, P (pick), X (reject), U (clear), or the bottom bar.
- **Edit**: Auto, B&W, Reset, Profile, then Light (exposure, contrast, highlights, shadows, whites, blacks), Color (temp, tint, vibrance, saturation), Effects (texture, clarity, dehaze, vignette, grain), Detail (sharpening, noise reduction), Optics (distortion, fringe), Calibration (primaries). Double-click a slider name to reset it.
- **Crop** tab: crop from each side, straighten, rotate 90 degrees, flip. **Presets** adds to the current edit. **History** steps back through this session's edits. **Info** shows size and format.
- **Copy Edit Settings** then paste to this or all photos. Hold backslash (or press Before) to see the original.
- **Export** renders the edited photo to JPEG, PNG or WebP at full size (up to 8192 px). The catalog is saved to `res://craft/catalog.lightcraft`.
- Not there: masks, healing, red-eye, tone curve, per-colour mixer, RAW, EXIF (Godot cannot read it), compare view.

## Zia

Lay out pages and write real PDF files. Since v2.4.0 the window follows an Acrobat-style layout: Menu (File / Edit / Pages / View / Help), All tools / Read / Edit / Convert / E-Sign, a Ctrl+K command search, a floating tool strip and an icon sidebar. The pages, items and PDF writer below are unchanged.

- **Pages**: add, copy, reorder, delete; A4, Letter, A5 or Legal, portrait or landscape (per page).
- **Items**: text (multi-line, Helvetica / Helvetica Bold / Times / Courier, colour), rectangles (fill and stroke), lines, images (PNG / JPG / WebP, transparency kept). Click and drag on the page to move them; edit exact numbers on the right.
- **Export PDF** writes a PDF 1.4 file. Only the four built-in PDF fonts are used (nothing embedded), and only Latin-1 characters (accents yes, other scripts show as ?).
- **PDF Info** reads an existing PDF and shows version, size, page count, title and whether it is encrypted. Counting is done on the file text, so PDFs that keep their page tree in compressed object streams may be undercounted.
- The preview uses the editor's font for every text item, so line breaks may differ slightly from the PDF.
- Images are stored compressed (Flate). If an image comes out wrong in a PDF viewer, set `COMPRESS_IMAGES` to `false` at the top of `zia_editor.gd` and tell me.
- No undo in Zia yet.

## Not there yet

- PhotoCraft: no lasso or free selection, text, free transform, brushes with textures, channels or paths (those tabs are placeholders); no PSD import.
- VectorCraft: no brushes with custom bristles / art brushes, no symbols with live instances, no text on a path or paragraph (area) text, no CMYK or Pantone colour, no AI / EPS files.
- EffectCraft: no brush / clone / eraser / roto tools, no puppet pins, no 3D layers or camera, no adjustment layers or masks, no expressions, no motion blur, fixed text shaping (no OpenType features), audio is played back but has no waveform editing, video footage is not imported.
- Zia: no viewer, no merging / splitting / editing of existing PDFs (Godot cannot render or rewrite them without a PDF library), no embedded fonts.
- DesignCraft is not started.


## PhotoCraft: New Document templates

File > New opens a template picker with the tabs Recent, Photo, Print, Art & Illustration, Web, Mobile and Film & Video. Pick a card (or double-click it), adjust the name, size, units, orientation, resolution and background on the right, then press Create. Templates are listed in `photocraft/photocraft_newdoc.gd` (`PRESETS`); add your own rows there. The largest side is limited to 8192 px.
