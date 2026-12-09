"""Build the existing Word report on Windows, macOS or Linux using pandoc."""
import argparse
import os
from pathlib import Path
import shutil
import subprocess


def normalize_tables(path):
    # Pandoc's body cells use auto widths while the header has fixed widths. Word
    # can then render numeric values in different columns from their headings.
    # Keep the reference styles and proportions, but give every row the same grid.
    from docx import Document
    from docx.oxml import OxmlElement
    from docx.oxml.ns import qn
    from docx.enum.text import WD_ALIGN_PARAGRAPH
    doc = Document(path)
    section = doc.sections[0]
    available = section.page_width - section.left_margin - section.right_margin
    for table in doc.tables:
        table.autofit = False
        old = [c.width or 1 for c in table.columns]
        widths = [int(available * w / sum(old)) for w in old]
        for col, width in zip(table.columns, widths):
            col.width = width
        for row in table.rows:
            for cell, width in zip(row.cells, widths):
                cell.width = width
                for paragraph in cell.paragraphs:
                    # Dense prose in a narrow table becomes unreadably spaced when justified.
                    if paragraph.alignment == WD_ALIGN_PARAGRAPH.JUSTIFY:
                        paragraph.alignment = WD_ALIGN_PARAGRAPH.LEFT
            row._tr.get_or_add_trPr().append(OxmlElement("w:cantSplit"))
        header = table.rows[0]._tr.get_or_add_trPr()
        if not header.findall(qn("w:tblHeader")):
            header.append(OxmlElement("w:tblHeader"))
        for cell in table.rows[0].cells:
            for paragraph in cell.paragraphs:
                paragraph.paragraph_format.keep_with_next = True
    doc.save(path)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--pandoc", help="Path to a working pandoc executable")
    args = parser.parse_args()
    root = Path(__file__).resolve().parent
    candidates = [args.pandoc, shutil.which("pandoc")]
    if os.name == "nt":
        candidates.insert(1, str(Path(os.environ.get("ProgramFiles", "C:/Program Files")) /
            "RStudio/resources/app/bin/quarto/bin/tools/pandoc.exe"))
    pandoc = next((p for p in candidates if p and Path(p).is_file()), None)
    if not pandoc:
        parser.error("Pandoc is required; use --pandoc to give its path.")
    out = root / "build/undercut_window_report.docx"
    out.parent.mkdir(exist_ok=True)
    subprocess.run([pandoc, *[str(p.relative_to(root)) for p in sorted((root / "sections").glob("*.md"))],
                    "--number-sections", "--reference-doc=reference.docx", "--resource-path=.:sections",
                    "-o", str(out)], cwd=root, check=True)
    normalize_tables(out)
    print(out)


if __name__ == "__main__":
    main()
