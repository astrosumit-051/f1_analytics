# Report (issue B7, #22)

Final report, December 10, 2026: the short plain-academic report and Aiden's revised
draft merged into one, following both partners' Word comments and the course rubric.
Sections 1 to 9 (`sections/01_introduction.md` to `08_limitations.md`) are the main
body: introduction, data, assumptions, model, results, validation, the dashboard,
limitations and conclusion. `09_ai_use.md` is the AI-use account, with highlighted
parts that only Sumit and Aiden can fill in. `10_appendix_technical.md` (Appendix A)
keeps the technical tables and `11_appendix_sources.md` (Appendix B) says where every
number comes from and how to rebuild it. Text in `[...]{.mark}` is highlighted yellow
in Word and marks something the authors must check before submission.

Build the Word file (needs pandoc):

```
sh report/build.sh          # writes report/build/undercut_window_report.docx
```

The Word styles (Times New Roman 12 pt, headings, tables, captions, the shaded
"In plain terms" boxes and page numbers) come from `report/reference.docx`. To change
them, edit and rerun `python report/make_reference_docx.py` (needs python-docx).

Every number in the text names the committed file it comes from. The figures, the
bootstrap ranges and the simulation counts come from the R version of the analysis
(`R/output/`, built by `Rscript R/run_all.R`); other numbers cite the Python files,
which R reproduces cell for cell (`R/README.md`). `report/figures/` keeps the earlier
Python versions of the figures for reference. Sections that
depend on the locked 2025 test (#19) say `PENDING #19` and must be filled only from
`evaluation/locked_results/test/` after that run.
