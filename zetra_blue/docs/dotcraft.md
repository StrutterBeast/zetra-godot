# DotCraft (Zetra Red tab)

A spreadsheet editor. Open the **Zetra Red** tab (next to Zetra Blue and Zetra Green) and click the **DotCraft** button in its top bar.
Original code written for Zetra; it follows what spreadsheet programs commonly do and uses nothing from any commercial program.

## Layout

| Area | What it does |
|---|---|
| Quick-access bar | **File** (backstage), Save, Undo, Redo, **AutoSave**, the workbook name (a dot means unsaved changes), and **Search commands** (Ctrl+Shift+P). |
| Ribbon tabs | **File**, **Home**, **Insert**, **Draw**, **Page Layout**, **Formulas**, **Data**, **Review**, **View**, **Automate**. Each tab is split into captioned groups. The ribbon scrolls sideways on a narrow window. |
| Name box | Shows the selected cell or range. Type an address, range or defined name and press Enter to jump there. |
| Formula bar | Shows and edits the raw text of the active cell. **fx** opens Insert Function. |
| Grid | 52 columns (A to AZ) by 1000 rows. Click, drag, Shift+click; click a header to select a column or row; drag a header edge to resize (double-click to auto-fit). Drag the fill handle to fill or continue a series. |
| Sheet bar | One tab per sheet, **+** to add, double-click to rename, right-click for insert / delete / move / duplicate / tab colour; the **☰** button lists every sheet. |
| Status bar | Average, Count and Sum of the selection, three view buttons (Normal, Page Layout, Page Break Preview) and a zoom slider. |

## Ribbon tabs

- **File**: Info, New, Open (recent files, CSV import), Save, Save As, Export (PDF for a sheet or the whole workbook, CSV), Print, Options, About, Close.
- **Home**: Paste (values, formats, transposed), Cut, Copy, Format Painter; font and size, **B I U S**, borders, fill and font colour; alignment, wrap, merge & centre, indent; number format, `$ % ,` and decimals; Conditional Formatting, Format as Table, Cell Styles; Insert / Delete / Format menus; AutoSum, Fill, Clear, Sort & Filter, Find & Select.
- **Insert**: tables, shapes, charts (column, bar, line, pie, scatter, area), rows, columns, sheets, comments, notes, Insert Function.
- **Draw**: Select Objects, Eraser, Pen Blue / Black / Red, Highlighter, Ink to Shape, Delete Selected.
- **Page Layout**: Themes, Margins, Orientation, Size, Print Area, Breaks, Print Titles, Gridlines and Headings (View and Print).
- **Formulas**: Insert Function, AutoSum, category menus (Financial, Logical, Text, Date & Time, Lookup & Reference, Math & Trig, More: Statistical and Information), Name Manager, Define Name, Use in Formula, Create from Selection, Trace Precedents / Dependents, Remove Arrows, Show Formulas, Error Checking, Evaluate Formula, Watch Window, Calculation Options (automatic or manual), Calculate Now (F9).
- **Data**: Get Data (CSV, pasted text), Sort A→Z / Z→A / custom, Filter, Clear, Reapply, Text to Columns, Flash Fill, Remove Duplicates, Data Validation (list, whole, decimal, date, length; Circle Invalid Data), What-If (Goal Seek), Forecast Sheet, Group / Ungroup, Subtotal, Show / Hide Detail, Data Analysis (descriptive statistics, correlation, moving average, regression, written to a new **Analysis** sheet).
- **Review**: Workbook Statistics, Check Accessibility, comments (new, delete, previous, next, show all), notes, Protect Sheet, Protect Workbook, Allow Edit Ranges.
- **View**: Normal / Page Break Preview / Page Layout, Ruler, Formula Bar, Gridlines, Headings, Zoom, 100%, Zoom to Selection, Freeze Panes, display Theme (Light, Dark, Sepia, Contrast, Mint), Interface Size, Animations.
- **Automate**: Macros, Record / Stop, Command Palette, Agent Control, Action Journal, About.

## Typing and shortcuts

Click a cell and type to replace it; F2 or double-click edits in place. Enter moves down, Tab moves right (Shift reverses both), Esc cancels, Delete clears.
Ctrl+C / X / V, Ctrl+B / I / U / 5, Ctrl+Z / Y (100 steps), Ctrl+S, Ctrl+F (find), Ctrl+H (replace), Ctrl+G (go to), Ctrl+D / R (fill down / right), Ctrl+arrows (jump), Ctrl+Shift+P (command palette), F9 (calculate), Ctrl+N / O / P.
`12%` becomes 0.12 shown as percent, `$5` becomes 5 shown as currency, `1,234` becomes 1234, dates and times are recognised.

## Formulas

Start with `=`. Operators `+ - * / ^ & %` and comparisons `= <> < > <= >=`; cells (`B2`, `$B$2`), ranges (`A1:A10`, `A:A`), other sheets (`Sheet2!A1`, `'My Sheet'!A1:B3`) and defined names. Arrays work element by element (`=SUMPRODUCT((A1:A9>5)*B1:B9)`).
Functions (150+): maths (`SUM ROUND MOD SUMPRODUCT SUMIFS …`), statistics (`AVERAGEIFS MEDIAN STDEV LARGE RANK PERCENTILE …`), logic (`IF IFS SWITCH IFERROR AND OR XOR`), text (`TEXT TEXTJOIN LEFT MID SUBSTITUTE …`), date and time (`TODAY DATE EDATE EOMONTH DATEDIF NETWORKDAYS …`), lookup (`VLOOKUP HLOOKUP XLOOKUP INDEX MATCH OFFSET INDIRECT …`), financial (`PMT FV PV NPV IRR RATE NPER …`), information (`ISNUMBER ISBLANK …`). The Insert Function dialog lists them all.
Errors: `#DIV/0!`, `#NAME?`, `#VALUE!`, `#REF!`, `#N/A`, `#NUM!`, `#CIRC!`, `#ERROR!`. Inserting or deleting rows, columns and renaming sheets rewrites the formulas that point at them.

## Macros, Agent Control and the command language

Everything in the ribbon can also be written as a command. The same language powers **macros** (Record, then Stop; they are saved inside the workbook), the **Agent Control** script runner and the **Command Palette**. Lines look like:

```
select A1:C5
set A1 "Total"          # the rest of the line is the value, so formulas with quotes work: set B1 =IF(A1>5,"big","small")
bold on
fill #ffeb9c
format currency
cf gt 100
chart column
sheet new Summary
```

Open **Automate > Agent Control > Command reference** for the full list. The **Action Journal** records everything done in the session.

## Files

- `.dotcraft`: the whole workbook (sheets, formulas, formatting, names, macros, charts, ink, protection) as JSON. Old files open unchanged.
- CSV: Import replaces the current sheet; Export writes what the sheet shows.
- PDF: gridlines, headings, fills, borders, alignment, wrapped text, repeated title rows, header / footer, conditional-format colours, page breaks and print area. Ink strokes, shapes and charts are **not** drawn in the PDF yet.
- AutoSave saves a `.dotcraft` file every 30 seconds once it has been saved once.

## Known gaps

No Spelling check, no Solver and no Sheet Right-to-Left. Charts, shapes and ink appear on screen but not in PDF export. Sheet protection passwords are only a hash check, not encryption.
