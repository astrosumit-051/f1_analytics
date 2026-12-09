# Report (issue B7, #22)

Draft assembled on Nov 21, 2026 for Aiden's review and restructured on Nov 29 for
readers on a pit wall, following the course rubric. Sections 1 to 5
(`sections/01_introduction.md` to `05_limitations.md`) are the plain-language main
body; `06_ai_use.md` is the AI-use account, with bracketed parts that only Sumit and
Aiden can fill in; `07_appendix_technical.md` (Appendix A) keeps the full technical
detail and `08_appendix_sources.md` (Appendix B) says how to rebuild every number.

Build the Word file (needs pandoc):

```
sh report/build.sh          # writes report/build/undercut_window_report.docx
python report/build.py      # same output; locates RStudio's pandoc on Windows
```

The Word styles (Times New Roman 12 pt, headings, tables, captions, the shaded
"In plain terms" boxes and page numbers) come from `report/reference.docx`. To change
them, edit and rerun `python report/make_reference_docx.py` (needs python-docx).

Every number in the text names the committed file it comes from. The figures, the
bootstrap ranges and the simulation counts come from the R version of the analysis
(`R/output/`, built by `Rscript R/run_all.R`); other numbers cite the Python files,
which R reproduces cell for cell (`R/README.md`). `report/figures/` keeps the earlier
Python versions of the figures for reference. The saved 2025 evaluation and partial
2026 check are included from `evaluation/locked_results/`; neither is rerun.

The December 9 validity revision (#70, D-019) corrects calibration inference,
missing-outcome sensitivity and causal language; documents retrospective circuit
features; and describes delivered work and remaining operational work.
`evaluation/audit_2026_12_09.json` records the raw-training checks and fingerprints
of unchanged archived results. The AI-use section still has author-only fields;
human review and completion of those fields remain outstanding.
