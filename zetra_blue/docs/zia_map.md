# Zia feature map

Zia uses the GitHub projects **storytold/pdfcraft** and **storytold/wordcraft** (ArtCraft team, MIT OR Apache-2.0) as a *feature map*: their READMEs say what a PDF workbench and a word processor should offer, and this table says what Zia has. **No code was copied**; both are Rust, Zia is GDScript, written from scratch. ArtCraft names and logos are trademarks of their owners and are not used.

| From | Feature | Zia |
|---|---|---|
| PdfCraft | Organize pages (rotate, delete, move, duplicate, insert blank) | Yes (Pages menu / panel) |
| PdfCraft | Combine files | Yes: Combine with project (Zia projects, not arbitrary PDFs) |
| PdfCraft | Extract pages | Yes |
| PdfCraft | Split every N pages | Yes |
| PdfCraft | Document properties (title, author, subject, keywords) | Yes (written to the PDF) |
| PdfCraft | Command palette (Ctrl+K), All tools catalogue | Yes |
| PdfCraft | Light and dark theme | Yes |
| PdfCraft | Find in document | Yes (Ctrl+F) |
| PdfCraft | Bookmarks / page list | Basic (panel lists pages and text) |
| PdfCraft | Read existing PDFs, forms, comments, layers, passwords, OCR | No (page count / title only) |
| PdfCraft | Undo history | Partial |
| WordCraft | Styles (Title, headings, body) | Yes |
| WordCraft | Lists | Yes |
| WordCraft | Tables | Yes (basic grid) |
| WordCraft | Table of contents | Yes (snapshot) |
| WordCraft | Header / footer, page numbers | Yes |
| WordCraft | Find and replace, word count | Yes |
| WordCraft | .docx export | Yes (text, tables; no images or exact layout) |
| WordCraft | .docx import | No |
| WordCraft | Track changes, mail merge, references, spelling and grammar, 422 commands via CLI / MCP | No |

Zia keeps its own pages-with-items model (like PdfCraft in Zetra Blue before), so a Word-style document is laid out by position, not reflowed text.
