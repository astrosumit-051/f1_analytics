# Report (issue B7, #22)

Draft assembled on Nov 21, 2026 for Aiden's review. Sumit's sections (data, cohort,
model) are in `sections/02_data.md`, `03_cohort.md` and `04_model.md`; the rest is a
draft for Aiden to edit and own.

Build the Word file (needs pandoc):

```
sh report/build.sh          # writes report/build/undercut_window_report.docx
```

The Word styles (Times New Roman 12 pt, headings, tables, captions, the shaded
"In plain terms" boxes and page numbers) come from `report/reference.docx`. To change
them, edit and rerun `python report/make_reference_docx.py` (needs python-docx).

Every number in the text names the committed file it comes from. Sections that
depend on the locked 2025 test (#19) say `PENDING #19` and must be filled only from
`evaluation/locked_results/test/` after that run.
