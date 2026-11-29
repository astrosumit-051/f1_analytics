"""Build report/reference.docx, the Word style sheet that report/build.sh passes to pandoc.

    python report/make_reference_docx.py      # needs pandoc and python-docx

Starts from pandoc's own default reference document and changes only its styles and
page setup: Times New Roman throughout, 12 pt body text, black headings, plain tables
with horizontal rules, smaller captions and footnotes, a shaded "Takeaway" paragraph
style for the plain-language summaries, and centred page numbers.
"""
from __future__ import annotations

import subprocess
import tempfile
from pathlib import Path

import docx
from docx.oxml import OxmlElement
from docx.oxml.ns import qn
from docx.shared import Inches

HERE = Path(__file__).resolve().parent
FONT = "Times New Roman"
MONO = "Courier New"
INK, GREY, RULE = "000000", "404040", "595959"


def el(tag, **attrs):
    e = OxmlElement(tag)
    for k, v in attrs.items():
        e.set(qn(f"w:{k}"), str(v))
    return e


def replace_child(parent, tag, new=None):
    """Drop every child with this tag, then append `new` if given."""
    for old in parent.findall(qn(tag)):
        parent.remove(old)
    if new is not None:
        parent.append(new)


def child(parent, tag):
    found = parent.find(qn(tag))
    if found is None:
        found = OxmlElement(tag)
        parent.append(found)
    return found


def fonts(name):
    return el("w:rFonts", ascii=name, hAnsi=name, cs=name, eastAsia=name)


def set_run(style, *, font=FONT, size=None, bold=None, italic=None, color=None):
    rpr = child(style, "w:rPr")
    replace_child(rpr, "w:rFonts", fonts(font))
    if size is not None:
        replace_child(rpr, "w:sz", el("w:sz", val=int(size * 2)))
        replace_child(rpr, "w:szCs", el("w:szCs", val=int(size * 2)))
    for tag, on in (("w:b", bold), ("w:bCs", bold), ("w:i", italic), ("w:iCs", italic)):
        if on is not None:
            replace_child(rpr, tag, el(tag) if on else el(tag, val=0))
    if color is not None:
        replace_child(rpr, "w:color", el("w:color", val=color))
    # Word wants rPr children in schema order; rFonts first is enough for these tags.
    rpr.insert(0, rpr.find(qn("w:rFonts")))


def set_par(style, *, before=None, after=None, line=None, align=None, keep_next=None,
            indent_left=None):
    ppr = style.find(qn("w:pPr"))
    if ppr is None:
        ppr = OxmlElement("w:pPr")
        name = style.find(qn("w:name"))
        anchor = [c for c in style if c.tag in (qn("w:name"), qn("w:basedOn"), qn("w:next"),
                                                 qn("w:link"), qn("w:uiPriority"), qn("w:qFormat"),
                                                 qn("w:semiHidden"), qn("w:unhideWhenUsed"))]
        (anchor[-1] if anchor else name).addnext(ppr)
    if keep_next is not None:
        replace_child(ppr, "w:keepNext", el("w:keepNext") if keep_next else None)
    sp = ppr.find(qn("w:spacing"))
    if sp is None:
        sp = el("w:spacing")
        ppr.append(sp)
    if before is not None:
        sp.set(qn("w:before"), str(int(before * 20)))
    if after is not None:
        sp.set(qn("w:after"), str(int(after * 20)))
    if line is not None:
        sp.set(qn("w:line"), str(int(line * 240)))
        sp.set(qn("w:lineRule"), "auto")
    if indent_left is not None:
        replace_child(ppr, "w:ind", el("w:ind", left=int(indent_left * 1440)))
    if align is not None:
        replace_child(ppr, "w:jc", el("w:jc", val=align))
    order = ["w:keepNext", "w:keepLines", "w:pBdr", "w:shd", "w:spacing", "w:ind", "w:jc", "w:outlineLvl"]
    kids = {t: ppr.find(qn(t)) for t in order}
    for t in order:
        if kids[t] is not None:
            ppr.remove(kids[t])
            ppr.append(kids[t])
    return ppr


def add_paragraph_style(styles_el, style_id, name, based_on="BodyText"):
    s = el("w:style", type="paragraph", customStyle=1, styleId=style_id)
    s.append(el("w:name", val=name))
    s.append(el("w:basedOn", val=based_on))
    s.append(el("w:qFormat"))
    styles_el.append(s)
    return s


def page_number_footer(section):
    p = section.footer.paragraphs[0]
    p.alignment = 1
    run = p.add_run()
    for kind, text in (("begin", None), (None, "PAGE"), ("end", None)):
        if kind:
            run._r.append(el("w:fldChar", fldCharType=kind))
        else:
            instr = OxmlElement("w:instrText")
            instr.set(qn("xml:space"), "preserve")
            instr.text = text
            run._r.append(instr)
    rpr = run._r.get_or_add_rPr()
    rpr.insert(0, fonts(FONT))
    rpr.append(el("w:sz", val=20))


