# Zia (Zetra Blue tab)

Zia is PdfCraft and the Word-style writing tools in one editor. It was called PdfCraft before v2.6.0; old `.pdfcraft` projects still open, and new ones save as `.zia`.

Layout: tab strip, **Menu**, mode buttons (**All tools / Read / Edit / Write / Convert / E-Sign**), a **Find tools and commands** box (Ctrl+K), a tool strip, the page, an icon sidebar.

## Page tools (from PdfCraft)
Text (click the page and type; double-click to edit), box / highlight, line, image, select, hand; pages (add, duplicate, move, delete, rotate, sizes); layers, properties; typed signature and date stamp; export as PDF 1.4; PDF Info for existing PDFs.

## Writing tools (from WordCraft)
- **Styles**: Title, Heading 1, Heading 2, Body (Write mode, menu, or the Style box in Properties).
- **Bulleted / numbered lists**, **tables** (rows, columns, cell size, cells edited as tab-separated text), **table of contents** (a snapshot of your headings).
- **Header and footer** with `{page}` and `{pages}`; **Add page numbers**.
- **Find and replace** (Ctrl+F, all pages, text and tables), **word count**.
- **Document properties** (title, author, subject, keywords) written into the PDF.

## Documents
- **Extract pages** (`1,3,5-8`) to a new PDF, **Split document** every N pages into a folder, **Combine with project** (appends the pages of another `.zia` / `.pdfcraft`).
- **Export as Word (.docx)**: headings, paragraphs, tables, page breaks. Not exported: images, shapes, header / footer, exact positions.

## Not in Zia
Showing or editing existing PDF pages (Godot cannot draw PDFs), OCR, forms, comments, certificate signatures, tracked changes, mail merge, spelling. See `zia_map.md`.
