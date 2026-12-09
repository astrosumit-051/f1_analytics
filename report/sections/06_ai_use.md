# Use of AI tools

::: {custom-style="Takeaway"}
**In plain terms.** AI tools wrote most of the code and drafted much of this report. We set the question, the rules the AI had to follow and the decisions recorded in the decision log, and every number was checked against the file that produced it. This section says which tools did what, how we checked their work, where they got things wrong, and which reasoning was our own.
:::

```{=openxml}
<w:p><w:pPr><w:pStyle w:val="BodyText"/></w:pPr><w:r><w:rPr><w:b/></w:rPr><w:t xml:space="preserve">[Draft for Sumit and Aiden. Check every statement below and fill in each bracketed part in your own words before submission.]</w:t></w:r></w:p>
```

**Which tools.** We used Claude, Anthropic's AI assistant, through Claude Code
sessions that each partner started from their own Claude project. Each session worked
on one GitHub issue under written rules in the repository:^[`CLAUDE.md` and
`CONTRIBUTING.md`.] stay inside the issue's folders, never read held-out outcomes
outside the issue authorized for them, record any change to a shared definition in
the decision log, and never merge. [Sumit and Aiden: list any other AI tools you used,
for example a chat assistant for reading papers or checking R syntax, or write
"none".]

On December 9, OpenAI Codex conducted the user-requested validity audit in issue
#70: independent raw training calculations, automated numerical and interface
checks, corrections to the explorer and verification scripts, and revisions to
this report. The work preserves the archived frozen predictions and locked scores;
it is AI-assisted verification, not independent human or professional validation.

**What the repository record shows.** Between November 19 and 29, 61 commits changed
files in the project: 44 were made by Claude sessions, 16 under Aiden's account and 1
under Sumit's, written with Claude's help. All 26 pull requests were merged into the
main branch by Sumit; no AI session merged its own work.^[`git log` on the main
branch.] [Aiden: say which of your 16 commits were written or assisted by an AI tool,
and which tool.]

| Task | What the AI did | How it was checked |
| -------------------- | -------------------------------------- | -------------------------------------- |
| Data coverage and proposal revision | Wrote the coverage script and drafted revision 3 of the proposal. | The script rebuilt all 354 battles in the original data export. The scope choices were Sumit's (below). |
| Pair building and features | Wrote the pipeline that builds every pit-cycle pair and its decision-time features. | A contract checker on every handoff table; a rebuild from the raw files reproduced the tables byte for byte. |
| Models, 2024 selection and freeze | Wrote the model code, the selection rule and the freeze. | The rule was committed before the code that scored 2024. Automated tests (64 pass). The freeze pinned the model, inputs and code by hash. |
| Evaluation, bootstrap, Shiny app, extensions 2 and 4 | [Aiden: describe what AI did here and how you checked it.] | Independent tests in `evaluation/` and a hand-checked review of the scoring arithmetic. |
| Locked 2025 test and 2026 check | An AI session ran each once, after Sumit's written sign-off in the decision log. | Receipts with input hashes are committed; neither run was repeated. |
| Audit of the whole project (Nov 28) | A separate AI session reviewed the project as a grader would, using training seasons only. | Sumit accepted its fixes, which went through a pull request like any other change. |
| Simulation | Wrote the simulator, its web page and the two print figures. | Labelled as an assumption-based illustration; an in-sample check against the training seasons. |
| Port to R | Translated every Python step into R (`R/`), wrote the R Markdown walkthrough and a script that compares each R table with the Python one. | Every deterministic number matches the Python run, with one documented exception; the bootstrap ranges match exactly on the same random draws; the R code reads no 2025 or 2026 outcome (decision D-017). |
| Report and slides | Drafted the text, tables, figures and formatting, including this restructure. | A script compared every number in the text with the previous version and the committed files it cites. [Sumit and Aiden: add your own read-through.] |

Table: What AI tools did and how we checked it.

**Where the AI got things wrong, and how it was caught.** These are the clearest
cases, all found before submission:

- *Overstated claims in the report.* An earlier draft called the model close to
  calibrated in 2026. The audit showed that 2026 has only 7 successes in 44 pairs and
  that one failed pair carries 0.087 of the 0.382 log loss, so 2026 is now described,
  not claimed as a test. The same audit found that the window had been reported only
  for the plain pair, which makes it look narrower than for a typical pair (1.87 s
  against 2.08 s at the 25% point), and that the report never said the window is
  conditional on the rival responding. Both are now in the main text.
- *Promises left out.* Four analyses promised in the proposal were missing: the
  curve at other horizons, the no-response rate, the matched comparison and the
  conditions that shift the window. They were added on the training seasons only.
- *A rounding slip.* Rebuilding the window table in R showed that the report gave a
  6% chance at a 5 s gap for a one-lap response, where the model gives 5.47%, which
  rounds to 5%. It was corrected before submission.
- *Code faults.* Tests and review caught a model fit that failed to converge on some
  bootstrap resamples, a bootstrap identifier leaking into the prediction grid, a
  wrong evidence label and a package version pin. Each fix is its own commit.
- *A look at 2025 before the freeze.* An earlier companion prototype computed some
  2025 scores before the model was frozen. It was caught in review and recorded before
  the locked test, and none of its numbers are used.^[Decision D-011.] [Aiden: say
  how this prototype was produced.]

**What we decided ourselves.** The AI proposed; people decided. Every entry in the
decision log names the person who approved it. Most were drafted by an AI session and
approved by Sumit, and several record that Aiden had not yet reviewed them. Decisions
that came from us include:

- the scope set on November 19: gaps up to 6 s, rivals who do not stop within three
  laps reported as their own outcome, and cars between the two drivers used as a
  feature rather than a filter;^[`README.md`, scope decisions of November 19, 2026.]
- the season split and the rule that 2025 is opened once, only after a written
  freeze;
- the sign-off for the freeze, the locked test and the 2026 check;
- accepting the audit's fixes, and labelling the simulation as an illustration rather
  than evidence;
- asking for this report to be rewritten for strategists rather than statisticians.

[Sumit and Aiden: in a short paragraph each, in your own words, explain the reasoning
that was yours. For example: why you chose the undercut question; why a three-lap
outcome and a random intercept make sense to you; which AI suggestions you rejected
or changed, and why; and what you checked by hand. Name anything you could not
check.]

**Limits of this account.** An AI checking another AI's work can share its blind
spots, so the audit is not a substitute for our own review. The commit counts measure
who typed the change, not who did the thinking. [Sumit and Aiden: add anything else
a reader should know.]
