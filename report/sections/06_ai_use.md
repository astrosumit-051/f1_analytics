# Use of AI tools

```{=openxml}
<w:p><w:pPr><w:pStyle w:val="BodyText"/></w:pPr><w:r><w:rPr><w:b/></w:rPr><w:t xml:space="preserve">[Draft for Sumit and Aiden. Check every statement below and fill in each bracketed part in your own words before submission.]</w:t></w:r></w:p>
```

We used Claude, Anthropic's AI assistant, through Claude Code sessions. Each session
worked on one GitHub issue under written rules kept in the repository: stay inside the
issue's folders, never read held-out outcomes outside the issue authorised for them,
record any change to a shared definition in the decision log, and never merge. AI
tools wrote most of the code and drafted much of this report. All pull requests were
merged by Sumit, and no AI session merged its own work. [Sumit and Aiden: list any
other AI tools you used, or write "none". Aiden: say which of your commits were
written or assisted by an AI tool.]

| Task | What the AI did | How it was checked |
| -------------------- | -------------------------------------- | -------------------------------------- |
| Data and pairs | Wrote the coverage script and the pipeline that builds every pair and its features. | It rebuilt all 354 battles in the original export, and a rebuild from raw reproduced the tables exactly. |
| Models, selection and freeze | Wrote the model code, the 2024 selection rule and the freeze. | The rule was committed before 2024 was scored. Automated tests pass. |
| Evaluation and extensions | [Aiden: describe what AI did here and how you checked it.] | Independent tests and a hand-checked review of the scoring. |
| Locked 2025 test and 2026 check | Ran each once, after Sumit's written sign-off. | Receipts with input hashes are committed. Neither run was repeated. |
| Port to R | Translated every Python step into R. | Every deterministic number matches the Python run, and the R code reads no 2025 or 2026 outcome. |
| Report and slides | Drafted the text, tables, figures and formatting. | Numbers were checked against the committed files. [Sumit and Aiden: add your own read-through.] |

Table: What AI tools did and how we checked it.

**Where the AI got things wrong.** An audit by a separate AI session found that an
earlier draft overstated how well the model fitted 2026, reported the window only for
the plain pair, and left out four analyses promised in the proposal. All were fixed.
Tests also caught a rounding slip and several code faults, and review caught an early
prototype that had looked at 2025 before the model was frozen; none of its numbers are
used. [Aiden: say how this prototype was produced.] Late in the project we doubted
the model ourselves: the explorer gave a 93% chance with nine cars between at a 1 s
gap. A training-only check that we asked for found no coding error but a model
stretched beyond its data (Section 4.3), and we changed the explorer, the Pit Wall
Assistant and this report to match, and took cars between out of the explorer's controls. [Aiden: add one line on using
OpenAI Codex for the December 9 validity audit, issue #70.]

**What we decided ourselves.** The AI made proposals, and people made the decisions.
Ours included the scope (gaps up to 6 s, cars between the two used as a feature), the
season split and the rule that 2025 is opened only once, the sign-offs for the freeze
and the locked test, labelling the simulation as an illustration, and, once we doubted
the full model, keeping it as the tested model while presenting only the gap, delay and
pace as reliable.

[Sumit and Aiden: in a short paragraph each, in your own words, explain the reasoning
that was yours. For example, why you chose the undercut question, why a three-lap
outcome and a random intercept make sense to you, which AI suggestions you rejected or
changed, and what you checked by hand.]