def main():
    with tempfile.TemporaryDirectory() as tmp:
        base = Path(tmp) / "default.docx"
        subprocess.run(["pandoc", "-o", str(base), "--print-default-data-file", "reference.docx"], check=True)
        d = docx.Document(str(base))

    styles_el = d.styles.element
    by_id = {s.get(qn("w:styleId")): s for s in styles_el.findall(qn("w:style"))}

    # Document defaults: every run is Times New Roman 12 pt unless a style says otherwise.
    rpr_default = styles_el.find(qn("w:docDefaults")).find(qn("w:rPrDefault")).find(qn("w:rPr"))
    replace_child(rpr_default, "w:rFonts", fonts(FONT))
    replace_child(rpr_default, "w:sz", el("w:sz", val=24))
    replace_child(rpr_default, "w:szCs", el("w:szCs", val=24))
    rpr_default.insert(0, rpr_default.find(qn("w:rFonts")))

    set_run(by_id["Normal"], size=12)
    for sid in ("BodyText", "FirstParagraph"):
        set_run(by_id[sid], size=12)
        set_par(by_id[sid], before=6, after=6, line=1.15, align="both")
    set_run(by_id["Compact"], size=12)
    set_par(by_id["Compact"], before=0, after=3, line=1.1)

    set_run(by_id["Title"], size=22, bold=True, color=INK)
    set_par(by_id["Title"], before=96, after=12, align="center")
    set_run(by_id["Subtitle"], size=14, italic=False, color=GREY)
    set_par(by_id["Subtitle"], before=0, after=24, align="center")
    for sid in ("Author", "Date"):
        set_run(by_id[sid], size=12, color=INK)
        set_par(by_id[sid], before=0, after=4, align="center")

    for sid, size, before, after, italic in (("Heading1", 16, 22, 8, False), ("Heading2", 13, 16, 6, False),
                                              ("Heading3", 12, 12, 4, True)):
        set_run(by_id[sid], size=size, bold=True, italic=italic, color=INK)
        set_par(by_id[sid], before=before, after=after, keep_next=True)

    for sid in ("Caption", "ImageCaption", "TableCaption"):
        set_run(by_id[sid], size=10, italic=True, color=GREY)
        ppr = set_par(by_id[sid], before=2, after=14, line=1.0, align="left")
        replace_child(ppr, "w:keepLines")
        ppr.insert(0, el("w:keepLines"))
    set_par(by_id["CaptionedFigure"], before=10, after=0, align="center", keep_next=True)
    set_par(by_id["Figure"], before=10, after=0, align="center", keep_next=True)

    set_run(by_id["FootnoteText"], size=10)
    set_par(by_id["FootnoteText"], before=0, after=2, line=1.0, align="left")
    set_run(by_id["VerbatimChar"], font=MONO, size=9.5)

    # Plain-language summaries: a shaded paragraph with a rule on the left.
    take = add_paragraph_style(styles_el, "Takeaway", "Takeaway")
    set_run(take, size=12)
    ppr = set_par(take, before=6, after=12, line=1.15, align="left", indent_left=0.12)
    bdr = el("w:pBdr")
    bdr.append(el("w:left", val="single", sz=18, space=8, color=RULE))
    ppr.insert(0, bdr)
    ppr.insert(1, el("w:shd", val="clear", color="auto", fill="F2F2F2"))

    # Tables: rule above, rule under the header row, rule below; no vertical lines.
    table = by_id["Table"]
    tblpr = table.find(qn("w:tblPr"))
    borders = el("w:tblBorders")
    borders.append(el("w:top", val="single", sz=8, space=0, color=INK))
    borders.append(el("w:bottom", val="single", sz=8, space=0, color=INK))
    replace_child(tblpr, "w:tblBorders")
    tblpr.find(qn("w:tblInd")).addnext(borders)
    replace_child(tblpr, "w:jc")
    tblpr.insert(0, el("w:jc", val="center"))
    mar = tblpr.find(qn("w:tblCellMar"))
    mar.find(qn("w:top")).set(qn("w:w"), "40")
    mar.find(qn("w:bottom")).set(qn("w:w"), "40")
    for first in table.findall(qn("w:tblStylePr")):
        if first.get(qn("w:type")) == "firstRow":
            rpr = child(first, "w:rPr")
            replace_child(rpr, "w:b", el("w:b"))
            tcb = first.find(qn("w:tcPr")).find(qn("w:tcBorders"))
            tcb.find(qn("w:bottom")).set(qn("w:sz"), "6")
            tcb.find(qn("w:bottom")).set(qn("w:color"), INK)

    sec = d.sections[0]
    sec.page_width, sec.page_height = Inches(8.5), Inches(11)
    for side in ("left_margin", "right_margin", "top_margin", "bottom_margin"):
        setattr(sec, side, Inches(1))
    page_number_footer(sec)

    out = HERE / "reference.docx"
    d.save(str(out))
    print(f"wrote {out.relative_to(HERE.parent)}")


if __name__ == "__main__":
    main()
